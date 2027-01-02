@echo off
setlocal DisableDelayedExpansion
set "CM_PWSH=%ProgramFiles%\PowerShell\7\pwsh.exe"
if defined ProgramW6432 set "CM_PWSH=%ProgramW6432%\PowerShell\7\pwsh.exe"
if not exist "%CM_PWSH%" (
    echo Se necesita PowerShell 7 en Archivos de programa para abrir la utilidad.
    pause
    exit /b 1
)
"%CM_PWSH%" -NoLogo -NoProfile -File "%~dp0recuperacion.ps1"
exit /b %errorlevel%
