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

function Read-LocalConfig($Path,[switch]$Stable) {
  if ($Stable) {
    $read=Read-IntegrationConfig $Path
    if ($read.Codigo -ne 'Ok') { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason $read.Codigo)) }
    return $read.Texto
  }
  # Mantener la lectura ligera que ya utiliza el panel abierto.
  if (![IO.File]::Exists($Path)) { throw 'No se encontró el config.toml de Codex. Comprueba CODEX_HOME.' }
  $file=[IO.FileInfo]::new($Path)
  if ($file.Length -gt 4MB -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'No se modifican enlaces ni configuraciones de más de 4 MB.'
  }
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
    throw [Pizarra.AvisoLocal]::new('La configuración resultante superaría los 4 MB y no podría volver a leerse.')
  }
  $tmp="$Path.$([guid]::NewGuid().ToString('N')).tmp"
  try {
    [IO.File]::WriteAllText($tmp,$After,[Text.UTF8Encoding]::new($false))
    if (![string]::Equals((Read-LocalConfig $Path -Stable),$Before,[StringComparison]::Ordinal)) {
      throw [Pizarra.AvisoLocal]::new('config.toml ha cambiado. Vuelve a abrir Configuración.')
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
  if (![Pizarra.LecturaLocal]::Compatible($text)) {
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
    $binding.Notice="No se pudo validar el bloque de actividad en config.toml.`nAbre «Diagnóstico del Monitor». Pueden faltar peticiones."
  }
  $binding.Notice
}

function Stop-LocalActivity {
  $script:localMarkedView=$false
  $script:localBinding=$null
  if ($script:localReceiver) { $script:localReceiver.Dispose(); $script:localReceiver=$null }
  if ($script:localForm) { $script:localForm.Close() }
}

function Start-LocalActivity {
  if ($script:localCut.Full -or !$script:preferences.localActivity -or $script:localReceiver) { return }
  New-LocalAttempt 'Ubicación'
  $a=$script:lastLocalStart
  $a.Code='Path'
  try {
    $path=Get-LocalConfigPath
    $script:localHome=$path
    $a.Stage='Lectura'
    $a.Code='Read'
    $read=Read-IntegrationConfig $path
    if ($read.Codigo -eq 'Ok') { $a.Stage='Integración' }
    $review=Get-LocalConfigReview $read
    $a.Code=$review.Code
    if ($a.Code -ne 'Ok') { return }
    $block=$review.Block
    $script:localReceiver=Open-LocalReceiver $block.Port $block.Key
    $script:localBinding=@{Path=$path;Digest=(Get-LocalLinkDigest $block.Key)}
    if ($script:preferences.localHistory -and !$script:localCut) {
      $a.Stage='Historial'
      $a.Code='History'
      if (!$script:localReceiver.ConfigurarHistorial((Get-LocalHistoryDirectory))) { throw 'Historial' }
    }
    $a.Stage='Inicio'
    $a.Code='Started'
  } catch {
    Stop-LocalActivity
  }
}

function Confirm-LocalActivity($Form,$Enable) {
  $message=if ($Enable) {
    "Se añadirán un servidor MCP local y dos hooks a la configuración de Codex. Pueden mezclarse cuentas y espacios. La actividad usa memoria y puede añadir latencia. Solo se guardan resúmenes si eliges el historial, sin mensajes ni respuestas.`n`nComprueba antes que tienes un respaldo. Reinicia Codex con el monitor abierto. Revisa por separado PreModelRequest y PostModelRequest en Configuración > Hooks de Desktop o con /hooks en la CLI. Verifica que ambos llaman solo a codex_monitor_local/cm_record. El monitor no concede confianza.`n`n¿Activar la actividad local?"
  } else {
    "Se detendrán la recepción y el historial y se borrarán los contadores en memoria. Se conservarán el historial guardado y la confianza. Solo se retirará el bloque si se confirma que pertenece a este receptor y es seguro hacerlo. Reinicia los clientes para que dejen de enviar eventos.`n`n¿Desactivar la actividad local?"
  }
  [Windows.Forms.MessageBox]::Show($Form,$message,'Actividad de Codex','YesNo','Question','Button2') -eq 'Yes'
}

# La autorización y el transporte se cortan antes de cualquier lectura o escritura.
# Solo el vínculo del receptor que se detuvo permite retirar una plantilla.
function Remove-BoundLocalBlock($Binding) {
  $path=Get-LocalConfigPath
  $read=Read-IntegrationConfig $path
  $review=Get-LocalConfigReview $read
  if ($review.Code -eq 'Absent' -and (!$Binding -or $Binding.Path -eq $path)) { return $true }
  if (!$Binding -or $Binding.Path -ne $path -or $review.Code -ne 'Ok') { return $false }
  $block=$review.Block
  if ($block.Port -ne $Binding.Port -or (Get-LocalLinkDigest $block.Key) -cne $Binding.Digest -or
      [string]::IsNullOrWhiteSpace($block.Other.TrimStart([char]0xfeff))) { return $false }
  if ($path -ne (Get-LocalConfigPath)) { return $false }
  Write-LocalConfig $path $read.Texto $block.Other
  $true
}

function Revoke-LocalActivity([bool]$Full) {
  $script:localWarning=$null
  $receiver=$script:localReceiver
  $prior=$script:localCut
  $binding=$prior.Binding
  if ($Full -and $receiver -and $script:localBinding) {
    $binding=@{Path=$script:localBinding.Path;Port=$receiver.Puerto;Digest=$script:localBinding.Digest}
  }
  $cut=@{Full=$Full;Binding=$binding;Stopped=$false;Saved=$false;Loss=[bool]$prior.Loss}
  $script:localCut=$cut
  $script:preferences.localHistory=$false
  if ($Full) { $script:preferences.localActivity=$false }
  $writer=$receiver.Archivo
  try {
    if ($Full) {
      Stop-LocalActivity
      $cut.Stopped=!$script:localReceiver
    } elseif ($receiver) {
      if (!$receiver.ConfigurarHistorial($null)) { $cut.Loss=$true }
      $cut.Stopped=$null -eq $receiver.Archivo
    } else { $cut.Stopped=$true }
  } catch {
    # Una incidencia al detener el transporte no debe mantener el escritor conectado.
    if ($Full -and $receiver.Archivo) {
      try { if (!$receiver.ConfigurarHistorial($null)) { $cut.Loss=$true } }
      catch { $cut.Loss=$true }
    }
    $cut.Stopped=if ($Full) { !$script:localReceiver } else { !$receiver.Archivo }
    if ($writer -and !$Full) { $cut.Loss=$true }
  }
  if ($writer.Error -or $writer.Pendiente) { $cut.Loss=$true }
  try {
    # Entre dos intentos también puede haber cambios externos tras una escritura correcta.
    if ($prior.Saved -and $prior.Full -eq $Full) { Assert-CurrentSettings }
    else { Save-LocalConsent (!$Full) }
    $cut.Saved=$true
  } catch { $cut.Saved=$false }
  $message=if (!$cut.Stopped) {
    if ($Full) { 'No se pudo confirmar la parada. Podrían seguir recibiéndose eventos. Vuelve a guardar o sal del Monitor.' }
    else { 'No se pudo confirmar la parada del historial. Podrían seguir guardándose datos. Vuelve a guardar o sal del Monitor.' }
  } elseif ($Full) { 'Se han detenido la recepción y el historial local.' }
  elseif ($receiver -and !$receiver.Cerrado) { 'Historial detenido. La actividad continúa en memoria.' }
  else { 'Historial detenido. El receptor no está iniciado.' }
  if ($cut.Loss) { $message+=' No se pudo confirmar el guardado de todo el historial pendiente.' }
  if (!$cut.Saved) {
    $message+=' No se pudo guardar la baja. Al reiniciar podrían volver a aplicarse las preferencias anteriores. Revisa los ajustes y vuelve a guardar.'
  }
  $residual=$false
  if ($Full) {
    $residual=$true
    if ($cut.Saved -and $cut.Stopped) {
      try { $residual=!(Remove-BoundLocalBlock $binding) } catch { $residual=$true }
    }
    if ($residual) { $message+=' Puede quedar el bloque en Codex. Revisa config.toml y los dos hooks antes de reiniciar Codex.' }
    if ($cut.Stopped) { $script:localHome=$null }
  }
  if (!$cut.Saved -or !$cut.Stopped) {
    $cut.Message=$message
    $script:settingsNotice=if (!$cut.Stopped) { 'Parada sin confirmar. Vuelve a guardar o sal del Monitor.' }
                           else { 'Desactivación temporal. Guarda los cambios antes de reiniciar el Monitor.' }
    throw [Pizarra.AvisoLocal]::new($message)
  }
  if ($residual -or $cut.Loss) { $script:localWarning=$message }
  $script:localCut=$null
  $script:settingsNotice=$null
}

function Save-LocalActivity($Values,$Plan=$null) {
  if (!$Values.localActivity) {
    if (!$script:preferences.localActivity -and !$script:localCut) { Assert-CurrentSettings; throw [Pizarra.AvisoLocal]::new('La actividad local ya está desactivada.') }
    Revoke-LocalActivity -Full $true
    return
  }
  $next=$null
  $script:localWarning=$null
  if (!$Plan) { $Plan=Get-LocalChange $Values.localActivity }
  $path=$Plan.Path
  $before=$Plan.Before
  try {
    New-LocalAttempt 'Preparación'
    $key=[guid]::NewGuid().ToString('N')
    $binding=@{Path=$path;Digest=(Get-LocalLinkDigest $key)}
    $next=Open-LocalReceiver 0 $key
    $script:lastLocalStart.Stage='Guardado'
    $script:lastLocalStart.Code='Save'
    $eol=if ($before.Contains("`r`n")) { "`r`n" } else { "`n" }
    $after=$before+(New-LocalBlock $next.Puerto $key $eol)
    $write=![string]::Equals($before,$after,[StringComparison]::Ordinal)
    if ($write) { Write-LocalConfig $path $before $after }
    elseif (![string]::Equals((Read-LocalConfig $path -Stable),$before,[StringComparison]::Ordinal)) {
      throw [Pizarra.AvisoLocal]::new('La configuración de Codex ha cambiado. Vuelve a abrir Configuración.')
    }
    try { Save-Preferences $Values }
    catch {
      if (!$write) { throw [Pizarra.AvisoLocal]::new('No se guardaron las preferencias. Se mantiene la opción anterior.') }
      try { Write-LocalConfig $path $after $before }
      catch { throw [Pizarra.AvisoLocal]::new('No se guardaron las preferencias ni se pudo revertir el cambio. Revisa la configuración antes de reiniciar Codex.') }
      throw [Pizarra.AvisoLocal]::new('No se guardaron las preferencias. Se ha revertido el cambio de Codex.')
    }
    $history=$script:localReceiver.Archivo
    Stop-LocalActivity
    if ($history.Error) { $script:localWarning='No se pudo guardar todo el historial de actividad.' }
    $script:localReceiver=$next
    if ($next) {
      $script:localBinding=$binding
      $script:localHome=$path
      $script:lastLocalStart.Stage='Inicio'
      $script:lastLocalStart.Code='Started'
    } else { $script:localHome=$null }
    $next=$null
  } finally {
    if ($next) { $next.Dispose() }
  }
}

function Get-LocalWindowBounds([Drawing.Rectangle]$Area,[Drawing.Size]$Size) {
  $width=[Math]::Min($Size.Width,$Area.Width)
  $height=[Math]::Min($Size.Height,$Area.Height)
  $left=$Area.Left+[Math]::Floor(($Area.Width-$width)/2)
  $top=$Area.Top+[Math]::Floor(($Area.Height-$height)/2)
  [Drawing.Rectangle]::new($left,$top,$width,$height)
}

function Set-LocalWindowBounds($Form,[Drawing.Rectangle]$Area) {
  # Crear el marco en el monitor de apertura antes de medir sus bordes y título.
  if (!$Form.IsHandleCreated) {
    $Form.Location=$Area.Location
    $null=$Form.Handle
  }
  $min=$Form.MinimumSize
  $Form.MinimumSize=[Drawing.Size]::new([Math]::Min($min.Width,$Area.Width),[Math]::Min($min.Height,$Area.Height))
  $Form.Bounds=Get-LocalWindowBounds $Area $Form.Size
}

function Set-LocalEstimateColumn($Form,$OpeningArea=$null) {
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
      $null=[Windows.Forms.MessageBox]::Show($Form,'No se pudo guardar la preferencia. Se mantiene la opción anterior.','Actividad de Codex','OK','Warning')
      return
    }
  }
  $list.BeginUpdate()
  try {
    if ($show -and !$list.Columns.ContainsKey('estimated')) {
      $title='Créditos estimados'
      $labelWidth=[Windows.Forms.TextRenderer]::MeasureText($title,$list.Font).Width
      $valueWidth=[Windows.Forms.TextRenderer]::MeasureText('99.999.999,99',$list.Font).Width
      $columnWidth=[Math]::Max($labelWidth,$valueWidth)+[int](20*$ui.scale)
      $list.Columns.Insert(8,'estimated',$title,$columnWidth,'Right',-1)
    } elseif (!$show -and $list.Columns.ContainsKey('estimated')) {
      $list.Columns.RemoveByKey('estimated')
    }
    # Tras un movimiento o ajuste manual, solo cambia la tabla, con desplazamiento interno.
    if ($OpeningArea -or ($Form.WindowState -eq 'Normal' -and $Form.Bounds -eq $ui.autoBounds)) {
      $area=if ($OpeningArea) { $OpeningArea } else { [Windows.Forms.Screen]::FromControl($Form).WorkingArea }
      $width=[int](1330*$ui.scale)
      if ($show) { $width+=$list.Columns['estimated'].Width }
      $Form.ClientSize=[Drawing.Size]::new([Math]::Min($width,$area.Width-40),$Form.ClientSize.Height)
      Set-LocalWindowBounds $Form $area
      $ui.autoBounds=$Form.Bounds
    }
    $ui.note.Text=if ($show) {
      "* Suma parcial. — Sin dato. Tu plan puede cubrir este uso.`nLa estimación no confirma cobros ni la cuota consumida."
    } else { "* Suma parcial. — Sin dato.`nLos tokens no indican la cuota ni los créditos cobrados." }
    $ui.revision=$null
    Update-LocalView
  } finally { $list.EndUpdate() }
}

