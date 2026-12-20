function Get-SettingsPath {
  Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'CodexMonitor\settings.json'
}

function New-Preferences {
  [ordered]@{
    schemaVersion=2; intervalMinutes=1; theme='system'; showAccount=$true
    showPlan=$false; showResets=$true; showReasons=$true
    fiveHourRed=$true; weeklyYellow=$true; weeklyRed=$true; autoUpdates=$false; visualTip=$true
  }
}

function Read-Preferences {
  $values = New-Preferences
  $script:settingsNotice = $null
  $script:futureSettings = $false
  $path = Get-SettingsPath
  if (-not [IO.File]::Exists($path)) { return $values }
  try {
    $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json -Depth 5 -NoEnumerate
    if ($data -isnot [pscustomobject]) { throw 'Formato desconocido.' }
    if ($null -ne $data.schemaVersion -and $data.schemaVersion -isnot [long] -and $data.schemaVersion -isnot [int]) {
      throw 'Versión incorrecta.'
    }
    if ($data.schemaVersion -gt 2) {
      $script:futureSettings = $true
      $values.autoUpdates = $false
      $script:settingsNotice = 'Ajustes de una versión posterior. Archivo protegido.'
      return $values
    }
    # En el esquema 1 un true podía proceder del valor inicial sin una decisión del usuario.
    if ($data.schemaVersion -eq 2) {
      $values.autoUpdates = $data.autoUpdates -is [bool] -and $data.autoUpdates
    }
    foreach ($key in 'showAccount','showPlan','showResets','showReasons','fiveHourRed','weeklyYellow','weeklyRed','visualTip') {
      if ($data.$key -is [bool]) { $values[$key] = $data.$key }
    }
    if ($data.theme -is [string] -and $data.theme -cin 'system','light','dark') { $values.theme = $data.theme }
    $minutes = $data.intervalMinutes
    if (($minutes -is [long] -or $minutes -is [int]) -and $minutes -in 1,2,5) { $values.intervalMinutes = [int]$minutes }
  } catch {
    $values.autoUpdates = $false
    $script:settingsNotice = 'Ajustes ilegibles. Comprueba las preferencias antes de guardar.'
  }
  return $values
}

function Save-Preferences($Values) {
  if ($script:futureSettings) { throw 'El archivo pertenece a una versión posterior.' }
  $record = New-Preferences
  foreach ($key in @($record.Keys)) {
    if ($key -eq 'schemaVersion') { continue }
    if ($key -eq 'intervalMinutes') {
      if ($Values[$key] -isnot [int] -or $Values[$key] -notin 1,2,5) { throw 'Intervalo incorrecto.' }
    } elseif ($key -eq 'theme') {
      if ($Values[$key] -isnot [string] -or $Values[$key] -cnotin 'system','light','dark') { throw 'Tema incorrecto.' }
    } elseif ($Values[$key] -isnot [bool]) { throw 'Opción incorrecta.' }
    $record[$key] = $Values[$key]
  }
  Write-MonitorJson (Get-SettingsPath) $record
  $script:settingsNotice = $null
}

function Write-MonitorJson($path,$record) {
  $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $path))
  $tmp = "$path.$([guid]::NewGuid().ToString('N')).tmp"
  try {
    [IO.File]::WriteAllText($tmp,($record | ConvertTo-Json),[Text.UTF8Encoding]::new($false))
    [IO.File]::Move($tmp,$path,$true)
  } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}

function Get-MonitorTheme($Mode) {
  if ([Windows.Forms.SystemInformation]::HighContrast) { return 'contrast' }
  if ($Mode -eq 'system') {
    $light = [Microsoft.Win32.Registry]::GetValue('HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize','AppsUseLightTheme',1)
    if ($null -ne $light -and $light -eq 0) { return 'dark' }
    return 'light'
  }
  $Mode
}

function Get-ThemeColors($Theme) {
  if ($Theme -eq 'contrast') {
    return @{background=[Drawing.SystemColors]::Window;surface=[Drawing.SystemColors]::Window
      ink=[Drawing.SystemColors]::WindowText;detail=[Drawing.SystemColors]::WindowText
      accent=[Drawing.SystemColors]::Highlight;onAccent=[Drawing.SystemColors]::HighlightText
      line=[Drawing.SystemColors]::WindowText;heading=[Drawing.SystemColors]::WindowText}
  }
  $colors = if ($Theme -eq 'dark') {
    @{background='#141B25';surface='#202B39';ink='#F3F6FB';detail='#B8C6D9';accent='#66DFCA';onAccent='#0C302C';line='#425168';heading='#79DDCB'}
  } else {
    @{background='#F2F5F9';surface='#FFFFFF';ink='#182F4E';detail='#48586F';accent='#076B60';onAccent='#FFFFFF';line='#CFDAE5';heading='#076B60'}
  }
  foreach ($key in @($colors.Keys)) { $colors[$key] = [Drawing.ColorTranslator]::FromHtml($colors[$key]) }
  $colors
}

