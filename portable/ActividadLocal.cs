using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Pizarra
{
    // MCP sin sesión. Solo se carga con consentimiento y no depende del hilo de WinForms.
    public sealed partial class ActividadLocal : IDisposable
    {
        public sealed class Fila
        {
            public int Sesion, Agente, Errores, Canceladas;
            public long Finalizadas, ConTotal, ConDesglose, ConTarifa, Estimables;
            public int Pendientes;
            public string Modelo, Estado;
            public long? Tokens, SinCache, EnCache, Salida, Milisegundos;
            public decimal? CreditosEstimados;
            public DateTime Ultima;
            public string Limitacion;
            internal Fila Copiar() => (Fila)MemberwiseClone();
        }

        // La interfaz solo conserva esta identidad. Las referencias de cálculo no salen del receptor.
        public sealed class MarcaSesion
        {
            public int Sesion { get; }
            public DateTime Desde { get; } = DateTime.Now;
            public int PendientesIniciales { get; }

            internal MarcaSesion(int sesion, int pendientes)
            {
                Sesion = sesion;
                PendientesIniciales = pendientes;
            }
        }

        public sealed class Periodo
        {
            public DateTime Desde { get; } = DateTime.Now;
            readonly long inicio = Environment.TickCount64;
            public TimeSpan Transcurrido => TimeSpan.FromMilliseconds(Environment.TickCount64 - inicio);
        }

        sealed class Grupo
        {
            public int Numero, Hijos;
            public Dictionary<string, Agente> Agentes = new Dictionary<string, Agente>();
        }
        sealed class Agente
        {
            public Fila Datos = new Fila();
            public Dictionary<string, long> Inicios = new Dictionary<string, long>();
        }

        readonly Dictionary<string, Grupo> grupos = new Dictionary<string, Grupo>();
        // Los cierres recientes sobreviven al borrado de la vista y a la expulsión de filas.
        // No se escriben en disco ni mantienen referencias a las filas retiradas.
        const int MaxCierres = 8192;
        readonly HashSet<(string,string,string)> cerrados = new HashSet<(string,string,string)>();
        readonly Queue<(string,string,string)> orden = new Queue<(string,string,string)>();
        public bool Recortada { get; private set; }
        readonly TcpListener servidor;
        readonly string enlace;
        int sesiones, conexiones, revision;
        Periodo periodo;
        public Periodo Acumulacion { get { lock (grupos) return periodo; } }
        public int Revision => Volatile.Read(ref revision);
        volatile bool cerrado;
        public bool Cerrado => cerrado;
        public int Puerto { get; private set; }

        public ActividadLocal(int puerto, string clave)
        {
            if (string.IsNullOrEmpty(clave)) throw new ArgumentException();
            enlace = clave;
            servidor = new TcpListener(IPAddress.Loopback, puerto);
            servidor.ExclusiveAddressUse = true;
            servidor.Start(32);
            Puerto = ((IPEndPoint)servidor.LocalEndpoint).Port;
            _ = Escuchar();
        }

        public void Dispose()
        {
            // El mismo bloqueo que Registrar fija el corte incluso para conexiones en curso.
            lock (grupos) cerrado = true;
            try { servidor?.Stop(); }
            finally
            {
                try { ConfigurarHistorial(null); }
                finally { Limpiar(); }
            }
        }

        public void Limpiar()
        {
            lock (grupos)
            {
                InvalidarMarca();
                grupos.Clear();
                Recortada = false;
                if (cerrado) { cerrados.Clear(); orden.Clear(); }
                sesiones = 0;
                periodo = null;
                historial?.NuevoPeriodo();
                Interlocked.Increment(ref revision);
            }
        }

        static Fila Mostrar(Agente agente)
        {
            var fila = agente.Datos.Copiar();
            fila.Pendientes = agente.Inicios.Count;
            if (fila.Pendientes != 0)
                fila.Estado = agente.Inicios.Values.Any(i => Environment.TickCount64 - i < 300000)
                    ? "En curso" : "Sin confirmar";
            return fila;
        }

        public Fila[] Consultar()
        {
            lock (grupos)
                return grupos.Values.SelectMany(g => g.Agentes.Values).Select(Mostrar)
                    .OrderBy(f => f.Sesion).ThenBy(f => f.Agente).ToArray();
        }

        // Una sesión puede tener el principal (0) y hasta MaxAgentes subagentes.
        // Es una sola referencia acotada, sin identificadores de solicitudes ni historial.
        const int MaxAgentes = 128;
        MarcaSesion marca;
        Fila[] alMarcar;
        bool marcaPerdida;
        public MarcaSesion Marca { get { lock (grupos) return marca; } }
        public bool MarcaPerdida { get { lock (grupos) return marcaPerdida; } }

        void InvalidarMarca()
        {
            if (marca == null) return;
            marca = null;
            alMarcar = null;
            marcaPerdida = true;
        }

        public bool MarcarInicio(int sesion, Periodo esperado, MarcaSesion anterior)
        {
            lock (grupos)
            {
                // Impide que una confirmación antigua se aplique a un número de sesión reutilizado.
                if (cerrado || esperado == null || periodo != esperado || anterior != marca) return false;
                var grupo = grupos.Values.FirstOrDefault(g => g.Numero == sesion);
                if (grupo == null) return false;
                var inicio = new Fila[MaxAgentes + 1];
                int pendientes = 0;
                foreach (var agente in grupo.Agentes.Values)
                {
                    var fila = agente.Datos.Copiar();
                    fila.Pendientes = agente.Inicios.Count;
                    pendientes += fila.Pendientes;
                    fila.Modelo = fila.Estado = null;
                    fila.Ultima = default;
                    fila.Milisegundos = null;
                    inicio[fila.Agente] = fila;
                }
                alMarcar = inicio;
                marca = new MarcaSesion(sesion, pendientes);
                marcaPerdida = false;
                return true;
            }
        }

        public Fila[] ConsultarDesdeMarca(MarcaSesion esperada)
        {
            lock (grupos)
            {
                if (cerrado || esperada == null || esperada != marca) return null;
                var grupo = grupos.Values.FirstOrDefault(g => g.Numero == marca.Sesion);
                return grupo?.Agentes.Values.Select(DesdeMarca).OrderBy(f => f.Agente).ToArray();
            }
        }

        Fila DesdeMarca(Agente agente)
        {
            var fila = Mostrar(agente);
            var anterior = alMarcar[fila.Agente] ?? new Fila();
            fila.Finalizadas -= anterior.Finalizadas;
            fila.ConTotal -= anterior.ConTotal;
            fila.ConDesglose -= anterior.ConDesglose;
            fila.ConTarifa -= anterior.ConTarifa;
            fila.Estimables -= anterior.Estimables;
            fila.Errores -= anterior.Errores;
            fila.Canceladas -= anterior.Canceladas;
            // Solo cuentan los cierres posteriores al corte. Los pendientes son el estado actual.
            fila.Modelo = anterior.Modelo ?? "—";
            if (fila.Finalizadas == 0)
            {
                fila.Tokens = fila.SinCache = fila.EnCache = fila.Salida = 0;
                fila.CreditosEstimados = 0m;
                fila.Milisegundos = null;
                if (fila.Pendientes == 0) fila.Estado = "Sin cierres";
                if (fila.Pendientes == anterior.Pendientes) fila.Ultima = default;
                return fila;
            }
            if (fila.ConTotal == 0)
            {
                fila.Tokens = fila.SinCache = fila.EnCache = fila.Salida = null;
                fila.CreditosEstimados = null;
                fila.Limitacion = "Sin totales válidos desde la marca.";
                return fila;
            }

            // Tras un desglose o una tarifa ausentes, el acumulado puede haber descartado
            // una suma. En ese caso no se puede reconstruir el intervalo restando ceros.
            fila.Tokens -= anterior.Tokens ?? 0;
            fila.SinCache -= anterior.SinCache ?? 0;
            fila.EnCache -= anterior.EnCache ?? 0;
            fila.Salida -= anterior.Salida ?? 0;
            fila.CreditosEstimados -= anterior.CreditosEstimados ?? 0m;
            if (fila.ConTotal < fila.Finalizadas)
                fila.Limitacion = "Subtotal de cierres con total válido.";
            if (!fila.SinCache.HasValue || !fila.CreditosEstimados.HasValue)
                fila.Limitacion = (fila.Limitacion == null ? "" : fila.Limitacion + " ") +
                    "El acumulado no permite calcular las cifras con guion.";
            return fila;
        }

        static string Campo(JsonElement a, string nombre)
        {
            var s = a.GetProperty(nombre).GetString();
            if (string.IsNullOrWhiteSpace(s) || s.Length > 128 || s.Any(char.IsControl))
                throw new FormatException();
            return s;
        }

        static long? Contador(JsonElement uso, string nombre)
        {
            if (uso.TryGetProperty(nombre,out var valor) && valor.ValueKind == JsonValueKind.Number &&
                valor.TryGetInt64(out long n) && n >= 0) return n;
            return null;
        }

        // Créditos por millón a velocidad estándar, revisados el 29/12/2026.
        // https://help.openai.com/en/articles/12642688-chatgpt-rate-card-for-plus-pro-and-business
        static decimal? EstimarCreditos(string modelo, long sinCache, long enCache, long salida)
        {
            decimal Calcular(decimal entrada, decimal cache, decimal generacion) =>
                (sinCache * entrada + enCache * cache + salida * generacion) / 1000000m;
            switch (modelo)
            {
                case "gpt-6.3-astra":
                case "gpt-6.2-astra": return Calcular(200m, 10m, 1000m);
                case "gpt-6.2-sol":
                case "gpt-6.1-sol": return Calcular(50m, 2.5m, 250m);
                case "gpt-6.1-terra": return Calcular(25m, 1.25m, 125m);
                case "gpt-6-astra": return Calcular(250m, 25m, 1250m);
                case "gpt-6-sol": return Calcular(50m, 5m, 250m);
                case "gpt-6-luna": return Calcular(2.5m, 0.25m, 12.5m);
                case "gpt-5.6-sol": return Calcular(125m, 12.5m, 750m);
                case "gpt-5.6-terra": return Calcular(50m, 5m, 300m);
                case "gpt-5.6-luna": return Calcular(5m, 0.5m, 30m);
                case "gpt-5.3-codex":
                case "gpt-5.2": return Calcular(43.75m, 4.375m, 350m);
                default: return null;
            }
        }

        static void SumarTokens(Fila datos, JsonElement uso)
        {
            datos.Finalizadas++;
            bool tarifa = EstimarCreditos(datos.Modelo,0,0,0).HasValue;
            if (tarifa) datos.ConTarifa++;
            if (uso.ValueKind != JsonValueKind.Object) return;
            var total = Contador(uso,"total_tokens");
            if (!total.HasValue || total.Value > long.MaxValue - (datos.Tokens ?? 0)) return;
            datos.ConTotal++;
            datos.Tokens = (datos.Tokens ?? 0) + total.Value;
            var entrada = Contador(uso,"input_tokens");
            var cache = Contador(uso,"cached_input_tokens");
            var salida = Contador(uso,"output_tokens");
            // La caché ya forma parte de la entrada. El razonamiento ya forma parte de la salida.
            bool razonamientoValido = !uso.TryGetProperty("reasoning_output_tokens",out var razonamiento)
                || razonamiento.ValueKind == JsonValueKind.Null || Contador(uso,"reasoning_output_tokens") <= salida;
            if (cache <= entrada && salida.HasValue && total - entrada == salida && razonamientoValido)
            {
                datos.ConDesglose++;
                if (tarifa) datos.Estimables++;
                // Contar cada intento válido aunque uno anterior impida mostrar la suma.
                if (datos.ConDesglose == datos.ConTotal)
                {
                    datos.SinCache = (datos.SinCache ?? 0) + (entrada - cache);
                    datos.EnCache = (datos.EnCache ?? 0) + cache;
                    datos.Salida = (datos.Salida ?? 0) + salida;
                }
                datos.CreditosEstimados = datos.Estimables == datos.ConTotal
                    ? (datos.CreditosEstimados ?? 0m) + EstimarCreditos(datos.Modelo,
                        entrada.Value - cache.Value, cache.Value, salida.Value)
                    : null;
            }
            else
            {
                // Un desglose parcial no sería comparable con el acumulado de este agente.
                datos.SinCache = datos.EnCache = datos.Salida = null;
                datos.CreditosEstimados = null;
            }
        }

        void Registrar(JsonElement a)
        {
            var evento = Campo(a,"hook_event_name");
            bool fin = evento == "PostModelRequest";
            if (!fin && evento != "PreModelRequest") throw new FormatException();
            var sesion = Campo(a,"session_id");
            var hilo = Campo(a,"thread_id");
            var modelo = Campo(a,"model");
            var clave = Campo(a,"request_id") + ":" + a.GetProperty("attempt_number").GetUInt32();
            var estado = fin ? Campo(a,"status") : "";
            var identidad = (sesion,hilo,clave);

            lock (grupos)
            {
                if (cerrado || cerrados.Contains(identidad)) return;
                if (!grupos.TryGetValue(sesion,out var g) || !g.Agentes.ContainsKey(hilo))
                {
                    if (grupos.Values.Sum(x => x.Agentes.Count) >= MaxAgentes)
                    {
                        var viejo = grupos.OrderBy(x => x.Value.Agentes.Values.Any(v => v.Inicios.Count != 0))
                            .ThenBy(x => x.Value.Agentes.Values.Max(v => v.Datos.Ultima)).First();
                        grupos.Remove(viejo.Key);
                        Recortada = true;
                        InvalidarMarca();
                    }
                    if (!grupos.TryGetValue(sesion,out g))
                        grupos[sesion] = g = new Grupo { Numero = ++sesiones };
                    g.Agentes[hilo] = new Agente { Datos = new Fila { Sesion=g.Numero, Agente=hilo==sesion ? 0 : ++g.Hijos } };
                }
                var agente = g.Agentes[hilo];
                var datos = agente.Datos;
                long ahora = Environment.TickCount64;
                if (fin)
                {
                    datos.Milisegundos = agente.Inicios.Remove(clave,out var inicio) ? ahora - inicio : null;
                    if (orden.Count >= MaxCierres) cerrados.Remove(orden.Dequeue());
                    cerrados.Add(identidad);
                    orden.Enqueue(identidad);
                }
                else
                {
                    if (agente.Inicios.ContainsKey(clave)) return;
                    if (agente.Inicios.Count >= 64)
                    {
                        agente.Inicios.Remove(agente.Inicios.OrderBy(x => x.Value).First().Key);
                        Recortada = true;
                        InvalidarMarca();
                    }
                    agente.Inicios.Add(clave, ahora);
                }
                periodo ??= new Periodo();
                datos.Modelo = modelo;
                datos.Ultima = DateTime.Now;
                Interlocked.Increment(ref revision);
                var uso = fin && a.TryGetProperty("token_usage",out var valor) ? valor : default;
                historial?.Anotar(datos, estado, uso);
                if (!fin) return;
                SumarTokens(datos,uso);
                if (marca != null && marca.Sesion == datos.Sesion)
                {
                    // Solo una etiqueta por agente. Un inicio posterior no cambia el modelo de sus cierres.
                    var baseAgente = alMarcar[datos.Agente] ??= new Fila();
                    if (baseAgente.Modelo == null) baseAgente.Modelo = modelo;
                    else if (baseAgente.Modelo != modelo) baseAgente.Modelo = "Varios";
                }
                switch (estado)
                {
                    case "completed": datos.Estado = "Completada"; break;
                    case "failed": datos.Errores++; datos.Estado = "Error"; break;
                    case "cancelled": datos.Canceladas++; datos.Estado = "Cancelada"; break;
                    default: datos.Estado = "Sin confirmar"; break;
                }
            }
        }

        byte[] Procesar(JsonElement msg)
        {
            if (Campo(msg,"jsonrpc") != "2.0") throw new FormatException();
            var metodo = Campo(msg,"method");
            if (!msg.TryGetProperty("id",out var id)) return null;
            object result;
            switch (metodo)
            {
                case "initialize":
                    result = new { protocolVersion = Campo(msg.GetProperty("params"),"protocolVersion"),
                        capabilities = new { tools = new {} },
                        serverInfo = new { name="codex_monitor_local", version="1.5.0" } };
                    break;
                case "ping": result = new {}; break;
                case "tools/list":
                    result = new { tools = new[] { new { name="cm_record", description="Actividad local",
                        inputSchema = new { type="object", properties=new {}, additionalProperties=true } } } };
                    break;
                case "tools/call":
                    var p = msg.GetProperty("params");
                    if (Campo(p,"name") != "cm_record") throw new FormatException();
                    Registrar(p.GetProperty("arguments"));
                    result = new { content = Array.Empty<object>() };
                    break;
                default:
                    return JsonSerializer.SerializeToUtf8Bytes(new { jsonrpc="2.0", id,
                        error=new { code=-32601, message="Método desconocido" } });
            }
            return JsonSerializer.SerializeToUtf8Bytes(new { jsonrpc="2.0", id, result });
        }

        async Task Escuchar()
        {
            while (!cerrado)
            {
                try
                {
                    var cliente = await servidor.AcceptTcpClientAsync().ConfigureAwait(false);
                    if (Interlocked.Increment(ref conexiones) > 24 || cerrado)
                    {
                        Interlocked.Decrement(ref conexiones);
                        cliente.Dispose();
                    }
                    else _ = Atender(cliente);
                }
                catch (ObjectDisposedException) { return; }
                catch (SocketException) { if (!cerrado) await Task.Delay(100).ConfigureAwait(false); }
            }
        }

        // Una petición HTTP/1.1 por conexión. Sin URLACL, CORS ni consultas al historial.
        async Task Atender(TcpClient cliente)
        {
            try
            {
                using var limite = new CancellationTokenSource(2000);
                using var corte = limite.Token.Register(cliente.Dispose);
                using var canal = cliente.GetStream();
                await AtenderHttp(canal).ConfigureAwait(false);
            }
            catch (Exception e) when (e is System.IO.IOException || e is SocketException ||
                e is ObjectDisposedException || e is ArgumentException || e is InvalidOperationException) {}
            finally { cliente.Dispose(); Interlocked.Decrement(ref conexiones); }
        }

        async Task AtenderHttp(System.IO.Stream canal)
        {
            var buffer = new byte[16384];
            int n = 0, inicio = -1;
            while (inicio < 0 && n < 8192)
            {
                int leidos = await canal.ReadAsync(buffer,n,8192-n).ConfigureAwait(false);
                if (leidos == 0) return;
                for (int j=Math.Max(0,n-3); j <= n+leidos-4; j++)
                    if (buffer[j]==13 && buffer[j+1]==10 && buffer[j+2]==13 && buffer[j+3]==10)
                    { inicio=j+4; break; }
                n += leidos;
            }
            if (inicio < 0) return;
            var lineas = Encoding.ASCII.GetString(buffer,0,inicio-4).Split(new[]{"\r\n"},StringSplitOptions.None);
            var h = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            foreach (var linea in lineas.Skip(1))
            {
                int i = linea.IndexOf(':');
                if (i <= 0) return;
                if (!h.TryAdd(linea.Substring(0,i).Trim(),linea.Substring(i+1).Trim())) return;
            }
            byte[] cuerpo = null;
            string codigo = "403 Forbidden";
            if (h.TryGetValue("Host",out var host) && host=="127.0.0.1:"+Puerto
                && !h.ContainsKey("Origin") && h.TryGetValue("X-CM-Local",out var valor) && valor==enlace)
            {
                codigo = "405 Method Not Allowed";
                if (lineas[0]=="POST /mcp HTTP/1.1")
                {
                    codigo = "400 Bad Request";
                    if (!h.ContainsKey("Transfer-Encoding") && h.TryGetValue("Content-Length",out var largo)
                        && int.TryParse(largo,out int tam) && tam > 0 && tam <= 8192 && n <= inicio+tam)
                    {
                        while (n < inicio+tam)
                        {
                            int leidos = await canal.ReadAsync(buffer,n,inicio+tam-n).ConfigureAwait(false);
                            if (leidos == 0) return;
                            n += leidos;
                        }
                        try
                        {
                            using var doc = JsonDocument.Parse(buffer.AsMemory(inicio,tam),new JsonDocumentOptions { MaxDepth=12 });
                            cuerpo = Procesar(doc.RootElement);
                            codigo = cuerpo == null ? "202 Accepted" : "200 OK";
                        }
                        catch (Exception e) when (e is JsonException || e is FormatException ||
                            e is InvalidOperationException || e is KeyNotFoundException) {}
                    }
                }
            }
            var cabecera = Encoding.ASCII.GetBytes("HTTP/1.1 "+codigo+"\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: "+(cuerpo?.Length ?? 0)+"\r\n\r\n");
            await canal.WriteAsync(cabecera,0,cabecera.Length).ConfigureAwait(false);
            if (cuerpo != null) await canal.WriteAsync(cuerpo,0,cuerpo.Length).ConfigureAwait(false);
        }
    }
}
