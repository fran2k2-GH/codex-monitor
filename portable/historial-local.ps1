function Get-LocalHistoryDirectory {
  Join-Path (Split-Path -Parent (Get-SettingsPath)) 'logs\actividad-local'
}

function Get-LocalHistoryFiles {
  Initialize-LocalTypes
  [Pizarra.ActividadLocal+Historial]::Archivos((Get-LocalHistoryDirectory))
}

function Confirm-LocalHistoryDeletion($Form) {
  $text='Se eliminará el historial de actividad local de todos los días. La tabla en directo y el historial de cuota se conservarán. Si el guardado sigue activo, empezará un historial nuevo con la próxima petición.'
  [Windows.Forms.MessageBox]::Show($Form,$text+"`n`n¿Borrar todo el historial de actividad?",'Codex Monitor','YesNo','Warning','Button2') -eq 'Yes'
}

function Clear-LocalHistory($Form) {
  if (!(Confirm-LocalHistoryDeletion $Form)) { return }
  try {
    $files=if ($script:localReceiver.Archivo) { $script:localReceiver.Archivo.PrepararBorrado() }
      else { Get-LocalHistoryFiles }
    foreach ($file in $files) { [IO.File]::Delete($file.FullName) }
  } catch {
    $null=[Windows.Forms.MessageBox]::Show($Form,'No se pudo borrar todo el historial. Comprueba los permisos y vuelve a intentarlo.','Historial de actividad','OK','Warning')
  }
  Update-LocalHistory $Form
}

function Show-LocalHistoryDay($Form) {
  $ui=$Form.Tag
  $list=$ui.list
  $list.BeginUpdate()
  try {
    $ui.summary=$null
    $list.Items.Clear()
    if ($null -eq $ui.day.SelectedItem) { return }
    $day=$ui.day.SelectedItem.ToString('yyyyMMdd',[cultureinfo]::InvariantCulture)
    $incomplete=$ui.incomplete
    $periods=foreach ($file in $ui.files) {
      if (!$file.Name.StartsWith($day)) { continue }
      try {
        $rows=[Pizarra.ActividadLocal+Historial]::Leer($file.FullName)
        [pscustomobject]@{First=$rows[0].Desde;Rows=$rows}
      } catch { $incomplete=$true }
    }
    $fields='SinCache','EnCache','Salida','Tokens','CreditosEstimados','Errores','Canceladas'
    $totals=@{}
    foreach ($field in $fields) { $totals[$field]=0d }
    $counts=@{Finalizadas=0d;ConTotal=0d;ConDesglose=0d;ConTarifa=0d;Estimables=0d}
    $coverageFields=@($counts.Keys)
    $legacy=$hasTokens=$false
    $period=0
    $first=[datetime]::MaxValue
    $last=[datetime]::MinValue
    foreach ($block in ($periods | Sort-Object First)) {
      $period++
      foreach ($row in ($block.Rows | Sort-Object Sesion,Agente,Desde)) {
        if ($row.Desde -lt $first) { $first=$row.Desde }
        if ($row.Hasta -gt $last) { $last=$row.Hasta }
        $agent=if ($row.Agente) { "Subagente $($row.Agente)" } else { 'Principal' }
        if ($null -eq $row.Finalizadas) { $legacy=$true; $agent+=' ?' }
        else {
          foreach ($field in $coverageFields) { $counts[$field]+=$row.$field }
          if ($row.ConTotal -lt $row.Finalizadas) { $agent+=' *' }
        }
        if ($null -ne $row.Tokens) { $hasTokens=$true }
        $span=$row.Hasta-$row.Desde
        $elapsed=if ($span.Ticks -lt 0) { '—' } else { $span.ToString('hh\:mm\:ss') }
        $values=foreach ($field in $fields) {
          $value=$row.$field
          if ($null -eq $value) {
            # Una fila sin total no aporta consumo, tampoco un cero. El día se marca parcial.
            if ($null -ne $row.Tokens) { $totals[$field]=$null }
            '—'; continue
          }
          if ($null -ne $totals[$field]) { $totals[$field]+=[decimal]$value }
          if ($field -eq 'CreditosEstimados') { Format-LocalCredits ([decimal]$value) } else { $value.ToString('N0') }
        }
        $data=[string[]](@($period,$row.Sesion,$agent,$row.Modelo,$row.Desde.ToString('HH:mm:ss'),$row.Hasta.ToString('HH:mm:ss'),$elapsed)+$values)
        $item=$list.Items.Add([Windows.Forms.ListViewItem]::new($data))
        $item.ToolTipText=Format-LocalCoverage $row -Historial
      }
    }
    if ($list.Items.Count) {
      $values=foreach ($field in $fields) {
        if ($null -eq $totals[$field] -or (!$hasTokens -and $field -notin 'Errores','Canceladas')) { '—' }
        elseif ($field -eq 'CreditosEstimados') { Format-LocalCredits $totals[$field] }
        else { $totals[$field].ToString('N0') }
      }
      $range=if ($last -ge $first) { ($last-$first).ToString('hh\:mm\:ss') } else { '—' }
      $title=if ($incomplete -or $counts.ConTotal -lt $counts.Finalizadas) { 'Parcial' }
        elseif ($legacy) { 'Suma ?' } else { 'Total' }
      $item=[Windows.Forms.ListViewItem]::new([string[]](@($title,'','','',$first.ToString('HH:mm:ss'),$last.ToString('HH:mm:ss'),$range)+$values))
      if ($ui.selection) { $item.BackColor=$ui.selection }
      if ($legacy) { $counts.Finalizadas=$null }
      $item.ToolTipText=$ui.summary=Format-LocalCoverage $counts -Historial
      $null=$list.Items.Insert(0,$item)
    }
    $ui.message=if ($incomplete) { 'Historial incompleto. Hay datos que no se han podido leer o guardar.' }
      else { 'Datos de este equipo, sin separar cuentas. Solo los cierres suman tokens. Elige una fila para ver su cobertura.' }
    Set-LocalCoverageHint $ui
  } catch {
    $list.Items.Clear()
    $ui.status.Text='No se pudo mostrar el resumen de este día.'
  } finally { $list.EndUpdate() }
}