function Set-DialogValues($Form,$Values,$StartupEnabled) {
  $ui = $Form.Tag
  $ui.interval.SelectedIndex = [array]::IndexOf(@(1,2,5),[int]$Values.intervalMinutes)
  $ui.theme.SelectedIndex = [array]::IndexOf(@('system','light','dark'),$Values.theme)
  foreach ($key in 'showAccount','showPlan','showResets','showReasons','fiveHourRed','weeklyYellow','weeklyRed','autoUpdates','visualTip') { $ui[$key].Checked = $Values[$key] }
  $ui.startup.Checked = $StartupEnabled
}

function Save-DialogValues($Form) {
  $ui = $Form.Tag
  $values = New-Preferences
  $values.intervalMinutes = @(1,2,5)[$ui.interval.SelectedIndex]
  $values.theme = @('system','light','dark')[$ui.theme.SelectedIndex]
  foreach ($key in 'showAccount','showPlan','showResets','showReasons','fiveHourRed','weeklyYellow','weeklyRed','autoUpdates','visualTip') { $values[$key] = $ui[$key].Checked }
  $changeStartup = $ui.startup.Enabled -and $ui.startup.Checked -ne $ui.startState.Valid
  if ($changeStartup) {
    $now = Get-AutostartState
    if ($now.Conflict -or $now.Fingerprint -ne $ui.startState.Fingerprint) { throw 'El acceso de Inicio ha cambiado. Vuelve a abrir Configuración.' }
    if ((Set-Autostart $ui.startup.Checked) -ne $ui.startup.Checked) { return $false }
    $ui.startState = Get-AutostartState
  }
  try { Save-Preferences $values }
  catch {
    if ($changeStartup) { throw 'Se cambió el inicio con Windows, pero no se pudieron guardar las demás preferencias.' }
    throw 'No se pudieron guardar las preferencias. Comprueba los permisos y el espacio disponible.'
  }
  $script:preferences = $values
  if ($script:releaseTimer) { Sync-ReleaseSchedule }
  Set-UpdateInterval
  Set-MenuTheme
  Refresh-Ui
  return $true
}

