using System;
using System.IO;
using System.Collections.Generic;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Pizarra
{
    // El diálogo solo da salida a avisos generados por el monitor.
    public sealed class AvisoLocal : Exception
    {
        public AvisoLocal(string texto) : base(texto) { }
    }

    // El texto solo vive durante la comprobación. La interfaz conserva códigos cerrados.
    public sealed class LecturaLocal
    {
        public string Codigo { get; }
        public string Texto { get; }

        LecturaLocal(string codigo, string texto = null) { Codigo = codigo; Texto = texto; }

        static byte[] Muestra(string ruta)
        {
            if ((File.GetAttributes(ruta) & (FileAttributes.Directory | FileAttributes.ReparsePoint)) != 0)
                throw new NotSupportedException();
            using var f = new FileStream(ruta, FileMode.Open, FileAccess.Read, FileShare.Read);
            if (f.Length > 4 * 1024 * 1024) return null;
            var bytes = new byte[(int)f.Length];
            int i = 0;
            while (i < bytes.Length)
            {
                int n = f.Read(bytes, i, bytes.Length - i);
                if (n == 0) throw new EndOfStreamException();
                i += n;
            }
            if (f.ReadByte() != -1) throw new EndOfStreamException();
            return bytes;
        }

        public static LecturaLocal Leer(string ruta, bool toml, bool estable)
        {
            bool primera = true;
            try
            {
                if (string.IsNullOrEmpty(ruta) || !Path.IsPathFullyQualified(ruta) ||
                    ruta[1] != ':' || new DriveInfo(ruta.Substring(0, 3)).DriveType == DriveType.Network)
                    return new LecturaLocal("Path");
                var dir = new FileInfo(ruta).Directory;
                // Comprobar de raíz a hoja antes de acceder al contenido.
                var padres = new Stack<string>();
                for (; dir != null; dir = dir.Parent) padres.Push(dir.FullName);
                foreach (string padre in padres)
                    if ((File.GetAttributes(padre) & FileAttributes.ReparsePoint) != 0)
                        return new LecturaLocal("Path");

                var bytes = Muestra(ruta);
                if (bytes == null) return new LecturaLocal("Large");
                if (estable)
                {
                    primera = false;
                    var segunda = Muestra(ruta);
                    if (segunda == null || !bytes.AsSpan().SequenceEqual(segunda)) return new LecturaLocal("Busy");
                }
                if (Array.IndexOf(bytes, (byte)0) >= 0) return new LecturaLocal("Nul");
                string texto = new UTF8Encoding(false, true).GetString(bytes);
                string sinMarca = texto.TrimStart('\ufeff');
                if (string.IsNullOrWhiteSpace(sinMarca)) return new LecturaLocal("Empty");
                if (toml && RevisarEstructura(sinMarca) is string motivo) return new LecturaLocal(motivo);
                return new LecturaLocal("Ok", texto);
            }
            catch (UnauthorizedAccessException) { return new LecturaLocal("Denied"); }
            catch (FileNotFoundException) { return new LecturaLocal(primera ? "Missing" : "Busy"); }
            catch (DirectoryNotFoundException) { return new LecturaLocal(primera ? "Missing" : "Busy"); }
            catch (EndOfStreamException) { return new LecturaLocal("Busy"); }
            catch (DecoderFallbackException) { return new LecturaLocal("Encoding"); }
            catch (IOException e)
            {
                int codigo = e.HResult & 0xffff;
                return new LecturaLocal(codigo == 32 || codigo == 33 ? "Busy" : "Read");
            }
            catch (Exception e) when (e is ArgumentException || e is NotSupportedException)
            { return new LecturaLocal("Path"); }
        }

        // Heurística de cortes evidentes, sin validar tipos, claves ni semántica TOML.
        static bool BooleanoIncompleto(string texto, int i)
        {
            while (i < texto.Length && (texto[i] == ' ' || texto[i] == '\t')) i++;
            if (i == texto.Length || (texto[i] != 't' && texto[i] != 'f')) return false;
            string valor = texto[i] == 't' ? "true" : "false";
            for (int j = 0; j < valor.Length; j++, i++)
            {
                if (i == texto.Length || char.IsWhiteSpace(texto[i]) || texto[i] == '#') return true;
                if (texto[i] != valor[j]) return false;
            }
            return false;
        }

        // Solo examinar claves de la raíz, features y hooks. Una cadena con ejemplos o
        // una variable de entorno de otro servidor no define opciones del cliente.
        static string Clave(string texto, int desde, int hasta)
        {
            return texto.Substring(desde, hasta-desde).Replace(" ", "").Replace("\t", "")
                .Replace("\"", "").Replace("'", "").ToLowerInvariant();
        }

        static bool Evento(string clave) =>
            clave == "premodelrequest" || clave.StartsWith("premodelrequest.", StringComparison.Ordinal) ||
            clave == "postmodelrequest" || clave.StartsWith("postmodelrequest.", StringComparison.Ordinal);

        static bool Desactivada(string texto, int valor)
        {
            while (valor < texto.Length && (texto[valor] == ' ' || texto[valor] == '\t')) valor++;
            return string.CompareOrdinal(texto, valor, "false", 0, 5) == 0;
        }

        public static bool Compatible(string texto) => RevisarEstructura(texto, true) == null;

        static string RevisarEstructura(string texto, bool ajeno = false)
        {
            var cierres = new Stack<char>();
            string tabla = "";
            int inicioClave = 0, inicioCampo = 0;
            bool featuresEnLinea = false;
            char comilla = '\0', ultimo = '\0';
            bool triple = false, comentario = false, cabecera = false, asignacion = false;
            for (int i = 0; i < texto.Length; i++)
            {
                char c = texto[i];
                if (c == '\r' && (i + 1 == texto.Length || texto[i+1] != '\n')) return "Cut";
                if (c < ' ' && c != '\n' && c != '\r' && c != '\t') return "Cut";
                if (c == '\n') comentario = false;
                if (comentario) continue;
                // Un ejemplo dentro de una cadena o un valor compuesto no es una integración.
                const string inicio = "# >>> Codex Monitor MCP";
                if (c == '#' && ((comilla != '\0' && triple) || cierres.Count != 0) &&
                    string.CompareOrdinal(texto, i, inicio, 0, inicio.Length) == 0) return "Embedded";
                if (comilla != '\0')
                {
                    if (c == '\n' && !triple) return "Cut";
                    if (c == '\\' && comilla == '"') { i++; continue; }
                    if (c == comilla)
                    {
                        if (triple)
                        {
                            if (i + 2 >= texto.Length || texto[i+1] != c || texto[i+2] != c) continue;
                            i += 2;
                            for (int j = 0; j < 2 && i+1 < texto.Length && texto[i+1] == c; j++) i++;
                        }
                        comilla = '\0';
                    }
                    continue;
                }
                if (c == '#') { comentario = true; continue; }
                if (c == '\n' && cierres.Count == 0)
                {
                    if (ultimo == '=' || (ultimo != '\0' && !cabecera && !asignacion)) return "Cut";
                    cabecera = asignacion = featuresEnLinea = false;
                    ultimo = '\0';
                }
                if (char.IsWhiteSpace(c)) continue;
                if (ultimo == '\0')
                {
                    inicioClave = i;
                    cabecera = c == '[';
                }
                if (c == '"' || c == '\'')
                {
                    comilla = c;
                    triple = i+2 < texto.Length && texto[i+1] == c && texto[i+2] == c;
                    if (triple) i += 2;
                }
                else if (c == '=' && cierres.Count == 0)
                {
                    if (BooleanoIncompleto(texto, i+1)) return "Cut";
                    if (ajeno && (tabla.Length == 0 || tabla == "features" || tabla == "hooks"))
                    {
                        string clave = Clave(texto, inicioClave, i);
                        if (tabla == "" && (clave == "hooks" || clave == "mcp_servers" ||
                            (clave.StartsWith("hooks.", StringComparison.Ordinal) && Evento(clave.Substring(6)))))
                            return "Conflict";
                        if ((tabla == "hooks" || tabla == "") && Evento(clave)) return "Conflict";
                        if ((tabla == "features" && (clave == "hooks" || clave == "codex_hooks") ||
                            tabla == "" && (clave == "features.hooks" || clave == "features.codex_hooks" ||
                            clave == "codex_hooks")) && Desactivada(texto, i+1)) return "Conflict";
                        featuresEnLinea = tabla == "" && clave == "features";
                    }
                    asignacion = true;
                }
                else if (ajeno && featuresEnLinea && cierres.Count == 1 && cierres.Peek() == '}' &&
                         (c == ',' || c == '='))
                {
                    if (c == ',') inicioCampo = i+1;
                    if (c == '=' && Desactivada(texto, i+1))
                    {
                        string campo = Clave(texto, inicioCampo, i);
                        if (campo == "hooks" || campo == "codex_hooks") return "Conflict";
                    }
                }
                else if (c == '[' || c == '{')
                {
                    if (featuresEnLinea && cierres.Count == 0) inicioCampo = i+1;
                    cierres.Push(c == '[' ? ']' : '}');
                }
                else if (c == ']' || c == '}')
                {
                    if (cierres.Count == 0 || cierres.Pop() != c) return "Cut";
                    if (ajeno && cabecera && cierres.Count == 0)
                    {
                        string nombre = Clave(texto, inicioClave, i+1);
                        tabla = nombre.Trim('[', ']');
                        if ((nombre.StartsWith("[[", StringComparison.Ordinal) &&
                            (tabla == "hooks" || tabla == "mcp_servers")) ||
                            (tabla.StartsWith("hooks.", StringComparison.Ordinal) && Evento(tabla.Substring(6))))
                            return "Conflict";
                    }
                }
                if (cierres.Count > 256) return "Cut";
                ultimo = c;
            }
            return comilla != '\0' || cierres.Count != 0 || ultimo == '=' ||
                (ultimo != '\0' && !cabecera && !asignacion) ? "Cut" : null;
        }

        // Un único trabajo por clic. No se toca el trabajador de cuota ni se espera en WinForms.
        public static Task LeerParaVista(Control vista, string ruta, string ajustes, Action<Control,LecturaLocal,LecturaLocal> mostrar)
        {
            return Task.Run(() => {
                var config = Leer(ruta, true, true);
                var preferencias = Leer(ajustes, false, true);
                try { vista.BeginInvoke(mostrar, vista, config, preferencias); }
                catch (InvalidOperationException) when (vista.IsDisposed || !vista.IsHandleCreated) { }
            });
        }
    }
}
