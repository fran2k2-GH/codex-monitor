@echo off
setlocal
for %%I in (pwsh.exe) do set "MONITOR_PWSH=%%~$PATH:I"
if not defined MONITOR_PWSH (
  echo Codex Monitor requiere PowerShell 7 en PATH.
  pause
  exit /b 1
)
start "" "%MONITOR_PWSH%" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0codex-monitor.ps1"
