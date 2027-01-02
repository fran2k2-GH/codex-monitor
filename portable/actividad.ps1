# Estado de la cuota y la vista previa usan la última lectura validada, sin consultas adicionales.
function Get-ViewTheme { if ($script:preferences.theme -eq 'dark') { 2 } elseif ($script:preferences.theme -eq 'light') { 1 } else { 0 } }

function Get-CreditLabel($credits) {
  if ($credits.unlimited) { 'Sin límite' }
  elseif ($null -ne $credits.balance) { $credits.balance }
  elseif ($credits.hasCredits) { 'Disponibles' }
  elseif ($credits.hasCredits -is [bool]) { 'Sin créditos' }
  elseif ($credits) { 'Saldo sin confirmar' }
}

function Get-VisibleLimits($Options,[switch]$All) {
  $s=$script:state
  if ($Options.showFiveHour -and $s.fiveHour) { @{name='5 horas';item=$s.fiveHour} }
  if ($Options.showWeekly -and $s.weekly) { @{name='Semana';item=$s.weekly} }
  if ($Options.showOther) {
    foreach ($limit in $s.otherRateLimits) {
      $label=if ($limit.duration) { Format-HistoryDuration $limit.duration } else { 'Sin duración' }
      @{name=$label;item=$limit}
    }
  }
  if ($Options.showReserve -and $s.gptReserve) { @{name='Reserva GPT';item=$s.gptReserve;reserve=$true} }
  if ($All) {
    foreach ($row in $s.additional) {
      if (($row.reserve -and !$Options.showReserve) -or (!$row.reserve -and !$Options.showOther)) { continue }
      $duration=if ($row.limit.duration) { Format-HistoryDuration $row.limit.duration } else { 'Sin duración' }
      @{name="$($row.label) · $duration";item=$row.limit;reserve=$row.reserve;extra=$true}
    }
  }
}

function Get-CapacityView($Options=$script:preferences) {
  $s=$script:state
  $m=[Pizarra.Capacidad]::new()
  if ($s.lastSuccessfulRateLimitsUpdate) {
    $age=[Math]::Floor(([datetime]::UtcNow-$s.lastSuccessfulRateLimitsUpdate.ToUniversalTime()).TotalMinutes)
    $m.Edad=if ($age -lt 0) { 'Hora por confirmar' } elseif (!$age) { 'Hace menos de un minuto' } else { "Hace $age min" }
  }
  $m.Vigente=!(Is-Stale) -and !$s.rateLimitsError
  if (!$m.Vigente) {
    $m.Estado=if ($s.rateLimitsError) { $s.rateLimitsError } elseif ($s.lastSuccessfulRateLimitsUpdate) { 'Datos desactualizados' } else { 'Esperando datos…' }
    return $m
  }
  $m.Cuenta=if ($s.badge.label) { $s.badge.label } else { 'Cuenta sin identificar' }
  $m.Plan=$s.plan
  $m.Hora=$s.lastSuccessfulRateLimitsUpdate.ToLocalTime().ToString('HH:mm')
  $m.MostrarHora=$Options.showTime
  $m.Restricciones=@($s.restrictions | Where-Object { $_ })
  if ($Options.showCredits) { $m.Saldo=Get-CreditLabel $s.credits }
  $m.Restringida=$s.restricted
  $m.Motivo=$s.reason
  $m.Parcial=$s.partial
  $m.Estado=if ($s.restricted) { 'Uso restringido' } elseif (!$s.hasLimits -and !$s.gptReserve -and !$s.additional.Count) { 'Sin límites disponibles' }
    elseif ($s.partial) { 'Lectura parcial' } elseif (Test-PendingRenewal) { 'Reinicio por confirmar' }
    elseif ($Options.showTime) { "Actualizado · $($m.Hora)" } else { 'Actualizado' }
  foreach ($row in Get-VisibleLimits $Options -All) {
    $limit=$row.item
    $v=[Pizarra.Ventana]::new()
    $v.Nombre=$row.name
    if ($row.reserve) { $v.Duracion=Format-HistoryDuration $limit.duration }
    $v.Reserva=[bool]$row.reserve
    $v.Extra=[bool]$row.extra
    if ($Options.showAutomatic) { $v.Renovacion=Get-ResetText $limit.reset }
    $v.Queda=Get-Remaining $limit
    $m.Ventanas.Add($v)
  }
  $r=$s.resetCredits
  if ($r) {
    $first=$r.credits | Sort-Object expiresAt | Select-Object -First 1
    $date=if ($first) { To-LocalTime $first.expiresAt }
    if ($m.Restringida -or $r.expired -or $r.invalidDates -or ($date -and $date -le [DateTimeOffset]::Now)) {
      $m.Reinicios='Disponibilidad por confirmar'
      $m.Caducidad="Último recuento · $($r.availableCount)"
    } else {
      $m.Reinicios=if ($r.availableCount -eq 1) {'1 reinicio disponible'} else {"$($r.availableCount) reinicios disponibles"}
      if ($date) {
        $prefix=if ($r.credits.Count -lt $r.availableCount) {'Vencimiento parcial'} else {'Próximo vencimiento'}
        $m.Caducidad="$prefix · "+$date.ToString('dd/MM/yyyy HH:mm')
        $m.OtrosVencimientos=@($r.credits | Sort-Object expiresAt | Select-Object -Skip 1 | ForEach-Object { (To-LocalTime $_.expiresAt).ToString('dd/MM/yyyy HH:mm') })
      }
    }
  }
  $m
}

