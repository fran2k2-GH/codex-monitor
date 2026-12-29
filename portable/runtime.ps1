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

function Read-Response($Reader, [int]$RequestId, [int]$TimeoutSeconds=25, $Cancellation=$null) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        # Si una consulta secundaria cede el canal, el siguiente lector recoge su línea
        # y la descarta por ID. Nunca hay dos ReadLineAsync simultáneos en stdio.
        if ($Cancellation) { $Cancellation.ThrowIfCancellationRequested() }
        $task = $script:pendingLine
        if (!$task) { $task = $script:pendingLine = $Reader.ReadLineAsync() }
        $remaining = [Math]::Max(1, [int]($TimeoutSeconds*1000 - $clock.ElapsedMilliseconds))
        # Permitir que Stop() cancele al salir incluso sin respuesta del auxiliar.
        while (-not $task.Wait([Math]::Min(200,$remaining))) {
            if ($Cancellation) { $Cancellation.ThrowIfCancellationRequested() }
            $remaining = [int]($TimeoutSeconds*1000 - $clock.ElapsedMilliseconds)
            if ($remaining -le 0) { throw 'Tiempo de espera agotado al consultar Codex.' }
        }
        $script:pendingLine = $null
        if ($Cancellation) { $Cancellation.ThrowIfCancellationRequested() }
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
    $script:serverEpoch++
    $script:requestId = 1
    $script:stderrTask = $script:server.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
    Send-JsonLine $script:server.StandardInput @{method='initialize';id=1;params=@{clientInfo=@{name='codex-monitor';title='Codex Monitor';version='1.3.0'}}}
    # El arranque en frío puede ocupar buena parte del primer intervalo de un minuto.
    $init = Read-Response $script:server.StandardOutput 1 -TimeoutSeconds 45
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
    $script:pendingLine = $script:server = $script:stderrTask = $null
    if (-not $closed.cleanup) { throw 'Limpieza temporal sin confirmar.' }
    $script:sqliteRoot = $null
    $script:closingServer = $false
}

function Get-LocalScopeKey([string]$Value) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value))).Replace('-','') }
    finally { $sha.Dispose() }
}

function Get-AccountBadge($snapshotId, $identity) {
    if ($snapshotId -isnot [string] -or [string]::IsNullOrWhiteSpace($snapshotId)) { return }
    # El distintivo es local. Solo se añade correo enmascarado si coincide la cuenta de la lectura.
    $key=Get-LocalScopeKey $snapshotId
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
function Get-ActivityBinding($SnapshotId,$Identity) {
    $id=$Identity.workspaceRouting.chatgptAccountId
    $account=$Identity.account
    if (!$script:server -or $SnapshotId -isnot [string] -or $id -isnot [string] -or [string]::IsNullOrWhiteSpace($id) -or
        $id -cne $SnapshotId -or $account.email -isnot [string] -or [string]::IsNullOrWhiteSpace($account.email) -or
        $account.planType -isnot [string] -or [string]::IsNullOrWhiteSpace($account.planType)) { return }
    # Un espacio puede tener varios usuarios. La máscara del correo no distingue sus sesiones.
    $scope=ConvertTo-Json -Compress -InputObject @($script:serverEpoch,$id,$account.email,$account.planType)
    Get-LocalScopeKey $scope
}
function Read-MonitorLimits([bool]$Reconnect=$false) {
    try {
        if ($Reconnect) { Stop-Server }
        Start-Server
        $script:requestId++
        Send-JsonLine $script:server.StandardInput @{method='account/rateLimits/read';id=$script:requestId}
        $response = Read-Response $script:server.StandardOutput $script:requestId
        # -32600 también cubre otras solicitudes no válidas. No mostrar el texto del servidor.
        if ($response.error.code -eq 401 -or ($response.error.code -eq -32600 -and
            $response.error.message -ceq 'codex account authentication required to read rate limits')) {
            throw 'Abre Codex y revisa la sesión'
        }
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
    $binding = Get-ActivityBinding $id $identity
    [pscustomobject]@{result=$response.result;badge=$badge;binding=$binding}
}

function Test-ActivityBinding($Expected,$Cancellation) {
    $Cancellation.ThrowIfCancellationRequested()
    $script:requestId++
    Send-JsonLine $script:server.StandardInput @{method='account/read';id=$script:requestId;params=@{refreshToken=$false}}
    $account = Read-Response $script:server.StandardOutput $script:requestId 3 $Cancellation
    if ($account.error -or !$account.result.account) { return $false }
    $id = $account.result.workspaceRouting.chatgptAccountId
    return (Get-ActivityBinding $id $account.result) -ceq $Expected
}

function ConvertTo-ActivityProfile($Response) {
    $result = $Response.result
    if ($null -ne $Response.error -or $result -isnot [pscustomobject] -or $null -ne $result.threadUsage -or
        $result.summary -isnot [pscustomobject]) { throw 'Perfil no disponible.' }
    $profile = [Pizarra.Perfil]::new()
    $profile.Consulta = [datetime]::Now
    $profile.Hoy = $profile.Consulta.Date
    $metrics=@{lifetimeTokens='Total';peakDailyTokens='Pico';currentStreakDays='Racha';longestStreakDays='MaxRacha';longestRunningTurnSec='Turno'}
    foreach ($field in $metrics.Keys) {
        $key=$metrics[$field]
        if (!$result.summary.PSObject.Properties[$field]) { $profile.Ausentes.Add($key); continue }
        $value=$result.summary.$field
        if ($null -eq $value) { continue }
        if (($value -isnot [long] -and $value -isnot [int]) -or $value -lt 0) { throw 'Indicador incorrecto.' }
        $profile.$key=$value
    }
    $days = $result.dailyUsageBuckets
    if ($null -ne $days) {
        if ($days -isnot [array] -or $days.Count -gt 10000) { throw 'Serie no admitida.' }
        foreach ($day in $days) {
            if ($day -isnot [pscustomobject] -or $day.startDate -isnot [string] -or
                ($day.tokens -isnot [int] -and $day.tokens -isnot [long])) { throw 'Día sin validar.' }
            $profile.Agregar($day.startDate,$day.tokens)
        }
        $profile.SerieVacia='Histórico vacío'
    } elseif ($result.PSObject.Properties['dailyUsageBuckets']) { $profile.SerieVacia='Histórico sin datos' }
    $profile
}

function Read-MonitorActivity($Expected, $Cancellation) {
    if (!$Expected -or !$script:server -or $script:server.HasExited -or
        !(Test-ActivityBinding $Expected $Cancellation)) { return 'identity' }
    $Cancellation.ThrowIfCancellationRequested()
    $script:requestId++
    Send-JsonLine $script:server.StandardInput @{method='account/usage/read';id=$script:requestId}
    $response = Read-Response $script:server.StandardOutput $script:requestId 12 $Cancellation
    if (!(Test-ActivityBinding $Expected $Cancellation)) { return 'identity' }
    if ($response.error) {
        switch ($response.error.code) {
            -32601 { return 'unsupported' }
            403 { return 'denied' }
            401 { return 'identity' }
        }
        return 'error'
    }
    if (!$response.PSObject.Properties['result']) { return 'invalid' }
    if ($null -eq $response.result) { return 'empty' }
    try { ConvertTo-ActivityProfile $response }
    catch { return 'invalid' }
}
