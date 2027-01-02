function Format-IntegrationAge($When,[datetime]$Now) {
  if ($null -eq $When) { return 'sin fecha conocida' }
  $age=$Now-$When.ToUniversalTime()
  if ($age.TotalSeconds -lt 0) { return 'antigüedad desconocida' }
  if ($age.TotalSeconds -lt 1) { return 'hace menos de un segundo' }
  if ($age.TotalSeconds -lt 60) { return "hace $([int][Math]::Floor($age.TotalSeconds)) s" }
  if ($age.TotalHours -lt 1) { return "hace $([int][Math]::Floor($age.TotalMinutes)) min" }
  if ($age.TotalDays -lt 1) { return "hace $($age.Hours) h y $($age.Minutes) min" }
  if ($age.Days -eq 1) { return 'hace 1 día' }
  "hace $($age.Days) días"
}

# Solo al abrir el diagnóstico. Consultar devuelve copias de las filas visibles en el
# acumulado, con independencia de la marca. No se retienen filas ni identificadores.
function Get-IntegrationCounts($Receiver) {
  $revision=$Receiver.Revision
  $counts=@{First=$Receiver.PrimeraRecepcion;Trimmed=$Receiver.Recortada
    Finalizadas=0L;ConTotal=0L;ConDesglose=0L;Pendientes=0L;Errores=0L;Canceladas=0L;Dudosa=$false}
  foreach ($row in $Receiver.Consultar()) {
    foreach ($key in 'Finalizadas','ConTotal','ConDesglose','Pendientes','Errores','Canceladas') {
      $counts[$key]+=$row.$key
    }
    if ($row.Estado -eq 'Sin confirmar') { $counts.Dudosa=$true }
  }
  if ($revision -eq $Receiver.Revision -and !$Receiver.Cerrado) { $counts }
}

