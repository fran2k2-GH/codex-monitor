@echo off
setlocal
for %%I in (pwsh.exe) do set "MONITOR_PWSH=%%~$PATH:I"
if not defined MONITOR_PWSH (
  echo Codex Monitor requiere PowerShell 7 en PATH.
  pause
  exit /b 1
)
set "MONITOR_SCRIPT=%~dp0codex-monitor.ps1"
"%MONITOR_PWSH%" -NoLogo -NoProfile -NonInteractive -Command "Start-Process -FilePath $env:MONITOR_PWSH -WindowStyle Hidden -ArgumentList ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File '+[char]34+$env:MONITOR_SCRIPT+[char]34)"
