[CmdletBinding()]
param()

#requires -Version 7.0

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$null = [Windows.Forms.Application]::SetHighDpiMode([Windows.Forms.HighDpiMode]::PerMonitorV2)
[Windows.Forms.Application]::EnableVisualStyles()
$references = @(
  [ComponentModel.Component].Assembly.Location
  [Drawing.Color].Assembly.Location
  [Drawing.Graphics].Assembly.Location
  [Windows.Forms.Padding].Assembly.Location
  [Windows.Forms.ProfessionalColorTable].Assembly.Location
  (Get-ChildItem -LiteralPath $PSHOME -Filter 'System.Private.Windows*.dll').FullName
) | Where-Object { $_ } | Select-Object -Unique
# Una compilación local para todas las vistas. Evita mantener varios contextos de compilación.
$viewFiles = 'Controles.cs','MonitorTray.cs','Estilo.cs','Actividad.cs','Ayudas.cs','Detalles.cs','LecturaLocal.cs','ComprobacionLocal.cs' | ForEach-Object {Join-Path $PSScriptRoot $_}
Add-Type -ReferencedAssemblies ($references + @([Microsoft.Win32.Registry].Assembly.Location,'System.Runtime.InteropServices','System.Linq','System.Collections','System.ObjectModel','System.IO.FileSystem.DriveInfo','System.Memory','System.Text.Encoding.Extensions')) -Path $viewFiles

$script:closing = $false
$script:updating = $false
$script:icons = @{}
$script:alertState = @{}

$script:staleAfter = [TimeSpan]::FromMinutes(5)
$script:state = [ordered]@{
  fiveHour=$null; weekly=$null; gptReserve=$null; otherRateLimits=@(); credits=$null; resetCredits=$null
  lastSuccessfulRateLimitsUpdate=$null; rateLimitsError=$null; historyError=$false
  partial=$false; mainPartial=$false; restricted=$false; hasLimits=$false
}

. (Join-Path $PSScriptRoot 'startup.ps1')
. (Join-Path $PSScriptRoot 'settings.ps1')
. (Join-Path $PSScriptRoot 'updates.ps1')
. (Join-Path $PSScriptRoot 'actividad.ps1')
. (Join-Path $PSScriptRoot 'integracion.ps1')
. (Join-Path $PSScriptRoot 'local.ps1')
. (Join-Path $PSScriptRoot 'diagnostico.ps1')
. (Join-Path $PSScriptRoot 'historial-local.ps1')