function Format-LocalCredits($Amount) {
  if ($null -eq $Amount) { return '—' }
  if ($Amount -gt 0 -and $Amount -lt 0.01) { return '< 0,01' }
  $Amount.ToString('N2',[cultureinfo]'es-ES')
}

function Format-LocalCoverage($Row,[switch]$Historial) {
  if ($null -eq $Row.Finalizadas) { return 'Cobertura desconocida · hay registros anteriores sin recuento de peticiones.' }
  $text="Cierres $($Row.Finalizadas) · con total $($Row.ConTotal) · desglose $($Row.ConDesglose) · tarifa $($Row.ConTarifa) · estimables $($Row.Estimables)"
  if (!$Historial -and $null -ne $Row.Pendientes) { $text+=" · pendientes $($Row.Pendientes)" }
  $text
}

function Confirm-LocalMark($Form,$Previous,[int]$Session) {
  $prompt="La marca actual es de la sesión $($Previous.Sesion) a las $($Previous.Desde.ToString('HH:mm:ss')). ¿Sustituirla por una nueva marca para la sesión $Session y todos sus agentes? Se conservarán el acumulado y el historial."
  [Windows.Forms.MessageBox]::Show($Form,$prompt,'Sustituir la marca','YesNo','Question','Button2') -eq 'Yes'
}