function Get-IntegrationView($Config,$Settings,$Path) {
  $a=$script:lastLocalStart
  $cut=$script:localCut
  $receiver=$script:localReceiver
  if ($receiver.Cerrado -or $cut.Full) { $receiver=$null }
  $source=Get-SettingsSource $Settings
  $settingsCode=Get-CurrentSettingsCode $source
  $enabled=$history=$null
  if ($settingsCode -eq 'Ok' -and $source.Data.schemaVersion -eq 3) {
    $enabled=$source.Data.localActivity
    $history=$source.Data.localHistory
  }
  $review=Get-LocalConfigReview $Config
  $code=$review.Code
  if ($script:localHome -and $script:localHome -ne $Path) { $code='OtherHome' }
  $binding='sin comprobar'
  if ($receiver -and $code -eq 'Ok') {
    if (Test-LocalBinding $Path $review.Block) { $binding='coincide con el bloque' }
    else { $binding='no coincide'; $code='OtherBinding' }
  }
  $preference=if ($enabled -eq $true) { 'activada' } elseif ($enabled -eq $false) { 'desactivada' } else { 'sin decisión acreditada' }
  $live=if (!$receiver) { 'Detenido.' }
    elseif ($binding -eq 'sin comprobar') { 'Iniciado. Vínculo sin comprobar.' }
    else { "Iniciado. El vínculo $binding." }
  $counts=if ($receiver) { Get-IntegrationCounts $receiver }
  $first=$counts.First
  $writer=$receiver.HistorialActual
  $pending=$writer.Pendiente
  $failed=$writer.Error
  $written=$writer.UltimoGuardadoUtc
  $now=[datetime]::UtcNow
  $last=if ($a) {
    $attempt=if ($a.Code -ne 'Started') {
      if ($a.Listen) { ' Se intentó abrir el puerto.' } else { ' No se ha intentado abrir el puerto.' }
    }
    "$($a.Stage), $(Format-IntegrationAge $a.At $now). $(Get-IntegrationReason $a.Code)$attempt"
  } else { 'Sin intentos en esta ejecución.' }
  $event=if (!$receiver) { 'Receptor detenido.' }
    elseif (!$counts) { 'Los contadores cambiaron durante la consulta. Vuelve a abrir el diagnóstico.' }
    elseif (!$first) { 'Receptor iniciado, aún sin eventos. La inactividad puede ser normal.' }
    else {
      $n=$counts.Finalizadas
      $text=if (!$n) { 'Se han recibido eventos, aún sin cierres.' }
        elseif ($n -eq 1) { 'Se ha recibido el cierre de una petición.' }
        else { "Se han recibido $n cierres de peticiones." }
      if ($n -eq 1) {
        $text+=if ($counts.ConDesglose) { ' Incluye el total de tokens y su desglose.' }
          elseif ($counts.ConTotal) { ' Incluye el total de tokens, sin desglose.' }
          else { ' Falta el total de tokens.' }
      } elseif ($n) { $text+=" Total de tokens en $($counts.ConTotal) de $n cierres. Desglose en $($counts.ConDesglose) de $n." }
      if ($counts.Pendientes) { $text+=" Inicios sin cierre · $($counts.Pendientes)." }
      if ($counts.Errores) { $text+=" Intentos fallidos · $($counts.Errores)." }
      if ($counts.Canceladas) { $text+=" Cancelaciones · $($counts.Canceladas)." }
      if ($counts.Dudosa) { $text+=' Hay estados sin confirmar.' }
      if ($counts.Trimmed) { $text+=' Datos parciales por el límite de memoria.' }
      $text
    }
  if ($enabled -eq $false -and !$receiver) { $event='Desactivada en Configuración.' }
  $saving=if ($writer) {
    $msg=if ($failed) { 'Error de guardado o historial incompleto.' }
      elseif ($pending) { 'Guardado pendiente.' }
      elseif (!$written) { 'Sin escrituras confirmadas desde que se activó o se borró el historial.' }
      else { '' }
    if ($pending -and $failed) { $msg+=' Hay datos pendientes.' }
    if ($written) { $msg+=" Última escritura confirmada $(Format-IntegrationAge $written $now)." }
    if ($history -ne $true) { $msg+=' No se ha podido confirmar la autorización de guardado.' }
    $msg.Trim()
  } elseif ($history -eq $true) { 'Activado, pero ahora no se guardan nuevos datos.' }
    elseif ($history -eq $false) { 'Desactivado en Configuración.' }
    else { 'Sin guardar. No consta una preferencia confirmada.' }
  $s=$script:state
  $stale=Is-Stale
  # Una consulta reciente puede haber quedado atrás justo al reiniciarse una ventana.
  # Se aplica el mismo criterio que en Estado de la cuota, incluso a las filas ocultas.
  $renewal=Test-PendingRenewal
  $unconfirmed=$s.resetCredits.expired -or $s.resetCredits.invalidDates
  foreach ($credit in $s.resetCredits.credits) {
    $date=To-LocalTime $credit.expiresAt
    if ($date -and $date -le [DateTimeOffset]::Now) { $unconfirmed=$true; break }
  }
  $incomplete=$stale -or $s.partial -or !$s.hasLimits -or $renewal -or $unconfirmed
  $restricted=$s.restricted -or $s.restrictions.Count
  $quota=if ($s.rateLimitsError) {
      if ($s.lastSuccessfulRateLimitsUpdate) { "Falló la última consulta. Último dato $(Format-IntegrationAge $s.lastSuccessfulRateLimitsUpdate $now)." }
      else { 'Falló la última consulta. Sin lectura confirmada.' }
    }
    elseif (!$s.lastSuccessfulRateLimitsUpdate) { 'Sin lectura confirmada.' }
    else {
      $when=Format-IntegrationAge $s.lastSuccessfulRateLimitsUpdate $now
      if ($stale) { "Lectura desactualizada, $when." }
      elseif ($s.partial -or !$s.hasLimits) { "Lectura parcial o sin límites válidos, $when." }
      elseif ($renewal -or $unconfirmed) { "Lectura de $when." }
      else { "Última consulta correcta $when." }
    }
  if ($renewal) { $quota+=' Hay un porcentaje pendiente de confirmar tras el reinicio.' }
  if ($unconfirmed) { $quota+=' Disponibilidad de reinicios adicionales por confirmar.' }
  if ($restricted) { $quota+=' La última lectura indica restricciones de uso.' }
  if ($s.historyError) { $quota+=' No se pudo guardar el historial de cuota.' }

  $guide=$null
  $trust='Reinicia Codex con el Monitor abierto. Revisa Configuración > Hooks en la aplicación de escritorio o usa /hooks en la línea de comandos. El Monitor no concede confianza. Comprueba por separado PreModelRequest y PostModelRequest. Cada uno debe llamar solo a codex_monitor_local/cm_record mediante mcp_tool. Si algo difiere, cancela y revisa el origen. Comprueba la siguiente actividad habitual.'
  $next=if ($settingsCode -notin 'Ok','Missing') {
    'Revisa primero las preferencias guardadas. No se puede confirmar el consentimiento.'
  } elseif ($code -notin 'Ok','Absent') {
    'Revisa la configuración y el perfil antes de modificar nada.'
  } elseif ($null -eq $enabled) {
    'Decide expresamente si deseas activar la actividad y el historial antes de guardar.'
  } elseif (!$enabled) {
    if ($receiver) { 'El receptor sigue iniciado con la actividad desactivada. Revisa la configuración antes de continuar.' }
    elseif ($code -eq 'Ok') { 'Hay un bloque con la actividad desactivada. Revisa su procedencia.' }
  } elseif ($script:localReceiver.Cerrado -or ($writer -and $history -eq $false) -or ($receiver -and !$counts)) {
    'Revisa el estado del receptor y del historial antes de continuar. Vuelve a abrir el diagnóstico.'
  } elseif ($code -eq 'Absent' -and !(Test-LocalBlockSpace $Config.Texto)) {
    Get-IntegrationReason 'NoSpace'
  } elseif ($code -eq 'Absent' -and !$receiver) {
    $choice=if ($history -eq $true) { 'Vuelve a marcar también el historial, que estaba activado.' }
      elseif ($history -eq $false) { 'Deja el historial desmarcado, tal como estaba.' }
      else { 'Decide expresamente si deseas guardar el historial. No consta tu decisión anterior.' }
    $guide=@(
      '1. Comprueba que tienes un respaldo privado y verificado de la configuración y las preferencias. Este monitor no comprueba el respaldo.'
      '2. Confirma el perfil, la validez del TOML y que la ausencia del bloque no es intencionada. Si hay dudas, detente.'
      '3. En Configuración > General, desmarca la actividad local y guarda. También se desactivará el historial. Los contadores en memoria se pierden.'
      "4. Vuelve a activar la actividad local. $choice Guarda de nuevo."
      "5. $trust"
    ) -join "`r`n`r`n"
    'La cuota puede seguir funcionando. Comprueba el respaldo antes de recuperar la integración.'
  } elseif ($code -eq 'Absent') {
    'El receptor sigue iniciado, pero falta su bloque. Conserva los cambios y revisa el perfil antes de intervenir.'
  } elseif (!$receiver -and $a.Code -eq 'Occupied') {
    'En el último intento el puerto estaba ocupado. Revisa el conflicto antes de reiniciar el monitor.'
  } elseif (!$receiver) {
    $guide="El bloque se reconoce ahora. Revisa la validez del archivo y el perfil. Si son correctos, vuelve a abrir el monitor. $trust"
    'El archivo actual no acredita que el receptor se haya reiniciado.'
  } elseif ($failed -or ($history -eq $true -and !$writer)) {
    'Comprueba el guardado del historial, los permisos y el espacio disponible.'
  } elseif (!$first) {
    $guide=$trust
    'Si esperabas actividad, revisa los dos avisos de Codex (hooks) en la guía.'
  }

  $file=if ($code -eq 'Absent' -and $enabled -eq $false) { 'Sin bloque, de acuerdo con la preferencia.' }
    else { Get-IntegrationReason $code }
  if ($cut) {
    # El objeto puede desaparecer o figurar cerrado incluso si la baja no terminó.
    # Stopped acredita la parada solicitada y Saved solo el guardado de la preferencia.
    $guide=$null
    if ($settingsCode -eq 'Ok') { $preference+=' en el archivo' }
    $saving=if ($cut.Stopped) { 'Detenido en esta ejecución.' } else { 'Parada sin confirmar.' }
    if ($cut.Loss) { $saving+=' Quedan escrituras sin confirmar.' }
    if ($cut.Full) {
      $event=if ($cut.Stopped) { 'Receptor detenido en esta ejecución.' }
             else { 'Parada sin confirmar. Podrían seguir recibiéndose eventos.' }
      $live=$event
    }
    $next=if (!$cut.Stopped) { 'Vuelve a guardar o sal del Monitor.' }
          else { 'Revisa los ajustes y vuelve a guardar antes de reiniciar el Monitor.' }
    if (!$cut.Saved) { $next+=' Al reiniciar podrían volver a aplicarse las preferencias anteriores.' }
    if ($cut.Full) { $next+=' Revisa el bloque y los dos hooks antes de reiniciar Codex.' }
  }
  $mismatch=($enabled -eq $false -and ($receiver -or $code -eq 'Ok')) -or
    ($enabled -eq $true -and $code -eq 'Absent') -or ($writer -and $history -eq $false)
  $invalid=$code -notin 'Ok','Absent' -or $settingsCode -notin 'Ok','Missing'
  $unknown=$null -eq $enabled -or $null -eq $history -or ($receiver -and !$counts)
  $partial=$counts.Trimmed -or $counts.Dudosa -or $counts.ConDesglose -lt $counts.Finalizadas
  $heading=if ($cut) {
      if ($cut.Stopped) {
        if ($cut.Full) { 'Recepción detenida · preferencias sin guardar' }
        else { 'Historial detenido · preferencias sin guardar' }
      } elseif ($cut.Full) { 'Desactivación sin confirmar' }
      else { 'Parada del historial sin confirmar' }
    }
    elseif ($enabled -eq $true -and !$receiver) { 'El receptor de actividad no está funcionando' }
    elseif ($invalid -or $mismatch -or $failed -or ($history -eq $true -and !$writer) -or
        $s.rateLimitsError -or $s.historyError) { 'Se ha detectado una incidencia' }
    elseif ($unknown -or $incomplete) { 'No se puede confirmar el estado' }
    elseif ($restricted) { 'La última lectura indica restricciones de uso' }
    elseif ($enabled -eq $false) { 'Actividad local desactivada' }
    elseif ($partial) { 'Información de actividad parcial' }
    elseif ($counts.Errores) { 'Hay peticiones con errores' }
    elseif ($pending) { 'Guardado pendiente' }
    elseif (!$first) { 'Pendiente de recibir actividad' }
    elseif ($counts.Pendientes -or !$counts.Finalizadas) { 'Hay peticiones sin cierre confirmado' }
    elseif ($history -eq $false) { 'Historial de actividad desactivado' }
    elseif (!$written) { 'Guardado sin confirmar' }
    else { 'Sin incidencias detectadas' }

  $actions=@(
    if ($script:localCut -or $invalid -or $mismatch -or !$receiver -or $failed -or !$first -or ($history -eq $true -and !$writer)) {
      if ($next) { $next }
    } elseif ($unknown) { 'Revisa las preferencias y vuelve a abrir el diagnóstico.' }
    elseif ($partial -or $counts.Errores) { 'Revisa las filas de Actividad de Codex. Un cierre puede incluir un error o una cancelación.' }
    elseif ($pending) { 'Espera unos segundos y vuelve a abrir el diagnóstico para comprobar el guardado.' }
    elseif ($counts.Pendientes -or ($history -and !$written)) { 'Vuelve a abrir el diagnóstico tras la próxima petición. Si faltan cierres, revisa los hooks.' }
    if ($s.rateLimitsError -or $incomplete) { 'Pulsa «Actualizar cuota ahora». Si el problema continúa, comprueba la sesión de Codex.' }
    if ($restricted) { 'Consulta las restricciones en «Estado de la cuota».' }
    if ($s.historyError) { 'Comprueba los permisos y el espacio disponible para el historial de cuota.' }
  )
  $consent=if ($cut) {
    $target=if ($cut.Full) { 'actividad e historial' } else { 'solo historial' }
    $result=if (!$cut.Saved) { 'Preferencias sin guardar.' }
            elseif ($settingsCode -eq 'Ok') { 'Preferencias guardadas.' }
            else { 'No se pudo confirmar la preferencia actual.' }
    "Baja solicitada ($target) · $result"
  }
  $summary=@(
    "Cuota · $quota"
    "Actividad en este equipo · $event"
    "Historial de actividad · $saving"
    if ($consent) { $consent }
    if ($invalid -or $mismatch) {
      if ($settingsCode -notin 'Ok','Missing') { Get-SettingsReason $settingsCode }
      if ($code -notin 'Ok','Absent' -or $mismatch) { "Configuración · $file" }
    }
    if ($actions.Count) { 'Qué hacer · '+($actions -join ' ') }
    if ($first) {
      if ($written) { 'La escritura se confirma para el historial en conjunto. No se puede atribuir a una petición concreta.' }
      'Solo se cuentan los eventos recibidos en este equipo. Pueden faltar peticiones.'
    }
  ) -join "`r`n`r`n"
  $technical=@(
    if ($settingsCode -eq 'Ok') { "Preferencias · Actividad local $preference." }
    else { "Preferencias · $(Get-SettingsReason $settingsCode) Actividad local $preference." }
    "Último intento de arranque · $last"
    "Archivo actual · $file"
    "Receptor · $live"
    if ($first) { "Primer evento del acumulado $(Format-IntegrationAge $first $now). Los cierres se cuentan aunque falte el inicio o el total de tokens." }
    "Historial de actividad · $saving"
    if ($consent) { $consent }
    "Comprobación parcial de config.toml a las $($now.ToLocalTime().ToString('HH:mm:ss')). No se verifica la carga de los hooks ni la confianza efectiva de Codex."
    'Comprueba PreModelRequest y PostModelRequest en Configuración > Hooks de Codex o con /hooks en la línea de comandos. El Monitor no concede confianza.'
  ) -join "`r`n`r`n"
  [pscustomobject]@{Heading=$heading;Summary=$summary;Technical=$technical;Guide=$guide;ConfigCode=$code;SettingsCode=$settingsCode;When=$now}
}