function New-SettingsForm {
  $form = [Windows.Forms.Form]::new()
  $form.SuspendLayout()
  $form.Text = 'Codex Monitor · Configuración'
  $form.StartPosition = 'CenterScreen'
  $form.FormBorderStyle = 'FixedDialog'
  $form.MaximizeBox = $form.MinimizeBox = $false
  $form.AutoScaleMode = 'None'
  $form.AutoScroll = $true
  $form.ShowIcon = $false
  $form.Font = [Drawing.Font]::new('Segoe UI',10)
  $scale = $form.Font.Height / 19.0
  $space = [Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea
  $wide = 980*$scale + 48 -le $space.Width
  $secondX = if ($wide) { 496 } else { 20 }
  $right = $secondX + 464
  $mode = Get-MonitorTheme $script:preferences.theme
  $colors = Get-ThemeColors $mode
  $form.BackColor = $colors.background
  $form.ForeColor = $colors.ink
  $start = Get-AutostartState
  $form.Tag = @{ startState=$start }
  $ui = $form.Tag
  $ui.titleFont = [Drawing.Font]::new('Segoe UI',16,[Drawing.FontStyle]::Bold)
  $ui.boldFont = [Drawing.Font]::new('Segoe UI',10,[Drawing.FontStyle]::Bold)
  $ui.smallFont = [Drawing.Font]::new('Segoe UI',9)
  $form.Add_Disposed({
    $this.Tag.titleFont.Dispose()
    $this.Tag.boldFont.Dispose()
    $this.Tag.smallFont.Dispose()
    $this.Tag.baseFont.Dispose()
  })
  $ui.baseFont = $form.Font

  function Add-SettingControl($Parent,$Type,$Name,$Text,$X,$Y,$Width,$Height) {
    if ($Type -eq 'CheckBox' -and $mode -ne 'contrast') {
      $control = [MonitorCheckBox]::new()
      $control.Accent = $colors.accent
      $control.DisabledText = $colors.detail
      $control.Outline = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#8294AA' } else { '#91A3B8' }))
      $control.SoftFill = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#234440' } else { '#DDF3ED' }))
    } elseif ($Type -eq 'ComboBox' -and $mode -ne 'contrast') {
      $control = [MonitorComboBox]::new()
      $control.Accent = $colors.accent
      $control.Outline = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#51637B' } else { '#A6B8C9' }))
      $control.HighlightFill = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#254843' } else { '#DDF3ED' }))
      $control.BackColor = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#182431' } else { '#F8FAFC' }))
      $control.ForeColor = $colors.ink
      $control.ItemHeight = [int](26*$scale)
    } else {
      $control = New-Object "System.Windows.Forms.$Type"
    }
    $control.Name = $Name
    $control.Text = $Text
    $control.TabIndex = $Parent.Controls.Count
    $control.SetBounds([int]($X*$scale),[int]($Y*$scale),[int]($Width*$scale),[int]($Height*$scale))
    if ($Type -eq 'Panel') { $control.BackColor = $colors.surface }
    if ($Type -eq 'Label') { $control.TextAlign = 'MiddleLeft' }
    if ($Type -eq 'ComboBox') {
      $control.DropDownStyle = 'DropDownList'
    }
    if ($Type -eq 'Button') {
      $control.FlatStyle = 'Flat'
      $control.FlatAppearance.BorderColor = $colors.line
      $control.BackColor = $colors.surface
    }
    $Parent.Controls.Add($control)
    $ui[$Name] = $control
  }

  Add-SettingControl $form Label title 'Configuración' 22 12 300 40
  $ui.title.Font = $ui.titleFont
  Add-SettingControl $form Label version 'Codex Monitor' ($right-185) 17 185 32
  $ui.version.TextAlign = 'MiddleRight'
  $ui.version.Font = $ui.smallFont
  $ui.version.ForeColor = $colors.detail

  Add-SettingControl $form Panel general '' 20 64 464 218
  $panel = $ui.general
  Add-SettingControl $panel Label generalTitle 'General' 16 8 420 28
  Add-SettingControl $panel Label intervalLabel '&Actualizar cada' 16 44 198 30
  Add-SettingControl $panel ComboBox interval '' 218 43 226 32
  $ui.interval.AccessibleName = 'Intervalo de actualización'
  $ui.interval.Items.AddRange(@('1 minuto','2 minutos','5 minutos'))
  Add-SettingControl $panel Label themeLabel '&Tema' 16 84 198 30
  Add-SettingControl $panel ComboBox theme '' 218 83 226 32
  $ui.theme.AccessibleName = 'Tema'
  $ui.theme.Items.AddRange(@('Sistema','Claro','Oscuro'))
  $startupText = if ($start.Previous) { 'Actualizar el acceso de inicio con &Windows' } else { 'Iniciar con &Windows' }
  Add-SettingControl $panel CheckBox startup $startupText 18 123 432 30
  $ui.startup.Enabled = -not $start.Conflict
  $hint = if ($start.Conflict) { 'Acceso no reconocido o duplicado. Se conserva sin cambios.' }
          elseif ($start.Previous) { 'Hay otra instalación. Se pedirá confirmación al guardar.' }
          else { 'Solo para tu usuario de Windows.' }
  $hintLeft = if ($mode -eq 'contrast') { 36 } else { 46 }
  Add-SettingControl $panel Label startupHint $hint $hintLeft 150 414 26
  $ui.startupHint.Font = $ui.smallFont
  $ui.startupHint.ForeColor = $colors.detail
  Add-SettingControl $panel CheckBox visualTip '&Panel visual al pasar el ratón por el icono' 18 178 438 30
  $ui.visualTip.Enabled = $mode -ne 'contrast'
  $ui.visualTip.AccessibleDescription = 'Desmarca para usar el texto de Windows. En alto contraste siempre se usa el texto.'

  $infoY = if ($wide) { 64 } else { 294 }
  Add-SettingControl $form Panel information '' $secondX $infoY 464 218
  $panel = $ui.information
  Add-SettingControl $panel Label infoTitle 'Información visible' 16 8 420 28
  Add-SettingControl $panel CheckBox showAccount 'Mostrar el &correo enmascarado' 18 43 438 30
  Add-SettingControl $panel CheckBox showPlan 'Mostrar el plan de &suscripción' 18 83 438 30
  Add-SettingControl $panel CheckBox showResets 'Mostrar reinicios adicionales &disponibles' 18 123 438 30
  Add-SettingControl $panel CheckBox showReasons 'Mostrar explicación de las restricciones de c&onsumo' 18 163 438 30
  $ui.showReasons.AccessibleDescription = 'El indicador de uso restringido permanece siempre visible.'
  $alertsY = $infoY + 230
  Add-SettingControl $form Panel alerts '' 20 $alertsY 464 196
  $panel = $ui.alerts
  Add-SettingControl $panel Label alertsTitle 'Avisos de capacidad restante' 16 8 420 28
  foreach ($title in $ui.generalTitle,$ui.infoTitle,$ui.alertsTitle) { $title.Font=$ui.boldFont; $title.ForeColor=$colors.heading }
  Add-SettingControl $panel CheckBox fiveHourRed '&5 horas al llegar al 20 % o menos' 18 45 430 30
  Add-SettingControl $panel CheckBox weeklyYellow 'Semana en ámbar (&más del 20 % y hasta el 50 %)' 18 89 442 30
  Add-SettingControl $panel CheckBox weeklyRed 'Semana en &rojo (20 % o menos)' 18 133 438 30
  $releaseY = if ($wide) { $alertsY } else { $alertsY + 208 }
  Add-SettingControl $form Panel releases '' $secondX $releaseY 464 196
  $panel = $ui.releases
  Add-SettingControl $panel Label releaseTitle 'Actualizaciones' 16 8 190 28
  $ui.releaseTitle.Font=$ui.boldFont
  $ui.releaseTitle.ForeColor=$colors.heading
  Add-SettingControl $panel Label installed "Versión instalada  $script:monitorVersion" 210 8 238 28
  $ui.installed.TextAlign='MiddleRight'
  $ui.installed.Font=$ui.smallFont
  $ui.installed.ForeColor=$colors.detail
  Add-SettingControl $panel CheckBox autoUpdates 'Comprobar &nuevas versiones automáticamente' 18 36 440 30
  Add-SettingControl $panel Label privacy 'Opcional, cada 24 h. GitHub recibe tu IP al consultar.' $hintLeft 65 410 22
  $ui.privacy.Font=$ui.smallFont
  $ui.privacy.ForeColor=$colors.detail
  Add-SettingControl $panel Label releaseStatus '' 16 90 432 28
  $ui.releaseStatus.Font=$ui.smallFont
  $ui.releaseStatus.LiveSetting='Polite'
  Add-SettingControl $panel Label lastValid '' 16 116 432 23
  $ui.lastValid.Font=$ui.smallFont
  $ui.lastValid.ForeColor=$colors.detail
  Add-SettingControl $panel Button checkNow '&Buscar actualizaciones ahora' 18 147 235 35
  Add-SettingControl $panel Button releasesLink 'Publicaciones en Git&Hub' 260 147 186 35
  $ui.releasesLink.ForeColor=$colors.heading
  $ui.releasesLink.Font=$ui.smallFont
  $ui.checkNow.Add_Click({ Start-ReleaseCheck -Manual })
  $ui.releasesLink.Add_Click({ Open-ReleasePage })
  Update-ReleaseDisplay $form
  $buttonsY = $releaseY + 212
  if ($script:settingsNotice) {
    Add-SettingControl $form Label notice $script:settingsNotice 22 ($buttonsY-15) ($right-24) 44
    $ui.notice.Font = $ui.smallFont
    $buttonsY += 34
  }
  Add-SettingControl $form Button reset 'Restablecer &valores' 20 $buttonsY 165 36
  Add-SettingControl $form Button cancel 'Cancelar' ($right-218) $buttonsY 104 36
  Add-SettingControl $form Button save '&Guardar' ($right-104) $buttonsY 104 36
  $ui.save.Font = $ui.boldFont
  $ui.save.BackColor = $colors.accent
  $ui.save.ForeColor = $colors.onAccent
  $ui.save.FlatAppearance.BorderSize = 0
  $ui.save.Enabled = -not $script:futureSettings
  $form.AcceptButton = $ui.save
  $form.CancelButton = $ui.cancel
  $ui.cancel.DialogResult = 'Cancel'
  $ui.reset.Add_Click({ Set-DialogValues $this.FindForm() (New-Preferences) $false })
  $ui.save.Add_Click({
    $dialog = $this.FindForm()
    try {
      if (Save-DialogValues $dialog) { $dialog.DialogResult = 'OK' }
    } catch { $null = [Windows.Forms.MessageBox]::Show($dialog,$_.Exception.Message,'Configuración','OK','Warning') }
  })
  Set-DialogValues $form $script:preferences $start.Valid
  $height = [int](($buttonsY+56)*$scale)
  $width = [int](($right+20)*$scale)
  if ($height -gt $space.Height-60) { $width += [Windows.Forms.SystemInformation]::VerticalScrollBarWidth }
  $form.ClientSize = [Drawing.Size]::new([Math]::Min($width,$space.Width-24),[Math]::Min($height,$space.Height-60))
  $form.ResumeLayout($true)
  return $form
}

function Show-Settings {
  if ($script:settingsForm) { $script:settingsForm.Activate(); return }
  $script:settingsForm = New-SettingsForm
  try { $null = $script:settingsForm.ShowDialog() }
  finally { $script:settingsForm.Dispose(); $script:settingsForm = $null }
}