function Update-DetailView {
  $f=$script:detailsForm
  if (!$f -or $f.IsDisposed) { return }
  $f.Tema=Get-ViewTheme
  $f.Datos=Get-CapacityView
  $f.MostrarReinicios=$script:preferences.detailResets
  $f.MostrarMotivo=$script:preferences.showReasons
  $f.Pedir()
}
function Show-Details {
  if (!$script:detailsForm -or $script:detailsForm.IsDisposed) {
    $script:detailsForm=[Pizarra.Detalles]::new((Get-ViewTheme))
    $script:detailsForm.Add_FormClosed({ $script:detailsForm=$null; Sync-ViewClock })
    Update-DetailView
    $script:detailsForm.Show()
    Sync-ViewClock
  }
  if ($script:detailsForm.WindowState -eq 'Minimized') { $script:detailsForm.WindowState='Normal' }
  $script:detailsForm.Activate()
}
function Sync-ViewClock {
  if ($script:closing) { return }
  $script:displayClock.Enabled=[bool]($script:menu.Visible -or $script:detailsForm -or $script:activityForm -or $script:settingsForm)
}

function Test-ActivityAllowed {
  $script:preferences.showActivity -and $script:preferences.allowActivity -and
    $script:state.binding -and !$script:state.rateLimitsError -and !(Is-Stale)
}
function Clear-Activity {
  $script:activityCache=$null
  $script:activityQueued=$null
  $script:checkCache=$false
  if ($script:activityCancel) { $script:activityCancel.Cancel() }
  if ($script:cacheTimer) { $script:cacheTimer.Stop() }
}
function Set-ActivityMessage($Title,$Info,[bool]$Enable=$false) {
  if ($script:activityForm -and !$script:activityForm.IsDisposed) {
    $script:activityForm.Mostrar($null,$Title,$Info,$Enable)
  }
}
function Sync-Activity {
  if ($script:closing) { return }
  $f=$script:activityForm
  if ($f -and !$f.IsDisposed) {
    if (!$script:preferences.showActivity) { $f.Close(); $f=$null }
    elseif ($f.Tema -ne (Get-ViewTheme)) { $f.Tema=Get-ViewTheme; $f.Pedir() }
  }
  if (!(Test-ActivityAllowed)) {
    Clear-Activity
    if (!$script:preferences.allowActivity) {
      Set-ActivityMessage 'Consulta desactivada' 'En Configuración → General, activa «Permitir consultar las estadísticas de la cuenta». Esta consulta es independiente de la actividad local.'
    } else {
      Set-ActivityMessage 'Sesión sin confirmar' 'Usa «Actualizar cuota ahora» en el menú antes de consultar las estadísticas de la cuenta.'
    }
  } elseif (!$script:activityCache -and $f -and !$f.PuedeLeer -and !$script:activityPending -and !$script:activityQueued -and !$script:updating) {
    Set-ActivityMessage 'Consulta disponible' 'Pulsa Actualizar para consultar la actividad de la cuenta.' $true
  } elseif ($script:activityCache -and ($script:activityCache.key -cne $script:state.binding -or
      [Environment]::TickCount64 -ge $script:activityCache.expires -or $script:activityCache.data.Consulta.Date -ne [datetime]::Today)) {
    Clear-Activity
    Set-ActivityMessage 'Lectura caducada' 'Pulsa Actualizar para consultar la cuenta actual.' $true
  }
}