function Set-LocalMarkView($Form,[bool]$Since) {
  if ($Since) { $Form.Tag.markError=$null }
  $script:localMarkedView=$Since
  $Form.Tag.revision=$null
  Update-LocalView
}

function Set-LocalMark($Form) {
  $ui=$Form.Tag
  if ($ui.list.SelectedItems.Count -ne 1 -or $Form -ne $script:localForm) { return }
  $session=[int]($ui.list.SelectedItems[0].Tag.Split('/')[0])
  $period=$ui.rowPeriod
  $receiver=$script:localReceiver
  $previous=$receiver.Marca
  if ($previous -and !(Confirm-LocalMark $Form $previous $session)) { return }
  if ($Form.IsDisposed -or $receiver -ne $script:localReceiver) { return }
  # La tabla puede cambiar durante el diálogo de sustitución.
  if (!$receiver.MarcarInicio($session,$period,$previous)) {
    Set-LocalMarkView $Form $false
    $ui.hiddenSelection=$null
    $ui.list.SelectedItems.Clear()
    $ui.markError='La sesión, el periodo o la marca han cambiado. Elige otra vez una fila.'
    Set-LocalMarkHint $ui
    return
  }
  $ui.markError=$null
  Set-LocalMarkView $Form $true
}

function Format-LocalInterval($Rows,$Counts,[bool]$Estimate) {
  # Sumar con precisión de contador y de tarifa antes de dar formato a la sesión.
  $tokens=$credits=[decimal]0
  $estimated=0L
  foreach ($row in $Rows) {
    if ($null -ne $row.Tokens) { $tokens+=$row.Tokens }
    if ($null -ne $row.CreditosEstimados) { $credits+=$row.CreditosEstimados; $estimated+=$row.Estimables }
  }
  $sum=if ($Counts.Finalizadas -and !$Counts.ConTotal) { 'Tokens sin datos' }
    else { $tokens.ToString('N0')+' tokens'+$(if ($Counts.ConTotal -lt $Counts.Finalizadas){' (parcial)'}) }
  if ($Estimate) {
    $sum+=' · '
    if ($Counts.Finalizadas -and !$estimated) { $sum+='Sin estimación disponible' }
    else {
      $sum+=(Format-LocalCredits $credits)+' créditos estimados'
      if ($estimated -lt $Counts.Finalizadas) { $sum+=' (parcial)' }
    }
  }
  $closing=if ($Counts.Finalizadas -eq 1) { '1 cierre' } else { "$($Counts.Finalizadas) cierres" }
  "$closing · $sum"
}