function To-LocalTime($unix) {
  if (($unix -isnot [long] -and $unix -isnot [int]) -or $unix -le 0 -or $unix -gt 253402300799) { return }
  [DateTimeOffset]::FromUnixTimeSeconds($unix).ToLocalTime()
}
function Test-QuotaObject($Value) {
  $Value -is [Collections.IDictionary] -or $Value -is [Management.Automation.PSCustomObject]
}
function Test-ResetCount($Value) {
  ($Value -is [int] -or $Value -is [long]) -and $Value -ge 0 -and $Value -le [int]::MaxValue
}
function New-Limit($bucket, $slot) {
  if (!(Test-QuotaObject $bucket)) { return }
  $used = $bucket.usedPercent
  if ($used -isnot [int] -and $used -isnot [long] -and $used -isnot [double]) { return }
  if (-not [double]::IsFinite($used) -or $used -lt 0 -or $used -gt 100) { return }
  $duration = $bucket.windowDurationMins
  if (($duration -isnot [int] -and $duration -isnot [long]) -or $duration -le 0 -or $duration -gt [int]::MaxValue) { $duration = $null }
  $reset = To-LocalTime $bucket.resetsAt
  if ($null -ne $bucket.resetsAt -and $null -eq $reset) { return }
  [pscustomobject]@{ used=$used; reset=$reset; duration=$duration; slot=$slot }
}
function Get-ConfirmedPlan($badge,$group) {
  if (!$badge.key -or $badge.plan -isnot [string] -or $group.planType -isnot [string] -or
      $badge.plan -cne $group.planType) { return }
  # Solo etiquetas conocidas. No convertir una familia de plan en un nivel de consumo.
  switch -CaseSensitive ($badge.plan) {
    'plus' { 'Plus' }
    'pro' { 'Pro' }
    'prolite' { 'Pro' }
    'business' { 'Business' }
    'free' { 'Free' }
    'go' { 'Go' }
    # El nombre comercial cambió. Los códigos de cuenta y consumo se cotejan antes de traducirlos.
    'team' { 'Business' }
    'enterprise' { 'Enterprise' }
    'edu' { 'Edu' }
  }
}
function Get-RestrictionReason($result,$group) {
  $code = $group.rateLimitReachedType
  $spend = $group.spendControlReached -is [bool] -and $group.spendControlReached
  $allowed = $result.ordinaryUsageAllowed
  if ($code -is [string] -and ![string]::IsNullOrWhiteSpace($code)) {
    if ($allowed -is [bool] -and $allowed) { return 'Motivo sin confirmar' }
    switch -CaseSensitive ($code) {
      'rate_limit_reached' { return 'Límite de uso alcanzado' }
      'workspace_owner_credits_depleted' { return 'Créditos del espacio agotados' }
      'workspace_member_credits_depleted' { return 'Créditos individuales agotados' }
      'workspace_owner_usage_limit_reached' { return 'Límite de uso de la organización alcanzado' }
      'workspace_member_usage_limit_reached' { return 'Límite individual del espacio alcanzado' }
      default { return 'Motivo sin confirmar' }
    }
  }
  if ($spend) { return 'Límite de gasto alcanzado' }
  if ($allowed -is [bool] -and !$allowed) { return 'Uso incluido restringido sin motivo específico' }
}
function Set-RateLimits($response) {
  $result = $response.result
  $map = $result.rateLimitsByLimitId
  $direct = $null -ne $map.codex
  $group = $reserve = $null
  $additional=@()
  $restrictions=@()
  $extraPartial=$false
  $aliases=$index=0
  $reserveConflict=$false
  $entries=if ($map -is [Collections.IDictionary]) { $map.GetEnumerator() } else { $map.PSObject.Properties }
  foreach ($entry in $entries) {
    $bucket=$entry.Value
    if ($null -eq $bucket) { continue }
    if (!(Test-QuotaObject $bucket)) { $extraPartial=$true; continue }
    $id=$bucket.limitId
    $name=$bucket.limitName
    if (($null -ne $id -and $id -isnot [string]) -or ($null -ne $name -and $name -isnot [string])) {
      $extraPartial=$true
      continue
    }
    # La clave principal tiene prioridad. No atribuir una ventana a dos grupos,
    # ni elegir un alias por el orden en que llegaron los campos.
    $kind=if ($id) { $id } elseif ($entry.Name -in 'codex','gpt-reserve') { $entry.Name } else { $name }
    if (($entry.Name -in 'codex','gpt-reserve' -and $kind -ne $entry.Name) -or
        ($name -in 'codex','gpt-reserve' -and $kind -ne $name)) {
      $extraPartial=$true
      continue
    }
    if ($kind -eq 'codex') {
      if ($entry.Name -eq 'codex') { $group=$bucket }
      elseif ($direct) { $extraPartial=$true }
      else {
        $aliases++
        $group=if ($aliases -eq 1) { $bucket }
      }
      continue
    }
    $isReserve=$kind -eq 'gpt-reserve'
    # Los nombres de grupos desconocidos no se muestran.
    $label=if ($isReserve) { 'Reserva GPT' } else { $index++; "Grupo adicional $index" }
    $reason=Get-RestrictionReason $null $bucket
    if ($reason) { $restrictions+="$label · $reason" }
    foreach ($slot in 'primary','secondary') {
      if ($null -eq $bucket.$slot) { continue }
      $extra=New-Limit $bucket.$slot $slot
      if (!$extra) { $extraPartial=$true; continue }
      if ($null -ne $bucket.$slot.windowDurationMins -and $null -eq $extra.duration) { $extraPartial=$true }
      if ($isReserve -and $slot -eq 'primary') {
        if ($reserveConflict) { continue }
        if (!$reserve) { $reserve=$extra; continue }
        # Conservar solo duplicados equivalentes, sin elegir por orden de llegada.
        $extraPartial=$true
        if ([double]$reserve.used -ne [double]$extra.used -or
            $reserve.duration -ne $extra.duration -or $reserve.reset -ne $extra.reset) {
          $reserveConflict=$true
          $reserve=$null
        }
      } else { $additional+=@{limit=$extra;label=$label;reserve=$isReserve} }
    }
  }
  if (!$direct -and !$aliases) {
    $group=$result.rateLimits
    if ($null -ne $group -and (!(Test-QuotaObject $group) -or
        ($null -ne $group.limitId -and $group.limitId -isnot [string]) -or
        ($null -ne $group.limitName -and $group.limitName -isnot [string]) -or
        ($group.limitId -and $group.limitId -ne 'codex') -or $group.limitName -eq 'gpt-reserve' -or
        (!$group.limitId -and $group.limitName -and $group.limitName -ne 'codex'))) {
      $group=$null
      $extraPartial=$true
    }
  }
  $limits = @{}
  $others = @()
  $partial = $aliases -gt 1
  foreach ($slot in 'primary','secondary') {
    if ($null -eq $group.$slot) { continue }
    $limit = New-Limit $group.$slot $slot
    if (-not $limit) { $partial = $true; continue }
    if ($null -ne $group.$slot.windowDurationMins -and $null -eq $limit.duration) { $partial=$true }
    $kind = switch ($limit.duration) { 300 {'fiveHour'} 10080 {'weekly'} default {'other'} }
    if ($kind -eq 'other') { $others += $limit; continue }
    if ($limits.ContainsKey($kind)) { $partial = $true; $limits[$kind] = $null }
    else { $limits[$kind] = $limit }
  }
  # Solo aceptar los valores escalares que se muestran o persisten.
  $credits = [ordered]@{}
  if (Test-QuotaObject $group.credits) {
    $balance = $group.credits.balance
    if (($balance -is [string] -or $balance -is [long] -or $balance -is [double] -or $balance -is [int]) -and [string]$balance -cmatch '\A-?[0-9]{1,14}(?:\.[0-9]{1,8})?\z') {
      $credits.balance = [string]$balance
    } elseif ($null -ne $balance) { $extraPartial=$true }
    foreach ($key in 'unlimited','hasCredits') {
      if ($group.credits.$key -is [bool]) { $credits[$key] = $group.credits.$key }
      elseif ($null -ne $group.credits.$key) { $extraPartial=$true }
    }
  } elseif ($null -ne $group.credits) { $extraPartial=$true }
  $resets = $null
  $count = $result.rateLimitResetCredits.availableCount
  if ($null -ne $result.rateLimitResetCredits -and !(Test-QuotaObject $result.rateLimitResetCredits)) {
    $extraPartial=$true
  } elseif (Test-ResetCount $count) {
    $dates = @()
    $expired = $false
    $seen = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $now = [DateTimeOffset]::Now
    $details = $result.rateLimitResetCredits.credits
    $invalidDates = $null -ne $details -and $details -isnot [array]
    if ($details -is [array]) {
      foreach ($detail in $details) {
        if (!(Test-QuotaObject $detail) -or $detail.status -isnot [string]) { $invalidDates=$true; continue }
        if ($detail.status -cne 'available') { continue }
        if ($count -eq 0) { $invalidDates=$true; continue }
        $date = To-LocalTime $detail.expiresAt
        if ($null -ne $detail.expiresAt -and !$date) { $invalidDates=$true; continue }
        if ($date -and $date -le $now) { $expired=$true }
        # Dos vencimientos para el mismo reinicio no se resuelven por orden de llegada.
        if ($detail.id -is [string] -and $detail.id) {
          if ($seen.ContainsKey($detail.id)) {
            if (![object]::Equals($seen[$detail.id], $date)) { $invalidDates=$true }
            continue
          }
          $seen[$detail.id]=$date
        }
        if ($date -and $date -gt $now) {
          $dates += [pscustomobject]@{expiresAt=$detail.expiresAt}
        }
      }
    }
    if ($dates.Count -gt $count) { $invalidDates=$true }
    if ($invalidDates) { $dates=@(); $extraPartial=$true }
    $resets = [pscustomobject]@{availableCount=$count;credits=$dates;expired=$expired;invalidDates=$invalidDates}
  } elseif ($null -ne $count) { $extraPartial=$true }
  if (-not $response.badge.key -or $script:state.badge.key -cne $response.badge.key) {
    $script:alertState.Clear()
  }
  if ($script:state.binding -cne $response.binding) {
    # Dos usuarios distintos pueden compartir el identificador de un mismo espacio.
    $script:alertState.Clear()
    Clear-Activity
    Set-ActivityMessage 'La sesión ha cambiado' 'Pulsa Actualizar para consultar la cuenta actual.' ([bool]$response.binding -and $script:preferences.allowActivity)
  }
  $script:state.binding = $response.binding
  $script:state.badge = $response.badge
  $script:state.plan = Get-ConfirmedPlan $response.badge $group
  # El nombre mostrado puede agrupar códigos de plan diferentes.
  $script:state.limitPlan = if ($group.planType -is [string]) { $group.planType }
  # Una entrada inválida de igual duración también vuelve ambigua la referencia.
  $first=$group.primary.windowDurationMins
  $second=$group.secondary.windowDurationMins
  $script:state.ambiguousDuration = if ($partial -and ($first -is [int] -or $first -is [long]) -and
      ($second -is [int] -or $second -is [long]) -and $first -eq $second) { $first }
  $script:state.fiveHour = $limits.fiveHour
  $script:state.weekly = $limits.weekly
  $script:state.gptReserve = $reserve
  $script:state.otherRateLimits = $others
  $script:state.additional=$additional
  $script:state.restrictions=$restrictions
  $script:state.credits = if ($credits.Count) { [pscustomobject]$credits }
  $script:state.resetCredits = $resets
  # Un dato adicional incompleto no cambia la modalidad semanal ni sus umbrales.
  $script:state.mainPartial = $partial
  $script:state.partial = $partial -or $extraPartial
  $script:state.reason = Get-RestrictionReason $result $group
  $script:state.restricted = [bool]$script:state.reason
  $script:state.hasLimits = [bool]($limits.fiveHour -or $limits.weekly -or $others.Count)
}
function Get-Remaining($limit) {
  if ($null -eq $limit.used -or ($limit.reset -and $limit.reset -le [DateTimeOffset]::Now)) { return }
  return [Math]::Round(100.0 - $limit.used, 8)
}

function Test-PendingRenewal {
  $s=$script:state
  foreach ($limit in (@($s.fiveHour,$s.weekly,$s.gptReserve)+$s.otherRateLimits+$s.additional.limit)) {
    if ($limit -and $null -eq (Get-Remaining $limit)) { return $true }
  }
  return $false
}