function Show-Activity {
  if (!$script:preferences.showActivity) { return }
  if ($script:activityForm -and !$script:activityForm.IsDisposed) {
    Sync-Activity
    if ($script:activityCache -and !$script:activityPending -and !$script:activityQueued) { Request-Activity -CheckCache }
    if ($script:activityForm.WindowState -eq 'Minimized') { $script:activityForm.WindowState='Normal' }
    $script:activityForm.Activate()
    return
  }
  $f=$script:activityForm=[Pizarra.Actividad]::new((Get-ViewTheme))
  $f.Add_Solicitar({ Request-Activity })
  $f.Add_Configurar({ Show-Settings })
  $f.Add_FormClosed({
    $script:activityForm=$null
    $script:activityQueued=$null
    if ($script:activityCancel) { $script:activityCancel.Cancel() }
    Sync-ViewClock
  })
  Sync-Activity
  if (Test-ActivityAllowed) {
    Request-Activity -CheckCache:([bool]$script:activityCache)
  }
  $f.Show()
  Sync-ViewClock
}

function Request-Activity([switch]$CheckCache) {
  if (!(Test-ActivityAllowed) -or !$script:activityForm -or $script:closing) { Sync-Activity; return }
  if ($script:activityQueued -or ($script:activityCancel -and !$script:activityCancel.IsCancellationRequested)) { return }
  $script:activityQueued=$script:state.binding
  $script:checkCache=[bool]$CheckCache
  if (!$CheckCache) {
    $script:activityCache=$null
    $script:cacheTimer.Stop()
  }
  Set-ActivityMessage 'Esperando al monitor…' 'La lectura habitual de capacidad tiene prioridad.'
  Start-QueuedActivity
}

function Start-QueuedActivity {
  if (!$script:activityQueued -or $script:updating -or $script:activityPending -or $script:closing) { return }
  if (!$script:activityForm -or !(Test-ActivityAllowed) -or $script:activityQueued -cne $script:state.binding) {
    Clear-Activity
    Set-ActivityMessage 'La sesión ha cambiado' 'Solicita una lectura para la cuenta actual.' (Test-ActivityAllowed)
    return
  }
  $budget=if ($script:checkCache) { 4000 } else { 20000 }
  if ($script:timer.Enabled -and $script:nextLimits -and $script:nextLimits-[Environment]::TickCount64 -lt $budget) { return }
  $script:activityKey=$script:activityQueued
  $script:activityQueued=$null
  $script:activityCancel=[Threading.CancellationTokenSource]::new()
  $script:activityCancel.CancelAfter(19000)
  $checking=$script:checkCache
  $script:checkCache=$false
  if ($checking) { Set-ActivityMessage 'Confirmando la cuenta…' 'Se comprueba la sesión antes de mostrar la lectura guardada en memoria.' }
  else { Set-ActivityMessage 'Consultando actividad…' 'Se está solicitando el resumen y las fechas disponibles.' }
  $w=$script:worker
  $w.Commands.Clear()
  $w.Streams.Error.Clear()
  $null=$w.AddScript({
    try {
      if ($args[2]) {
        if ($script:server -and !$script:server.HasExited -and (Test-ActivityBinding $args[0] $args[1])) { 'verified' }
        else { 'identity' }
      } else { Read-MonitorActivity $args[0] $args[1] }
    } catch { if ($_.Exception.Message -like '*Tiempo de espera*') { 'timeout' } else { 'error' } }
  }.ToString()).AddArgument($script:activityKey).AddArgument($script:activityCancel.Token).AddArgument($checking)
  $script:activityPending=$w.BeginInvoke()
  $script:poll.Start()
}