function Set-LocalMarkHint($Ui) {
  $list=$Ui.list
  $Ui.mark.Enabled=$list.SelectedItems.Count -eq 1
  $session=if ($Ui.mark.Enabled) { $list.SelectedItems[0].Tag.Split('/')[0] }
  $Ui.interval.Text=if ($Ui.markError) { $Ui.markError }
  elseif ($script:localMarkedView) { $Ui.markSummary }
  elseif ($Ui.hasMark) {
    $action=if ($session) { "«Sustituir marca» iniciará otra medición para la sesión $session y todos sus agentes." }
      else { 'Para sustituir la marca, elige una fila de la sesión que quieras medir.' }
    "$($Ui.markSummary)`n$action"
  } elseif (!$list.Items.Count) {
    if ($Ui.lostMark) { 'Se ha invalidado la marca al borrar la tabla. Podrás marcar de nuevo cuando haya actividad.' }
    else { 'Cuando aparezca una sesión, pulsa «Marcar inicio» para medir los cierres posteriores de todos sus agentes.' }
  } else {
    $action=if ($session) { "Sesión $session · Pulsa «Marcar inicio» para medir el consumo de todos sus agentes." }
      elseif ($Ui.several) { 'Hay varias sesiones. Selecciona una fila de la sesión que quieras medir y pulsa «Marcar inicio».' }
      else { 'Selecciona una fila de la sesión y pulsa «Marcar inicio» para medir el consumo de todos sus agentes.' }
    $detail=if ($Ui.lostMark) { 'Se ha invalidado la marca por borrado o recorte. Se muestra el acumulado.' }
      else { 'La marca solo se guarda en memoria. Cuenta los cierres posteriores de la sesión, incluso de peticiones ya en curso.' }
    "$action`n$detail"
  }
}

