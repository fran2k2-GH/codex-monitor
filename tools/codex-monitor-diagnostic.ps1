[CmdletBinding()]
param(
    [string]$CodexExe
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot '..\portable\runtime.ps1')
$runtime = if ([string]::IsNullOrWhiteSpace($CodexExe)) { Get-OfficialRuntime } else { $CodexExe }
$version = Get-RuntimeVersion $runtime
if (-not $version) { throw 'No se encontró un entorno válido de Codex.' }

$sqliteRoot = Join-Path ([IO.Path]::GetTempPath()) ("codex-monitor-sqlite-" + [guid]::NewGuid().ToString('N'))
$process = $null
$stderrTask = $null
$created = $false
$report = [ordered]@{
    runtime = [ordered]@{ path = $runtime; version = $null }
    sqliteIsolation = [ordered]@{ temporaryPath = $sqliteRoot; initiallyEmpty = $false; filesCreated = @(); observed = $false; cleanup = $false }
    handshake = 'NO_PROBADO'
    rateLimits = [ordered]@{ status = 'NO_PROBADO'; snapshot1 = @(); snapshot2 = @() }
    credits = [ordered]@{ classification = 'NO_CONFIRMADO'; functionalValues = @(); otherFieldNames = @(); resetCredits = 'NO_CONFIRMADO'; availableCount = $null; expirations = @() }
    usage = [ordered]@{ status = 'NO_PROBADO'; todayBucket = 'TODAY_BUCKET_NO_DEVUELTO'; today = $null; summary = @() }
    reuse = 'NO_PROBADO'
    cleanup = [ordered]@{ processId = $null; terminated = $false; forcedKill = $false }
    stoppedReason = $null
}

