[CmdletBinding()]
param([string]$CodexExe)

$ErrorActionPreference = 'Stop'
# Crear un informe cerrado. No copiar cadenas, campos futuros ni errores del servidor.
$report = $null
try {
    $diagnostic = Join-Path $PSScriptRoot 'codex-monitor-diagnostic.ps1'
    $report = & $diagnostic -CodexExe $CodexExe 3>$null 4>$null 5>$null 6>$null | ConvertFrom-Json -Depth 30
} catch {
    $report = $null
}
[ordered]@{
    sanitizedForSharing = $true
    diagnosticAvailable = [bool]$report
    sqliteObserved = ($report.sqliteIsolation.observed -is [bool] -and $report.sqliteIsolation.observed)
    initialized = ($report.handshake -is [string] -and $report.handshake -ceq 'PASS')
    limitsRead = ($report.rateLimits.status -is [string] -and $report.rateLimits.status -ceq 'PASS')
    usageRead = ($report.usage.status -is [string] -and $report.usage.status -ceq 'PASS')
    reused = ($report.reuse -is [string] -and $report.reuse -ceq 'REUTILIZACION_PASS')
    terminated = ($report.cleanup.terminated -is [bool] -and $report.cleanup.terminated)
    cleaned = ($report.sqliteIsolation.cleanup -is [bool] -and $report.sqliteIsolation.cleanup)
    interrupted = (-not $report -or [bool]$report.stoppedReason)
} | ConvertTo-Json
