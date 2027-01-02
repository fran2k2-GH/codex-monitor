function Get-StartupShortcutPath {
  $dir = [Environment]::GetFolderPath('Startup')
  if ($dir) { Join-Path $dir 'Codex Monitor.lnk' }
}
function Get-MonitorLauncherPath { Join-Path $PSScriptRoot 'iniciar-monitor.vbs' }

function Test-MonitorInstallation([string]$Launcher) {
  # No ejecutar nada en el destino. Las copias anteriores deben conservar el lanzador y el monitor conocidos.
  $dir = [IO.Path]::GetDirectoryName($Launcher)
  if ($dir -notmatch '^[A-Za-z]:\\' -or [IO.Path]::GetFileName($dir) -ne 'portable') { return $false }
  $main = Join-Path $dir 'codex-monitor.ps1'
  if (-not [IO.File]::Exists($Launcher) -or -not [IO.File]::Exists($main)) { return $false }
  if ([IO.FileInfo]::new($main).Length -gt 1MB -or [IO.FileInfo]::new($Launcher).Length -gt 16KB) { return $false }
  $knownBat = @(
    '5f82b37d19920bb05201bcf8146173d9fd010068c41989ee843b0fbb8a9f8c14' # 1.2.0
    'f21c9513ea2bc123d6114678eb6a09c0a27aa0d6d85ab6cdf50d550106956d74'
    'a8bbd48a8dae28d6ea6f59ce82f6f8560ce82049e95432f14c85204765488a7d'
  )
  $knownMain = @(
    '2ebe1e57692c1c801d66cfa39eb70dfbe1a88f49ed097b281ee6bb6672f15aa3' # 1.3.0 pública
    '11e35f777122266519457197ce7e48a277def95608a4a03662e3e06e4434cb88' # 1.2.1 y 1.2.2
    'ad37ae4bd3fca358485c7a69296c89aa4644f7eeeffb7f9e48716815baeb19e0' # 1.2.0
    'd03e33718400f5e40b323a00c15948d2d961b1adeabfb1e0a21134a5a87d2657' # 1.1.0
    'f93d1cf51378560955f2614b7f5f8b262871d95aeb35a65385fd6eeb737a24d7'
    '2cd4363699597b71407af822b60919ccb3f3dd4a00cb2c506fe96ff6d39a15ed'
  )
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $content = [IO.File]::ReadAllText($Launcher).Replace("`r`n","`n")
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($content))).Replace('-','')
    if ([IO.Path]::GetFileName($Launcher) -eq 'iniciar-monitor.bat') {
      if ($hash -notin $knownBat) { return $false }
    } elseif ($content -cne [IO.File]::ReadAllText((Get-MonitorLauncherPath)).Replace("`r`n","`n")) {
      return $false
    }
    $source = [IO.File]::ReadAllText($main).Replace("`r`n","`n")
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($source))).Replace('-','')
    return $hash -in $knownMain -or $source -ceq [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'codex-monitor.ps1')).Replace("`r`n","`n")
  } finally { $sha.Dispose() }
}

