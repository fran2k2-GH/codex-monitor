"""Codex Monitor · Copias manuales. Solo recupera en una carpeta nueva.
Windows, Python 3.13 o posterior. Sin red, servicios ni dependencias externas.
"""
import base64
import ctypes
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import time
import tomllib
import uuid
from datetime import datetime, timezone

LIMITE = 2 * 1024 * 1024
NOMBRES = ("config.toml", "settings.json")
FORMATO = "CodexMonitor.copia.1"


def _dpapi(datos, cifrar):
    if os.name != "nt":
        raise OSError("Se necesita Windows")

    class Blob(ctypes.Structure):
        _fields_ = [("cbData", ctypes.c_uint32), ("pbData", ctypes.c_void_p)]

    api = ctypes.WinDLL("crypt32.dll", winmode=0x800, use_last_error=True)
    liberar = ctypes.WinDLL("kernel32.dll", winmode=0x800).LocalFree
    liberar.argtypes = [ctypes.c_void_p]
    liberar.restype = ctypes.c_void_p
    funcion = api.CryptProtectData if cifrar else api.CryptUnprotectData
    puntero = ctypes.POINTER(Blob)
    funcion.argtypes = [puntero, ctypes.c_void_p, puntero, ctypes.c_void_p,
                        ctypes.c_void_p, ctypes.c_uint32, puntero]
    funcion.restype = ctypes.c_int
    buf = ctypes.create_string_buffer(datos)
    entrada = Blob(len(datos), ctypes.addressof(buf))
    salida = Blob()
    try:
        # CRYPTPROTECT_UI_FORBIDDEN. Protección del usuario actual.
        if not funcion(ctypes.byref(entrada), None, None, None, None, 1, ctypes.byref(salida)):
            raise OSError("No se pudo procesar la copia en esta cuenta")
        return ctypes.string_at(salida.pbData, salida.cbData)
    finally:
        ctypes.memset(ctypes.addressof(buf), 0, len(buf))
        if salida.pbData:
            ctypes.memset(salida.pbData, 0, salida.cbData)
            liberar(salida.pbData)


def proteger(datos):
    return _dpapi(datos, True)


def abrir(datos):
    return _dpapi(datos, False)


def _unicos(pares):
    objeto = dict(pares)
    if len(objeto) != len(pares):
        raise ValueError("Claves duplicadas")
    return objeto


def _invalido(_):
    raise ValueError("Valor no válido")


def validar(nombre, datos):
    if nombre not in NOMBRES or not 0 < len(datos) <= LIMITE or b"\0" in datos:
        raise ValueError("Archivo no válido")
    texto = datos.decode("utf-8-sig")
    obj = (tomllib.loads(texto) if nombre == "config.toml" else
           json.loads(texto, object_pairs_hook=_unicos, parse_constant=_invalido))
    if not isinstance(obj, dict) or not obj:
        raise ValueError("Configuración vacía")
    # Una sintaxis válida no demuestra que funcionen los hooks ni las preferencias.


def _ruta(p):
    p = Path(p)
    if not p.is_absolute() or ".." in p.parts or p.drive.startswith("\\\\"):
        raise ValueError("Solo se admiten rutas locales absolutas")
    if os.name == "nt" and ctypes.windll.kernel32.GetDriveTypeW(p.anchor) != 3:
        raise ValueError("Se necesita una unidad local fija")
    return p


def _comprobar(p):
    p = _ruta(p)
    for parte in [*reversed(p.parents), p]:
        s = parte.lstat()
        if stat.S_ISLNK(s.st_mode) or getattr(s, "st_file_attributes", 0) & 0x400:
            raise ValueError("Ruta redirigida")
        if parte != p and not stat.S_ISDIR(s.st_mode):
            raise ValueError("Ruta no válida")
    return s


def _leer(p, maximo):
    antes = _comprobar(p)
    if not stat.S_ISREG(antes.st_mode) or antes.st_nlink != 1 or not 0 < antes.st_size <= maximo:
        raise ValueError("Archivo no válido")
    with p.open("rb") as f:
        abierto = os.fstat(f.fileno())
        if not os.path.samestat(antes, abierto):
            raise ValueError("Archivo sustituido")
        datos = f.read(maximo + 1)
    despues = _comprobar(p)
    if (not os.path.samestat(antes, despues) or antes.st_mtime_ns != despues.st_mtime_ns
            or len(datos) != antes.st_size or len(datos) != despues.st_size):
        raise ValueError("Archivo en edición")
    return datos


