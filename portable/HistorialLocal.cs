using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;

namespace Pizarra
{
    public sealed partial class ActividadLocal
    {
        Historial historial;
        public Historial Archivo { get { lock (grupos) return historial; } }

        // Instantáneas de lectura sin consultar filas ni tomar el bloqueo del receptor.
        public DateTime? PrimeraRecepcion => Volatile.Read(ref periodo)?.Desde;
        public Historial HistorialActual => Volatile.Read(ref historial);

        public bool ConfigurarHistorial(string carpeta)
        {
            Historial anterior;
            lock (grupos)
            {
                if (cerrado && !string.IsNullOrEmpty(carpeta)) return false;
                anterior = historial;
                historial = string.IsNullOrEmpty(carpeta) ? null : new Historial(carpeta);
            }
            return anterior == null || anterior.Cerrar();
        }

        // El receptor solo actualiza contadores. El temporizador escribe una instantánea
        // por día y periodo, sin bloquear la recepción de nuevas peticiones durante la E/S.
        public sealed class Historial
        {
            const int MaxFilas = 1024;
            const int MaxPendientes = 8;

            // La RC1 no guardaba la cobertura. Nunca inferirla de los importes o errores.
            public sealed class Resumen
            {
                public int? Esquema { get; internal set; }
                public DateTime Desde { get; internal set; }
                public DateTime Hasta { get; internal set; }
                public int Sesion { get; internal set; }
                public int Agente { get; internal set; }
                public string Modelo { get; internal set; }
                public long? SinCache { get; internal set; }
                public long? EnCache { get; internal set; }
                public long? Salida { get; internal set; }
                public long? Tokens { get; internal set; }
                public decimal? CreditosEstimados { get; internal set; }
                public int Errores { get; internal set; }
                public int Canceladas { get; internal set; }
                public long? Finalizadas { get; internal set; }
                public long? ConTotal { get; internal set; }
                public long? ConDesglose { get; internal set; }
                public long? ConTarifa { get; internal set; }
                public long? Estimables { get; internal set; }
            }

            sealed class Bloque
            {
                public DateTime Dia;
                public string Ruta;
                public Dictionary<(int, int, string), (DateTime Desde, Fila Datos)> Filas =
                    new Dictionary<(int, int, string), (DateTime, Fila)>();
                public int Revision;
            }

            readonly string carpeta;
            readonly Timer reloj;
            readonly object escritura = new object();
            readonly List<Bloque> pendientes = new List<Bloque>();
            Bloque actual;
            bool cerrado;
            volatile bool fallo, incompleto;
            public bool Error => fallo || incompleto;
            volatile bool pendiente;
            long ultimoGuardado;
            public bool Pendiente => pendiente;
            public DateTime? UltimoGuardadoUtc {
                get {
                    long ticks = Interlocked.Read(ref ultimoGuardado);
                    return ticks == 0 ? (DateTime?)null : new DateTime(ticks, DateTimeKind.Utc);
                }
            }

            internal Historial(string ruta)
            {
                carpeta = ruta;
                reloj = new Timer(_ => Guardar(), null, Timeout.Infinite, Timeout.Infinite);
            }

            internal void NuevoPeriodo() { lock (pendientes) actual = null; }

            static bool NombreValido(string nombre, out DateTime dia)
            {
                dia = default;
                return ((nombre.Length == 46 && nombre.EndsWith(".json", StringComparison.Ordinal)) ||
                    (nombre.Length == 50 && nombre.EndsWith(".json.tmp", StringComparison.Ordinal))) &&
                    nombre[8] == '-' && nombre.Substring(9, 32).All(c => c >= '0' && c <= '9' || c >= 'a' && c <= 'f') &&
                    DateTime.TryParseExact(nombre.Substring(0, 8), "yyyyMMdd", CultureInfo.InvariantCulture,
                        DateTimeStyles.None, out dia);
            }

            public static FileInfo[] Archivos(string ruta)
            {
                var dir = new DirectoryInfo(ruta);
                if (!dir.Exists) return Array.Empty<FileInfo>();
                if ((dir.Attributes & FileAttributes.ReparsePoint) != 0) throw new IOException();
                return dir.EnumerateFiles().Where(f => NombreValido(f.Name, out _) &&
                    (f.Attributes & FileAttributes.ReparsePoint) == 0).ToArray();
            }

            // El temporizador no puede escribir durante esta rotación. Las peticiones
            // posteriores se guardarán en otro archivo, fuera de la lista de borrado.
            public FileInfo[] PrepararBorrado()
            {
                lock (escritura)
                {
                    if (cerrado) throw new ObjectDisposedException(nameof(Historial));
                    var archivos = Archivos(carpeta);
                    lock (pendientes)
                    {
                        reloj.Change(Timeout.Infinite, Timeout.Infinite);
                        pendientes.Clear();
                        pendiente = false;
                        Interlocked.Exchange(ref ultimoGuardado, 0);
                        actual = null;
                        incompleto = fallo = false;
                    }
                    return archivos;
                }
            }