function To-LocalResetTime {
    param($UnixSeconds)
    if ($null -eq $UnixSeconds) { return $null }
    try { return [DateTimeOffset]::FromUnixTimeSeconds([int64]$UnixSeconds).ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss zzz') }
    catch { return $null }
}

function Safe-FunctionalLimitId {
    param($Value)
    if ($null -eq $Value) { return $null }
    $text = [string]$Value
    if ($text -match '^(codex|codex_[a-z0-9_]+|primary|secondary|weekly)$') { return $text }
    return 'IDENTIFICADOR_NO_FUNCIONAL_REDACTADO'
}

function Convert-RateLimitSnapshot {
    param($Response)
    $rows = @()
    # Prefer the multi-limit view. The legacy rateLimits field mirrors one group.
    $groups = @()
    if ($Response.result.rateLimitsByLimitId.PSObject.Properties.Name) {
        foreach ($property in $Response.result.rateLimitsByLimitId.PSObject.Properties) {
            $groups += [ordered]@{ source = 'rateLimitsByLimitId'; mapKey = $property.Name; value = $property.Value }
        }
    } elseif ($null -ne $Response.result.rateLimits) {
        $groups += [ordered]@{ source = 'rateLimits_legacy'; mapKey = $null; value = $Response.result.rateLimits }
    }
    $index = 0
    foreach ($entry in $groups) {
        $group = $entry.value
        $identifier = Safe-FunctionalLimitId $(if ($null -ne $group.limitId) { $group.limitId } else { $entry.mapKey })
        foreach ($slot in @('primary', 'secondary')) {
            $bucket = $group.$slot
            if ($null -eq $bucket -or $null -eq $bucket.windowDurationMins) { continue }
            $index++
            $rows += [ordered]@{
                index = $index
                functionalIdentifier = $identifier
                limitName = $group.limitName
                slot = $slot
                planType = $group.planType
                rateLimitReachedType = $group.rateLimitReachedType
                durationMins = $bucket.windowDurationMins
                usedPercent = $bucket.usedPercent
                remainingPercent = if ($null -ne $bucket.usedPercent) { 100 - [double]$bucket.usedPercent } else { $null }
                resetsAtLocal = To-LocalResetTime $bucket.resetsAt
            }
        }
    }
    return $rows
}

function Get-CreditsObject {
    param($Response)
    if ($null -ne $Response.result.rateLimits.credits) { return $Response.result.rateLimits.credits }
    if ($null -ne $Response.result.rateLimitsByLimitId) {
        foreach ($property in $Response.result.rateLimitsByLimitId.PSObject.Properties) {
            if ($null -ne $property.Value.credits) { return $property.Value.credits }
        }
    }
    return $null
}

try {
    $report.runtime.version = $version
    New-Item -ItemType Directory -Path $sqliteRoot | Out-Null
    $created = $true
    $report.sqliteIsolation.initiallyEmpty = @((Get-ChildItem -LiteralPath $sqliteRoot -Force)).Count -eq 0

    $startInfo = [Diagnostics.ProcessStartInfo]::new($runtime, 'app-server --listen stdio://')
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.CreateNoWindow = $true
    # Only the auxiliary process receives this temporary SQLite location.
    $startInfo.Environment['CODEX_SQLITE_HOME'] = $sqliteRoot

    $process = [Diagnostics.Process]::Start($startInfo)
    if (-not $process) { throw 'No se pudo iniciar app-server.' }
    $report.cleanup.processId = $process.Id
    $stderrTask = $process.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)

    Send-JsonLine $process.StandardInput @{ method = 'initialize'; id = 1; params = @{ clientInfo = @{ name = 'codex-monitor-diagnostic'; title = 'Codex Monitor Diagnostic'; version = '0D' } } }
    $initialize = Read-Response $process.StandardOutput 1
    if (-not (Test-RpcResult $initialize 'initialize')) { throw 'initialize devolvió un error.' }

    $report.sqliteIsolation.filesCreated = @(Get-ChildItem -LiteralPath $sqliteRoot -Recurse -File -Force | ForEach-Object { [ordered]@{ name = $_.Name; length = $_.Length } })
    $report.sqliteIsolation.observed = @($report.sqliteIsolation.filesCreated | Where-Object name -Like '*.sqlite*').Count -gt 0
    if (-not $report.sqliteIsolation.observed) {
        $report.stoppedReason = 'TEMP_SQLITE_UNUSED_STOPPED: no se consultó la cuenta para evitar usar SQLite no aislado.'
        return
    }

    Send-JsonLine $process.StandardInput @{ method = 'initialized' }
    $report.handshake = 'PASS'

    Send-JsonLine $process.StandardInput @{ method = 'account/rateLimits/read'; id = 2 }
    $firstRateLimits = Read-Response $process.StandardOutput 2
    if (-not (Test-RpcResult $firstRateLimits 'account/rateLimits/read')) { throw 'account/rateLimits/read devolvió un error.' }
    $report.rateLimits.status = 'PASS'

    $report.rateLimits.snapshot1 = @(Convert-RateLimitSnapshot $firstRateLimits)

    $creditsObject = Get-CreditsObject $firstRateLimits
    if ($null -eq $creditsObject) {
        $report.credits.classification = 'SALDO_CREDITOS_NO_EXPUESTO'
    } else {
        $safeNames = @('balance', 'remaining', 'used', 'limit', 'currency', 'unit', 'unlimited', 'hasCredits', 'amount', 'available')
        foreach ($property in $creditsObject.PSObject.Properties) {
            if ($safeNames -contains $property.Name) {
                $report.credits.functionalValues += [ordered]@{ name = $property.Name; value = $property.Value }
            } else {
                $report.credits.otherFieldNames += $property.Name
            }
        }
        $hasBalance = $null -ne $creditsObject.PSObject.Properties['balance']
        $hasUnit = $null -ne $creditsObject.PSObject.Properties['currency'] -or $null -ne $creditsObject.PSObject.Properties['unit']
        if ($hasBalance -and $hasUnit) { $report.credits.classification = 'BALANCE_COMPLETO' }
        elseif ($hasBalance) { $report.credits.classification = 'BALANCE_NUMERICO_SIN_UNIDAD' }
        else { $report.credits.classification = 'SOLO_ESTADO_CREDITOS' }
    }
    $resetCredits = $firstRateLimits.result.rateLimitResetCredits
    if ($null -ne $resetCredits) {
        $report.credits.resetCredits = 'DISPONIBLE'
        $report.credits.availableCount = $resetCredits.availableCount
        foreach ($credit in @($resetCredits.credits)) {
            $report.credits.expirations += To-LocalResetTime $credit.expiresAt
        }
    } else { $report.credits.resetCredits = 'NO_DEVUELTO' }

    Send-JsonLine $process.StandardInput @{ method = 'account/usage/read'; id = 3 }
    $usage = Read-Response $process.StandardOutput 3
    if (-not (Test-RpcResult $usage 'account/usage/read')) { throw 'account/usage/read devolvió un error.' }
    $report.usage.status = 'PASS'
    foreach ($name in @('lifetimeTokens', 'peakDailyTokens', 'longestRunningTurnSec', 'currentStreakDays', 'longestStreakDays')) {
        if ($null -ne $usage.result.summary.PSObject.Properties[$name]) {
            $report.usage.summary += [ordered]@{ metric = $name; value = $usage.result.summary.$name }
        }
    }
    $today = (Get-Date).ToString('yyyy-MM-dd')
    foreach ($bucket in @($usage.result.dailyUsageBuckets)) {
        if ($bucket.startDate -eq $today) {
            $report.usage.todayBucket = 'TODAY_BUCKET_DISPONIBLE'
            $report.usage.today = [ordered]@{ date = $bucket.startDate; tokens = $bucket.tokens }
        }
    }

    Send-JsonLine $process.StandardInput @{ method = 'account/rateLimits/read'; id = 4 }
    $secondRateLimits = Read-Response $process.StandardOutput 4
    $valid = Test-RpcResult $secondRateLimits 'account/rateLimits/read'
    $report.reuse = if ($valid) { 'REUTILIZACION_PASS' } else { 'REUTILIZACION_FAIL' }
    if ($valid) { $report.rateLimits.snapshot2 = @(Convert-RateLimitSnapshot $secondRateLimits) }
}
catch {
    $report.stoppedReason = $_.Exception.Message
}
finally {
    $closed = Close-CodexProcess $process $(if ($created) { $sqliteRoot })
    $report.cleanup.terminated = $closed.terminated
    $report.cleanup.forcedKill = $closed.forcedKill
    $report.sqliteIsolation.cleanup = $closed.cleanup
    if (-not $closed.terminated -or -not $closed.cleanup) { $report.stoppedReason = 'Cierre o limpieza sin confirmar.' }
    $report | ConvertTo-Json -Depth 12
}