function New-IntegrationWindow {
  $colors=Get-ThemeColors (Get-MonitorTheme $script:preferences.theme)
  $form=[Pizarra.ComprobacionLocal]::new($colors.background,$colors.surface,$colors.ink)
  $form.Add_Shown({
    try { $this.Tag=Get-LocalConfigPath } catch { $this.Tag='' }
    $done=[Action[Windows.Forms.Control,Pizarra.LecturaLocal,Pizarra.LecturaLocal]]{
      param($window,$config,$settings)
      if ($window.IsDisposed -or $window -ne $script:integrationWindow) { return }
      try {
        $window.Tag=Get-IntegrationView $config $settings $window.Tag
        $window.Presentar($window.Tag.Heading,$window.Tag.Summary,$window.Tag.Technical,$window.Tag.Guide)
      } catch {
        $window.Tag=$null
        $window.Presentar('No se puede confirmar el estado','No se pudo completar la comprobación. Revisa los archivos manualmente.',$null,$null)
      }
    }
    try { $null=[Pizarra.LecturaLocal]::LeerParaVista($this,$this.Tag,(Get-SettingsPath),$done) }
    catch {
      $this.Tag=$null
      $this.Presentar('No se puede confirmar el estado','No se pudo iniciar la comprobación. Revisa los archivos manualmente.',$null,$null)
    }
  })
  $form
}

function Show-IntegrationCheck($Owner=$null) {
  if ($script:integrationWindow) { $script:integrationWindow.Activate(); return }
  $form=$null
  try {
    $form=New-IntegrationWindow
    $script:integrationWindow=$form
    if ($Owner) { $null=$form.ShowDialog($Owner) } else { $null=$form.ShowDialog() }
  } catch {
    $null=[Windows.Forms.MessageBox]::Show('No se pudo abrir el diagnóstico del Monitor.','Codex Monitor','OK','Warning')
  } finally {
    $script:integrationWindow=$null
    if ($form) { $form.Dispose() }
  }
}
