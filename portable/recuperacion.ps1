#requires -Version 7.0
$ErrorActionPreference='Stop'

function Find-RecoveryPython {
    # Solo instalaciones para todo el equipo. No buscar en PATH ni junto al producto.
    $key=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Python\PythonCore')
    if (!$key) { return }
    try {
        $versions=$key.GetSubKeyNames() | Where-Object { $_ -match '^3\.\d{2}$' -and [version]$_ -ge [version]'3.13' } |
            Sort-Object { [version]$_ } -Descending
        foreach ($version in $versions) {
            $install=$key.OpenSubKey("$version\InstallPath")
            if (!$install) { continue }
            try { $exe=[string]$install.GetValue('ExecutablePath') } finally { $install.Dispose() }
            if ($exe -notmatch '^[A-Z]:\\' -or [IO.Path]::GetFileName($exe) -ine 'python.exe' -or
                [IO.DriveInfo]::new($exe.Substring(0,3)).DriveType -ne 'Fixed' -or ![IO.File]::Exists($exe)) { continue }
            $file=[IO.FileInfo]::new($exe)
            if ($file.DirectoryName -in $PSScriptRoot,$PWD.Path,[Environment]::CurrentDirectory) { continue }
            $node=$file
            while ($node -and !($node.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                $node=if ($node -is [IO.FileInfo]) { $node.Directory } else { $node.Parent }
            }
            if ($node -or ![FirmaLocal]::Valida($file.FullName)) { continue }
            $cert=[Security.Cryptography.X509Certificates.X509Certificate]::CreateFromSignedFile($file.FullName)
            try {
                if ($cert.Subject -notmatch '(^|, )CN=Python Software Foundation(,|$)') { continue }
            } finally { $cert.Dispose() }
            $info=[Diagnostics.FileVersionInfo]::GetVersionInfo($file.FullName)
            if ($info.FileMajorPart -eq 3 -and $info.FileMinorPart -ge 13) { return $file.FullName }
        }
    } finally { $key.Dispose() }
}

$code=1
try {
    # WinVerifyTrust con caché local, sin interfaz de usuario ni descargas de certificados.
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class FirmaLocal
{
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct Archivo { public uint Size; public string Ruta; public IntPtr Handle, Subject; }
    [StructLayout(LayoutKind.Sequential)]
    struct Datos {
        public uint Size;
        public IntPtr Policy, Client;
        public uint Ui, Revocation, Choice;
        public IntPtr File;
        public uint Action;
        public IntPtr State, Url;
        public uint Flags, Context;
        public IntPtr Settings;
    }
    [DllImport("wintrust.dll", ExactSpelling=true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    static extern int WinVerifyTrust(IntPtr hwnd, ref Guid action, ref Datos data);
    public static bool Valida(string path) {
        var action = new Guid("00AAC56B-CD44-11D0-8CC2-00C04FC295EE");
        var file = new Archivo { Size=(uint)Marshal.SizeOf<Archivo>(), Ruta=path };
        var data = new Datos { Size=(uint)Marshal.SizeOf<Datos>(), Ui=2, Choice=1, Flags=0x1000|0x10 };
        data.File=Marshal.AllocHGlobal((int)file.Size);
        try {
            Marshal.StructureToPtr(file, data.File, false);
            try { return WinVerifyTrust(new IntPtr(-1), ref action, ref data)==0; }
            finally { Marshal.DestroyStructure<Archivo>(data.File); }
        } finally { Marshal.FreeHGlobal(data.File); }
    }
}
'@
    $python=Find-RecoveryPython
    if (!$python) {
        Write-Host 'No se encontró una instalación local verificada de Python 3.13 o posterior.'
        Write-Host 'Comprueba que Python oficial esté registrado para todos los usuarios y vuelve a abrir Recuperar.bat.'
        Write-Host 'El Monitor puede seguir funcionando sin esta utilidad.'
        $code=2
    } else {
        & $python -I -S -B (Join-Path $PSScriptRoot 'recuperacion.py')
        $code=$LASTEXITCODE
    }
} catch {
    Write-Host 'No se pudo iniciar la recuperación. Comprueba los archivos de la carpeta portable y la instalación de Python.'
    Write-Host 'El Monitor puede seguir funcionando sin esta utilidad.'
}
$null=Read-Host 'Pulsa Intro para cerrar'
exit $code
