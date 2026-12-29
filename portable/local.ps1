# La actividad local y su historial son independientes de las consultas de cuenta.
function Get-LocalConfigPath {
  $base = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
  if (![IO.Path]::IsPathFullyQualified($base) -or $base -match '^[\\/]{2}') {
    throw 'La actividad local requiere un directorio de Codex local y absoluto.'
  }
  Join-Path $base 'config.toml'
}

function New-LocalBlock([int]$Port,[string]$Key,[string]$Eol) {
  $lines = @(
    '# >>> Codex Monitor MCP v1'
    '[mcp_servers.codex_monitor_local]'
    "url = ""http://127.0.0.1:$Port/mcp"""
    "http_headers = { X-CM-Local = ""$Key"" }"
    'startup_timeout_sec = 0.3'
    'tool_timeout_sec = 0.05'
    'omit_tools_from = ["direct", "deferred", "code_mode"]'
    foreach ($event in 'PreModelRequest','PostModelRequest') {
      $fields = 'hook_event_name','model','session_id','thread_id','request_id','attempt_number'
      if ($event -eq 'PostModelRequest') { $fields += 'status','token_usage' }
      $pairs = foreach ($field in $fields) { $field + ' = "${' + $field + '}"' }
      "[[hooks.$event]]"
      "[[hooks.$event.hooks]]"
      'type = "mcp_tool"'
      'server = "codex_monitor_local"'
      'tool = "cm_record"'
      'timeout = 1'
      $inputLine='input = { ' + ($pairs -join ', ') + ' }'
      if ($event -eq 'PostModelRequest') { $inputLine+=' # <<< Codex Monitor MCP v1' }
      $inputLine
    }
  )
  $Eol + ($lines -join $Eol) + $Eol
}

function Read-LocalConfig($Path) {
  if (![IO.File]::Exists($Path)) { throw 'No se encontró el config.toml de Codex. Comprueba CODEX_HOME.' }
  $file=[IO.FileInfo]::new($Path)
  if ($file.Length -gt 4MB -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'No se modifican enlaces ni configuraciones de más de 4 MB.'
  }
  # Conservar también el BOM, si existe.
  [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($Path))
}

function Get-LocalBlock([string]$Text) {
  if ($Text -notmatch 'Codex Monitor MCP|codex_monitor_local') { return }
  $pattern='(?m)(\r?\n)# >>> Codex Monitor MCP v1\r?\n\[mcp_servers\.codex_monitor_local\]\r?\nurl = "http://127\.0\.0\.1:(\d{4,5})/mcp"\r?\nhttp_headers = \{ X-CM-Local = "([a-f0-9]{32})" \}'
  if ($Text -cmatch $pattern) {
    $port=[int]$Matches[2]
    $key=$Matches[3]
    $eol=$Matches[1]
    $block=New-LocalBlock $port $key $eol
    $index=$Text.IndexOf($block,[StringComparison]::Ordinal)
    if ($index -ge 0 -and $port -ge 1024 -and $port -le 65535) {
      $prefix=$Text.Substring(0,$index)
      $suffix=$Text.Substring($index+$block.Length)
      # Los campos añadidos tras el último marcador pertenecen al último hook
      # hasta encontrar una tabla nueva. Quitarlo cambiaría su significado.
      if ($suffix -match '\A(?:[ \t]*(?:#[^\n]*)?\r?\n)*[ \t]*[^ \t\r\n#\[]') {
        throw 'Hay campos añadidos al último hook local. Revisa config.toml. No se sobrescribirá.'
      }
      # Otra tabla hija sin su propio grupo quedaría huérfana al retirar el bloque.
      foreach ($event in 'PreModelRequest','PostModelRequest') {
        $header='(?im)^[ \t]*\[+\s*["'']?hooks["'']?\s*\.\s*["'']?'+$event+'["'']?\s*(\.|\])'
        if ($suffix -match $header -and $Matches[1] -eq '.') {
          throw 'Hay tablas añadidas a los hooks locales. Revisa config.toml. No se sobrescribirá.'
        }
      }
      # Si el archivo original terminaba sin salto, el bloque aportaba el único
      # separador entre esa última línea y una sección añadida posteriormente.
      if ($prefix -and !$prefix.EndsWith("`n") -and $suffix -and !$suffix.StartsWith("`n") -and !$suffix.StartsWith("`r`n")) {
        $prefix+=$eol
      }
      $other=$prefix+$suffix
      if ($other -notmatch 'Codex Monitor MCP|codex_monitor_local') {
        return @{Port=$port;Key=$key;Other=$other}
      }
    }
  }
  throw 'El bloque de Codex Monitor está modificado o duplicado. Revisa config.toml. No se sobrescribirá.'
}

