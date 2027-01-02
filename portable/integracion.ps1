# El estado que se conserva entre comprobaciones nunca contiene el TOML ni el enlace.
function Get-IntegrationReason([string]$Code) {
  switch ($Code) {
    'Missing'       { 'No se encontró el archivo de configuración de Codex.' }
    'Denied'        { 'Acceso denegado al leer la configuración.' }
    'Busy'          { 'Lectura inestable. El archivo está ocupado o ha cambiado.' }
    'Path'          { 'La ubicación no es local, está redirigida o no se pudo comprobar.' }
    'Large'         { 'El archivo supera el límite de 4 MiB.' }
    'Empty'         { 'El archivo está vacío. Si es intencionado, añade un comentario antes de activar la integración.' }
    'Nul'           { 'Se han encontrado bytes NUL. Comprueba el archivo antes de continuar.' }
    'Encoding'      { 'La codificación UTF-8 no es válida.' }
    'Cut'           { 'La configuración parece incompleta. Revisa las últimas modificaciones.' }
    'Embedded'      { 'El marcador está dentro de otro valor. Revisa el archivo manualmente.' }
    'NoSpace'       { 'No hay espacio para el bloque dentro del límite de 4 MiB.' }
    'Absent'        { 'Falta el bloque de Codex Monitor.' }
    'Partial'       { 'El bloque de Codex Monitor está incompleto.' }
    'Duplicate'     { 'Hay más de un bloque de Codex Monitor.' }
    'Altered'       { 'El bloque se ha modificado o hay contenido ajeno vinculado a él.' }
    'Foreign'       { 'Hay referencias a la integración sin una plantilla reconocida.' }
    'Conflict'      { 'Hay hooks o servidores MCP incompatibles con la integración.' }
    'OtherBinding'  { 'La configuración ya no corresponde al receptor de este monitor.' }
    'OtherHome'     { 'Ha cambiado la ubicación de configuración. Comprueba el perfil y vuelve a abrir el monitor.' }
    'Existing'      { 'Ya existe un bloque de Codex Monitor. Revísalo antes de activar la integración.' }
    'Occupied'      { 'El puerto de la integración ya está ocupado.' }
    'Receiver'      { 'No se pudo preparar el receptor local.' }
    'Listen'        { 'No se pudo iniciar la escucha del receptor.' }
    'History'       { 'No se pudo iniciar el historial de actividad.' }
    'Save'          { 'La activación no se completó al guardar los cambios.' }
    'Started'       { 'El receptor se inició correctamente.' }
    'Ok'            { 'Se reconoce el bloque de Codex Monitor.' }
    default         { 'No se ha podido leer o comprobar la configuración.' }
  }
}

function Read-IntegrationConfig($Path) {
  [Pizarra.LecturaLocal]::Leer($Path,$true,$true)
}

function Get-LocalConfigReview($Read) {
  if ($Read.Codigo -ne 'Ok') { return @{Code=$Read.Codigo} }
  $text=$Read.Texto
  # Conservar la marca UTF-8 en el original y omitirla solo al localizar marcadores.
  $markers=$text.TrimStart([char]0xfeff)
  $opens=[regex]::Matches($markers,'(?im)^[ \t]*# >>> Codex Monitor MCP').Count
  $ends=[regex]::Matches($text,'(?i)# <<< Codex Monitor MCP').Count
  if ($opens -gt 1 -or $ends -gt 1) { return @{Code='Duplicate'} }
  if ($opens -ne $ends -or $markers -match '(?im)^[ \t]*# (?:>>>|<<<) Codex Monitor(?: M(?:C)?)?\s*\z') {
    return @{Code='Partial'}
  }
  try { $block=Get-LocalBlock $text }
  catch {
    if (!$opens) { return @{Code='Foreign'} }
    return @{Code='Altered'}
  }
  $other=if ($block) { $block.Other } else { $text }
  try { Assert-LocalCompatibility $other }
  catch { return @{Code='Conflict'} }
  if ($block) { return @{Code='Ok';Block=$block} }
  @{Code='Absent'}
}

function Get-SettingsDigest([string]$Text) {
  $sha=[Security.Cryptography.SHA256]::Create()
  try { [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))) }
  finally { $sha.Dispose() }
}

function Get-SettingsSource($Read) {
  if ($Read.Codigo -ne 'Ok') { return @{Code=$Read.Codigo} }
  try {
    $text=$Read.Texto.TrimStart([char]0xfeff)
    $doc=[Text.Json.JsonDocument]::Parse([string]$text)
    try {
      $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
      foreach ($property in $doc.RootElement.EnumerateObject()) {
        if (!$seen.Add($property.Name)) { return @{Code='Invalid'} }
      }
    } finally { $doc.Dispose() }
    $data=$text | ConvertFrom-Json -Depth 5 -NoEnumerate -ErrorAction Stop
    if ($data -isnot [pscustomobject]) { return @{Code='Invalid'} }
    if ($seen.Contains('schemaVersion') -and $data.schemaVersion -isnot [long] -and $data.schemaVersion -isnot [int]) {
      return @{Code='Invalid'}
    }
    if ($seen.Contains('schemaVersion') -and $data.schemaVersion -lt 1) { return @{Code='Invalid'} }
    if ($data.schemaVersion -gt 3) { return @{Code='Future'} }
    if ($data.schemaVersion -ne 3 -and ($seen.Contains('localActivity') -or $seen.Contains('localHistory'))) {
      return @{Code='Invalid'}
    }
    if ($data.schemaVersion -eq 3) {
      foreach ($key in 'localActivity','localHistory') {
        if ($seen.Contains($key) -and $data.$key -isnot [bool]) { return @{Code='Invalid'} }
      }
      if ($data.localHistory -and !$data.localActivity) { return @{Code='Invalid'} }
    }
    @{Code='Ok';Data=$data;Digest=(Get-SettingsDigest $Read.Texto)}
  } catch { @{Code='Invalid'} }
}

