# Compartido por el monitor y el diagnóstico. Solo sondear binarios de la instalación local.
function Get-RuntimeVersion([string]$Candidate) {
    if (-not $Candidate -or -not (Test-Path -LiteralPath $Candidate -PathType Leaf)) { return }
    $process = $null
    try {
        $info = [Diagnostics.ProcessStartInfo]::new($Candidate, '--version')
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $info.RedirectStandardError = $info.CreateNoWindow = $true
        $process = [Diagnostics.Process]::Start($info)
        $output = $process.StandardOutput.ReadToEndAsync()
        $null = $process.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
        if (-not $process.WaitForExit(5000)) { $process.Kill(); return }
        if ($process.ExitCode -eq 0 -and $output.Wait(500) -and $output.Result.Trim() -match '^codex-cli\s\S+$') {
            return $output.Result.Trim()
        }
    } catch [ComponentModel.Win32Exception] { return }
    finally { if ($process) { $process.Dispose() } }
}

function Get-OfficialRuntime {
    $bin = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'
    if (-not (Test-Path -LiteralPath $bin -PathType Container)) { return }
    foreach ($folder in (Get-ChildItem -LiteralPath $bin -Directory | Sort-Object LastWriteTimeUtc -Descending)) {
        $candidate = Join-Path $folder.FullName 'codex.exe'
        if (Get-RuntimeVersion $candidate) { return $candidate }
    }
}

function Send-JsonLine($Writer, [hashtable]$Message) {
    $json = $Message | ConvertTo-Json -Compress -Depth 12
    if (-not $Writer.WriteLineAsync($json).Wait(5000) -or -not $Writer.FlushAsync().Wait(5000)) {
        throw 'Tiempo de espera agotado al enviar la consulta.'
    }
}

function Read-Response($Reader, [int]$RequestId, [int]$TimeoutSeconds=25) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $task = $Reader.ReadLineAsync()
        $remaining = [Math]::Max(1, [int]($TimeoutSeconds*1000 - $clock.ElapsedMilliseconds))
        # Permitir que Stop() cancele al salir incluso sin respuesta del auxiliar.
        while (-not $task.Wait([Math]::Min(200,$remaining))) {
            $remaining = [int]($TimeoutSeconds*1000 - $clock.ElapsedMilliseconds)
            if ($remaining -le 0) { throw 'Tiempo de espera agotado al consultar Codex.' }
        }
        if ($null -eq $task.Result) { throw 'El proceso auxiliar de Codex se cerró.' }
        $message = $task.Result | ConvertFrom-Json -Depth 40 -NoEnumerate
        if ($message -isnot [pscustomobject]) { throw 'Respuesta de Codex no válida.' }
        if ($null -eq $message.method -and ($message.id -is [long] -or $message.id -is [int] -or $message.id -is [string]) -and
            [string]$message.id -eq [string]$RequestId) { return $message }
    }
    throw 'Tiempo de espera agotado al consultar Codex.'
}

function Test-RpcResult($Response, [string]$Method) {
    $result = $Response.result
    if ($null -ne $Response.error -or $result -isnot [pscustomobject]) { return $false }
    switch ($Method) {
        'initialize' {
            return $result.userAgent -is [string] -and -not [string]::IsNullOrWhiteSpace($result.userAgent)
        }
        'account/usage/read' {
            if ($result.summary -isnot [pscustomobject]) { return $false }
            if ($null -ne $result.dailyUsageBuckets -and $result.dailyUsageBuckets -isnot [array]) { return $false }
            foreach ($metric in 'lifetimeTokens','peakDailyTokens','longestRunningTurnSec','currentStreakDays','longestStreakDays') {
                $value = $result.summary.$metric
                if ($null -ne $value -and $value -isnot [long] -and $value -isnot [int]) { return $false }
            }
            return $true
        }
        'account/rateLimits/read' {
            $map = $result.rateLimitsByLimitId
            if ($null -ne $map -and $map -isnot [pscustomobject]) { return $false }
            $groups = if ($map.PSObject.Properties.Name) { $map.PSObject.Properties.Value } else { $result.rateLimits }
            foreach ($group in $groups) {
                if ($group -isnot [pscustomobject]) { continue }
                foreach ($bucket in $group.primary,$group.secondary) {
                    if ($bucket -isnot [pscustomobject]) { continue }
                    $used = $bucket.usedPercent
                    if (($used -is [long] -or $used -is [int] -or $used -is [double]) -and $used -ge 0 -and $used -le 100) {
                        return $true
                    }
                }
            }
            return $false
        }
        default { return $false }
    }
}