function Complete-Activity {
  if (!$script:activityPending.IsCompleted) { return }
  $script:poll.Stop()
  try {
    $reply=$script:worker.EndInvoke($script:activityPending)
    $valid= !$script:activityCancel.IsCancellationRequested -and (Test-ActivityAllowed) -and $script:activityKey -ceq $script:state.binding
    if ($script:activityForm -and $valid) {
      if (!$script:worker.HadErrors -and $reply.Count -eq 1 -and $reply[0] -is [Pizarra.Perfil]) {
        $script:activityCache=@{key=$script:activityKey;data=$reply[0];expires=[Environment]::TickCount64+1800000}
        $script:cacheTimer.Start()
        $script:activityForm.Mostrar($reply[0],'','',$true)
      } elseif (!$script:worker.HadErrors -and $reply.Count -eq 1 -and $reply[0] -eq 'verified') {
        Sync-Activity
        if ($script:activityCache) { $script:activityForm.Mostrar($script:activityCache.data,'','',$true) }
      } else {
        Clear-Activity
        $code=if ($reply.Count -eq 1) { $reply[0] }
        switch ($code) {
          'identity' {
            Set-RateLimits @{result=@{}}
            $script:state.lastSuccessfulRateLimitsUpdate=$null
            $script:state.rateLimitsError='Sesión sin confirmar'
            Refresh-Ui
          }
          'unsupported' { Set-ActivityMessage 'Función no compatible' 'Esta versión de Codex no ofrece la consulta de actividad.' $true }
          'denied' { Set-ActivityMessage 'Acceso no disponible' 'Esta cuenta no puede consultar las estadísticas.' $true }
          'empty' { Set-ActivityMessage 'Sin datos de actividad' 'El servicio no facilitó datos de actividad.' $true }
          'invalid' { Set-ActivityMessage 'Datos no válidos' 'No se ha podido validar la respuesta de actividad.' $true }
          'timeout' { Set-ActivityMessage 'Tiempo de espera agotado' 'Puedes volver a intentarlo más tarde.' $true }
          default { Set-ActivityMessage 'Error de comunicación' 'No se ha podido consultar la actividad. Inténtalo más tarde.' $true }
        }
      }
    } elseif ($script:activityForm -and !$script:activityQueued -and (Test-ActivityAllowed)) {
      Set-ActivityMessage 'Consulta interrumpida' 'Pulsa Actualizar para volver a consultar la cuenta actual.' $true
    }
  } catch {
    Set-ActivityMessage 'Actividad no disponible' 'No se ha podido completar la lectura.' (Test-ActivityAllowed)
  } finally {
    $script:activityPending=$null
    $script:activityCancel.Dispose()
    $script:activityCancel=$null
    $script:activityKey=$null
  }
  if ($script:limitsQueued) {
    $kind=$script:limitsQueued
    $script:limitsQueued=$null
    Invoke-Update $kind
  } else { Start-QueuedActivity }
}