function Get-SettingsReason([string]$Code) {
  switch ($Code) {
    'Ok'      { 'Preferencias leídas.' }
    'Missing' { 'Sin preferencias guardadas. Se aplican los valores iniciales.' }
    'Future'  { 'Ajustes de una versión posterior. Archivo protegido.' }
    'Changed' { 'Las preferencias han cambiado. Vuelve a abrir el monitor antes de guardar.' }
    'Denied'  { 'Acceso denegado a las preferencias. Se conservan sin cambios.' }
    'Busy'    { 'Lectura inestable de preferencias. Vuelve a comprobarlas.' }
    default   { 'Preferencias ilegibles o incoherentes. Revisa el archivo antes de guardar.' }
  }
}

function Get-CurrentSettingsCode($Source) {
  if ($Source.Code -notin 'Ok','Missing') { return $Source.Code }
  if ($Source.Code -ne $script:settingsSource.Code -or $Source.Digest -cne $script:settingsSource.Digest) { return 'Changed' }
  $Source.Code
}

function Assert-CurrentSettings {
  if ($script:futureSettings) { throw [Pizarra.AvisoLocal]::new((Get-SettingsReason 'Future')) }
  if ($script:settingsSource.Code -notin 'Ok','Missing') { throw [Pizarra.AvisoLocal]::new((Get-SettingsReason $script:settingsSource.Code)) }
  $read=[Pizarra.LecturaLocal]::Leer((Get-SettingsPath),$false,$true)
  $code=Get-CurrentSettingsCode (Get-SettingsSource $read)
  if ($code -notin 'Ok','Missing') { throw [Pizarra.AvisoLocal]::new((Get-SettingsReason $code)) }
}

function New-LocalAttempt([string]$Stage) {
  $script:lastLocalStart=@{At=[datetime]::UtcNow;Stage=$Stage;Code='Read';Listen=$false}
}

function Open-LocalReceiver($Port,$Key) {
  $a=$script:lastLocalStart
  $a.Stage='Preparación'
  $a.Code='Receiver'
  Initialize-LocalTypes
  $a.Stage='Escucha'
  $a.Code='Listen'
  $a.Listen=$true
  try { New-LocalReceiver $Port $Key }
  catch {
    $errorBase=$_.Exception.GetBaseException()
    if ($errorBase -is [Net.Sockets.SocketException] -and $errorBase.SocketErrorCode -eq [Net.Sockets.SocketError]::AddressAlreadyInUse) {
      $a.Code='Occupied'
    }
    throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason $a.Code))
  }
}

function Test-LocalBlockSpace([string]$Text) {
  # Reservar el máximo de cinco cifras del puerto antes de preparar el receptor.
  $eol=if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
  $template=New-LocalBlock 65535 ('0'*32) $eol
  [Text.Encoding]::UTF8.GetByteCount($Text) + [Text.Encoding]::UTF8.GetByteCount($template) -le 4MB
}

function Get-LocalChange([bool]$Enable,[switch]$HistoryOnly) {
  Assert-CurrentSettings
  try { $path=Get-LocalConfigPath } catch { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'Path')) }
  if ($script:localHome -and $script:localHome -ne $path) { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'OtherHome')) }
  $read=Read-IntegrationConfig $path
  $review=Get-LocalConfigReview $read
  if ($review.Code -notin 'Ok','Absent') { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason $review.Code)) }
  if ($HistoryOnly) {
    if (!$review.Block) { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'Absent')) }
    if ($script:localReceiver -and !(Test-LocalBinding $path $review.Block)) { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'OtherBinding')) }
    return
  }
  if (!$Enable -or $script:localCut) { throw [Pizarra.AvisoLocal]::new('Revisa la baja solicitada antes de activar la integración.') }
  if (!(Test-LocalBlockSpace $read.Texto)) { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'NoSpace')) }
  if ($review.Block -or $script:localReceiver) { throw [Pizarra.AvisoLocal]::new((Get-IntegrationReason 'Existing')) }
  @{Path=$path;Before=$read.Texto;Block=$review.Block}
}

function Get-LocalStartNotice {
  $a=$script:lastLocalStart
  if ($a -and !$script:localReceiver -and $script:preferences.localActivity -and $a.Code -ne 'Started') {
    $reason=Get-IntegrationReason $a.Code
    if ($reason.Length -gt 52) { $reason='Revisa la integración local.' }
    'Último intento · '+$reason
  }
}