function Start-Server {
    if (-not $script:closingServer -and $script:server -and -not $script:server.HasExited) { return }
    Stop-Server
    $runtime = Get-OfficialRuntime
    if (-not $runtime) { throw 'No se encontró Codex Desktop.' }
    $script:sqliteRoot = Join-Path ([IO.Path]::GetTempPath()) ('codex-monitor-sqlite-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $script:sqliteRoot | Out-Null
    $info = [Diagnostics.ProcessStartInfo]::new($runtime,'app-server --listen stdio://')
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $info.RedirectStandardOutput = $info.RedirectStandardError = $info.CreateNoWindow = $true
    $info.Environment['CODEX_SQLITE_HOME'] = $script:sqliteRoot
    $script:server = [Diagnostics.Process]::Start($info)
    $script:requestId = 1
    $script:stderrTask = $script:server.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
    Send-JsonLine $script:server.StandardInput @{method='initialize';id=1;params=@{clientInfo=@{name='codex-monitor';title='Codex Monitor';version='1.1.0'}}}
    $init = Read-Response $script:server.StandardOutput 1
    if (-not (Test-RpcResult $init 'initialize')) { throw 'No se pudo iniciar Codex.' }
    if (-not (Get-ChildItem -LiteralPath $script:sqliteRoot -File -Filter '*.sqlite*')) {
        throw 'No se pudo verificar el aislamiento de SQLite.'
    }
    Send-JsonLine $script:server.StandardInput @{method='initialized'}
}

function Close-CodexProcess($Process, $Directory) {
    $result = [ordered]@{ terminated=($null -eq $Process); forcedKill=$false; cleanup=$false }
    try {
        if ($null -ne $Process) {
            try {
                if (-not $Process.HasExited) { $Process.StandardInput.Close() }
                $result.terminated = $Process.WaitForExit(1500)
            } catch { $result.terminated = $false }
            if (-not $result.terminated) {
                try {
                    $result.forcedKill = $true
                    $Process.Kill($true)
                    $result.terminated = $Process.WaitForExit(3000)
                } catch {
                    try { $result.terminated = $Process.HasExited } catch { $result.terminated = $false }
                }
            }
        }
    } finally {
        # No borrar una base que aún podría estar en uso. El monitor reintenta al reconectar.
        if ($result.terminated) {
            try {
                if ($Process) { $Process.Dispose() }
            } finally {
                if ($Directory) {
                    try {
                        if ([IO.Directory]::Exists($Directory)) { [IO.Directory]::Delete($Directory,$true) }
                        $result.cleanup = -not [IO.Directory]::Exists($Directory)
                    } catch { $result.cleanup = $false }
                } else { $result.cleanup = $true }
            }
        }
    }
    [pscustomobject]$result
}

function Stop-Server {
    $script:closingServer = $true
    $closed = Close-CodexProcess $script:server $script:sqliteRoot
    if (-not $closed.terminated) { throw 'Cierre del auxiliar sin confirmar.' }
    $script:server = $script:stderrTask = $null
    if (-not $closed.cleanup) { throw 'Limpieza temporal sin confirmar.' }
    $script:sqliteRoot = $null
    $script:closingServer = $false
}

function Get-AccountBadge($snapshotId, $identity) {
    if ($snapshotId -isnot [string] -or [string]::IsNullOrWhiteSpace($snapshotId)) { return }
    # El distintivo es local. Solo se añade correo enmascarado si coincide la cuenta de la lectura.
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $key = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($snapshotId))).Replace('-','') }
    finally { $sha.Dispose() }
    $name = 'Cuenta sin identificar'
    $email = $identity.account.email
    $routing = $identity.workspaceRouting.chatgptAccountId
    $matched = $routing -is [string] -and $routing -ceq $snapshotId -and $identity.account -isnot [array]
    if ($matched -and $email -is [string] -and $email -match '\A([a-z0-9._+-]{1,3})[^@\s]+@([a-z0-9-]{1,3})[^@\s]+\z') {
        $name = "$($Matches[1])…@$($Matches[2])…"
    }
    $plan = if ($matched -and $identity.account.planType -is [string]) { $identity.account.planType }
    [pscustomobject]@{ key=$key; label=$name; plan=$plan }
}
function Read-MonitorLimits([bool]$Reconnect=$false) {
    try {
        if ($Reconnect) { Stop-Server }
        Start-Server
        $script:requestId++
        Send-JsonLine $script:server.StandardInput @{method='account/rateLimits/read';id=$script:requestId}
        $response = Read-Response $script:server.StandardOutput $script:requestId
        if ($null -ne $response.error -or $response.result -isnot [pscustomobject] -or
            ($response.result.rateLimits -isnot [pscustomobject] -and $response.result.rateLimitsByLimitId -isnot [pscustomobject])) { throw 'No se pudieron leer los límites.' }
    } catch {
        Stop-Server
        throw
    }
    $id = $response.result.accountId
    $identity = $null
    if ($id) {
        try {
            $script:requestId++
            Send-JsonLine $script:server.StandardInput @{method='account/read';id=$script:requestId;params=@{refreshToken=$false}}
            $account = Read-Response $script:server.StandardOutput $script:requestId 5
            if ($null -eq $account.error) { $identity = $account.result }
        } catch {
            # La identificación es opcional. Evitar una segunda lectura sobre un canal con espera pendiente.
            Stop-Server
        }
    }
    # La sesión puede cambiar entre las dos respuestas. Descartar la lectura cruzada.
    $routing = $identity.workspaceRouting.chatgptAccountId
    if (($null -ne $identity -and !$identity.account) -or
        ($routing -is [string] -and $routing -and $routing -cne $id)) {
        return [pscustomobject]@{failure='Sesión sin confirmar'}
    }
    $badge = Get-AccountBadge $id $identity
    [pscustomobject]@{result=$response.result;badge=$badge}
}