function Write-LocalConfig($Path,$Before,$After) {
  if ([Text.Encoding]::UTF8.GetByteCount($After) -gt 4MB) {
    throw 'La configuración resultante superaría los 4 MB y no podría volver a leerse.'
  }
  $tmp="$Path.$([guid]::NewGuid().ToString('N')).tmp"
  try {
    [IO.File]::WriteAllText($tmp,$After,[Text.UTF8Encoding]::new($false))
    if (![string]::Equals((Read-LocalConfig $Path),$Before,[StringComparison]::Ordinal)) {
      throw 'config.toml ha cambiado. Vuelve a abrir Configuración.'
    }
    [IO.File]::Replace($tmp,$Path,[NullString]::Value)
  } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}

function Initialize-LocalTypes {
  if (!('Pizarra.ActividadLocal' -as [type])) {
    $libraries='System.Collections','System.Linq','System.Text.Json','System.Net.Sockets',
      'System.Net.Primitives','System.Threading','System.Threading.Timer','System.Memory','Microsoft.Win32.Primitives'
    $files='ActividadLocal.cs','HistorialLocal.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }
    Add-Type -Path $files -ReferencedAssemblies $libraries
  }
}

function New-LocalReceiver($Port,$Key) {
  Initialize-LocalTypes
  [Pizarra.ActividadLocal]::new($Port,$Key)
}

function Assert-LocalCompatibility([string]$Text) {
  # Comprobación conservadora de conflictos habituales, no un analizador TOML.
  $text=$Text.TrimStart([char]0xfeff)
  $inline='(?im)^[ \t]*["'']?(?:hooks|mcp_servers)["'']?\s*=\s*[\[{]'
  $disabled='(?im)^[ \t]*(?:["'']?features["'']?\s*(?:\.\s*|=\s*\{[^}\r\n]*?))?["'']?(?:codex_)?hooks["'']?\s*=\s*false\b'
  $existing='(?im)^[ \t]*(?:\[+\s*)?["'']?(?:hooks["'']?\s*\.\s*["'']?)?(?:Pre|Post)ModelRequest\b'
  if ($text -match $inline -or $text -match $disabled -or $text -match $existing) {
    throw 'Hay una configuración de hooks o MCP incompatible. Revisa config.toml antes de activar la opción.'
  }
}

function Get-LocalLinkDigest([string]$Key) {
  $hash=[Security.Cryptography.SHA256]::Create()
  try { [Convert]::ToBase64String($hash.ComputeHash([Text.Encoding]::ASCII.GetBytes($Key))) }
  finally { $hash.Dispose() }
}

function Test-LocalBinding($Path,$Block) {
  $Block -and $script:localBinding.Path -eq $Path -and $Block.Port -eq $script:localReceiver.Puerto -and
    (Get-LocalLinkDigest $Block.Key) -ceq $script:localBinding.Digest
}

function Get-LocalIntegrationNotice([switch]$Force) {
  # Solo con el panel abierto. Esto comprueba el bloque de este receptor,
  # no la conexión de cada cliente ni las decisiones de confianza de Codex.
  $binding=$script:localBinding
  if (!$script:localReceiver -or !$binding) { return }
  $now=[Environment]::TickCount64
  if (!$Force -and $binding.NextCheck -gt $now) { return $binding.Notice }
  $binding.NextCheck=$now+10000
  try {
    $block=Get-LocalBlock (Read-LocalConfig $binding.Path)
    if (!(Test-LocalBinding $binding.Path $block)) { throw 'El bloque no corresponde al receptor.' }
    Assert-LocalCompatibility $block.Other
    $binding.Notice=$null
  } catch {
    $binding.Notice="No se pudo validar el bloque de actividad en config.toml.`nRevisa el archivo y reinicia el monitor y Codex. Pueden faltar peticiones."
  }
  $binding.Notice
}