function Get-AutostartState {
  $path = Get-StartupShortcutPath
  $state = [pscustomobject]@{
    Path=$path; Exists=$false; Valid=$false; Previous=$false; Conflict=$false; Launcher=$null; Fingerprint=$null
  }
  if (-not $path) { $state.Conflict=$true; return $state }
  $shell = $link = $null
  try {
    $dir = Split-Path -Parent $path
    $state.Exists = Test-Path -LiteralPath $path
    if (Get-ChildItem -LiteralPath $dir -Filter '*Codex*Monitor*.lnk' -Force | Where-Object FullName -NE $path) {
      $state.Conflict = $true
      return $state
    }
    if (-not $state.Exists) { return $state }
    $state.Conflict = $true
    if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { return $state }
    $state.Fingerprint = (Get-FileHash -LiteralPath $path).Hash
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($path)
    if ($link.Description -cne 'Iniciar Codex Monitor') { return $state }
    if ($link.TargetPath -eq (Join-Path ([Environment]::SystemDirectory) 'wscript.exe') -and
        $link.Arguments -match '^"([a-z]:\\[^"]+\\iniciar-monitor\.vbs)"$') {
      $launcher = $Matches[1]
    } elseif ($link.TargetPath -like '*\iniciar-monitor.bat' -and -not $link.Arguments) {
      $launcher = $link.TargetPath
    } else { return $state }
    $folder = [IO.Path]::GetDirectoryName($launcher)
    $icon = [IO.Path]::GetFullPath((Join-Path $folder '..\assets\codex-monitor.ico'))
    if ($link.WorkingDirectory -ne $folder -or $link.IconLocation -ne "$icon,0") { return $state }
    $state.Valid = $launcher -eq (Get-MonitorLauncherPath)
    if (-not $state.Valid -and -not (Test-MonitorInstallation $launcher)) { return $state }
    $state.Launcher = $launcher
    $state.Previous = -not $state.Valid
    $state.Conflict = $false
  } catch { $state.Conflict = $true; $state.Valid = $state.Previous = $false }
  finally {
    if ($link) { $null = [Runtime.InteropServices.Marshal]::FinalReleaseComObject($link) }
    if ($shell) { $null = [Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) }
  }
  return $state
}

function Confirm-ShortcutUpdate($Current) {
  $text = "Se encontró una instalación anterior de Codex Monitor.`n`n$($Current.Launcher)`n`n¿Quieres sustituir su acceso directo por el de esta carpeta?`n`n$(Get-MonitorLauncherPath)"
  return [Windows.Forms.MessageBox]::Show($text,'Actualizar inicio con Windows','YesNo','Question','Button2') -eq 'Yes'
}

function Set-Autostart([bool]$Enable) {
  $current = Get-AutostartState
  if ($current.Conflict) { throw 'Hay un acceso directo incompatible o duplicado. Se ha conservado sin cambios.' }
  $path = $current.Path
  if (-not $Enable) {
    if ($current.Previous) { throw 'El acceso directo pertenece a otra instalación.' }
    if ($current.Valid) {
      if ((Get-FileHash -LiteralPath $path).Hash -ne $current.Fingerprint) { throw 'El acceso directo ha cambiado.' }
      Remove-Item -LiteralPath $path -ErrorAction Stop
    }
    return $false
  }
  if ($current.Valid) { return $true }
  $launcher = Get-MonitorLauncherPath
  $hostPath = Join-Path ([Environment]::SystemDirectory) 'wscript.exe'
  if (-not [IO.File]::Exists($launcher) -or -not [IO.File]::Exists($hostPath)) { throw 'No está disponible el lanzador de Windows.' }
  if ($current.Previous -and -not (Confirm-ShortcutUpdate $current)) { return $false }
  $tmp = Join-Path ([IO.Path]::GetTempPath()) ('codex-monitor-'+[guid]::NewGuid().ToString('N')+'.lnk')
  $shell = $link = $null
  try {
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($tmp)
    $link.TargetPath = $hostPath
    $link.Arguments = '"' + $launcher + '"'
    $link.WorkingDirectory = Split-Path -Parent $launcher
    $link.Description = 'Iniciar Codex Monitor'
    $link.IconLocation = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\assets\codex-monitor.ico')) + ',0'
    $link.Save()
    $check = Get-AutostartState
    if ($check.Conflict -or $check.Fingerprint -ne $current.Fingerprint) { throw 'El acceso directo ha cambiado. Vuelve a abrir Configuración.' }
    if ($current.Previous) { [IO.File]::Replace($tmp,$path,[NullString]::Value) }
    else { [IO.File]::Move($tmp,$path) }
    if (-not (Get-AutostartState).Valid) { throw 'No se pudo verificar el acceso directo de inicio.' }
    return $true
  } finally {
    if ($link) { $null = [Runtime.InteropServices.Marshal]::FinalReleaseComObject($link) }
    if ($shell) { $null = [Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) }
    if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
  }
}