function Update-LocalHistory($Form) {
  $ui=$Form.Tag
  $previous=$ui.day.SelectedItem
  $ui.day.Items.Clear()
  $ui.list.Items.Clear()
  $ui.status.Text='Todavía no hay actividad guardada.'
  try {
    $ui.incomplete=$script:localReceiver.Archivo -and !$script:localReceiver.Archivo.Guardar()
    if ($ui.incomplete) { $ui.status.Text='No se pudo guardar todo el historial de actividad.' }
    $files=@(Get-LocalHistoryFiles)
    $ui.files=@($files | Where-Object Extension -eq '.json')
    if ($files.Count -gt $ui.files.Count) {
      $ui.incomplete=$true
      $ui.status.Text='Historial incompleto. Hay escrituras sin confirmar.'
    }
    $ui.clear.Enabled=$files.Count -gt 0 -or $ui.incomplete
    foreach ($day in ($ui.files | ForEach-Object { $_.Name.Substring(0,8) } | Sort-Object -Descending -Unique)) {
      $null=$ui.day.Items.Add([datetime]::ParseExact($day,'yyyyMMdd',[cultureinfo]::InvariantCulture))
    }
    if ($ui.day.Items.Count) {
      $ui.day.SelectedIndex=if ($previous -and $ui.day.Items.Contains($previous)) { $ui.day.Items.IndexOf($previous) } else { 0 }
    }
  } catch { $ui.status.Text='No se pudo abrir el historial. Comprueba los permisos de la carpeta.' }
}