function Stop-LocalActivity {
  $script:localBinding=$null
  if ($script:localReceiver) { $script:localReceiver.Dispose(); $script:localReceiver=$null }
  if ($script:localForm) { $script:localForm.Close() }
}

function Start-LocalActivity {
  if (!$script:preferences.localActivity -or $script:localReceiver) { return }
  $notice='Actividad local detenida. Revisa config.toml y el puerto. Reinicia el monitor y después Codex.'
  try {
    $path=Get-LocalConfigPath
    $block=Get-LocalBlock (Read-LocalConfig $path)
    if (!$block) { throw 'Falta el bloque local.' }
    Assert-LocalCompatibility $block.Other
    $script:localReceiver=New-LocalReceiver $block.Port $block.Key
    $script:localBinding=@{Path=$path;Digest=(Get-LocalLinkDigest $block.Key)}
    if ($script:preferences.localHistory) { $null=$script:localReceiver.ConfigurarHistorial((Get-LocalHistoryDirectory)) }
    if ($script:settingsNotice -ceq $notice) { $script:settingsNotice=$null }
  } catch {
    Stop-LocalActivity
    $script:settingsNotice=$notice
  }
}

function Confirm-LocalActivity($Form,$Enable) {
  try { $path=Get-LocalConfigPath }
  catch { if ($Enable) { throw }; $path='config.toml si es posible' }
  $message=if ($Enable) {
    "Un receptor MCP compartido mostrará peticiones, modelo y tokens observados por agente. Puede mezclar cuentas y espacios. Usa memoria y puede añadir latencia. Solo guarda resúmenes si eliges el historial, sin mensajes ni respuestas. Para ver la cuota basta con el monitor.`n`nSe añadirán un servidor en 127.0.0.1 y dos hooks a $path para los clientes que usen ese archivo.`n`nReinicia Codex y revisa PreModelRequest y PostModelRequest en /hooks. Antes de elegir «Trust», comprueba que ambos llaman solo a codex_monitor_local/cm_record. Codex puede pedirte esta revisión en cada equipo. El monitor no concede confianza.`n`nMantén el monitor abierto. Si pierdes la conexión, abre primero el monitor y reinicia Codex. Para retirar la integración, desmarca la opción y guarda.`n`n¿Activar la actividad local?"
  } else {
    "Se borrarán los datos en memoria y se retirará el bloque de Codex Monitor de $path. El historial guardado y las decisiones de confianza se conservan. Reinicia los clientes para que dejen de enviar eventos.`n`n¿Desactivar la actividad local?"
  }
  [Windows.Forms.MessageBox]::Show($Form,$message,'Actividad local de Codex','YesNo','Question','Button2') -eq 'Yes'
}

function Save-LocalActivity($Values) {
  $next=$null
  $script:localWarning=$null
  try {
    $write=$false
    try {
      $path=Get-LocalConfigPath
      $before=Read-LocalConfig $path
      $block=Get-LocalBlock $before
      if ($Values.localActivity) {
        if ($block) { throw 'Ya existe un bloque de Codex Monitor. Revisa config.toml.' }
        Assert-LocalCompatibility $before
        $key=[guid]::NewGuid().ToString('N')
        $binding=@{Path=$path;Digest=(Get-LocalLinkDigest $key)}
        $next=New-LocalReceiver 0 $key
        $eol=if ($before.Contains("`r`n")) { "`r`n" } else { "`n" }
        $after=$before+(New-LocalBlock $next.Puerto $key $eol)
      } else {
        if ($block -and $script:localBinding -and !(Test-LocalBinding $path $block)) {
          throw 'La configuración del receptor ha cambiado.'
        }
        $after=if ($block) { $block.Other } else { $before }
      }
      if (![string]::Equals($before,$after,[StringComparison]::Ordinal)) {
        Write-LocalConfig $path $before $after
        $write=$true
      }
    } catch {
      if ($Values.localActivity) { throw }
      $script:localWarning='Se detuvo el receptor. No se pudo retirar el bloque de Codex Monitor. Revisa config.toml y retíralo manualmente antes de reiniciar Codex.'
    }
    try { Save-Preferences $Values }
    catch {
      if (!$write) { throw 'No se guardaron las preferencias. Se mantiene la opción anterior.' }
      try { Write-LocalConfig $path $after $before }
      catch { throw 'No se guardaron las preferencias ni se pudo revertir el cambio. Revisa config.toml antes de reiniciar Codex.' }
      throw 'No se guardaron las preferencias. Se ha revertido el cambio de Codex.'
    }
    $history=$script:localReceiver.Archivo
    Stop-LocalActivity
    if ($history.Error) {
      $script:localWarning=($script:localWarning+' No se pudo guardar todo el historial de actividad.').Trim()
    }
    $script:localReceiver=$next
    if ($next) { $script:localBinding=$binding }
    $next=$null
  } finally {
    if ($next) { $next.Dispose() }
  }
}