def _estable(p):
    datos = _leer(p, LIMITE)
    validar(p.name, datos)
    time.sleep(0.25)
    if datos != _leer(p, LIMITE):
        raise ValueError("Archivo en edición")
    return datos


def _contenido(cifrado, abrir):
    paquete = json.loads(abrir(cifrado).decode("ascii"),
                         object_pairs_hook=_unicos)
    if not isinstance(paquete, dict) or paquete.get("formato") != FORMATO:
        raise ValueError("Formato incorrecto")
    nombre = paquete.get("nombre")
    datos = base64.b64decode(paquete.get("datos", ""), validate=True)
    validar(nombre, datos)
    if hashlib.sha256(datos).hexdigest() != paquete.get("sha256"):
        raise ValueError("La copia no coincide")
    fecha = datetime.fromisoformat(paquete["utc"])
    if fecha.tzinfo is None:
        raise ValueError("Fecha sin zona")
    return nombre, datos, fecha


def verificar(copia, abrir):
    return _contenido(_leer(copia, 3 * LIMITE), abrir)[:2]


def _escribir_nuevo(destino, datos):
    if not stat.S_ISDIR(_comprobar(destino.parent).st_mode):
        raise ValueError("Se necesita una carpeta")
    with destino.open("xb") as f:
        if f.write(datos) != len(datos):
            raise OSError("Escritura incompleta")
        f.flush()
        os.fsync(f.fileno())
    if _leer(destino, len(datos)) != datos:
        raise OSError("Escritura no verificada")


def guardar(origen, almacen, proteger, abrir):
    datos = _estable(origen)
    if not stat.S_ISDIR(_comprobar(almacen).st_mode):
        raise ValueError("Almacén inválido")
    previas = sorted(almacen.glob(origen.name + "-*.cmb"))
    if previas:
        try:
            if verificar(previas[-1], abrir) == (origen.name, datos):
                return previas[-1]
        except (ValueError, KeyError, TypeError, OSError):
            pass  # Mantener la copia ilegible y crear otra independiente.
    ahora = datetime.now(timezone.utc)
    paquete = dict(formato=FORMATO, nombre=origen.name, utc=ahora.isoformat(),
                   sha256=hashlib.sha256(datos).hexdigest(),
                   datos=base64.b64encode(datos).decode("ascii"))
    cifrado = proteger(json.dumps(paquete).encode("ascii"))
    etiqueta = ahora.strftime("%Y%m%dT%H%M%S%fZ")
    final = almacen / f"{origen.name}-{etiqueta}-{uuid.uuid4().hex}.cmb"
    temporal = final.with_suffix(".incompleta")
    _escribir_nuevo(temporal, cifrado)
    if verificar(temporal, abrir) != (origen.name, datos) or _leer(origen, LIMITE) != datos:
        raise ValueError("La copia o el original han cambiado")
    if os.name == "nt":
        temporal.rename(final)  # Windows rechaza un destino existente.
    else:  # Ensayos aislados sobre un sistema POSIX.
        os.link(temporal, final)
        temporal.unlink()
    if verificar(final, abrir) != (origen.name, datos):
        raise OSError("Fallo al comprobar la copia final")
    return final


class RecuperacionInterrumpida(OSError):
    def __init__(self, carpeta):
        super().__init__("Recuperación sin confirmar")
        self.carpeta = carpeta


def recuperar(copia, destino_base, abrir, esperada=None):
    cifrado = _leer(copia, 3 * LIMITE)
    if esperada is not None and hashlib.sha256(cifrado).digest() != esperada:
        raise ValueError("Copia modificada desde la selección")
    nombre, datos, _ = _contenido(cifrado, abrir)
    if not stat.S_ISDIR(_comprobar(destino_base).st_mode):
        raise ValueError("Destino inválido")
    carpeta = destino_base / ("Recuperada-" + uuid.uuid4().hex)
    carpeta.mkdir(mode=0o700)
    destino = carpeta / nombre
    temporal = carpeta / "escritura.incompleta"
    try:
        _escribir_nuevo(temporal, datos)
        if os.name == "nt":
            temporal.rename(destino)
        else:
            os.link(temporal, destino)
            temporal.unlink()
        if _leer(destino, LIMITE) != datos:
            raise OSError("Fallo de lectura")
        return destino
    except (Exception, KeyboardInterrupt) as error:
        raise RecuperacionInterrumpida(carpeta) from error


