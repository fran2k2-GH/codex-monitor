$script:monitorVersion = [Pizarra.Identidad]::Tecnica
$script:monitorDisplay = [Pizarra.Identidad]::Version
$script:releaseApi = 'https://api.github.com/repos/fran2k2-GH/codex-monitor/releases/latest'
$script:releasePage = 'https://github.com/fran2k2-GH/codex-monitor/releases'

function Get-ReleaseVersion($Tag) {
  if ($Tag -is [string] -and $Tag -cmatch '\A[vV]?((?:0|[1-9][0-9]{0,8})(?:\.(?:0|[1-9][0-9]{0,8})){2})\z') {
    return [version]$Matches[1]
  }
}

# Solo una versión local sin sufijo puede consultar publicaciones estables.
$script:monitorNumber = Get-ReleaseVersion ($script:monitorVersion.Split('-')[0])
$script:stableChannel = $null -ne (Get-ReleaseVersion $script:monitorVersion)

function Test-NewerRelease([version]$Version) {
  # Una publicación estable sucede a las preliminares del mismo número.
  $Version -gt $script:monitorNumber -or (!$script:stableChannel -and $Version -eq $script:monitorNumber)
}

function Get-ReleaseTime { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
function Get-ReleasePath { Join-Path (Split-Path (Get-SettingsPath) -Parent) 'updates.json' }
function New-ReleaseState {
  [ordered]@{ checkedAt=0L; retryAt=0L; result='none'; available=''; notified=@(); lastTag=''; validAt=0L }
}
$script:releases = New-ReleaseState

function Read-ReleaseState {
  $path = Get-ReleasePath
  $record = New-ReleaseState
  if (![IO.File]::Exists($path)) { return $record }
  try {
    $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json -Depth 4 -NoEnumerate
    foreach ($key in 'checkedAt','retryAt') {
      if ($data.$key -isnot [long] -or $data.$key -lt 0 -or $data.$key -gt 253402300799999) { throw 'Fecha incorrecta' }
      $record[$key] = $data.$key
    }
    if ($data.result -isnot [string] -or $data.result -cnotin 'none','current','ahead','available','missing','error','limited') { throw 'Estado incorrecto' }
    $record.result = $data.result
    if (Test-NewerRelease (Get-ReleaseVersion $data.available)) {
      $record.available = $data.available
    } elseif ($record.result -eq 'available') { $record.result = 'none' }
    if (Get-ReleaseVersion $data.lastTag) {
      $record.lastTag = $data.lastTag
      if ($data.validAt -is [long] -and $data.validAt -gt 0 -and $data.validAt -le $record.checkedAt) {
        $record.validAt = $data.validAt
      }
    } elseif ($record.available) { $record.lastTag = $record.available }
    foreach ($tag in $data.notified) {
      $version = Get-ReleaseVersion $tag
      if ($version) { $record.notified += $version.ToString() }
    }
  } catch {
    $record.result = 'error'
    # Un estado ilegible no debe causar consultas automáticas en cada arranque.
    $record.checkedAt = ([DateTimeOffset][IO.File]::GetLastWriteTimeUtc($path)).ToUnixTimeMilliseconds()
  }
  return $record
}

function Save-ReleaseState {
  try {
    Write-MonitorJson (Get-ReleasePath) $script:releases
    return $true
  } catch {
    $script:releases.result = 'error'
    return $false
  }
}

function New-ReleaseHandler {
  $handler = [Net.Http.SocketsHttpHandler]::new()
  $handler.AllowAutoRedirect = $false
  $handler.UseCookies = $false
  $handler.UseProxy = $false
  if ($handler.PSObject.Properties['ActivityHeadersPropagator']) { $handler.ActivityHeadersPropagator = $null }
  return $handler
}

function New-ReleaseClient {
  $client = [Net.Http.HttpClient]::new((New-ReleaseHandler))
  $client.Timeout = [TimeSpan]::FromSeconds(10)
  $client.MaxResponseContentBufferSize = 1MB
  $client.DefaultRequestHeaders.UserAgent.ParseAdd('Codex-Monitor')
  $client.DefaultRequestHeaders.Accept.ParseAdd('application/vnd.github+json')
  return $client
}

function Read-ReleaseResponse([Net.Http.HttpResponseMessage]$Response) {
  $status = [int]$Response.StatusCode
  if ($status -eq 404) { return @{result='missing'} }
  if ($status -in 403,429) {
    $now = Get-ReleaseTime
    $retry = $now + 60000L
    $after = $Response.Headers.RetryAfter
    if ($after.Delta) { $retry = [Math]::Max($retry, $now + [long]$after.Delta.TotalMilliseconds) }
    if ($after.Date) { $retry = [Math]::Max($retry, $after.Date.ToUnixTimeMilliseconds()) }
    if ($Response.Headers.Contains('X-RateLimit-Reset')) {
      $value = @($Response.Headers.GetValues('X-RateLimit-Reset'))[0]
      if ($value -match '\A[0-9]{1,11}\z') { $retry = [Math]::Max($retry, [long]$value * 1000L) }
    }
    return @{result='limited';retryAt=$retry}
  }
  if ($status -ne 200) { return @{result='error'} }
  $json = $null
  try {
    # GetAsync ya ha recibido la respuesta completa y limitada en memoria.
    $json = [Text.Json.JsonDocument]::Parse($Response.Content.ReadAsStringAsync().GetAwaiter().GetResult())
    $item = $json.RootElement
    if ($item.GetProperty('draft').GetBoolean() -or $item.GetProperty('prerelease').GetBoolean()) {
      return @{result='missing'}
    }
    $tag = $item.GetProperty('tag_name').GetString()
    $version = Get-ReleaseVersion $tag
    if (!$version) { return @{result='error'} }
    if (Test-NewerRelease $version) { return @{result='available';tag=$tag} }
    if ($version -lt $script:monitorNumber) { return @{result='ahead';tag=$tag} }
    return @{result='current';tag=$tag}
  } catch { return @{result='error'} }
  finally { if ($json) { $json.Dispose() } }
}

function Open-ReleasePage {
  if (!$script:stableChannel) { return }
  $url = $script:releasePage
  $tag = $script:releases.available
  # Nunca abrir direcciones recibidas en la respuesta ni en el archivo local.
  if (Get-ReleaseVersion $tag) { $url += '/tag/' + $tag }
  try { Start-Process -FilePath $url }
  catch { $null = [Windows.Forms.MessageBox]::Show('No se pudo abrir GitHub en el navegador.','Actualizaciones','OK','Warning') }
}

function Update-ReleaseDisplay($Form=$script:settingsForm) {
  if (!$Form -or $Form.IsDisposed) { return }
  $ui = $Form.Tag
  $r = $script:releases
  if (!$script:stableChannel) {
    $ui.checkNow.Enabled=$ui.releasesLink.Enabled=$ui.autoUpdates.Enabled=$false
    $ui.releaseStatus.Text='Búsqueda de versiones deshabilitada en esta edición preliminar.'
    $ui.privacy.Text='Se conserva tu preferencia para la versión estable.'
    return
  }
  $ui.checkNow.Enabled = !$script:releaseTask
  $text = if ($script:releaseTask) { 'Buscando actualizaciones…' }
    else {
      switch ($r.result) {
        'current'   { if ($r.lastTag) { 'Versión actualizada' } else { 'No hay una versión más reciente' } }
        'ahead'     { 'No hay una versión más reciente' }
        'available' { 'Disponible ' + $r.available.TrimStart('v','V') }
        'missing'   { 'Sin publicación estable' }
        'limited'   { 'Límite de GitHub. Inténtalo más tarde' }
        'error'     { 'Comprobación no disponible' }
        default     { 'Sin comprobaciones todavía' }
      }
    }
  $detail = ''
  $ui.releaseStatus.AccessibleDescription = ''
  if (!$script:releaseTask -and $r.checkedAt) {
    $when = [DateTimeOffset]::FromUnixTimeMilliseconds($r.checkedAt).ToLocalTime().ToString('dd/MM/yyyy HH:mm')
    $detail = "Última comprobación el $when"
    $ui.releaseStatus.AccessibleDescription = $detail
    if ($r.result -in 'error','limited' -and $r.lastTag) {
      $text += "  ·  $when"
      $detail = "Última versión conocida · $($r.lastTag)"
      if ($r.validAt) { $detail += ' · ' + [DateTimeOffset]::FromUnixTimeMilliseconds($r.validAt).ToLocalTime().ToString('dd/MM/yyyy HH:mm') }
    }
  }
  $ui.lastValid.Text = $detail
  $ui.releaseStatus.Text = $text
  $ui.releasesLink.Text = if ($r.available) { 'Ver versión en Git&Hub' } else { 'Publicaciones en Git&Hub' }
}

function Show-ReleaseNotice($Version) {
  if (!$script:notify.TryShowBalloonTip(5000,'Actualización disponible',
    "Instalada $script:monitorDisplay · Disponible $Version. Consulta la publicación en Configuración.",[Windows.Forms.ToolTipIcon]::Info)) {
    throw 'Windows no aceptó el aviso de actualización.'
  }
}

function Complete-ReleaseCheck {
  if (!$script:stableChannel) { return }
  if (!$script:releaseTask.IsCompleted) { return }
  $response = $null
  try {
    $response = $script:releaseTask.GetAwaiter().GetResult()
    $reply = Read-ReleaseResponse $response
  } catch { $reply = @{result='error'} }
  finally {
    if ($response) { $response.Dispose() }
    $script:releaseClient.Dispose()
    $script:releaseTask = $script:releaseClient = $null
  }
  $r = $script:releases
  $r.result = $reply.result
  $r.retryAt = [long]$reply.retryAt
  if ($reply.result -in 'current','ahead','available','missing') {
    $r.lastTag = [string]$reply.tag
    $r.validAt = $r.checkedAt
  }
  $announce = $null
  if ($reply.result -eq 'available') {
    $r.available = $reply.tag
    $version = (Get-ReleaseVersion $reply.tag).ToString()
    if ($version -notin $r.notified) {
      $r.notified += $version
      $announce = $version
    }
  } elseif ($reply.result -in 'current','ahead','missing') { $r.available = '' }
  # Persistir antes de solicitar el aviso evita repetirlo tras reiniciar.
  if ((Save-ReleaseState) -and $announce) {
    try { Show-ReleaseNotice $announce }
    catch { $r.notified = @($r.notified | Where-Object { $_ -ne $announce }); $null = Save-ReleaseState }
  }
  Update-ReleaseDisplay
  Sync-ReleaseSchedule
}

function Start-ReleaseCheck([switch]$Manual) {
  if (!$script:stableChannel -or $script:closing -or $script:releaseTask -or !$script:releaseTimer) { return }
  $now = Get-ReleaseTime
  $r = $script:releases
  if (!$Manual -and (!$script:preferences.autoUpdates -or $now -lt ($r.checkedAt + 86400000L))) { return }
  if ($now -lt $r.retryAt) { Update-ReleaseDisplay; return }
  # Registrar también intentos sin respuesta. Ni un fallo ni un reinicio adelantan la consulta diaria.
  $r.checkedAt = $now
  $r.result = 'error'
  if (Save-ReleaseState) {
    try {
      $script:releaseManual = $Manual.IsPresent
      $script:releaseClient = New-ReleaseClient
      $script:releaseTask = $script:releaseClient.GetAsync($script:releaseApi)
    } catch {
      if ($script:releaseClient) { $script:releaseClient.Dispose(); $script:releaseClient = $null }
    }
  }
  Update-ReleaseDisplay
  Sync-ReleaseSchedule
}

function Sync-ReleaseSchedule {
  if (!$script:stableChannel) { return }
  $timer = $script:releaseTimer
  $timer.Stop()
  if ($script:releaseTask -and !$script:releaseManual -and !$script:preferences.autoUpdates) {
    $script:releaseClient.Dispose()
    $script:releaseTask = $script:releaseClient = $null
    Update-ReleaseDisplay
  }
  if ($script:releaseTask) {
    $timer.Interval = 250
  } elseif ($script:preferences.autoUpdates) {
    $due = [Math]::Max(($script:releases.checkedAt + 86400000L),$script:releases.retryAt)
    $delay = $due - (Get-ReleaseTime)
    if ($delay -le 0) { Start-ReleaseCheck; return }
    $timer.Interval = [int][Math]::Min(86400000L,$delay)
  } else { return }
  $timer.Start()
}

function Initialize-ReleaseChecks {
  if (!$script:stableChannel) { return }
  $script:releases = Read-ReleaseState
  $script:releaseTimer = [Windows.Forms.Timer]::new()
  $script:releaseTimer.Add_Tick({
    if ($script:releaseTask) { Complete-ReleaseCheck } else { Sync-ReleaseSchedule }
  })
  Sync-ReleaseSchedule
}

function Stop-ReleaseChecks {
  if ($script:releaseTimer) { $script:releaseTimer.Dispose(); $script:releaseTimer = $null }
  if ($script:releaseClient) { $script:releaseClient.Dispose(); $script:releaseClient = $script:releaseTask = $null }
}