function Set-LocalEstimateColumn($Form) {
  $ui=$Form.Tag
  $list=$ui.list
  $show=$ui.estimate.Checked
  if ($show -ne $script:preferences.showLocalEstimate) {
    $previous=$script:preferences.showLocalEstimate
    $script:preferences.showLocalEstimate=$show
    try { Save-Preferences $script:preferences }
    catch {
      $script:preferences.showLocalEstimate=$previous
      $ui.estimate.Checked=$previous
      $null=[Windows.Forms.MessageBox]::Show($Form,'No se pudo guardar la preferencia. Se mantiene la opción anterior.','Actividad local','OK','Warning')
      return
    }
  }
  $list.BeginUpdate()
  try {
    $list.Items.Clear()
    if ($show -and !$list.Columns.ContainsKey('estimated')) {
      $title='Créditos estimados'
      $labelWidth=[Windows.Forms.TextRenderer]::MeasureText($title,$list.Font).Width
      $valueWidth=[Windows.Forms.TextRenderer]::MeasureText('99.999.999,99',$list.Font).Width
      $columnWidth=[Math]::Max($labelWidth,$valueWidth)+[int](20*$ui.scale)
      $list.Columns.Insert(8,'estimated',$title,$columnWidth,'Right',-1)
    } elseif (!$show -and $list.Columns.ContainsKey('estimated')) {
      $list.Columns.RemoveByKey('estimated')
    }
    # Mantener el ancho que haya elegido el usuario si ha redimensionado el panel.
    if ($Form.WindowState -eq 'Normal' -and $Form.ClientSize.Width -eq $ui.autoWidth) {
      $area=[Windows.Forms.Screen]::FromControl($Form).WorkingArea
      $width=[int](1330*$ui.scale)
      if ($show) { $width+=$list.Columns['estimated'].Width }
      $ui.autoWidth=[Math]::Min($width,$area.Width-40)
      $center=$Form.Left+$Form.Width/2
      $Form.ClientSize=[Drawing.Size]::new($ui.autoWidth,$Form.ClientSize.Height)
      if ($Form.Visible) { $Form.Left=[Math]::Max($area.Left,[Math]::Min([int]($center-$Form.Width/2),$area.Right-$Form.Width)) }
    }
    $ui.note.Text=if ($show) {
      "* Suma parcial. Tu suscripción puede cubrir el consumo.`nLa estimación no indica la cuota real ni los créditos cobrados."
    } else { '* Suma parcial por cierres sin total. Un guion indica que falta el dato. Los tokens no equivalen a cuota ni a créditos.' }
    $ui.revision=$null
    Update-LocalView
  } finally { $list.EndUpdate() }
}

function Format-LocalCredits($Amount) {
  if ($null -eq $Amount) { return '—' }
  if ($Amount -gt 0 -and $Amount -lt 0.01) { return '< 0,01' }
  $Amount.ToString('N2',[cultureinfo]'es-ES')
}

function Format-LocalCoverage($Row) {
  if ($null -eq $Row.Finalizadas) { return 'Cobertura desconocida · hay registros anteriores sin recuento de peticiones.' }
  $text="Cierres $($Row.Finalizadas) · con total $($Row.ConTotal) · desglose $($Row.ConDesglose) · tarifa $($Row.ConTarifa) · estimables $($Row.Estimables)"
  if ($null -ne $Row.Pendientes) { $text+=" · pendientes $($Row.Pendientes)" }
  $text
}