function Set-LocalCoverageHint($Ui) {
  $list=$Ui.list
  if ($Ui.ContainsKey('mark')) { Set-LocalMarkHint $Ui }
  $coverage=if ($list.SelectedItems.Count -eq 1) { "Fila · "+$list.SelectedItems[0].ToolTipText } else { $Ui['summary'] }
  $Ui.hint.Text=(@($Ui['message'],$coverage) | Where-Object { $_ }) -join "`n"
}

function Update-LocalView {
  $form=$script:localForm
  if (!$form -or $form.IsDisposed -or $form.WindowState -eq 'Minimized') { return }
  $ui=$form.Tag
  $list=$ui.list
  $revision=$script:localReceiver.Revision
  # El reloj avanza incluso cuando no hay que volver a consultar las filas.
  $periodo=$script:localReceiver.Acumulacion
  $sinCambios=$ui.revision -eq $revision -and [Environment]::TickCount64 -lt $ui.review
  if ($sinCambios -and $script:localMarkedView) { return }
  if (!$sinCambios) {
    $ui.revision=$revision
    $ui.review=[Environment]::TickCount64+10000
    $newPeriod=$ui.rowPeriod -ne $periodo
    $ui.rowPeriod=$periodo
    $mark=$script:localReceiver.Marca
    if (!$mark) { $script:localMarkedView=$false }
    if ($script:localMarkedView) {
      $rows=$script:localReceiver.ConsultarDesdeMarca($mark)
      if ($null -eq $rows) {
        $mark=$null
        $script:localMarkedView=$false
      }
    }
    if (!$script:localMarkedView) {
      # Si acaba de llegar el primer evento, la siguiente revisión traerá también su periodo.
      if ($periodo) { $rows=$script:localReceiver.Consultar() } else { $rows=@() }
    }
  }
  # Un recorte durante la consulta puede haber obligado a volver al acumulado.
  $ui.period.Text=if ($script:localMarkedView) {
    "Desde la marca · Sesión $($mark.Sesion) · $($mark.Desde.ToString('dd/MM/yyyy HH:mm:ss'))"
  } elseif ($periodo) {
    $elapsed=$periodo.Transcurrido
    $time="$($elapsed.Seconds) s"
    if ($elapsed.TotalMinutes -ge 1) { $time="$($elapsed.Minutes) min $time" }
    if ($elapsed.TotalHours -ge 1) { $time="$($elapsed.Hours) h $time" }
    if ($elapsed.Days) { $time="$($elapsed.Days) d $time" }
    "Acumulado local desde el $($periodo.Desde.ToString('dd/MM/yyyy')) a las $($periodo.Desde.ToString('HH:mm:ss'))   ·   $time"
  } else { 'Actividad local por agente' }
  if ($sinCambios) { return }
  $ui.since.Enabled=[bool]$mark -and !$script:localMarkedView
  $ui.all.Enabled=[bool]$script:localMarkedView
  $ui.mark.Text=if ($mark) { 'Sustituir &marca…' } else { '&Marcar inicio' }
  $ui.since.Text=if ($script:localMarkedView) { 'Desde la mar&ca (actual)' } else { 'Ver desde la mar&ca' }
  $ui.all.Text=if (!$script:localMarkedView -and $rows.Count) { '&Acumulado (actual)' } else { 'Ver &acumulado' }
  foreach ($button in $ui.mark,$ui.since,$ui.all) { $button.AccessibleName=$button.Text.Replace('&','') }
  if ($ui.mark -is [Pizarra.Accion]) { $ui.mark.Tipo=if ($mark) { 0 } else { 1 } }
  $list.Columns[2].Text=if ($script:localMarkedView) { 'Modelo de cierre' } else { 'Último modelo' }
  $notice=Get-LocalIntegrationNotice
  $ui.message=if ($notice) { $notice }
  elseif ($rows.Count) {
    if ($script:localReceiver.Recortada) { 'Se han retirado sesiones o inicios por el límite de memoria. El recuento es parcial.' }
    else { 'Solo peticiones observadas en este equipo. Pueden faltar datos y mezclarse cuentas.' }
  } else {
    "Aún no se ha recibido actividad en este equipo. Puede ser normal.`nSi esperabas actividad, abre «Diagnóstico del Monitor»."
  }
  $counts=@{Finalizadas=0L;ConTotal=0L;ConDesglose=0L;ConTarifa=0L;Estimables=0L;Pendientes=0L}
  $fields=@($counts.Keys)
  $selected=if ($list.SelectedItems.Count) { $list.SelectedItems[0].Tag }
  $focused=if (!$newPeriod -and $list.FocusedItem) { $list.FocusedItem.Tag }
  # Consultar ordena por sesión y agente. El principal, si existe, es el agente 0.
  $ui.several=$rows.Count -gt 1 -and $rows[0].Sesion -ne $rows[-1].Sesion
  if ($newPeriod) {
    $ui.hiddenSelection=$null
    $selected=if ($rows.Count -and !$ui.several) { "$($rows[0].Sesion)/$($rows[0].Agente)" }
  } elseif ($script:localMarkedView -and $selected -and $selected.Split('/')[0] -ne [string]$mark.Sesion) {
    $ui.hiddenSelection=$selected
    $selected=$null
  } elseif (!$script:localMarkedView -and $ui.hiddenSelection) {
    if (!$selected) { $focused=$selected=$ui.hiddenSelection }
    $ui.hiddenSelection=$null
  }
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
    $last=if ($row.Ultima -eq [datetime]::MinValue) { '—' } else { $row.Ultima.ToString('dd/MM HH:mm:ss') }
    $data=[string[]](@($row.Sesion,$agent,$row.Modelo,$row.Estado) + $tokens +
      @($duration,$row.Errores,$row.Canceladas,$last))
    if ($i -eq $list.Items.Count) {
      $null=$list.Items.Add([Windows.Forms.ListViewItem]::new($data))
    } else {
      $cells=$list.Items[$i].SubItems
      # Conservar el elemento y su selección al insertar o retirar la columna de créditos.
      if ($cells.Count -lt $data.Length) { $null=$cells.Add('') }
      elseif ($cells.Count -gt $data.Length) { $cells.RemoveAt($cells.Count-1) }
      for ($j=0; $j -lt $data.Length; $j++) {
        if ($cells[$j].Text -cne $data[$j]) { $cells[$j].Text=$data[$j] }
      }
    }
    $item=$list.Items[$i]
    $item.Tag="$($row.Sesion)/$($row.Agente)"
    $item.ToolTipText=Format-LocalCoverage $row
    if ($row.Limitacion) { $item.ToolTipText+=" · $($row.Limitacion)" }
    $choose=$item.Tag -eq $selected
    if ($item.Selected -ne $choose) { $item.Selected=$choose }
    if ($item.Tag -eq $focused -and !$item.Focused) { $item.Focused=$true }
  }
  while ($list.Items.Count -gt $rows.Count) { $list.Items.RemoveAt($list.Items.Count-1) }
  $ui.summary=if ($rows.Count) { Format-LocalCoverage $counts }
  $ui.hasMark=[bool]$mark
  $ui.lostMark=$script:localReceiver.MarcaPerdida
  $ui.markSummary=if ($script:localMarkedView) {
    $total=Format-LocalInterval $rows $counts $ui.estimate.Checked
    if (!$counts.Finalizadas) { $total="Marca establecida · $total" }
    $pending=if ($mark.PendientesIniciales -eq 1) { '1 pendiente' } else { "$($mark.PendientesIniciales) pendientes" }
    "$total`nMarca en memoria · Cierres posteriores de la sesión y sus subagentes, incluso de peticiones ya en curso ($pending al marcar)."
  } elseif ($mark) {
    "Marca en memoria · Sesión $($mark.Sesion) · $($mark.Desde.ToString('dd/MM HH:mm:ss')). Cuenta los cierres posteriores de la sesión, incluso de peticiones ya en curso."
  }
  Set-LocalCoverageHint $ui
}