            // Un bloque es una instantánea completa. No sumar filas de un bloque
            // corrupto ni pasar los créditos por una conversión intermedia a double.
            public static Resumen[] Leer(string ruta)
            {
                var archivo = new FileInfo(ruta);
                if (archivo.Extension != ".json" || !NombreValido(archivo.Name, out var dia) ||
                    (archivo.Attributes & FileAttributes.ReparsePoint) != 0 ||
                    (archivo.Directory.Attributes & FileAttributes.ReparsePoint) != 0)
                    throw new InvalidDataException();
                using var flujo = archivo.OpenRead();
                if (flujo.Length > 1024 * 1024) throw new InvalidDataException();
                using var doc = JsonDocument.Parse(flujo, new JsonDocumentOptions { MaxDepth = 3 });
                int n = doc.RootElement.GetArrayLength();
                if (n == 0 || n > MaxFilas) throw new InvalidDataException();
                var claves = new HashSet<(int, int, string)>();
                var filas = new Resumen[n];
                int i = 0;
                foreach (var json in doc.RootElement.EnumerateArray())
                {
                    bool nuevo = json.TryGetProperty("Esquema", out var esquema);
                    if ((nuevo && esquema.GetInt32() != 2) ||
                        json.EnumerateObject().Count() != (nuevo ? 18 : 12)) throw new InvalidDataException();
                    if (i > 0 && nuevo != filas[0].Esquema.HasValue) throw new InvalidDataException();
                    long? Tokens(string nombre)
                    {
                        var valor = json.GetProperty(nombre);
                        return valor.ValueKind == JsonValueKind.Null ? null : valor.GetInt64();
                    }
                    var importe = json.GetProperty("CreditosEstimados");
                    var r = filas[i++] = new Resumen {
                        Desde = json.GetProperty("Desde").GetDateTimeOffset().DateTime,
                        Hasta = json.GetProperty("Hasta").GetDateTimeOffset().DateTime,
                        Sesion = json.GetProperty("Sesion").GetInt32(), Agente = json.GetProperty("Agente").GetInt32(),
                        Modelo = json.GetProperty("Modelo").GetString(),
                        SinCache = Tokens("SinCache"), EnCache = Tokens("EnCache"),
                        Salida = Tokens("Salida"), Tokens = Tokens("Tokens"),
                        CreditosEstimados = importe.ValueKind == JsonValueKind.Null ? null : importe.GetDecimal(),
                        Errores = json.GetProperty("Errores").GetInt32(), Canceladas = json.GetProperty("Canceladas").GetInt32()
                    };
                    bool desglose = r.SinCache.HasValue;
                    if (r.Desde.Date != dia || r.Hasta.Date != dia || r.Sesion <= 0 || r.Agente < 0 ||
                        (r.Modelo != "Otro" && !EstimarCreditos(r.Modelo, 0, 0, 0).HasValue) ||
                        !claves.Add((r.Sesion, r.Agente, r.Modelo)) ||
                        r.Errores < 0 || r.Canceladas < 0 || r.Tokens < 0 || r.CreditosEstimados < 0 ||
                        r.SinCache < 0 || r.EnCache < 0 || r.Salida < 0 ||
                        desglose != r.EnCache.HasValue || desglose != r.Salida.HasValue ||
                        (desglose && (decimal?)r.SinCache + r.EnCache + r.Salida != r.Tokens) ||
                        r.CreditosEstimados.HasValue != (desglose && r.Modelo != "Otro"))
                        throw new InvalidDataException();
                    if (!nuevo) continue;
                    r.Esquema = 2;
                    r.Finalizadas = json.GetProperty("Finalizadas").GetInt64();
                    r.ConTotal = json.GetProperty("ConTotal").GetInt64();
                    r.ConDesglose = json.GetProperty("ConDesglose").GetInt64();
                    r.ConTarifa = json.GetProperty("ConTarifa").GetInt64();
                    r.Estimables = json.GetProperty("Estimables").GetInt64();
                    if (r.Finalizadas < (long)r.Errores + r.Canceladas || r.Finalizadas < r.ConTotal ||
                        r.ConTotal < r.ConDesglose || r.ConDesglose < 0 ||
                        r.ConTarifa != (r.Modelo == "Otro" ? 0 : r.Finalizadas) ||
                        r.Estimables != (r.Modelo == "Otro" ? 0 : r.ConDesglose) ||
                        r.Tokens.HasValue != (r.ConTotal > 0) ||
                        desglose != (r.ConTotal > 0 && r.ConTotal == r.ConDesglose))
                        throw new InvalidDataException();
                }
                return filas;
            }