function Set-LocalCoverageHint($Ui) {
  $list=$Ui.list
  $coverage=if ($list.SelectedItems.Count -eq 1) { "Fila · "+$list.SelectedItems[0].ToolTipText } else { $Ui.summary }
  $Ui.hint.Text=(@($Ui.message,$coverage) | Where-Object { $_ }) -join "`n"
}

function Update-LocalView {
  $form=$script:localForm
  if (!$form -or $form.IsDisposed -or $form.WindowState -eq 'Minimized') { return }
  $ui=$form.Tag
  $list=$ui.list
  $revision=$script:localReceiver.Revision
  # El reloj avanza incluso cuando no hay que volver a consultar las filas.
  $periodo=$script:localReceiver.Acumulacion
  $ui.period.Text=if ($periodo) {
    $elapsed=$periodo.Transcurrido
    $time="$($elapsed.Seconds) s"
    if ($elapsed.TotalMinutes -ge 1) { $time="$($elapsed.Minutes) min $time" }
    if ($elapsed.TotalHours -ge 1) { $time="$($elapsed.Hours) h $time" }
    if ($elapsed.Days) { $time="$($elapsed.Days) d $time" }
    "Actividad acumulada desde el $($periodo.Desde.ToString('dd/MM/yyyy')) a las $($periodo.Desde.ToString('HH:mm:ss'))   ·   $time"
  } else { 'Actividad local por agente' }
  # Las filas sin cambios solo necesitan revisar la caducidad de peticiones abiertas.
  if ($ui.revision -eq $revision -and [Environment]::TickCount64 -lt $ui.review) { return }
  $ui.revision=$revision
  $ui.review=[Environment]::TickCount64+10000
  $rows=$script:localReceiver.Consultar()
  $notice=Get-LocalIntegrationNotice
  $ui.message=if ($notice) { $notice }
  elseif ($rows.Count) {
    if ($script:localReceiver.Recortada) { 'Se han retirado sesiones o inicios por el límite de memoria. El recuento es parcial.' }
    else { 'Solo peticiones observadas, sin separar cuentas. Elige una fila para ver su cobertura.' }
  } else {
    "Aún no hay actividad. Con el monitor abierto, reinicia Codex.`nRevisa PreModelRequest y PostModelRequest en /hooks si no llegan peticiones."
  }
  $counts=@{Finalizadas=0L;ConTotal=0L;ConDesglose=0L;ConTarifa=0L;Estimables=0L;Pendientes=0L}
  $fields=@($counts.Keys)
  $selected=if ($list.SelectedItems.Count) { $list.SelectedItems[0].Tag }
  $ui.clear.Enabled=$rows.Count -gt 0
  for ($i=0; $i -lt $rows.Count; $i++) {
    $row=$rows[$i]
    foreach ($field in $fields) { $counts[$field]+=$row.$field }
    $agent=if ($row.Agente) { "Subagente $($row.Agente)" } else { 'Principal' }
    if ($row.ConTotal -lt $row.Finalizadas) { $agent+=' *' }
    $tokens=foreach ($n in $row.SinCache,$row.EnCache,$row.Salida,$row.Tokens) {
      if ($null -eq $n) { '—' } else { $n.ToString('N0') }
    }
    $duration=if ($null -eq $row.Milisegundos) { '—' } else { '{0:N2} s' -f ($row.Milisegundos/1000) }
    if ($ui.estimate.Checked) {
      $tokens+=Format-LocalCredits $row.CreditosEstimados
    }
    $data=[string[]](@($row.Sesion,$agent,$row.Modelo,$row.Estado) + $tokens +
      @($duration,$row.Errores,$row.Canceladas,$row.Ultima.ToString('dd/MM HH:mm:ss')))
    if ($i -eq $list.Items.Count) {
      $null=$list.Items.Add([Windows.Forms.ListViewItem]::new($data))
    } else {
      $cells=$list.Items[$i].SubItems
      for ($j=0; $j -lt $data.Length; $j++) {
        if ($cells[$j].Text -cne $data[$j]) { $cells[$j].Text=$data[$j] }
      }
    }
    $item=$list.Items[$i]
    $item.Tag="$($row.Sesion)/$($row.Agente)"
    $item.ToolTipText=Format-LocalCoverage $row
    if ($selected) { $item.Selected=($item.Tag -eq $selected) }
  }
  while ($list.Items.Count -gt $rows.Count) { $list.Items.RemoveAt($list.Items.Count-1) }
  $ui.summary=if ($rows.Count) { Format-LocalCoverage $counts }
  Set-LocalCoverageHint $ui
}

