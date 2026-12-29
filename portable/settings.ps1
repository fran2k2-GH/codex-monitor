function Get-SettingsPath {
  Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'CodexMonitor\settings.json'
}

# Los perfiles solo contienen decisiones de presentación. La privacidad se guarda aparte.
$script:compactFields=@('showFiveHour','showWeekly','showTime','tipTime','showAutomatic')
$script:expandedFields=@('showPlan','showOther','showReserve','showCredits','showResets','detailResets','showReasons','showActivity')
$script:displayFields=$script:compactFields+$script:expandedFields
$script:dialogFields=$script:displayFields+@('showAccount','fiveHourYellow','fiveHourRed','weeklyYellow','weeklyRed','weeklyYellowWithFiveHour','weeklyRedWithFiveHour','autoUpdates','visualTip','allowActivity','localActivity','localHistory')

function New-Preferences {
  [ordered]@{
    schemaVersion=3; intervalMinutes=1; theme='system'; showAccount=$true
    showPlan=$false; showResets=$false; showReasons=$false
    showFiveHour=$true; showWeekly=$true; showTime=$true; showAutomatic=$true
    showOther=$false; showReserve=$false; showCredits=$false; showLocalEstimate=$false
    profile='essential'; showActivity=$false; allowActivity=$false; localActivity=$false; localHistory=$false; tipTime=$true; detailResets=$false
    fiveHourYellow=$false; fiveHourRed=$true; weeklyYellow=$true; weeklyRed=$true; autoUpdates=$false; visualTip=$true
    weeklyYellowWithFiveHour=$false; weeklyRedWithFiveHour=$false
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
    if ($data.schemaVersion -gt 3) {
      $script:futureSettings = $true
      $values.autoUpdates = $false
      $script:settingsNotice = 'Ajustes de una versión posterior. Archivo protegido.'
      return $values
    }
    # En el esquema 1 un true podía proceder del valor inicial sin una decisión del usuario.
    if ($data.schemaVersion -in 2,3) {
      $values.autoUpdates = $data.autoUpdates -is [bool] -and $data.autoUpdates
    }
    # En 1.1.0 y en la primera candidata estos elementos eran visibles sin una clave propia.
    foreach ($key in $script:expandedFields) { if ($key -ne 'showPlan') { $values[$key]=$true } }
    foreach ($key in 'showAccount','showPlan','showResets','showReasons','fiveHourYellow','fiveHourRed','weeklyYellow','weeklyRed','weeklyYellowWithFiveHour','weeklyRedWithFiveHour','visualTip') {
      if ($data.$key -is [bool]) { $values[$key] = $data.$key }
    }
    $values.detailResets=$values.showResets
    if ($data.schemaVersion -eq 3) {
      foreach ($key in ($script:displayFields+@('allowActivity','localActivity','localHistory','showLocalEstimate'))) {
        if ($data.$key -is [bool]) { $values[$key]=$data.$key }
      }
    }
    if (!$values.localActivity) { $values.localHistory=$false }
    $values.profile='custom'
    if ($data.schemaVersion -ne 3 -or $data.profile -cne 'custom') {
      $on=@($script:displayFields | Where-Object { $values[$_] })
      if ($on.Count -eq $script:displayFields.Count) { $values.profile='expanded' }
      elseif ($on.Count -eq $script:compactFields.Count -and !($script:compactFields | Where-Object { !$values[$_] })) { $values.profile='essential' }
    }
    if ($data.theme -is [string] -and $data.theme -cin 'system','light','dark') { $values.theme = $data.theme }
    $minutes = $data.intervalMinutes
    if (($minutes -is [long] -or $minutes -is [int]) -and $minutes -in 1,2,5) { $values.intervalMinutes = [int]$minutes }
  } catch {
    $values = New-Preferences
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
    } elseif ($key -eq 'profile') {
      if ($Values[$key] -isnot [string] -or $Values[$key] -cnotin 'essential','expanded','custom') { throw 'Perfil incorrecto.' }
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
  $e = [Pizarra.Estilo]::new($(if ($Theme -eq 'dark') { 2 } else { 1 }),1)
  @{background=$e.Fondo;surface=$e.Panel;ink=$e.Tinta;detail=$e.Suave;accent=$e.Azul;onAccent=$e.SobreAzul
    line=$e.Borde;heading=$e.Azul;selection=$e.Seleccion;green=$e.Verde;yellow=$e.Ambar;red=$e.Rojo;gray=$e.Neutro}
}

function Update-SettingsPreview($Form) {
  $u=$Form.Tag
  if (!$u.preview -or $u.loading -or $Form.IsDisposed) { return }
  $p=$u.preview
  $selection=@{}
  foreach ($key in $script:displayFields) { $selection[$key]=$u[$key].Checked }
  $p.Datos=Get-CapacityView $selection
  $p.Cuenta=$u.showAccount.Checked
  $p.Plan=$u.showPlan.Checked
  $p.Reinicios=$u.showResets.Checked
  $p.Motivo=$u.showReasons.Checked
  $p.Hora=$u.tipTime.Checked
  $p.Visual=$u.visualTip.Checked
  $p.Acceso=$u.showActivity.Checked
  $p.E=[Pizarra.Estilo]::new([Math]::Max(0,$u.theme.SelectedIndex),$u.factor)
  $p.BackColor=$p.E.Fondo
  $p.Height=$p.AltoNecesario()
  $u.advancedBottom=[Math]::Max(613,$u.previewY+48+[Math]::Ceiling($p.Height/$u.factor))
  if ($u.options.Visible) { Set-SettingsFooter $Form $u.advancedBottom }
  $p.Invalidate()
}

function Set-DisplayProfile($Form,$Name,[switch]$ApplyPreset) {
  $u=$Form.Tag
  $u.loading=$true
  $u.profile=$Name
  if ($ApplyPreset -and $Name -ne 'custom') {
    foreach ($key in $script:displayFields) { $u[$key].Checked=$Name -eq 'expanded' -or $key -in $script:compactFields }
  }
  foreach ($id in 'essential','expanded','custom') {
    $b=$u[$id]
    $b.Tipo=if ($id -eq $Name) {2} else {0}
    $b.AccessibleDescription=if ($id -eq $Name) {'Perfil seleccionado'} else {'Seleccionar perfil'}
    $b.Invalidate()
  }
  $u.loading=$false
  Update-SettingsPreview $Form
}

function Set-SettingsFooter($Form,$pos) {
  $u=$Form.Tag
  $offset=$Form.AutoScrollPosition.Y
  if ($u.notice) { $u.notice.Top=[int]($pos*$u.factor)+$offset; $pos+=44 }
  foreach ($b in $u.reset,$u.cancel,$u.save) { $b.Top=[int]($pos*$u.factor)+$offset }
}

function Set-SettingsPage($Form,[bool]$Advanced) {
  $u=$Form.Tag
  $Form.SuspendLayout()
  $Form.AutoScrollPosition=[Drawing.Point]::Empty
  foreach ($key in 'general','alerts','information','releases') { $u[$key].Visible=!$Advanced }
  $u.options.Visible=$u.preview.Visible=$u.previewTitle.Visible=$Advanced
  $u.basicTab.Tipo=if ($Advanced) {0} else {2}
  $u.advancedTab.Tipo=if ($Advanced) {2} else {0}
  $u.advancedTab.Invalidate()
  $u.basicTab.Invalidate()
  $pos=if ($Advanced) {$u.advancedBottom} else {$u.basicBottom}
  Set-SettingsFooter $Form $pos
  $Form.ResumeLayout($true)
  Update-SettingsPreview $Form
}

function Set-DialogValues($Form,$Values,$StartupEnabled) {
  $ui = $Form.Tag
  $ui.loading=$true
  $ui.interval.SelectedIndex = [array]::IndexOf(@(1,2,5),[int]$Values.intervalMinutes)
  $ui.theme.SelectedIndex = [array]::IndexOf(@('system','light','dark'),$Values.theme)
  foreach ($key in $script:dialogFields) { $ui[$key].Checked = $Values[$key] }
  $ui.startup.Checked = $StartupEnabled
  $ui.showLocalEstimate=$Values.showLocalEstimate
  Set-DisplayProfile $Form $Values.profile
}

function Save-DialogValues($Form) {
  $ui = $Form.Tag
  $values = New-Preferences
  $values.profile=$ui.profile
  $values.showLocalEstimate=$ui.showLocalEstimate
  $values.intervalMinutes = @(1,2,5)[$ui.interval.SelectedIndex]
  $values.theme = @('system','light','dark')[$ui.theme.SelectedIndex]
  foreach ($key in $script:dialogFields) { $values[$key] = $ui[$key].Checked }
  if (!$values.localActivity) { $values.localHistory=$false }
  $changeHistory=$values.localHistory -ne $script:preferences.localHistory
  $changeLocal=$values.localActivity -ne $script:preferences.localActivity
  if ($changeLocal -and !(Confirm-LocalActivity $Form $values.localActivity)) { return $false }
  $changeStartup = $ui.startup.Enabled -and $ui.startup.Checked -ne $ui.startState.Valid
  if ($changeStartup) {
    $now = Get-AutostartState
    if ($now.Conflict -or $now.Fingerprint -ne $ui.startState.Fingerprint) { throw 'El acceso de Inicio ha cambiado. Vuelve a abrir Configuración.' }
    if ((Set-Autostart $ui.startup.Checked) -ne $ui.startup.Checked) { return $false }
    $ui.startState = Get-AutostartState
  }
  try {
    if ($changeLocal) { Save-LocalActivity $values }
    else { Save-Preferences $values }
  }
  catch {
    if ($changeStartup) { throw 'Se cambió el inicio con Windows, pero no se pudieron guardar las demás preferencias.' }
    if ($changeLocal) { throw }
    throw 'No se pudieron guardar las preferencias. Comprueba los permisos y el espacio disponible.'
  }
  $script:preferences = $values
  if ($changeHistory -and $script:localReceiver) {
    $directory=if ($values.localHistory) { Get-LocalHistoryDirectory } else { $null }
    if (!$script:localReceiver.ConfigurarHistorial($directory)) {
      $null=[Windows.Forms.MessageBox]::Show($Form,'No se pudo guardar todo el historial de actividad.','Actividad local','OK','Warning')
    }
  }
  if ($script:localForm) { $script:localForm.Tag.estimate.Checked=$values.showLocalEstimate }
  if ($changeLocal -and $script:localWarning) {
    $null=[Windows.Forms.MessageBox]::Show($Form,$script:localWarning,'Actividad local','OK','Warning')
  }
  if ($script:releaseTimer) { Sync-ReleaseSchedule }
  Set-UpdateInterval
  Set-MenuTheme
  Refresh-Ui
  Start-QueuedActivity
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
  $form.ShowInTaskbar = $false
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
  $style=[Pizarra.Estilo]::new((Get-ViewTheme),$scale)
  $form.Tag = @{ startState=$start;factor=$scale;loading=$true }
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
    if ($Type -eq 'Panel' -and $mode -ne 'contrast') {
      $control = [Pizarra.Tarjeta]::new()
      $control.Estilo=$style
    } elseif ($Type -eq 'Choice' -or ($Type -eq 'Button' -and $mode -ne 'contrast')) {
      $control=[Pizarra.Accion]::new($style,$Text,([int]($Name -eq 'save')),$Parent.BackColor)
      $control.AccessibleName=$Text.Replace('&','')
    } elseif ($Type -eq 'CheckBox' -and $mode -ne 'contrast') {
      $control = [MonitorCheckBox]::new()
      $control.Accent = $colors.accent
      $control.DisabledText = $colors.detail
      $control.Outline = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#8294AA' } else { '#91A3B8' }))
      $control.SoftFill = $colors.selection
    } elseif ($Type -eq 'ComboBox' -and $mode -ne 'contrast') {
      $control = [MonitorComboBox]::new()
      $control.Accent = $colors.accent
      $control.Outline = [Drawing.ColorTranslator]::FromHtml($(if ($mode -eq 'dark') { '#51637B' } else { '#A6B8C9' }))
      $control.HighlightFill = $colors.selection
      $control.BackColor = $colors.background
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
    if ($Type -eq 'Button' -and $mode -eq 'contrast') {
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

  Add-SettingControl $form Choice basicTab 'General' 20 60 158 40
  Add-SettingControl $form Choice advancedTab 'Avanzada' 186 60 158 40
  $ui.basicTab.Add_Click({ Set-SettingsPage $this.FindForm() $false })
  $ui.advancedTab.Add_Click({ Set-SettingsPage $this.FindForm() $true })
  Add-SettingControl $form Panel general '' 20 112 464 218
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

  $infoY = if ($wide) { 112 } else { 342 }
  Add-SettingControl $form Panel information '' $secondX $infoY 464 408
  $panel = $ui.information
  Add-SettingControl $panel Label infoTitle 'Privacidad y consultas' 16 8 420 28
  Add-SettingControl $panel CheckBox showAccount 'Mostrar el &correo enmascarado' 18 43 438 30
  Add-SettingControl $panel CheckBox allowActivity 'Permitir la consulta de actividad bajo demanda' 18 83 438 30
  Add-SettingControl $panel Label help 'Solo al abrir Estadísticas o pulsar Actualizar. Se consulta el resumen de cuenta y el histórico diario, sin conversaciones. Los datos se conservan hasta 30 minutos en memoria.' 20 115 422 84
  $ui.help.ForeColor=$colors.detail
  $ui.help.Font=$ui.smallFont
  Add-SettingControl $panel CheckBox localActivity 'Monitorizar la actividad local de Codex' 18 204 438 30
  Add-SettingControl $panel Label localHelp 'Modelo y tokens parciales por agente, sin mensajes. Añade un servidor MCP local y dos hooks que debes revisar en Codex. La cuota se consulta por separado.' 20 236 422 72
  $ui.localHelp.Font=$ui.smallFont
  $ui.localHelp.ForeColor=$colors.detail
  $ui.localActivity.AccessibleDescription=$ui.localHelp.Text
  Add-SettingControl $panel CheckBox localHistory 'Guardar el historial de actividad local' 18 306 438 30
  Add-SettingControl $panel Label historyHelp 'Desde ahora, guarda horas, modelos, tokens, créditos estimados y errores por agente en este equipo. Sin conversaciones. Se conserva hasta que lo borres.' 20 338 422 66
  $ui.historyHelp.Font=$ui.smallFont
  $ui.historyHelp.ForeColor=$colors.detail
  $ui.localHistory.AccessibleDescription=$ui.historyHelp.Text
  $ui.localHistory.Enabled=$false
  $ui.localActivity.Add_CheckedChanged({
    $controls=$this.FindForm().Tag
    $controls.localHistory.Enabled=$this.Checked
    if (!$this.Checked) { $controls.localHistory.Checked=$false }
  })
  $alertsY = if ($wide) { 342 } else { $infoY + 420 }
  Add-SettingControl $form Panel alerts '' 20 $alertsY 464 196
  $panel = $ui.alerts
  Add-SettingControl $panel Label alertsTitle 'Avisos de capacidad restante' 16 8 420 28
  foreach ($title in $ui.generalTitle,$ui.infoTitle,$ui.alertsTitle) { $title.Font=$ui.boldFont; $title.ForeColor=$colors.heading }
  Add-SettingControl $panel Label fiveHourTitle '5 horas' 18 38 140 30
  Add-SettingControl $panel CheckBox fiveHourYellow 'Ámbar (&50 %)' 166 38 144 30
  Add-SettingControl $panel CheckBox fiveHourRed 'Rojo (&20 %)' 316 38 132 30
  $ui.fiveHourYellow.AccessibleName='5 horas, ámbar al 50 %'
  $ui.fiveHourRed.AccessibleName='5 horas, rojo al 20 %'
  Add-SettingControl $panel Label weeklyTitle 'Avisos semanales según el icono' 16 75 420 26
  $ui.weeklyTitle.Font=$ui.boldFont
  $ui.weeklyTitle.ForeColor=$colors.heading
  Add-SettingControl $panel Label weeklyOnly 'Un cuadrado' 18 107 140 30
  Add-SettingControl $panel CheckBox weeklyYellow 'Á&mbar (50 %)' 166 107 144 30
  Add-SettingControl $panel CheckBox weeklyRed '&Rojo (20 %)' 316 107 132 30
  Add-SettingControl $panel Label bothLimits 'Dos franjas' 18 149 140 30
  Add-SettingControl $panel CheckBox weeklyYellowWithFiveHour 'Ámbar (50 %)' 166 149 144 30
  Add-SettingControl $panel CheckBox weeklyRedWithFiveHour 'Rojo (20 %)' 316 149 132 30
  $ui.weeklyYellow.AccessibleName='Semana con un cuadrado, ámbar al 50 %'
  $ui.weeklyRed.AccessibleName='Semana con un cuadrado, rojo al 20 %'
  $ui.weeklyYellowWithFiveHour.AccessibleName='Semana con dos franjas, ámbar al 50 %'
  $ui.weeklyRedWithFiveHour.AccessibleName='Semana con dos franjas, rojo al 20 %'
  $releaseY = if ($wide) { $infoY + 420 } else { $alertsY + 208 }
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
  $ui.basicBottom=$releaseY+216
  $previewY=if ($wide) {112} else {613}
  $ui.previewY=$previewY
  $ui.advancedBottom=$previewY+504
  Add-SettingControl $form Panel options '' 20 112 464 486
  $panel=$ui.options
  Add-SettingControl $panel Label profileTitle 'Perfil de visualización' 16 10 415 26
  Add-SettingControl $panel Choice essential 'Esencial' 16 46 112 38
  Add-SettingControl $panel Choice expanded 'Ampliado' 135 46 135 38
  Add-SettingControl $panel Choice custom 'Personalizado' 277 46 169 38
  foreach ($id in 'essential','expanded','custom') {
    $ui[$id].Add_Click({ Set-DisplayProfile $this.FindForm() $this.Name -ApplyPreset })
  }
  function Add-OptionGroup($id,$title,$x,$y,$fields) {
    Add-SettingControl $panel Label $id $title $x $y 211 25
    $ui[$id].Font=$ui.boldFont
    $ui[$id].ForeColor=$colors.heading
    foreach ($name in $fields.Keys) {
      $y+=31
      Add-SettingControl $panel CheckBox $name $fields[$name] $x $y 211 30
      $ui[$name].AccessibleDescription=$title
    }
  }
  Add-OptionGroup 'accountTitle' 'Cuenta' 16 96 ([ordered]@{
    showPlan='Plan de &suscripción';showTime='Hora en el menú';tipTime='Hora en el panel'
  })
  Add-OptionGroup 'capacityTitle' 'Capacidad restante' 237 96 ([ordered]@{
    showFiveHour='Cinco horas';showWeekly='Semana';showOther='Otras ventanas'
  })
  Add-OptionGroup 'resetsTitle' 'Reinicios y fechas' 16 232 ([ordered]@{
    showAutomatic='Automáticos';showResets='Extras en el menú';detailResets='Extras en Detalles'
  })
  Add-OptionGroup 'creditTitle' 'Créditos y reservas' 237 232 ([ordered]@{
    showCredits='Saldo de créditos';showReserve='Reserva GPT'
  })
  Add-OptionGroup 'restrictionsTitle' 'Restricciones' 16 366 ([ordered]@{showReasons='Explicar el motivo'})
  Add-OptionGroup 'activityTitle' 'Actividad' 237 366 ([ordered]@{showActivity='Ver Estadísticas'})
  Add-SettingControl $panel Label profileHint 'La visibilidad no cambia la privacidad ni autoriza consultas.' 16 437 430 38
  $ui.profileHint.Font=$ui.smallFont
  $ui.profileHint.ForeColor=$colors.detail
  Add-SettingControl $form Label previewTitle 'Vista previa' $secondX $previewY 464 26
  foreach ($id in 'profileTitle','previewTitle') {
    $ui[$id].Font=$ui.boldFont
    $ui[$id].ForeColor=$colors.heading
  }
  $ui.preview=[Pizarra.VistaPrevia]::new()
  $ui.preview.SetBounds([int]($secondX*$scale),[int](($previewY+32)*$scale),[int](464*$scale),[int](456*$scale))
  $form.Controls.Add($ui.preview)
  foreach ($key in $script:displayFields) {
    $ui[$key].Add_CheckedChanged({
      $dialog=$this.FindForm()
      if ($dialog -and !$dialog.Tag.loading) { Set-DisplayProfile $dialog 'custom' }
    })
  }
  foreach ($key in 'showAccount','visualTip') { $ui[$key].Add_CheckedChanged({ Update-SettingsPreview $this.FindForm() }) }
  $ui.theme.Add_SelectedIndexChanged({ Update-SettingsPreview $this.FindForm() })
  $buttonsY = [Math]::Max($ui.advancedBottom,$ui.basicBottom)
  if ($script:settingsNotice) {
    Add-SettingControl $form Label notice $script:settingsNotice 22 ($buttonsY-15) ($right-24) 44
    $ui.notice.Font = $ui.smallFont
    $buttonsY += 34
  }
  Add-SettingControl $form Button reset 'Restablecer &valores' 20 $buttonsY 165 36
  Add-SettingControl $form Button cancel 'Cancelar' ($right-218) $buttonsY 104 36
  Add-SettingControl $form Button save '&Guardar' ($right-104) $buttonsY 104 36
  $ui.save.Font = $ui.boldFont
  if ($mode -eq 'contrast') { $ui.save.BackColor = $colors.accent }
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
  Set-SettingsPage $form $false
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
  Sync-ViewClock
  try { $null = $script:settingsForm.ShowDialog() }
  finally { $script:settingsForm.Dispose(); $script:settingsForm = $null; Sync-ViewClock }
}