function Show-LocalHistory {
  if ($script:historyForm) {
    if ($script:historyForm.WindowState -eq 'Minimized') { $script:historyForm.WindowState='Normal' }
    Update-LocalHistory $script:historyForm
    $script:historyForm.Activate()
    return
  }
  $form=[Windows.Forms.Form]::new()
  $form.Text='Codex Monitor · Historial de actividad local'
  $form.StartPosition='Manual'
  $form.ShowInTaskbar=$form.ShowIcon=$false
  $form.AutoScaleMode='None'
  $form.Font=[Drawing.Font]::new('Segoe UI',10)
  $scale=$form.Font.Height/19.0
  $space=[Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position).WorkingArea
  $width=1480*$scale+[Windows.Forms.SystemInformation]::VerticalScrollBarWidth
  $form.ClientSize=[Drawing.Size]::new([Math]::Min($width,$space.Width-40),[Math]::Min(455*$scale,$space.Height-64))
  $form.MinimumSize=[Drawing.Size]::new([Math]::Min(680*$scale,$form.Width),[Math]::Min(330*$scale,$form.Height))
  $mode=Get-MonitorTheme $script:preferences.theme
  $colors=Get-ThemeColors $mode
  $form.BackColor=$colors.background
  $form.ForeColor=$colors.ink
  $form.Padding=[Windows.Forms.Padding]::new([int](16*$scale))
  $top=[Windows.Forms.Panel]::new()
  $top.Dock='Top'
  $top.Height=[int](49*$scale)
  $label=[Windows.Forms.Label]::new()
  $label.Text='Resumen &diario'
  $label.TextAlign='MiddleLeft'
  $label.SetBounds(0,0,[int](124*$scale),[int](34*$scale))
  $day=[Windows.Forms.ComboBox]::new()
  $day.AccessibleName='Día del historial'
  $day.DropDownStyle='DropDownList'
  $day.FormattingEnabled=$true
  $day.FormatString='dd/MM/yyyy'
  $day.SetBounds($label.Right,[int](4*$scale),[int](144*$scale),[int](32*$scale))
  $day.Add_SelectedIndexChanged({ Show-LocalHistoryDay $this.FindForm() })
  if ($mode -eq 'contrast') {
    $refresh=[Windows.Forms.Button]::new()
    $clear=[Windows.Forms.Button]::new()
    $refresh.Text='&Actualizar'
    $clear.Text='&Borrar historial…'
  } else {
    $style=[Pizarra.Estilo]::new((Get-ViewTheme),$scale)
    $refresh=[Pizarra.Accion]::new($style,'&Actualizar',0,$colors.background)
    $clear=[Pizarra.Accion]::new($style,'&Borrar historial…',0,$colors.background)
  }
  $refresh.AccessibleName=$refresh.Text.Replace('&','')
  $refresh.AccessibleDescription='Actualiza los resúmenes guardados en este equipo.'
  $clear.AccessibleDescription='Pide confirmación para borrar todos los días del historial de actividad. Conserva la tabla y el historial de cuota.'
  $clear.AccessibleName=$clear.Text.Replace('&','')
  $refresh.SetBounds([int](284*$scale),0,[int](114*$scale),[int](34*$scale))
  $clear.Dock='Right'
  $clear.Width=[int](162*$scale)
  $top.Padding=[Windows.Forms.Padding]::new(0,0,0,[int](15*$scale))
  $refresh.Add_Click({ Update-LocalHistory $this.FindForm() })
  $clear.Add_Click({ Clear-LocalHistory $this.FindForm() })
  $top.Controls.AddRange(@($label,$day,$refresh,$clear))
  $status=[Windows.Forms.Label]::new()
  $status.Dock='Top'
  $status.Height=[int](66*$scale)
  $status.ForeColor=$colors.heading
  $list=[Windows.Forms.ListView]::new()
  $list.Dock='Fill'
  $list.View='Details'
  $list.FullRowSelect=$true
  $list.MultiSelect=$false
  $list.ShowItemToolTips=$true
  $list.Add_SelectedIndexChanged({
    $owner=$this.FindForm()
    if ($owner -and $owner.Tag -and !$owner.Disposing) { Set-LocalCoverageHint $owner.Tag }
  })
  $list.HeaderStyle='Nonclickable'
  $list.AccessibleName='Totales del día y actividad local por agente y modelo'
  $list.AccessibleDescription='Puede haber inicios sin cierre. Solo los cierres suman tokens. Selecciona una fila para ver cuántos tienen datos.'
  $list.BackColor=$colors.surface
  $list.ForeColor=$colors.ink
  $columns=[ordered]@{'Periodo'=78;'Sesión'=68;'Agente'=124;'Modelo'=132;'Desde'=88;'Hasta'=88;'Intervalo'=92
    'Sin caché'=100;'En caché'=105;'Salida'=88;'Total de tokens'=126;'Créditos estimados'=164;'Errores'=75;'Canceladas'=110}
  foreach ($column in $columns.Keys) {
    $header=$list.Columns.Add($column,[int]($columns[$column]*$scale))
    if ($header.Index -ge 7) { $header.TextAlign='Right' }
  }
  $note=[Windows.Forms.Label]::new()
  $note.Dock='Bottom'
  $note.Height=[int](58*$scale)
  $note.TextAlign='MiddleLeft'
  $note.ForeColor=$colors.detail
  $note.Text="* Suma parcial por cierres sin total.   ? Cobertura desconocida.   — Sin dato.`nEl intervalo incluye pausas. La estimación no confirma cobros ni la cuota consumida."
  $form.Controls.AddRange(@($list,$status,$top,$note))
  $form.Tag=@{day=$day;clear=$clear;list=$list;status=$status;hint=$status;selection=$colors.selection}
  $form.Add_Disposed({
    $this.Font.Dispose()
    if ($script:historyForm -eq $this) { $script:historyForm=$null }
  })
  $script:historyForm=$form
  try {
    Update-LocalHistory $form
    Set-LocalWindowBounds $form $space
    $form.Show()
  } catch { $form.Dispose(); throw }
}