function Show-LocalActivity {
  if (!$script:preferences.localActivity) { return }
  if (!$script:localReceiver) {
    $null=[Windows.Forms.MessageBox]::Show('No se pudo iniciar el receptor. Comprueba el bloque de config.toml y que el puerto esté libre. Reinicia el monitor o desactiva la opción y vuelve a activarla.','Actividad local','OK','Warning')
    return
  }
  if ($script:localForm) {
    if ($script:localForm.WindowState -eq 'Minimized') { $script:localForm.WindowState='Normal' }
    $script:localForm.Activate()
    return
  }
  $form=[Windows.Forms.Form]::new()
  $form.Text='Codex Monitor · Actividad local'
  $form.StartPosition='CenterScreen'
  $form.ShowInTaskbar=$form.ShowIcon=$false
  $form.AutoScaleMode='None'
  $form.Font=[Drawing.Font]::new('Segoe UI',10)
  $scale=$form.Font.Height/19.0
  $space=[Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea
  $form.ClientSize=[Drawing.Size]::new([Math]::Min(1330*$scale,$space.Width-40),[Math]::Min(496*$scale,$space.Height-64))
  $form.MinimumSize=[Drawing.Size]::new([Math]::Min(680*$scale,$form.Width),[Math]::Min(344*$scale,$form.Height))
  $mode=Get-MonitorTheme $script:preferences.theme
  $colors=Get-ThemeColors $mode
  $form.BackColor=$colors.background
  $form.ForeColor=$colors.ink
  $form.Padding=[Windows.Forms.Padding]::new([int](16*$scale))
  $period=[Windows.Forms.Label]::new()
  $period.Dock='Top'
  $period.Height=[int](28*$scale)
  $period.Font=[Drawing.Font]::new($form.Font,[Drawing.FontStyle]::Bold)
  $hint=[Windows.Forms.Label]::new()
  $hint.Dock='Top'
  $hint.Height=[int](66*$scale)
  $hint.ForeColor=$colors.heading
  $options=[Windows.Forms.Panel]::new()
  $options.Dock='Top'
  $options.Height=[int](43*$scale)
  if ($mode -eq 'contrast') {
    $estimate=[Windows.Forms.CheckBox]::new()
  } else {
    $estimate=[MonitorCheckBox]::new()
    $estimate.Accent=$colors.accent
    $estimate.SoftFill=$colors.selection
    $estimate.Outline=$colors.detail
  }
  $estimate.Text='Mostrar consumo estimado en créditos'
  $estimate.AccessibleDescription='Compara la actividad de los agentes a velocidad estándar. Tu suscripción puede cubrir este consumo.'
  $estimate.SetBounds(0,0,[int](302*$scale),[int](32*$scale))
  $estimate.Checked=$script:preferences.showLocalEstimate
  $info=[Windows.Forms.Button]::new()
  $info.AccessibleName='Cómo se calcula el consumo estimado'
  $info.Text=[char]0xE946
  $info.Font=[Drawing.Font]::new('Segoe MDL2 Assets',12)
  $info.FlatStyle='Flat'
  $info.FlatAppearance.BorderSize=0
  $info.ForeColor=$colors.heading
  $info.Cursor=[Windows.Forms.Cursors]::Hand
  $info.SetBounds($estimate.Right,0,[int](34*$scale),[int](32*$scale))
  $tip=[Windows.Forms.ToolTip]::new()
  $tip.SetToolTip($info,$info.AccessibleName)
  $info.Add_Click({
    $text=@(
      'Para cada petición, el monitor aplica la tarifa estándar del modelo a los tokens sin caché, en caché y de salida. Después suma los resultados de cada agente por separado.'
      'Cada cierre es un intento observado, incluidos errores y cancelaciones. El asterisco indica subtotales sin los cierres que no aportan un total válido. Un pendiente puede haber perdido su cierre. No podemos contar los eventos que nunca llegaron.'
      'El modelo es el del último evento. La duración corresponde al último cierre si se observó su inicio. Una petición completada no implica que hayan terminado el turno, el agente o la sesión. La tabla puede mezclar cuentas y espacios.'
      'Por ejemplo, con GPT-6.3 Astra, un millón de tokens sin caché equivale a 200 créditos, en caché a 10 y de salida a 1.000. Reutilizar texto pesa 20 veces menos que leerlo sin caché.'
      'La ventana de contexto muestra cuánto espacio ocupa la conversación en ese momento. El monitor acumula lo que Codex procesa en cada petición, aunque vuelva a leer el mismo texto.'
      'Tu suscripción puede cubrir parte o todo el consumo estimado. El monitor no sabe si se han descontado créditos de tu saldo. Si falta el desglose o la tarifa, verás un guion.'
    ) -join "`n`n"
    $null=[Windows.Forms.MessageBox]::Show($this.FindForm(),$text,$this.AccessibleName,'OK','Information')
  })
  $options.Controls.AddRange(@($estimate,$info))
  $list=[Windows.Forms.ListView]::new()
  $list.Dock='Fill'
  $list.View='Details'
  $list.FullRowSelect=$true
  $list.MultiSelect=$false
  $list.ShowItemToolTips=$true
  $list.Add_SelectedIndexChanged({ Set-LocalCoverageHint $this.FindForm().Tag })
  $list.HeaderStyle='Nonclickable'
  $list.AccessibleName='Peticiones locales por sesión y agente'
  $list.BackColor=$colors.surface
  $list.ForeColor=$colors.ink
  $columns=[ordered]@{'Sesión'=66;'Agente'=121;'Último modelo'=135;'Petición'=126
    'Sin caché'=100;'En caché'=104;'Salida'=86;'Total de tokens'=126
    'Últ. duración'=111;'Errores'=76;'Canceladas'=105;'Último evento'=138}
  foreach ($column in $columns.Keys) {
    $header=$list.Columns.Add($column,[int]($columns[$column]*$scale))
    if ($column -in 'Sin caché','En caché','Salida','Total de tokens','Últ. duración') { $header.TextAlign='Right' }
  }
  $footer=[Windows.Forms.Panel]::new()
  $footer.Dock='Bottom'
  $footer.Height=[int](62*$scale)
  $footer.Padding=[Windows.Forms.Padding]::new(0,[int](14*$scale),0,[int](12*$scale))
  $note=[Windows.Forms.Label]::new()
  $note.Dock='Fill'
  $note.Padding=[Windows.Forms.Padding]::new(0,0,[int](12*$scale),0)
  $note.TextAlign='MiddleLeft'
  $note.ForeColor=$colors.detail
  if ($mode -eq 'contrast') {
    $clear=[Windows.Forms.Button]::new()
    $clear.Text='&Borrar tabla'
  } else {
    $style=[Pizarra.Estilo]::new((Get-ViewTheme),$scale)
    $clear=[Pizarra.Accion]::new($style,'&Borrar tabla',0,$colors.background)
  }
  $clear.AccessibleName='Borrar tabla'
  $clear.AccessibleDescription='Descarta la actividad en memoria de todos los agentes y conserva el historial guardado.'
  $clear.Dock='Right'
  $clear.Width=[int](128*$scale)
  $clear.Add_Click({ $script:localReceiver.Limpiar(); Update-LocalView })
  $footer.Controls.AddRange(@($note,$clear))
  $form.Controls.AddRange(@($list,$options,$hint,$period,$footer))
  $timer=[Windows.Forms.Timer]::new()
  $timer.Interval=1000
  $timer.Add_Tick({ Update-LocalView })
  $form.Tag=@{list=$list;period=$period;hint=$hint;clear=$clear;timer=$timer;estimate=$estimate;info=$info;tip=$tip;note=$note;scale=$scale;autoWidth=$form.ClientSize.Width}
  $estimate.Add_CheckedChanged({ Set-LocalEstimateColumn $this.FindForm() })
  $form.Add_FormClosed({
    $this.Tag.timer.Dispose()
    $this.Tag.tip.Dispose()
    $this.Tag.info.Font.Dispose()
    $this.Tag.period.Font.Dispose()
    $this.Font.Dispose()
    $script:localForm=$null
  })
  $script:localForm=$form
  Set-LocalEstimateColumn $form
  $form.Show()
  $timer.Start()
}