function Show-LocalActivity {
  if (!$script:preferences.localActivity) { return }
  if (!$script:localReceiver) {
    Show-IntegrationCheck
    return
  }
  if ($script:localForm) {
    if ($script:localForm.WindowState -eq 'Minimized') { $script:localForm.WindowState='Normal' }
    $script:localForm.Activate()
    return
  }
  $form=New-LocalActivityForm
  $form.Show()
  $form.Tag.timer.Start()
}

function New-LocalActivityForm {
  $form=[Windows.Forms.Form]::new()
  $form.Text='Codex Monitor · Actividad de Codex · Datos locales'
  $form.StartPosition='Manual'
  $form.ShowInTaskbar=$form.ShowIcon=$false
  $form.AutoScaleMode='None'
  $form.Font=[Drawing.Font]::new('Segoe UI',10)
  $scale=$form.Font.Height/19.0
  $space=[Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea
  $form.ClientSize=[Drawing.Size]::new([Math]::Min(1330*$scale,$space.Width-40),[Math]::Min(602*$scale,$space.Height-64))
  # El mínimo incluye el marco. Reservar desplazamiento solo para áreas de trabajo más pequeñas.
  $frame=$form.Height-$form.ClientSize.Height
  $form.MinimumSize=[Drawing.Size]::new([Math]::Min(680*$scale,$form.Width),[Math]::Min(524*$scale+$frame,$form.Height))
  $form.AutoScroll=$true
  $form.AutoScrollMinSize=[Drawing.Size]::new([int](590*$scale),[int](416*$scale))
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
  $hint.Height=[int](78*$scale)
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
  $estimate.Text='Mostrar consumo &estimado en créditos'
  $estimate.AccessibleName=$estimate.Text.Replace('&','')
  $estimate.AccessibleDescription='La estimación usa las tarifas estándar. No confirma cobros ni permite deducir la cuota exacta.'
  $estimate.SetBounds(0,0,[int](302*$scale),[int](32*$scale))
  $estimate.Checked=$script:preferences.showLocalEstimate
  $helpText='A&yuda de actividad…'
  if ($mode -eq 'contrast') {
    $info=[Windows.Forms.Button]::new()
    $info.Text=$helpText
  } else {
    $style=[Pizarra.Estilo]::new((Get-ViewTheme),$scale)
    $info=[Pizarra.Accion]::new($style,$helpText,0,$colors.background)
  }
  $info.AccessibleName=$info.Text.Replace('&','')
  $info.AccessibleDescription='Explica los tokens, los créditos estimados, las sesiones y la marca.'
  $info.SetBounds($estimate.Right,0,[int](176*$scale),[int](32*$scale))
  $tip=[Windows.Forms.ToolTip]::new()
  $tip.SetToolTip($info,$info.AccessibleDescription)
  $info.Add_Click({
    $text=@(
      'Una sesión puede abarcar varios encargos. El agente principal puede delegar tareas en subagentes. Hay una fila por agente.'
      'Los tokens son unidades de información. «Sin caché» es la entrada procesada sin reutilizar datos previos. «En caché» es la entrada reutilizada. «Salida» es lo que genera el modelo, incluido el razonamiento.'
      'Cada cierre corresponde a una petición terminada, incluso con error o cancelación. Si falta el cierre, puede seguir pendiente. Solo se cuenta lo recibido en este equipo. Pueden mezclarse cuentas y espacios.'
      'El acumulado reúne las sesiones observadas desde la fecha indicada. La marca solo se guarda en memoria. Cuenta los cierres posteriores de la sesión elegida y sus subagentes, incluso de peticiones ya en curso.'
      'Para estimar los créditos se aplica la tarifa estándar del modelo a cada tipo de token y se suma por agente. Si falta el desglose o la tarifa, verás un guion. Tu suscripción puede cubrir este consumo. La estimación no acredita un cobro ni permite deducir la cuota exacta.'
    ) -join "`n`n"
    $null=[Windows.Forms.MessageBox]::Show($this.FindForm(),$text,'Ayuda de actividad','OK','Information')
  })
  $options.Controls.AddRange(@($estimate,$info))
  $marks=[Windows.Forms.FlowLayoutPanel]::new()
  $marks.Dock='Top'
  $marks.AutoSize=$true
  $marks.AutoSizeMode='GrowAndShrink'
  $marks.WrapContents=$true
  $markButtons=foreach ($label in '&Marcar inicio','Ver desde la mar&ca','Ver &acumulado') {
    if ($mode -eq 'contrast') {
      $button=[Windows.Forms.Button]::new()
      $button.Text=$label
    } else {
      $button=[Pizarra.Accion]::new($style,$label,1,$colors.background)
    }
    $button.AccessibleName=$label.Replace('&','')
    $button.AutoSize=$true
    $button.MinimumSize=[Drawing.Size]::new(0,[int](32*$scale))
    $button.Padding=[Windows.Forms.Padding]::new([int](6*$scale),0,[int](6*$scale),0)
    $button.TabIndex=$marks.Controls.Count
    $marks.Controls.Add($button)
    $button
  }
  $markButton,$since,$all=$markButtons
  $markButton.AccessibleDescription='Guarda en memoria una marca para la sesión seleccionada y todos sus agentes, incluidos los que se incorporen después.'
  $since.AccessibleDescription='Cuenta los cierres posteriores de la sesión marcada, incluso de peticiones ya en curso al marcar.'
  $all.AccessibleDescription='Muestra todas las sesiones observadas desde el inicio del periodo y conserva la marca.'
  $markButton.Add_Click({ Set-LocalMark $this.FindForm() })
  $since.Add_Click({ Set-LocalMarkView $this.FindForm() $true })
  $all.Add_Click({ Set-LocalMarkView $this.FindForm() $false })
  $interval=[Windows.Forms.Label]::new()
  $interval.Dock='Top'
  # En el ancho mínimo, los subtotales con cobertura parcial pueden ocupar cuatro líneas.
  $interval.Height=4*$form.Font.Height+2
  $interval.UseMnemonic=$false
  $interval.ForeColor=$colors.heading
  $list=[Windows.Forms.ListView]::new()
  $list.Dock='Fill'
  $list.View='Details'
  $list.FullRowSelect=$true
  $list.HideSelection=$false
  $list.MultiSelect=$false
  $list.ShowItemToolTips=$true
  $list.TabIndex=0
  $marks.TabIndex=1
  $options.TabIndex=2
  $list.Add_SelectedIndexChanged({
    $owner=$this.FindForm()
    if ($owner -and $owner.Tag -and !$owner.Disposing) {
      if ($this.SelectedItems.Count) {
        $owner.Tag.hiddenSelection=$null
        $owner.Tag.markError=$null
      }
      Set-LocalCoverageHint $owner.Tag
    }
  })
  $list.HeaderStyle='Nonclickable'
  $list.AccessibleName='Peticiones locales por sesión y agente'
  $list.AccessibleDescription='Selecciona una fila para consultar su cobertura. La última duración requiere observar el inicio y el cierre. «Varios» indica distintos modelos desde la marca.'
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
  $footer.Height=[int](68*$scale)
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
    $clear=[Pizarra.Accion]::new($style,'&Borrar tabla',0,$colors.background)
  }
  $clear.AccessibleName='Borrar tabla'
  $clear.AccessibleDescription='Descarta la actividad en memoria de todos los agentes y la marca. Se conserva el historial guardado.'
  $clear.Dock='Right'
  $clear.Width=[int](128*$scale)
  $clear.Add_Click({ $this.FindForm().Tag.markError=$null; $script:localReceiver.Limpiar(); Update-LocalView })
  $footer.Controls.AddRange(@($note,$clear))
  $form.Controls.AddRange(@($list,$interval,$marks,$options,$hint,$period,$footer))
  $timer=[Windows.Forms.Timer]::new()
  $timer.Interval=1000
  $timer.Add_Tick({ Update-LocalView })
  $form.Tag=@{list=$list;mark=$markButton;since=$since;all=$all;interval=$interval;bar=$marks
    period=$period;hint=$hint;clear=$clear;timer=$timer;estimate=$estimate;info=$info;tip=$tip;note=$note;scale=$scale}
  $estimate.Add_CheckedChanged({ Set-LocalEstimateColumn $this.FindForm() })
  $form.Add_Disposed({
    $this.Tag.timer.Dispose()
    $this.Tag.tip.Dispose()
    $this.Tag.period.Font.Dispose()
    $this.Font.Dispose()
    if ($script:localForm -eq $this) { $script:localForm=$null }
  })
  $script:localForm=$form
  try { Set-LocalEstimateColumn $form $space; $form }
  catch { $form.Dispose(); throw }
}