def _local():
    # Mismo directorio especial que LocalApplicationData en el Monitor.
    funcion = ctypes.WinDLL("shell32.dll", winmode=0x800).SHGetFolderPathW
    funcion.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p,
                        ctypes.c_uint32, ctypes.c_wchar_p]
    funcion.restype = ctypes.c_long
    carpeta = ctypes.create_unicode_buffer(260)
    if funcion(None, 0x001C, None, 0, carpeta) != 0:
        raise OSError("LocalApplicationData no disponible")
    return _ruta(carpeta.value)


def menu():
    if os.name != "nt" or sys.version_info < (3, 13):
        print("Esta utilidad requiere Windows y Python 3.13 o posterior.")
        return 2
    return _opciones(_local())


def _opciones(local):
    _comprobar(local)
    almacen = local / "CodexMonitor-Copias"
    print("Codex Monitor · Recuperación básica")
    print("1  Guardar config.toml de Codex")
    print("2  Guardar settings.json del Monitor")
    print("3  Comprobar copias o recuperar en una carpeta aparte")
    opcion = input("Elige una opción. Intro cancela  ").strip()
    if opcion in ("1", "2"):
        if opcion == "1":
            base = os.environ.get("CODEX_HOME") or str(Path(os.environ["USERPROFILE"]) / ".codex")
            origen = _ruta(base) / NOMBRES[0]
        else:
            origen = local / "CodexMonitor" / NOMBRES[1]
        print("Archivo elegido", origen)
        print("Guárdalo solo si funciona. Se protege con tu cuenta de Windows en este equipo.")
        print("Una copia con sintaxis válida puede estar incompleta. Se conservan las anteriores.")
        if input("Escribe GUARDAR para confirmar  ").strip() == "GUARDAR":
            almacen.mkdir(mode=0o700, exist_ok=True)
            final = guardar(origen, almacen, proteger, abrir)
            print("Copia verificada. Si era idéntica se reutilizó la anterior.", final)
    elif opcion == "3":
        try:
            _comprobar(almacen)
        except FileNotFoundError:
            print("Aún no has creado ninguna copia.")
            return 0
        validas = []
        for ruta in sorted(almacen.glob("*.cmb"), reverse=True):
            try:
                cifrado = _leer(ruta, 3 * LIMITE)
                nombre, _, fecha = _contenido(cifrado, abrir)
                etiqueta = fecha.astimezone().strftime("%d/%m/%Y %H:%M:%S")
            except (OSError, ValueError, TypeError, KeyError, RecursionError, OverflowError):
                print("Una copia no se pudo validar. Se conserva sin cambios.")
                continue
            validas.append((ruta, hashlib.sha256(cifrado).digest()))
            print(len(validas), nombre, etiqueta)
        if not validas:
            print("No hay copias verificadas disponibles.")
            return 1
        eleccion = input("Número de copia para recuperar o Intro para terminar  ").strip()
        if not eleccion:
            return 0
        if not eleccion.isdecimal() or not 1 <= int(eleccion) <= len(validas):
            print("Selección inválida.")
            return 1
        elegida, inicial = validas[int(eleccion)-1]
        print("Se creará un archivo en claro que puede contener secretos. No lo compartas.")
        print("La configuración activa quedará intacta. Revisa permisos y hooks antes de usarlo.")
        if input("Escribe RECUPERAR para confirmar  ").strip() == "RECUPERAR":
            print("Archivo recuperado y verificado en", recuperar(elegida, almacen, abrir, inicial))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(menu())
    except RecuperacionInterrumpida as error:
        print("Recuperación interrumpida. Puede quedar un archivo en claro en", error.carpeta)
        sys.exit("No lo compartas ni lo uses. El original sigue intacto.")
    except (KeyboardInterrupt, EOFError):
        sys.exit("Operación cancelada.")
    except Exception:
        sys.exit("No se pudo completar la operación. Revisa la ruta, los permisos, la cuenta de Windows y el archivo. Conserva las copias anteriores.")