            internal void Anotar(Fila datos, string estado, JsonElement uso)
            {
                // Nunca persistir texto arbitrario recibido del cliente, ni los identificadores de Codex.
                string modelo = EstimarCreditos(datos.Modelo, 0, 0, 0).HasValue ? datos.Modelo : "Otro";
                var clave = (datos.Sesion, datos.Agente, modelo);
                lock (pendientes)
                {
                    if (actual == null || actual.Dia != datos.Ultima.Date)
                    {
                        // Mantener acotada la memoria incluso si el disco deja de responder.
                        if (pendientes.Count >= MaxPendientes) { incompleto = true; return; }
                        actual = new Bloque { Dia = datos.Ultima.Date,
                            Ruta = Path.Combine(carpeta, datos.Ultima.ToString("yyyyMMdd", CultureInfo.InvariantCulture)
                                + "-" + Guid.NewGuid().ToString("N") + ".json") };
                    }
                    if (!actual.Filas.TryGetValue(clave, out var registro))
                    {
                        if (actual.Filas.Count >= MaxFilas) { incompleto = true; return; }
                        registro = (datos.Ultima, new Fila { Sesion = datos.Sesion, Agente = datos.Agente, Modelo = modelo });
                        actual.Filas.Add(clave, registro);
                    }
                    var fila = registro.Datos;
                    fila.Ultima = datos.Ultima;
                    if (estado == "failed") fila.Errores++;
                    if (estado == "cancelled") fila.Canceladas++;
                    // Pre solo determina el intervalo. El cierre pertenece al día
                    // en que llega, incluso sin inicio previo o sin token_usage.
                    if (!string.IsNullOrEmpty(estado)) SumarTokens(fila, uso);
                    actual.Revision++;
                    if (pendientes.Count == 0)
                    {
                        pendiente = true;
                        reloj.Change(10000, Timeout.Infinite);
                    }
                    if (!pendientes.Contains(actual)) pendientes.Add(actual);
                }
            }

            void Guardar(Bloque bloque)
            {
                int revision;
                Resumen[] filas;
                lock (pendientes)
                {
                    revision = bloque.Revision;
                    filas = bloque.Filas.Values.Select(r => new Resumen {
                        Esquema = 2, Desde = r.Desde, Hasta = r.Datos.Ultima,
                        Sesion = r.Datos.Sesion, Agente = r.Datos.Agente, Modelo = r.Datos.Modelo,
                        SinCache = r.Datos.SinCache, EnCache = r.Datos.EnCache,
                        Salida = r.Datos.Salida, Tokens = r.Datos.Tokens,
                        CreditosEstimados = r.Datos.CreditosEstimados,
                        Errores = r.Datos.Errores, Canceladas = r.Datos.Canceladas,
                        Finalizadas = r.Datos.Finalizadas, ConTotal = r.Datos.ConTotal,
                        ConDesglose = r.Datos.ConDesglose, ConTarifa = r.Datos.ConTarifa, Estimables = r.Datos.Estimables
                    }).ToArray();
                }
                if ((Directory.CreateDirectory(carpeta).Attributes & FileAttributes.ReparsePoint) != 0)
                    throw new IOException();
                var temporal = bloque.Ruta + ".tmp";
                // No sobrescribir un temporal ajeno ni seguir enlaces.
                var flujo = new FileStream(temporal, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                try
                {
                    using (flujo) JsonSerializer.Serialize(flujo, filas);
                    File.Move(temporal, bloque.Ruta, true);
                    Interlocked.Exchange(ref ultimoGuardado, DateTime.UtcNow.Ticks);
                }
                finally { File.Delete(temporal); }
                lock (pendientes)
                    if (revision == bloque.Revision) pendientes.Remove(bloque);
            }

            public bool Guardar()
            {
                lock (escritura)
                {
                    if (cerrado) return !Error;
                    Bloque[] bloques;
                    lock (pendientes) bloques = pendientes.ToArray();
                    // Si un archivo está ocupado, guardar el resto y reintentar
                    // solo las instantáneas fallidas o actualizadas durante la E/S.
                    bool error = false;
                    foreach (var bloque in bloques)
                    {
                        try { Guardar(bloque); }
                        catch (Exception) { error = true; }
                    }
                    fallo = error;
                    lock (pendientes)
                    {
                        pendiente = pendientes.Count != 0;
                        if (pendiente) reloj.Change(10000, Timeout.Infinite);
                    }
                    return !Error;
                }
            }

            internal bool Cerrar()
            {
                lock (escritura)
                {
                    bool resultado = Guardar();
                    cerrado = true;
                    reloj.Dispose();
                    return resultado;
                }
            }
        }
    }
}