function Get-ColorName($limit) {
  $remaining=Get-Remaining $limit; if($null -eq $remaining){return 'gray'}
  if($remaining -gt 50){return 'green'}; if($remaining -gt 20){return 'yellow'}; 'red'
}
function Test-WeeklyOnlyIcon {
  $s = $script:state
  $s.weekly -and !$s.fiveHour -and !$s.mainPartial
}
function Test-AlertTransition($kind, $previous, $current) {
  if($null -eq $previous -or $current -notin @('green','yellow','red')){return $false}
  if ($kind -eq 'weekly') {
    $single = Test-WeeklyOnlyIcon
    if ($current -eq 'yellow' -and $previous -eq 'green') {
      if ($single) { return $script:preferences.weeklyYellow }
      return $script:preferences.weeklyYellowWithFiveHour
    }
    if ($current -eq 'red' -and $previous -in 'green','yellow') {
      if ($single) { return $script:preferences.weeklyRed }
      return $script:preferences.weeklyRedWithFiveHour
    }
    return $false
  }
  if ($current -eq 'yellow' -and $previous -eq 'green') { return $script:preferences.fiveHourYellow }
  return $script:preferences.fiveHourRed -and $previous -in 'green','yellow' -and $current -eq 'red'
}
function Get-HistoryLimitRecord($current, $previous) {
  $remaining=Get-Remaining $current; if($null -eq $remaining){return $null}
  $record=[ordered]@{}
  if($null -ne $previous -and $null -ne (Get-Remaining $previous)){$record.previousRemainingPercent=Get-Remaining $previous;$record.previousLevel=Get-ColorName $previous}
  $record.remainingPercent=$remaining; if($null -ne $current.used){$record.usedPercent=$current.used}; $record.level=Get-ColorName $current
  if($null -ne $current.reset){$record.resetAt=$current.reset.ToUniversalTime().ToString('o')}; if($null -ne $current.duration){$record.durationMinutes=$current.duration}; if($null -ne $current.slot){$record.slot=[string]$current.slot}
  [pscustomobject]$record
}
function Get-HistoryReserveRecord($limit) {
  $remaining=Get-Remaining $limit; if($null -eq $remaining){return $null}; $record=[ordered]@{remainingPercent=$remaining}
  if($null -ne $limit.used){$record.usedPercent=$limit.used}; if($null -ne $limit.reset){$record.resetAt=$limit.reset.ToUniversalTime().ToString('o')}; if($null -ne $limit.duration){$record.durationMinutes=$limit.duration}; [pscustomobject]$record
}
function Get-HistoryCreditsRecord($credits, $resetCredits) {
  # El historial no distingue un cero confirmado de uno contradictorio.
  if ($resetCredits.invalidDates -and $resetCredits.availableCount -eq 0) { $resetCredits=$null }
  if($null -eq $credits -and $null -eq $resetCredits){return $null}; $record=[ordered]@{}
  if($null -ne $credits){foreach($name in @('balance','hasCredits','unlimited')){if($null -ne $credits.PSObject.Properties[$name] -and $null -ne $credits.$name){$record[$name]=$credits.$name}}}
  if($null -ne $resetCredits){$reset=[ordered]@{};if($null -ne $resetCredits.PSObject.Properties['availableCount'] -and $null -ne $resetCredits.availableCount){$reset.availableCount=$resetCredits.availableCount};if($reset.Count){$record.resetCredits=[pscustomobject]$reset};$expirations=@($resetCredits.credits|ForEach-Object{if($null -ne $_.expiresAt){To-LocalTime $_.expiresAt}}|Where-Object{$_}|Sort-Object);if($expirations.Count){$record.expiration=$expirations[0].ToUniversalTime().ToString('o')}}
  if($record.Count -eq 0){return $null}; [pscustomobject]$record
}
function New-UsageHistoryEvent($eventType, $changedLimits, $updateSource, $fiveHour, $previousFiveHour, $weekly, $previousWeekly) {
  $event=[ordered]@{schemaVersion=1;observedAt=[DateTime]::UtcNow.ToString('o');updateSource=$updateSource;eventType=$eventType;changedLimits=@($changedLimits)}
  $fiveRecord=Get-HistoryLimitRecord $fiveHour $previousFiveHour; if($null -ne $fiveRecord){$event.fiveHour=$fiveRecord};$weeklyRecord=Get-HistoryLimitRecord $weekly $previousWeekly;if($null -ne $weeklyRecord){$event.weekly=$weeklyRecord}
  $reserveRecord=Get-HistoryReserveRecord $script:state.gptReserve;if($null -ne $reserveRecord){$event.gptReserve=$reserveRecord};$creditsRecord=Get-HistoryCreditsRecord $script:state.credits $script:state.resetCredits;if($null -ne $creditsRecord){$event.credits=$creditsRecord}; [pscustomobject]$event
}
function Get-UsageHistoryPath {
  $local=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData); if([string]::IsNullOrWhiteSpace($local)){return $null}; Join-Path (Join-Path $local 'CodexMonitor') 'logs\usage-history.jsonl'
}
function Test-UsageHistoryExists($path) {
  if([string]::IsNullOrWhiteSpace($path)){return $false}; try { Test-Path -LiteralPath $path -PathType Leaf -ErrorAction Stop } catch { $false }
}
function Get-HistoryProperty($Object, [string]$Name) {
  if($null -eq $Object){return $null}; $property=$Object.PSObject.Properties[$Name]; if($null -eq $property){return $null}; $property.Value
}
function Format-HistoryPercent($Value) {
  if($null -eq $Value){return $null}; try{$number=[double]$Value}catch{return $null}; if([double]::IsNaN($number) -or [double]::IsInfinity($number)){return $null}; if([Math]::Truncate($number) -eq $number){return ('{0:0}%' -f $number)}; '{0:0.##}%' -f $number
}
function Format-HistoryDate($Value, [bool]$WithSeconds=$true) {
  if($null -eq $Value){return $null}; try{if($Value -is [DateTimeOffset]){$date=$Value.ToLocalTime()}elseif($Value -is [DateTime]){if($Value.Kind -eq [DateTimeKind]::Utc){$date=[DateTimeOffset]::new($Value,[TimeSpan]::Zero).ToLocalTime()}else{$date=[DateTimeOffset]::new($Value).ToLocalTime()}}else{$date=[DateTimeOffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime()};$format=if($WithSeconds){'dd/MM/yyyy HH:mm:ss'}else{'dd/MM/yyyy HH:mm'};$date.ToString($format,[Globalization.CultureInfo]::CurrentCulture)}catch{$null}
}
function Get-HistoryEventLabel($Value) {
  $labels=@{baseline='Inicio';percentage_change='Cambio';reset_or_increase='Aumento';window_change='Cambio de ventana'};$key=[string]$Value; if($labels.ContainsKey($key)){return $labels[$key]}; if([string]::IsNullOrWhiteSpace($key)){return 'Evento'}; $key
}
function Get-HistoryOriginLabel($Value) {
  $labels=@{automatic='automático';manual='manual'};$key=[string]$Value; if($labels.ContainsKey($key)){return $labels[$key]}; if([string]::IsNullOrWhiteSpace($key)){return $null}; $key
}
function Get-HistoryLimitLabel($Value) {
  $labels=@{fiveHour='5 horas';weekly='Semana'};$key=[string]$Value; if($labels.ContainsKey($key)){return $labels[$key]}; if([string]::IsNullOrWhiteSpace($key)){return $null}; $key
}
function Get-HistoryLevelLabel($Value) {
  $labels=@{green='verde';yellow='amarillo';red='rojo';gray='gris'};$key=[string]$Value; if($labels.ContainsKey($key)){return $labels[$key]}; if([string]::IsNullOrWhiteSpace($key)){return $null}; $key
}
function Format-HistoryDuration($Value) {
  if($null -eq $Value){return $null}; try{$minutes=[int]$Value}catch{return $null}; if($minutes -le 0){return $null}; if($minutes % 1440 -eq 0){return ('{0} d' -f ($minutes/1440))}; if($minutes % 60 -eq 0){return ('{0} h' -f ($minutes/60))}; '{0} min' -f $minutes
}
function Get-HistoryChangedLimits($Event) {
  $changed=Get-HistoryProperty $Event 'changedLimits'; if($null -eq $changed){return @()}; @($changed|ForEach-Object{[string]$_})
}
function Add-HistoryLimitSection([Collections.Generic.List[string]]$Lines, [string]$Title, $Record, [bool]$ShowChange) {
  if($null -eq $Record){return}; $section=[Collections.Generic.List[string]]::new();$section.Add($Title)
  $current=Format-HistoryPercent (Get-HistoryProperty $Record 'remainingPercent');$previous=Format-HistoryPercent (Get-HistoryProperty $Record 'previousRemainingPercent')
  if($null -ne $current){if($ShowChange -and $null -ne $previous){$section.Add(('  Restante: {0} -> {1}' -f $previous,$current))}else{$section.Add(('  Restante: '+$current))}}
  $used=Format-HistoryPercent (Get-HistoryProperty $Record 'usedPercent');if($null -ne $used){$section.Add(('  Usado:    '+$used))};$level=Get-HistoryLevelLabel (Get-HistoryProperty $Record 'level');if($null -ne $level){$section.Add(('  Nivel:    '+$level))};$reset=Format-HistoryDate (Get-HistoryProperty $Record 'resetAt') $false;if($null -ne $reset){$section.Add(('  Reinicio: '+$reset))};$duration=Format-HistoryDuration (Get-HistoryProperty $Record 'durationMinutes');if($null -ne $duration){$section.Add(('  Ventana:  '+$duration))}
  if($section.Count -gt 1){foreach($line in $section){$Lines.Add($line)};$Lines.Add('')}
}
function Add-HistoryCreditsSection([Collections.Generic.List[string]]$Lines, $Credits) {
  if (!(Test-QuotaObject $Credits)) { return }
  $section=[Collections.Generic.List[string]]::new()
  $section.Add('Créditos adicionales')
  $balance=Get-HistoryProperty $Credits 'balance';if($null -ne $balance -and -not [string]::IsNullOrWhiteSpace([string]$balance)){$section.Add(('  Saldo: '+[string]$balance))};$hasCredits=Get-HistoryProperty $Credits 'hasCredits';if($hasCredits -is [bool]){if($hasCredits){$section.Add('  Tiene créditos: sí')}elseif($null -eq $balance){$section.Add('  Tiene créditos: no')}};$unlimited=Get-HistoryProperty $Credits 'unlimited';if($unlimited -is [bool] -and $unlimited){$section.Add('  Sin límite')}
  # Leer el valor directamente para no convertir una lista de un elemento en un entero.
  $resetCredits=$Credits.resetCredits
  if ($null -ne $resetCredits) {
    if ((Test-QuotaObject $resetCredits) -and (Test-ResetCount $resetCredits.availableCount)) {
      $section.Add(('  Reinicios disponibles: '+$resetCredits.availableCount))
    } else { $section.Add('  Reinicios adicionales sin confirmar') }
  }
  $expiration=Format-HistoryDate (Get-HistoryProperty $Credits 'expiration') $false;if($null -ne $expiration){$section.Add(('  Expiración: '+$expiration))};if($section.Count -gt 1){foreach($line in $section){$Lines.Add($line)};$Lines.Add('')}
}
function Format-HistoryEvent($Event) {
  $lines=[Collections.Generic.List[string]]::new();$observed=Format-HistoryDate (Get-HistoryProperty $Event 'observedAt');$eventLabel=Get-HistoryEventLabel (Get-HistoryProperty $Event 'eventType');$heading=if($null -ne $observed){'{0} · {1}' -f $observed,$eventLabel}else{$eventLabel};$lines.Add($heading);$origin=Get-HistoryOriginLabel (Get-HistoryProperty $Event 'updateSource');if($null -ne $origin){$lines.Add(('Origen: '+$origin))};$lines.Add('')
  $changed=Get-HistoryChangedLimits $Event;$showFive=$changed -contains 'fiveHour';$showWeekly=$changed -contains 'weekly';Add-HistoryLimitSection $lines '5 horas' (Get-HistoryProperty $Event 'fiveHour') ($showFive);Add-HistoryLimitSection $lines 'Semana' (Get-HistoryProperty $Event 'weekly') ($showWeekly);Add-HistoryLimitSection $lines 'Reserva GPT' (Get-HistoryProperty $Event 'gptReserve') $false;Add-HistoryCreditsSection $lines $Event.credits
  if($changed.Count -gt 0){$labels=@($changed|ForEach-Object{Get-HistoryLimitLabel $_}|Where-Object{$_});if($labels.Count -gt 0){$lines.Add('Cambio detectado:');$lines.Add(('  '+($labels -join ', ')));$lines.Add('')}}
  while($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count-1])){$lines.RemoveAt($lines.Count-1)}; $lines.ToArray()
}
function New-UsageHistoryView($SourcePath, $ViewPath) {
  $directory=Split-Path -Parent $ViewPath;if(-not (Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force|Out-Null};$staging=Join-Path $directory ('usage-history-view-'+[guid]::NewGuid().ToString('N')+'.tmp');$writer=$null
  try {
    $writer=[IO.StreamWriter]::new($staging,$false,[Text.UTF8Encoding]::new($false));$writer.WriteLine('Codex Monitor · Historial de cuota');$writer.WriteLine('Fuente: usage-history.jsonl');$writer.WriteLine(('Generado: '+(Get-Date).ToString('dd/MM/yyyy HH:mm:ss')));$writer.WriteLine('');$separator='------------------------------------------------------------';$writer.WriteLine($separator);$first=$true
    foreach($line in [IO.File]::ReadLines($SourcePath,[Text.Encoding]::UTF8)){
      if([string]::IsNullOrWhiteSpace($line)){continue}
      try{$event=$line|ConvertFrom-Json;if($null -eq $event){throw 'Registro vacío'};$eventLines=@(Format-HistoryEvent $event);if(-not $first){$writer.WriteLine('');$writer.WriteLine($separator)};foreach($eventLine in $eventLines){$writer.WriteLine($eventLine)};$first=$false}
      catch{$writer.WriteLine('');$writer.WriteLine('[Registro no interpretable omitido]');$first=$false}
    }
    $writer.Flush();$writer.Dispose();$writer=$null;Move-Item -LiteralPath $staging -Destination $ViewPath -Force
  } catch { if($null -ne $writer){try{$writer.Dispose()}catch{}};if(Test-Path -LiteralPath $staging -PathType Leaf){try{Remove-Item -LiteralPath $staging -Force}catch{}};throw }
}
function Open-UsageHistory {
  $path=Get-UsageHistoryPath
  if(-not (Test-UsageHistoryExists $path)) { try{[Windows.Forms.MessageBox]::Show('Todavía no hay datos en el historial de cuota.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null}catch{};return }
  $viewPath=Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'CodexMonitor') 'usage-history-view.txt'
  try { New-UsageHistoryView $path $viewPath } catch { try{[Windows.Forms.MessageBox]::Show('No se pudo abrir el historial de cuota.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)|Out-Null}catch{};return }
  try { Start-Process -FilePath $viewPath -ErrorAction Stop }
  catch { try { Start-Process -FilePath 'notepad.exe' -ArgumentList @($viewPath) -ErrorAction Stop } catch { try{[Windows.Forms.MessageBox]::Show('No se pudo abrir el historial de cuota.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)|Out-Null}catch{} } }
}
function Write-UsageHistory($event) {
  try {
    $path = Get-UsageHistoryPath
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    $json = $event | ConvertTo-Json -Compress -Depth 8
    [IO.File]::AppendAllText($path,$json+[Environment]::NewLine,[Text.UTF8Encoding]::new($false))
    $script:state.historyError = $false
  } catch { $script:state.historyError = $true }
}

function Update-RateLimitAlerts([bool]$ResetBaseline, [string]$UpdateSource='automatic') {
  $alerts = @()
  $s = $script:state
  if ($s.badge.key -isnot [string] -or [string]::IsNullOrWhiteSpace($s.badge.key)) {
    $script:alertState.Clear()
    return [pscustomobject]@{alerts=@();historyEvent=$null}
  }
  $scope = $script:alertState.scope
  if ($scope -and ($scope.key -cne $s.badge.key -or $scope.binding -cne $s.binding -or
      $scope.accountPlan -cne $s.badge.plan -or $scope.limitPlan -cne $s.limitPlan)) {
    $script:alertState.Clear()
  }
  $script:alertState.scope = @{key=$s.badge.key;binding=$s.binding;accountPlan=$s.badge.plan;limitPlan=$s.limitPlan}
  # El distintivo por sí solo puede ser común a varios usuarios del espacio.
  $confirmed = $s.binding -is [string] -and ![string]::IsNullOrWhiteSpace($s.binding) -and $s.plan
  $changed = @()
  $previous = @{}
  $increased = $cycle = $baseline = $false
  foreach ($kind in 'fiveHour','weekly') {
    $current = $script:state[$kind]
    $last = $script:alertState[$kind]
    $anchorKey = $kind+'Anchor'
    $anchor = $script:alertState[$anchorKey]
    $value = Get-Remaining $current
    $script:alertState[$kind] = $null
    $script:alertState[$anchorKey] = $null
    if ($null -eq $value -or $current.duration -eq $s.ambiguousDuration) { continue }
    $script:alertState[$kind] = $current
    $script:alertState[$anchorKey] = $current.reset
    if ($ResetBaseline -or $null -eq $last) { $baseline = $true; continue }
    if (!$anchor -or !$last.reset -or !$current.reset) {
      # Sin hora de referencia no se cruzan umbrales entre ciclos desconocidos.
      if ($last.reset -or $current.reset -or $last.used -ne $current.used) { $baseline = $true }
      continue
    }
    # Comparar instantes contra el inicio fijo del ciclo, no contra la última oscilación.
    $now = [DateTimeOffset]::Now
    $jitter = $confirmed -and [Math]::Abs(($current.reset - $anchor).Ticks) -le [TimeSpan]::TicksPerSecond
    if ($anchor -le $now -or $last.reset -le $now -or $last.duration -ne $current.duration -or
        ($anchor -ne $current.reset -and !$jitter)) {
      $cycle = $true
      $changed += $kind
      continue
    }
    $script:alertState[$anchorKey] = $anchor
    $before = 100.0 - $last.used
    $previous[$kind] = $last
    if ($current.used -eq $last.used) { continue }
    $changed += $kind
    if ($value -gt $before) { $increased = $true; continue }
    $level = Get-ColorName $current
    if (Test-AlertTransition $kind (Get-ColorName $last) $level) {
      $alerts += [pscustomobject]@{kind=$kind;level=$level;text="$value % restante"}
    }
  }
  $eventType = if ($cycle) {'window_change'} elseif ($increased) {'reset_or_increase'}
               elseif ($changed.Count) {'percentage_change'} elseif ($baseline) {'baseline'}
  $historyEvent = $null
  if ($eventType) {
    $historyEvent = New-UsageHistoryEvent $eventType $changed $UpdateSource $script:state.fiveHour $previous.fiveHour $script:state.weekly $previous.weekly
    Write-UsageHistory $historyEvent
  }
  [pscustomobject]@{alerts=$alerts;historyEvent=$historyEvent}
}
function Get-CapacityNotice($Alerts) {
  if ($Alerts.Count -eq 1) {
    $title = if ($Alerts[0].kind -eq 'weekly') { 'Capacidad semanal' } else { 'Capacidad de 5 horas' }
    $body = $Alerts[0].text
  } else {
    $title = 'Capacidad restante'
    $body = ($Alerts | ForEach-Object { "$(Get-HistoryLimitLabel $_.kind) · $($_.text)" }) -join "`n"
  }
  [pscustomobject]@{title=$title;body=$body;critical=($Alerts.level -contains 'red')}
}
function Is-Stale {
  $time = $script:state.lastSuccessfulRateLimitsUpdate
  if ($null -eq $time) { return $true }
  $age = [DateTime]::UtcNow - $time.ToUniversalTime()
  return $age -ge $script:staleAfter -or $age.Ticks -lt 0
}

function New-StatusIcon($top,$bottom) {
  $colors=@{green=[Drawing.Color]::FromArgb(46,160,67);yellow=[Drawing.Color]::FromArgb(220,170,0);red=[Drawing.Color]::FromArgb(210,55,45);gray=[Drawing.Color]::FromArgb(125,125,125)}
  $bmp=[Drawing.Bitmap]::new(16,16); $g=[Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::Transparent)
  $lower = [Drawing.SolidBrush]::new($colors[$bottom])
  $pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb(60,60,60))
  if ($null -eq $top) {
    $g.FillRectangle($lower,1,1,14,14)
  } else {
    $upper = [Drawing.SolidBrush]::new($colors[$top])
    $g.FillRectangle($upper,1,1,14,6)
    $g.FillRectangle($lower,1,9,14,6)
    $upper.Dispose()
    $g.DrawLine($pen,1,8,14,8)
  }
  $lower.Dispose()
  $g.DrawRectangle($pen,1,1,13,13); $pen.Dispose(); $g.Dispose()
  $h=$bmp.GetHicon(); $temp=[Drawing.Icon]::FromHandle($h); $icon=[Drawing.Icon]$temp.Clone(); $temp.Dispose(); [CodexMonitorNative]::DestroyIcon($h)|Out-Null; $bmp.Dispose(); return $icon
}
function Get-Icon($top,$bottom) { $key="$top/$bottom"; if(-not $script:icons.ContainsKey($key)){$script:icons[$key]=New-StatusIcon $top $bottom}; $script:icons[$key] }
function Add-MenuLabel($text, $font, $color, $top=2) {
  $item = [Windows.Forms.ToolStripLabel]::new($text)
  $item.TextAlign = 'MiddleLeft'
  $item.AccessibleName = $text
  $item.Font = $font
  $item.ForeColor = if ($script:contrast) { [Drawing.SystemColors]::MenuText }
                    elseif ($script:dark) {
                      switch ($color) {
                        '#182F4E' { $script:colors.ink }
                        '#B32C3E' { $script:colors.red }
                        '#945500' { $script:colors.yellow }
                        default { $script:colors.detail }
                      }
                    } else { [Drawing.ColorTranslator]::FromHtml($color) }
  $item.Padding = [Windows.Forms.Padding]::new(0,$top,6,2)
  $item.Margin = [Windows.Forms.Padding]::Empty
  $null = $script:menu.Items.Add($item)
  return $item
}
function Add-MenuSeparator {
  $separator = [Windows.Forms.ToolStripSeparator]::new()
  $separator.Margin = [Windows.Forms.Padding]::new(10,4,10,4)
  $null = $script:menu.Items.Add($separator)
}
function Get-ResetText($reset) {
  if (-not $reset) { return 'Sin fecha de reinicio' }
  $minutes = [Math]::Ceiling(($reset - [DateTimeOffset]::Now).TotalMinutes)
  if ($minutes -le 0) { return 'Reinicio por confirmar' }
  $span = [TimeSpan]::FromMinutes($minutes)
  $left = if ($span.Days) { "$($span.Days) d $($span.Hours) h" }
          elseif ($span.Hours) { "$($span.Hours) h $($span.Minutes) min" }
          else { "$minutes min" }
  "Reinicio automático · $($reset.ToLocalTime().ToString('dd/MM HH:mm')) · $left"
}
function Add-AccountRow($s) {
  $account = if ($script:preferences.showAccount) {
    if ($s.badge.label) { $s.badge.label } else { 'Cuenta sin identificar' }
  }
  $plan = if ($script:preferences.showPlan -and !(Is-Stale) -and !$s.rateLimitsError) { $s.plan }
  if (!$plan -and !$account) { return }
  $text = (@($account,$plan) | Where-Object { $_ }) -join '  ·  '
  if (!$plan -or $script:contrast) {
    $null = Add-MenuLabel $text $script:menuDetailFont '#48586F'
    return
  }
  $row = [AccountRow]::new()
  $row.Text = $row.AccessibleName = $text
  $row.Account = $account
  $row.Plan = $plan
  $row.Font = $script:menuDetailFont
  $row.ForeColor = $script:colors.detail
  $row.Ink = $script:colors.heading
  $row.Fill = $script:colors.selection
  $row.AutoSize = $false
  $row.Size = [Drawing.Size]::new([int](250*$script:menuHeaderFont.Height/18),($row.Font.Height+10))
  $row.Margin = [Windows.Forms.Padding]::Empty
  $null = $script:menu.Items.Add($row)
}
function Add-LimitBlock($title,$item) {
  $percent = Get-Remaining $item
  $color = if ($script:dim) { 'gray' } else { Get-ColorName $item }
  $label = if ($null -ne $percent) { "$title   ·   $percent %" } else { "$title   ·   —" }
  if ($null -eq $percent -or $script:contrast) {
    $null = Add-MenuLabel $label $script:menuHeaderFont '#48586F' 5
  } else {
    $row = [LimitRow]::new()
    $row.Text = $row.AccessibleName = $label
    $row.CaptionColor = $script:colors.ink
    $row.TrackColor = $script:colors.line
    $row.Caption = $title
    $row.ValueText = "$percent %"
    $row.Fraction = $percent/100
    $row.Font = $script:menuHeaderFont
    $row.ForeColor = $script:colors[$color]
    $row.AutoSize = $false
    $row.Size = [Drawing.Size]::new([int](250*$row.Font.Height/18),[int]($row.Font.Height*1.25 + 13))
    $row.Margin = [Windows.Forms.Padding]::Empty
    $row.Padding = [Windows.Forms.Padding]::new(0,5,0,($row.Font.Height/4 + 6))
    $null = $script:menu.Items.Add($row)
  }
  if ($script:preferences.showAutomatic) { $null = Add-MenuLabel (Get-ResetText $item.reset) $script:menuDetailFont '#48586F' }
}
function Add-Action($text,$handler,$description=$null) {
  $action = $script:menu.Items.Add($text)
  $action.AccessibleName = $text.Replace('&','')
  if ($description) { $action.AccessibleDescription = $description }
  $action.ForeColor = $script:colors.ink
  $action.Padding = [Windows.Forms.Padding]::new(10,5,10,5)
  $action.Add_Click($handler)
  return $action
}
function Set-MenuTheme {
  $mode = Get-MonitorTheme $script:preferences.theme
  if ($mode -eq $script:menuTheme) { return }
  $script:menuTheme = $mode
  $script:contrast = $mode -eq 'contrast'
  $script:dark = $mode -eq 'dark'
  $script:colors = Get-ThemeColors $mode
  if ($script:contrast) {
    $script:menu.RenderMode = 'System'
  } else {
    $table = [CodexMonitorColorTable]::new()
    $table.Surface = $script:colors.surface
    $table.Selection = $script:colors.selection
    $table.Line = $script:colors.line
    $script:menu.Renderer = [Windows.Forms.ToolStripProfessionalRenderer]::new($table)
  }
  $script:menu.BackColor = $script:colors.surface
  $script:menu.ForeColor = $script:colors.ink
}

function Set-UpdateInterval {
  $minutes = $script:preferences.intervalMinutes
  # Con el intervalo máximo queda un minuto de margen para recibir la siguiente respuesta.
  $script:staleAfter = [TimeSpan]::FromMinutes([Math]::Max(5,$minutes+1))
  if ($script:timer.Interval -ne $minutes*60000) {
    $script:timer.Interval = $minutes*60000
    $script:nextLimits = [Environment]::TickCount64 + $script:timer.Interval
  }
}

function Get-MonitorTip([switch]$Rows) {
  $s = $script:state
  if ($s.rateLimitsError) { return $s.rateLimitsError }
  if (-not $s.lastSuccessfulRateLimitsUpdate) { return 'Actualizando…' }
  if (Is-Stale) { return 'Datos desactualizados' }
  if ($s.restricted) { return 'Uso restringido' }
  $parts = @()
  $visible=@(Get-VisibleLimits $script:preferences)
  foreach ($row in $visible) {
    $limit=$row.item
    $remaining = Get-Remaining $limit
    if ($null -eq $remaining) { continue }
    $title = if ($limit -eq $s.gptReserve) { 'Reserva' }
             elseif ($limit.duration -eq 10080) { 'Semana' }
             elseif ($limit.duration) { Format-HistoryDuration $limit.duration }
             else { 'Sin duración' }
    $parts += [pscustomobject]@{ title=$title; remaining=$remaining; level=(Get-ColorName $limit) }
  }
  if (-not $parts.Count) {
    if ($visible.Count) { return 'Reinicio por confirmar' }
    if ($s.hasLimits -or $s.gptReserve -or $s.additional.Count) { return 'Sin ventanas visibles' }
    return 'Sin límites disponibles'
  }
  $when = if ($script:preferences.tipTime) { 'Actualizado a las ' + $s.lastSuccessfulRateLimitsUpdate.ToLocalTime().ToString('HH:mm') }
  if ($Rows) { return @{rows=$parts;when=$when} }
  $labels = @($parts | ForEach-Object { "$($_.title): $($_.remaining) %" })
  $text = $labels -join ' · '
  if ($when -and $text.Length + 1 + $when.Length -le 63) { return $text + [char]10 + $when }
  if ($text.Length -le 63) { return $text }
  return $labels[0] + ' · …'
}

function Hide-UsageTip {
  if ($script:tipTimer) { $script:tipTimer.Stop() }
  if ($script:tipForm) { $script:tipForm.Dispose(); $script:tipForm = $null }
}
function Set-UsageTip {
  $visual = $script:tipTimer -and $script:preferences.visualTip -and !$script:tipFailed -and ![Windows.Forms.SystemInformation]::HighContrast
  $visual = $visual -and (Get-MonitorTip -Rows) -is [hashtable]
  if (!$visual) { Hide-UsageTip }
  $script:notify.SetTip((Get-MonitorTip),$visual)
}
function Show-UsageTip($Point) {
  $data = Get-MonitorTip -Rows
  if (!$script:notify.Visual -or $data -isnot [hashtable] -or [Windows.Forms.SystemInformation]::HighContrast) {
    Hide-UsageTip
    Set-UsageTip
    return
  }
  $theme = Get-MonitorTheme $script:preferences.theme
  $colors = Get-ThemeColors $theme
  $tip = $script:tipForm = [UsageTip]::new()
  $tip.Font = $script:menuHeaderFont
  $tip.Small = $script:menuDetailFont
  $tip.BackColor = $colors.surface
  $tip.ForeColor = $colors.ink
  $tip.Track = $colors.line
  $tip.Detail = $colors.detail
  $tip.Titles = @($data.rows | ForEach-Object { if ($_.title -eq '5 h') { '5 horas' } else { $_.title } })
  $tip.Percent = @($data.rows | ForEach-Object { $_.remaining })
  $tip.Inks = @($data.rows | ForEach-Object { $colors[$_.level] })
  $tip.Updated = $data.when
  $tip.AccessibleName = Get-MonitorTip
  $tip.Place($Point,[Windows.Forms.Screen]::FromPoint($Point).WorkingArea)
  # Mostrar en primer plano sin activar el formulario ni alterar el foco del hilo.
  if (![CodexMonitorNative]::SetWindowPos($tip.Handle,-1,0,0,0,0,0x53)) { throw 'No se pudo mostrar el panel.' }
}
function Initialize-UsageTip {
  $script:tipTimer = [Windows.Forms.Timer]::new()
  $script:tipTimer.Interval = 100
  $script:tipTimer.Add_Tick({
    $pt = [Windows.Forms.Cursor]::Position
    $elapsed = [Environment]::TickCount64 - $script:tipStarted
    if ($script:menu.Visible -or $elapsed -gt 7000 -or [Math]::Abs($pt.X-$script:tipOrigin.X) -gt 6 -or
        [Math]::Abs($pt.Y-$script:tipOrigin.Y) -gt 6) { Hide-UsageTip; return }
    if (!$script:tipForm -and $elapsed -ge 300) {
      try { Show-UsageTip $pt }
      catch { Hide-UsageTip; $script:tipFailed=$true; Set-UsageTip }
    }
  })
  $script:notify.Add_MouseDown({ Hide-UsageTip })
  $script:notify.Add_PopupClosed({ Hide-UsageTip })
}

function Add-CreditDetails {
  $s = $script:state
  $summary = if ($script:preferences.showResets) { $s.resetCredits }
  $balance=if ($script:preferences.showCredits) { Get-CreditLabel $s.credits }
  if (!$balance -and !$summary) { return }
  Add-MenuSeparator
  if ($balance) {
    $title = if ($script:dim) { "Créditos adicionales · Último saldo $balance" } else { "Créditos adicionales · $balance" }
    $null = Add-MenuLabel $title $script:menuHeaderFont '#182F4E'
  }
  if ($summary) {
    $null = Add-MenuLabel 'REINICIOS ADICIONALES' $script:menuDetailFont '#48586F' 5
    $count = $summary.availableCount
    $first = $summary.credits | Sort-Object expiresAt | Select-Object -First 1
    $date = if ($first) { To-LocalTime $first.expiresAt }
    if ($script:dim -or $summary.expired -or $summary.invalidDates -or ($date -and $date -le [DateTimeOffset]::Now)) {
      $null = Add-MenuLabel "Último recuento de reinicios · $count" $script:menuDetailFont '#48586F'
      $null = Add-MenuLabel 'Disponibilidad por confirmar' $script:menuDetailFont '#945500'
    } else {
      $text = if (!$count) { 'Sin reinicios disponibles' } elseif ($count -eq 1) {'1 reinicio disponible'} else {"$count reinicios disponibles"}
      $null = Add-MenuLabel $text $script:menuDetailFont '#374962'
      if ($date) {
        $prefix = if ($summary.credits.Count -lt $count) { 'Vencimiento parcial' }
                  elseif ($count -eq 1) { 'Vence' } else { 'Primer vencimiento' }
        $null = Add-MenuLabel ($prefix+' · '+$date.ToString('dd/MM/yyyy HH:mm')) $script:menuDetailFont '#48586F'
      } elseif ($count) { $null = Add-MenuLabel 'Fecha de vencimiento no facilitada' $script:menuDetailFont '#48586F' }
    }
  } elseif ($script:dim) {
    $null = Add-MenuLabel 'Saldo por confirmar' $script:menuDetailFont '#945500'
  }
}

function Open-ManualRecovery {
  $launcher = Join-Path $PSScriptRoot 'recuperacion.ps1'
  try {
    if (![IO.File]::Exists($launcher)) { throw 'Falta el lanzador de recuperación.' }
    # La consola es independiente. Start-Process une los argumentos antes de abrirla.
    $arguments = '-NoLogo -NoProfile -File "' + $launcher + '"'
    Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList $arguments -WorkingDirectory $PSHOME -WindowStyle Normal -ErrorAction Stop
  } catch {
    $null = [Windows.Forms.MessageBox]::Show('No se pudo abrir la utilidad. Comprueba que has extraído el ZIP completo y abre Recuperar.bat en la carpeta portable.','Copias manuales y recuperación','OK','Warning')
  }
}

function Refresh-Ui {
  Sync-Activity
  Update-DetailView
  if ($script:settingsForm -and !$script:settingsForm.IsDisposed) { Update-SettingsPreview $script:settingsForm }
  $s = $script:state
  $stale = Is-Stale
  $script:dim = $stale -or $s.rateLimitsError -or $s.restricted
  # Solo la ventana semanal confirmada ocupa todo el cuadrado, con independencia del plan.
  $top = if (Test-WeeklyOnlyIcon) { $null }
         elseif ($script:dim) {'gray'} else {Get-ColorName $s.fiveHour}
  $bottom = if ($script:dim) {'gray'} else {Get-ColorName $s.weekly}
  $script:notify.Icon = Get-Icon $top $bottom
  $when = if ($s.lastSuccessfulRateLimitsUpdate) { $s.lastSuccessfulRateLimitsUpdate.ToLocalTime().ToString('HH:mm') }
  $status = if ($s.rateLimitsError) { $s.rateLimitsError }
            elseif ($script:updating) { 'Actualizando…' }
            elseif (-not $when) { 'Esperando datos…' }
            elseif ($stale) { 'Datos desactualizados' }
            elseif (-not $s.hasLimits -and !$s.gptReserve -and !$s.additional.Count) { 'Sin límites válidos de Codex' }
            elseif ($s.partial) { 'Lectura parcial' }
            elseif (Test-PendingRenewal) { 'Reinicio por confirmar' }
            else { 'Actualizado' }
  Hide-UsageTip
  Set-UsageTip
  $menu = $script:menu
  $selected = if ($menu.Visible) { ($menu.Items | Where-Object Selected | Select-Object -First 1).Text }
  $menu.SuspendLayout()
  try {
    while ($menu.Items.Count) {
      $old = $menu.Items[0]
      $old.Dispose()
    }
    $null = Add-MenuLabel ([Pizarra.Identidad]::Cabecera) $script:menuTitleFont '#182F4E' 9
    if ($when -and !$s.rateLimitsError) { Add-AccountRow $s }
    $info = if (!$script:preferences.showTime) { $status }
            elseif ($when -and $s.rateLimitsError) { "$status · Última lectura $when" }
            elseif ($when) { "$status · $when" } else { $status }
    $null = Add-MenuLabel $info $script:menuDetailFont '#48586F'
    if ($script:settingsNotice) { $null = Add-MenuLabel 'Revisa la configuración' $script:menuDetailFont '#945500' }
    elseif ($script:lastLocalStart -and !$script:localReceiver -and $script:preferences.localActivity) {
      $reason=Get-LocalStartNotice
      if ($reason) { $null=Add-MenuLabel $reason $script:menuDetailFont '#945500' }
    }
    if ($s.restricted) {
      if ($stale -or $s.rateLimitsError) {
        $null = Add-MenuLabel 'Última lectura con restricción' $script:menuDetailFont '#945500'
      } else {
        $null = Add-MenuLabel 'Uso restringido · Ajustes → Uso' $script:menuHeaderFont '#B32C3E'
        if ($script:preferences.showReasons -and $s.reason) {
          $null = Add-MenuLabel $s.reason $script:menuDetailFont '#48586F'
        }
      }
    }
    if ($s.rateLimitsError -and $stale -and $when) { $null = Add-MenuLabel 'Datos desactualizados' $script:menuHeaderFont '#945500' }
    if ($s.restrictions.Count) { $null=Add-MenuLabel 'Restricción adicional · Estado de la cuota' $script:menuDetailFont '#945500' }
    $visible=@(Get-VisibleLimits $script:preferences)
    if ($visible.Count) {
      Add-MenuSeparator
      $heading = if ($script:dim) { 'RESTANTE · ÚLTIMA LECTURA' } else { 'CAPACIDAD RESTANTE' }
      $null = Add-MenuLabel $heading $script:menuDetailFont '#48586F'
      foreach ($row in $visible) { Add-LimitBlock $row.name $row.item }
    }
    $extraCount=@($s.additional | Where-Object { if ($_.reserve) { $script:preferences.showReserve } else { $script:preferences.showOther } }).Count
    if ($extraCount) { $null=Add-MenuLabel "Estado de la cuota · Otras ventanas ($extraCount)" $script:menuDetailFont '#48586F' }
    Add-CreditDetails
    if ($s.historyError) { $null = Add-MenuLabel 'No se pudo guardar el historial de cuota' $script:menuDetailFont '#B32C3E' }
    Add-MenuSeparator
    $null = Add-Action '&Estado de la cuota…' { Show-Details } 'Muestra la última lectura, los reinicios y las restricciones disponibles.'
    if ($script:preferences.showActivity) { $null = Add-Action 'Es&tadísticas de la cuenta…' { Show-Activity } 'Tokens y rachas de la cuenta. Puede incluir actividad de ChatGPT.' }
    if ($script:preferences.localActivity) {
      if ($script:localReceiver) {
        $null = Add-Action 'Acti&vidad de Codex…' { Show-LocalActivity } 'Solo peticiones observadas en este equipo. El recuento puede ser parcial.'
      } else {
        $null = Add-Action 'Acti&vidad de Codex · Recepción detenida…' { Show-LocalActivity } 'Abre el diagnóstico del Monitor para revisar la recepción local.'
      }
    }
    $null = Add-Action '&Diagnóstico del Monitor…' { Show-IntegrationCheck } 'Comprueba la consulta de cuota, la recepción local y el historial.'
    $refresh = Add-Action '&Actualizar cuota ahora' { Invoke-Update 'manual' }
    $refresh.Enabled = -not $script:updating
    $history = Add-Action '&Historial de cuota…' { Open-UsageHistory }
    $history.Enabled = Test-UsageHistoryExists (Get-UsageHistoryPath)
    if ($script:preferences.localHistory -or [IO.Directory]::Exists((Get-LocalHistoryDirectory))) {
      if ($script:localReceiver.Archivo.Error) { $null = Add-MenuLabel 'Historial de actividad incompleto' $script:menuDetailFont '#B32C3E' }
      $null = Add-Action 'H&istorial de actividad…' { Show-LocalHistory } 'Resúmenes de peticiones observadas y guardadas en este equipo.'
    }
    $pause = if (Test-AlertsPaused) { 'Reanudar avisos · &pausa hasta ' + $script:pausedUntil.ToLocalTime().ToString('HH:mm') }
             else { '&Pausar avisos durante 1 h' }
    $null = Add-Action $pause { Toggle-Alerts }
    if ($script:releases.available) {
      $null = Add-Action ("Versión " + $script:releases.available.TrimStart('v','V') + " disponible en GitHub") { Open-ReleasePage }
    }
    $null = Add-Action '&Configuración…' { Show-Settings }
    $null = Add-Action 'Copias manuales y &recuperación…' { Open-ManualRecovery } 'Guarda cada archivo antes de un fallo. Recupera una copia en una carpeta nueva.'
    $null = Add-MenuLabel 'Crea tus copias antes de un fallo.' $script:menuDetailFont '#48586F'
    Add-MenuSeparator
    $null = Add-Action '&Salir' { Close-Monitor }
  } finally { $menu.ResumeLayout($true) }
  if ($selected) {
    $action = $menu.Items | Where-Object { $_.Enabled -and $_.Text -eq $selected } | Select-Object -First 1
    if ($action) { $action.Select() }
  }
}

function Invoke-Update([ValidateSet('automatic','manual')][string]$UpdateSource='automatic') {
  if ($script:closing -or $script:updating) { return }
  if ($script:activityPending) {
    if ($script:limitsQueued -ne 'manual') { $script:limitsQueued=$UpdateSource }
    $script:activityCancel.Cancel()
    return
  }
  if ($UpdateSource -eq 'manual') {
    Clear-Activity
    Set-ActivityMessage 'Actualizando la sesión…' 'Espera a que se confirmen los límites.'
  }
  $script:updating = $true
  $script:source = $UpdateSource
  $script:worker.Commands.Clear()
  $script:worker.Streams.Error.Clear()
  # Capturar dentro de la sesión para que una excepción no invalide la siguiente lectura asíncrona.
  $null = $script:worker.AddScript({
    try { Read-MonitorLimits $args[0] }
    catch {
      $reason = switch -CaseSensitive ($_.Exception.GetBaseException().Message) {
        'No se encontró Codex Desktop.' { 'Codex no detectado' }
        'No se pudo verificar el aislamiento de SQLite.' { 'SQLite sin verificar' }
        'Cierre del auxiliar sin confirmar.' { $_ }
        'Limpieza temporal sin confirmar.' { $_ }
        'Abre Codex y revisa la sesión' { $_ }
        'No se pudo iniciar Codex.' { 'No se pudo iniciar el auxiliar de Codex' }
        'El proceso auxiliar de Codex se cerró.' { $_ }
        'Tiempo de espera agotado al consultar Codex.' { $_ }
        default { 'Error de lectura' }
      }
      [pscustomobject]@{ failure=$reason }
    }
  }.ToString()).AddArgument(($UpdateSource -eq 'manual'))
  $script:pending = $script:worker.BeginInvoke()
  $script:poll.Start()
  if ($UpdateSource -eq 'manual' -or -not $script:state.lastSuccessfulRateLimitsUpdate -or (Is-Stale)) { Refresh-Ui }
}
function Complete-Update {
  if ($script:activityPending) { Complete-Activity; return }
  if (-not $script:pending.IsCompleted) { return }
  $script:poll.Stop()
  $alerts = @()
  $failure = 'Error de lectura'
  try {
    $reply = $script:worker.EndInvoke($script:pending)
    if ($reply.Count -ne 1) { throw 'Lectura incompleta.' }
    # HadErrors también se activa con excepciones ya capturadas por el lector.
    # Conservar el aviso filtrado antes de descartar cualquier resultado con errores.
    if ($reply[0].failure) { $failure = $reply[0].failure; throw $failure }
    if ($script:worker.HadErrors) { throw 'Lectura incompleta.' }
    Set-RateLimits $reply[0]
    $processed = Update-RateLimitAlerts (Is-Stale) $script:source
    $alerts = $processed.alerts
    $script:state.lastSuccessfulRateLimitsUpdate = [DateTime]::UtcNow
    $script:state.rateLimitsError = $null
  } catch {
    $script:alertState.Clear()
    # Una desconexión también puede ser un cierre de sesión. El histórico no se toca.
    Set-RateLimits @{result=@{}}
    $script:state.lastSuccessfulRateLimitsUpdate = $null
    $script:state.rateLimitsError = $failure
  } finally { $script:pending = $null; $script:updating = $false }
  Refresh-Ui
  if ($script:source -eq 'manual' -and $script:activityForm -and (Test-ActivityAllowed)) {
    Set-ActivityMessage 'Límites actualizados' 'Pulsa Actualizar para consultar la actividad de la cuenta.' $true
  }
  Start-QueuedActivity
  if ($script:source -eq 'manual' -and $script:state.rateLimitsError) {
    $reason = $script:state.rateLimitsError
    if ($reason -eq 'Error de lectura') { $reason = 'Comprueba la conexión y la sesión de Codex y vuelve a intentarlo.' }
    $null = $script:notify.TryShowBalloonTip(3000,'Error de lectura',$reason,[Windows.Forms.ToolTipIcon]::Warning)
  } elseif ($alerts.Count -and -not (Test-AlertsPaused)) {
    $notice = Get-CapacityNotice $alerts
    $null = $script:notify.TryShowCapacityAlert($notice.title,$notice.body,$notice.critical)
  }
}
function Test-AlertsPaused { $script:pausedUntil -gt [DateTimeOffset]::UtcNow }
function Toggle-Alerts {
  $script:pausedUntil = if (-not (Test-AlertsPaused)) { [DateTimeOffset]::UtcNow.AddHours(1) }
  Refresh-Ui
}
function Close-Monitor {
  if ($script:closing) { return }
  $script:closing = $true
  Stop-LocalActivity
  Clear-Activity
  foreach ($form in $script:detailsForm,$script:activityForm,$script:settingsForm,$script:historyForm) {
    if ($form -and !$form.IsDisposed) { $form.Close() }
  }
  if ($script:cacheTimer) { $script:cacheTimer.Dispose() }
  [Pizarra.Estilo]::Liberar()
  Stop-ReleaseChecks
  Hide-UsageTip
  if ($script:tipTimer) { $script:tipTimer.Dispose(); $script:tipTimer=$null }
  $script:displayClock.Stop()
  $script:timer.Dispose()
  $script:poll.Dispose()
  $script:notify.Visible = $false
  $script:notify.Dispose()
  $script:menu.Dispose()
  $script:displayClock.Dispose()
  foreach ($icon in $script:icons.Values) { $icon.Dispose() }
  $script:menuTitleFont.Dispose()
  $script:menuHeaderFont.Dispose()
  $script:menuDetailFont.Dispose()
  try {
    if ($script:pending -or $script:activityPending) { $script:worker.Stop() }
    if ($script:activityCancel) { $script:activityCancel.Dispose() }
    $script:worker.Commands.Clear()
    try { $null = $script:worker.AddScript('Stop-Server').Invoke() }
    catch {
      $null = [Windows.Forms.MessageBox]::Show('No se pudo confirmar el cierre del auxiliar o la limpieza temporal.','Codex Monitor','OK','Warning')
    }
  } finally {
    $script:worker.Dispose()
    if ($script:mutex) { $script:mutex.ReleaseMutex(); $script:mutex.Dispose() }
    [Windows.Forms.Application]::Exit()
  }
}
function New-MonitorWorker {
  # Una sesión persistente conserva el auxiliar y mantiene la espera fuera de WinForms.
  $worker = [powershell]::Create()
  $runtime = Join-Path $PSScriptRoot 'runtime.ps1'
  $null = $worker.AddScript('$ErrorActionPreference="Stop"; . $args[0]').AddArgument($runtime).Invoke()
  return $worker
}

function Initialize-MonitorUi {
  $script:preferences = Read-Preferences
  Start-LocalActivity
  $script:menuTitleFont=[Drawing.Font]::new('Segoe UI',12,[Drawing.FontStyle]::Bold)
  $script:menuHeaderFont=[Drawing.Font]::new('Segoe UI',10,[Drawing.FontStyle]::Bold)
  $script:menuDetailFont=[Drawing.Font]::new('Segoe UI',9)
  $script:menu = [Windows.Forms.ContextMenuStrip]::new()
  $script:menuTheme = $null
  Set-MenuTheme
  $script:menu.ShowImageMargin = $false
  $script:menu.ShowCheckMargin = $false
  $script:menu.MinimumSize = [Drawing.Size]::new(272,0)
  $script:notify = [MonitorTray]::new()
  $script:notify.ContextMenuStrip = $script:menu
  $script:worker = New-MonitorWorker
  $script:timer = [Windows.Forms.Timer]::new()
  Set-UpdateInterval
  $script:timer.Add_Tick({
    $script:nextLimits = [Environment]::TickCount64 + $script:timer.Interval
    Invoke-Update
  })
  $script:cacheTimer = [Windows.Forms.Timer]::new()
  $script:cacheTimer.Interval=1800000
  $script:cacheTimer.Add_Tick({
    Clear-Activity
    Set-ActivityMessage 'Lectura caducada' 'Pulsa Actualizar para renovar la información.' (Test-ActivityAllowed)
  })
  $script:poll = [Windows.Forms.Timer]::new()
  $script:poll.Interval = 150
  $script:poll.Add_Tick({ Complete-Update })
  $script:displayClock = [Windows.Forms.Timer]::new()
  $script:displayClock.Interval = 15000
  $script:displayClock.Add_Tick({
    if ($script:menu.Visible) { Refresh-Ui }
    else {
      Sync-Activity
      Update-DetailView
      if ($script:settingsForm) { Update-SettingsPreview $script:settingsForm }
    }
  })
  $script:menu.Add_Opening({ Hide-UsageTip; Set-MenuTheme; Refresh-Ui })
  $script:menu.Add_Opened({ $script:displayClock.Start() })
  $script:menu.Add_Closed({ Sync-ViewClock })
  $script:notify.Add_MouseMove({
    $second = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    if ($second -ne $script:lastHover) {
      $script:lastHover = $second
      Set-UsageTip
    }
    if ($script:tipTimer -and $script:notify.Visual -and !$script:menu.Visible) {
      $script:tipOrigin = [Windows.Forms.Cursor]::Position
      if (!$script:tipTimer.Enabled) {
        $script:tipStarted = [Environment]::TickCount64
        $script:tipTimer.Start()
      }
    }
  })
}

if ($MyInvocation.InvocationName -eq '.') { return }
$created=$false; $script:mutex=[Threading.Mutex]::new($true,'Local\CodexMonitor',[ref]$created); if(-not $created){try{[Windows.Forms.MessageBox]::Show('Codex Monitor ya está en ejecución.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null}catch{};try{$script:mutex.Dispose()}catch{};exit 0}
[MonitorTray]::SetNotificationIdentity()
Initialize-MonitorUi
Initialize-UsageTip
$script:notify.Visible=$true
try {
  Invoke-Update
  $script:timer.Start()
  Initialize-ReleaseChecks
  [Windows.Forms.Application]::Run()
} finally { Close-Monitor }
