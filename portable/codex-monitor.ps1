[CmdletBinding()]
param()

#requires -Version 7.0

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class CodexMonitorNative {
  [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern bool DestroyIcon(IntPtr handle);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
}
'@
$references = @(
  [ComponentModel.Component].Assembly.Location
  [Drawing.Color].Assembly.Location
  [Drawing.Graphics].Assembly.Location
  [Windows.Forms.Padding].Assembly.Location
  [Windows.Forms.ProfessionalColorTable].Assembly.Location
  (Get-ChildItem -LiteralPath $PSHOME -Filter 'System.Private.Windows*.dll').FullName
) | Where-Object { $_ } | Select-Object -Unique
Add-Type -ReferencedAssemblies ($references + 'System.Runtime.InteropServices') -Path (Join-Path $PSScriptRoot 'MonitorTray.cs')
Add-Type -ReferencedAssemblies $references @'
using System.Drawing;
using System.Windows.Forms;
public sealed class MonitorCheckBox : CheckBox {
  public Color Accent { get; set; }
  public Color DisabledText { get; set; }
  public Color SoftFill { get; set; }
  public Color Outline { get; set; }
  public int BoxSize => System.Math.Min(Height - 4, System.Math.Max(17, Font.Height));
  public int TextStart => 2 + BoxSize + BoxSize / 2;
  private bool hover;

  public MonitorCheckBox() { DoubleBuffered = true; }
  protected override void OnMouseEnter(System.EventArgs e) { base.OnMouseEnter(e); hover = true; Invalidate(); }
  protected override void OnMouseLeave(System.EventArgs e) { base.OnMouseLeave(e); hover = false; Invalidate(); }
  protected override void OnPaint(PaintEventArgs e) {
    if (SystemInformation.HighContrast) { base.OnPaint(e); return; }
    var g = e.Graphics;
    // CheckBox es opaco. El búfer reutilizado puede contener píxeles de otra fila.
    g.Clear(BackColor);
    var state = g.Save();
    g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
    float s = BoxSize - 1, x = 2, y = (Height - BoxSize) / 2;
    float d = s * .55f;
    var ink = Enabled ? Accent : Outline;
    using (var path = new System.Drawing.Drawing2D.GraphicsPath())
    using (var brush = new SolidBrush(Checked ? SoftFill : BackColor))
    using (var edge = new Pen(hover && Enabled ? Accent : (Checked ? Color.FromArgb(110, ink) : Outline), s / 15f)) {
      path.AddArc(x, y, d, d, 180, 90);
      path.AddArc(x+s-d, y, d, d, 270, 90);
      path.AddArc(x+s-d, y+s-d, d, d, 0, 90);
      path.AddArc(x, y+s-d, d, d, 90, 90);
      path.CloseFigure();
      g.FillPath(brush, path);
      g.DrawPath(edge, path);
    }
    if (Checked) {
      using (var tick = new Pen(ink, s * .135f)) {
        tick.StartCap = tick.EndCap = System.Drawing.Drawing2D.LineCap.Round;
        tick.LineJoin = System.Drawing.Drawing2D.LineJoin.Round;
        g.DrawLines(tick, new PointF[] {
          new PointF(x+s*.23f, y+s*.51f), new PointF(x+s*.43f, y+s*.70f), new PointF(x+s*.78f, y+s*.31f)
        });
      }
    }
    g.Restore(state);
    var text = new Rectangle(TextStart, 0, Width - TextStart - 2, Height);
    var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPadding |
                TextFormatFlags.PreserveGraphicsClipping | TextFormatFlags.PreserveGraphicsTranslateTransform;
    if (!ShowKeyboardCues) flags |= TextFormatFlags.HidePrefix;
    TextRenderer.DrawText(g, Text, Font, text, Enabled ? ForeColor : DisabledText, flags);
    if (Focused && ShowFocusCues)
      ControlPaint.DrawFocusRectangle(g, new Rectangle(0,0,Width-1,Height-1), ForeColor, BackColor);
  }
}
public sealed class MonitorComboBox : ComboBox {
  public Color Accent { get; set; }
  public Color Outline { get; set; }
  public Color HighlightFill { get; set; }
  private bool hover;

  public MonitorComboBox() {
    DropDownStyle = ComboBoxStyle.DropDownList;
    DrawMode = DrawMode.OwnerDrawFixed;
    SetStyle(ControlStyles.UserPaint | ControlStyles.Opaque | ControlStyles.ResizeRedraw, true);
    DoubleBuffered = true;
  }
  protected override void OnMouseEnter(System.EventArgs e) { base.OnMouseEnter(e); hover = true; Invalidate(); }
  protected override void OnMouseLeave(System.EventArgs e) { base.OnMouseLeave(e); hover = false; Invalidate(); }
  protected override void OnGotFocus(System.EventArgs e) { base.OnGotFocus(e); Invalidate(); }
  protected override void OnLostFocus(System.EventArgs e) { base.OnLostFocus(e); RefreshHover(); }
  protected override void OnDropDown(System.EventArgs e) { base.OnDropDown(e); Invalidate(); }
  protected override void OnDropDownClosed(System.EventArgs e) { base.OnDropDownClosed(e); RefreshHover(); }
  protected override void OnSelectedIndexChanged(System.EventArgs e) { base.OnSelectedIndexChanged(e); Invalidate(); }
  private void RefreshHover() {
    hover = ClientRectangle.Contains(PointToClient(MousePosition));
    Invalidate();
  }

  private void DrawLabel(Graphics g, Rectangle bounds, int index, Color color) {
    if (index < 0 || index >= Items.Count) return;
    bounds.Inflate(-Font.Height / 2, 0);
    TextRenderer.DrawText(g, GetItemText(Items[index]), Font, bounds, color,
      TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix |
      TextFormatFlags.NoPadding | TextFormatFlags.PreserveGraphicsClipping | TextFormatFlags.PreserveGraphicsTranslateTransform);
  }

  // Windows mantiene la lista, la selección, la accesibilidad y la navegación.
  protected override void OnDrawItem(DrawItemEventArgs e) {
    bool selected = (e.State & DrawItemState.Selected) != 0;
    using (var fill = new SolidBrush(selected ? HighlightFill : BackColor))
      e.Graphics.FillRectangle(fill, e.Bounds);
    DrawLabel(e.Graphics, e.Bounds, e.Index, selected ? Accent : ForeColor);
  }
  protected override void OnPaint(PaintEventArgs e) {
    var g = e.Graphics;
    g.Clear(Parent?.BackColor ?? BackColor);
    if (Height < 8 || Width < Height) return;
    var state = g.Save();
    g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
    float w = Width-2, h = Height-2, d = h*.54f;
    bool active = Focused || DroppedDown;
    using (var path = new System.Drawing.Drawing2D.GraphicsPath())
    using (var fill = new SolidBrush(BackColor))
    using (var edge = new Pen(active || hover ? Accent : Outline, active ? 1.65f : 1f)) {
      path.AddArc(1,1,d,d,180,90);
      path.AddArc(1+w-d,1,d,d,270,90);
      path.AddArc(1+w-d,1+h-d,d,d,0,90);
      path.AddArc(1,1+h-d,d,d,90,90);
      path.CloseFigure();
      g.FillPath(fill,path);
      g.DrawPath(edge,path);
    }
    float x = Width - Height*.55f, y = Height*.5f, a = Height*.125f, b = (DroppedDown ? -1 : 1)*a*.5f;
    using (var pen = new Pen(Accent, System.Math.Max(1.5f, Height*.055f))) {
      pen.StartCap = pen.EndCap = System.Drawing.Drawing2D.LineCap.Round;
      pen.LineJoin = System.Drawing.Drawing2D.LineJoin.Round;
      g.DrawLines(pen, new PointF[] {new PointF(x-a,y-b),new PointF(x,y+b),new PointF(x+a,y-b)});
    }
    g.Restore(state);
    DrawLabel(g, new Rectangle(0,0,Width-Height,Height), SelectedIndex, ForeColor);
  }
}
public sealed class UsageTip : Control {
  public string[] Titles;
  public double[] Percent;
  public Color[] Inks;
  public Color Track;
  public Color Detail;
  public Font Small;
  public string Updated;
  protected override CreateParams CreateParams {
    get {
      var p = base.CreateParams;
      p.Style = unchecked((int)0x80000000); // WS_POPUP
      p.ExStyle |= 0x08000000 | 0x80 | 0x20; // Sin activar, ventana auxiliar y transparente al ratón.
      return p;
    }
  }
  public UsageTip() {
    Visible = false;
    SetTopLevel(true);
    SetStyle(ControlStyles.Selectable, false);
    DoubleBuffered = true;
  }
  public void Place(Point point, Rectangle area) {
    int unit = Font.Height;
    int width = 12*unit, height = (Titles.Length * 2 + 2)*unit + unit/2;
    int x = System.Math.Clamp(point.X-width/2, area.Left+4, area.Right-width-4);
    int y = point.Y-height-unit;
    if (y < area.Top) y = point.Y+unit;
    SetBounds(x, System.Math.Clamp(y,area.Top+4,area.Bottom-height-4),width,height);
    using (var path = new System.Drawing.Drawing2D.GraphicsPath()) {
      path.AddArc(0,0,unit,unit,180,90);
      path.AddArc(width-unit,0,unit,unit,270,90);
      path.AddArc(width-unit,height-unit,unit,unit,0,90);
      path.AddArc(0,height-unit,unit,unit,90,90);
      path.CloseFigure();
      Region = new Region(path);
    }
  }
  protected override void OnPaint(PaintEventArgs e) {
    var g=e.Graphics;
    g.Clear(BackColor);
    g.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
    int u=Font.Height, left=2*u/3, width=Width-2*left, top=u/2;
    var flags=TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter;
    for (int i=0;i<Titles.Length;i++) {
      var line=new Rectangle(left,top,width,u);
      TextRenderer.DrawText(g,Titles[i],Font,line,ForeColor,flags);
      TextRenderer.DrawText(g,Percent[i].ToString("0.##")+" %",Font,line,Inks[i],flags|TextFormatFlags.Right);
      int y=top+u+u/3;
      using(var pen=new Pen(Track,u*.25f)) {
        pen.StartCap=pen.EndCap=System.Drawing.Drawing2D.LineCap.Round;
        int x=left+2, span=width-4;
        g.DrawLine(pen,x,y,x+span,y);
        pen.Color=Inks[i];
        if(Percent[i]>0) g.DrawLine(pen,x,y,x+(float)(span*Percent[i]/100),y);
      }
      top+=2*u;
    }
    using(var rule=new Pen(Track)) g.DrawLine(rule,left,top,Width-left,top);
    TextRenderer.DrawText(g,Updated,Small,new Rectangle(left,top,width,Height-top),Detail,flags);
  }
}
public sealed class AccountRow : ToolStripLabel {
  public string Account { get; set; }
  public string Plan { get; set; }
  public Color Fill { get; set; }
  public Color Ink { get; set; }
  protected override void OnPaint(PaintEventArgs e) {
    var flags = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix;
    int h = Font.Height + 4, y = (Height-h)/2;
    int w = TextRenderer.MeasureText(e.Graphics, Plan, Font, Size.Empty, flags).Width + h;
    int x = 5;
    if (!string.IsNullOrEmpty(Account)) {
      int used = System.Math.Min(Width-w-22, TextRenderer.MeasureText(e.Graphics, Account, Font, Size.Empty, flags).Width + 2);
      TextRenderer.DrawText(e.Graphics, Account, Font, new Rectangle(x,0,used,Height), ForeColor, flags|TextFormatFlags.EndEllipsis);
      x += used + 10;
    }
    using (var path = new System.Drawing.Drawing2D.GraphicsPath())
    using (var fill = new SolidBrush(Fill)) {
      path.AddArc(x,y,h,h,90,180);
      path.AddArc(x+w-h,y,h,h,270,180);
      path.CloseFigure();
      e.Graphics.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
      e.Graphics.FillPath(fill,path);
    }
    TextRenderer.DrawText(e.Graphics, Plan, Font, new Rectangle(x,y,w,h), Ink, flags|TextFormatFlags.HorizontalCenter);
  }
}
public sealed class LimitRow : ToolStripLabel {
  public string Caption { get; set; }
  public string ValueText { get; set; }
  public Color CaptionColor { get; set; }
  public Color TrackColor { get; set; }
  public double Fraction { get; set; }

  protected override void OnPaint(PaintEventArgs e) {
    var rect = new Rectangle(2, Padding.Top, Width - 4, Height - Padding.Vertical);
    var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine;
    TextRenderer.DrawText(e.Graphics, Caption, Font, rect, CaptionColor, flags);
    TextRenderer.DrawText(e.Graphics, ValueText, Font, rect, ForeColor, flags | TextFormatFlags.Right);
    int h = System.Math.Max(4, Font.Height / 4);
    var bar = new Rectangle(5, Height - h - 2, Width - 10, h);
    using (var track = new SolidBrush(TrackColor))
    using (var fill = new SolidBrush(ForeColor)) {
      e.Graphics.FillRectangle(track, bar);
      bar.Width = (int)System.Math.Round(bar.Width * Fraction);
      e.Graphics.FillRectangle(fill, bar);
    }
  }
}
public sealed class CodexMonitorColorTable : ProfessionalColorTable {
  public bool Dark { get; set; }
  public override Color ToolStripDropDownBackground => Dark ? Color.FromArgb(32,43,57) : Color.White;
  public override Color MenuItemSelected => Dark ? Color.FromArgb(48,72,89) : Color.FromArgb(224,243,240);
  public override Color MenuItemBorder => MenuItemSelected;
  public override Color SeparatorLight => Dark ? Color.FromArgb(66,81,104) : Color.FromArgb(222,229,238);
  public override Color SeparatorDark => SeparatorLight;
  public override Color MenuBorder => SeparatorLight;
}
'@

$script:closing = $false
$script:updating = $false
$script:icons = @{}
$script:alertState = @{}

$script:staleAfter = [TimeSpan]::FromMinutes(5)
$script:state = [ordered]@{
  fiveHour=$null; weekly=$null; gptReserve=$null; otherRateLimits=@(); credits=$null; resetCredits=$null
  lastSuccessfulRateLimitsUpdate=$null; rateLimitsError=$null; historyError=$false
  partial=$false; restricted=$false; hasLimits=$false
}

. (Join-Path $PSScriptRoot 'startup.ps1')
. (Join-Path $PSScriptRoot 'settings.ps1')
. (Join-Path $PSScriptRoot 'updates.ps1')

function To-LocalTime($unix) {
  if (($unix -isnot [long] -and $unix -isnot [int]) -or $unix -le 0 -or $unix -gt 253402300799) { return }
  [DateTimeOffset]::FromUnixTimeSeconds($unix).ToLocalTime()
}
function New-Limit($bucket, $slot) {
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
  $group = $map.codex
  $reserve = $null
  foreach ($entry in $map.PSObject.Properties) {
    if ($entry.Value.limitName -eq 'gpt-reserve') { $reserve = New-Limit $entry.Value.primary 'primary' }
    if ($null -eq $group -and ($entry.Value.limitId -eq 'codex' -or
        (-not $entry.Value.limitId -and $entry.Value.limitName -eq 'codex'))) { $group = $entry.Value }
  }
  if ($null -eq $group) { $group = $result.rateLimits }
  if (($group.limitId -and $group.limitId -ne 'codex') -or $group.limitName -eq 'gpt-reserve' -or
      (-not $group.limitId -and $group.limitName -and $group.limitName -ne 'codex' -and $null -eq $map.codex)) {
    $group = $null
  }
  $limits = @{}
  $others = @()
  $partial = $false
  foreach ($slot in 'primary','secondary') {
    if ($null -eq $group.$slot) { continue }
    $limit = New-Limit $group.$slot $slot
    if (-not $limit) { $partial = $true; continue }
    $kind = switch ($limit.duration) { 300 {'fiveHour'} 10080 {'weekly'} default {'other'} }
    if ($kind -eq 'other') { $others += $limit; continue }
    if ($limits.ContainsKey($kind)) { $partial = $true; $limits[$kind] = $null }
    else { $limits[$kind] = $limit }
  }
  # Solo aceptar los valores escalares que se muestran o persisten.
  $credits = [ordered]@{}
  $balance = $group.credits.balance
  if (($balance -is [string] -or $balance -is [long] -or $balance -is [double] -or $balance -is [int]) -and [string]$balance -cmatch '\A-?[0-9]{1,14}(?:\.[0-9]{1,8})?\z') {
    $credits.balance = [string]$balance
  }
  foreach ($key in 'unlimited','hasCredits') {
    if ($group.credits.$key -is [bool]) { $credits[$key] = $group.credits.$key }
  }
  $resets = $null
  $count = $result.rateLimitResetCredits.availableCount
  if (($count -is [int] -or $count -is [long]) -and $count -ge 0 -and $count -le [int]::MaxValue) {
    $dates = @()
    $expired = $false
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($count -gt 0 -and $result.rateLimitResetCredits.credits -is [array]) {
      foreach ($detail in $result.rateLimitResetCredits.credits) {
        if ($detail.status -isnot [string] -or $detail.status -cne 'available') { continue }
        if ($detail.id -is [string] -and $detail.id -and !$seen.Add($detail.id)) { continue }
        $date = To-LocalTime $detail.expiresAt
        if ($date -and $date -le [DateTimeOffset]::Now) { $expired = $true }
        elseif ($date) {
          $dates += [pscustomobject]@{expiresAt=$detail.expiresAt}
        }
      }
    }
    if ($dates.Count -gt $count) { $dates = @() }
    $resets = [pscustomobject]@{availableCount=$count;credits=$dates;expired=$expired}
  }
  if (-not $response.badge.key -or $script:state.badge.key -cne $response.badge.key) {
    $script:alertState.Clear()
  }
  $script:state.badge = $response.badge
  $script:state.plan = Get-ConfirmedPlan $response.badge $group
  $script:state.fiveHour = $limits.fiveHour
  $script:state.weekly = $limits.weekly
  $script:state.gptReserve = $reserve
  $script:state.otherRateLimits = $others
  $script:state.credits = if ($credits.Count) { [pscustomobject]$credits }
  $script:state.resetCredits = $resets
  $script:state.partial = $partial
  $script:state.reason = Get-RestrictionReason $result $group
  $script:state.restricted = [bool]$script:state.reason
  $script:state.hasLimits = [bool]($limits.fiveHour -or $limits.weekly -or $others.Count)
}
function Get-Remaining($limit) {
  if ($null -eq $limit.used -or ($limit.reset -and $limit.reset -le [DateTimeOffset]::Now)) { return }
  return [Math]::Round(100.0 - $limit.used, 8)
}

function Get-ColorName($limit) {
  $remaining=Get-Remaining $limit; if($null -eq $remaining){return 'gray'}
  if($remaining -gt 50){return 'green'}; if($remaining -gt 20){return 'yellow'}; 'red'
}
function Test-AlertTransition($kind, $previous, $current) {
  if($null -eq $previous -or $current -notin @('green','yellow','red')){return $false}
  if ($kind -eq 'weekly') {
    if ($current -eq 'yellow') { return $script:preferences.weeklyYellow -and $previous -eq 'green' }
    return $script:preferences.weeklyRed -and $current -eq 'red' -and $previous -in 'green','yellow'
  }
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
  if($null -eq $Credits){return};$section=[Collections.Generic.List[string]]::new();$section.Add('Créditos');$balance=Get-HistoryProperty $Credits 'balance';if($null -ne $balance -and -not [string]::IsNullOrWhiteSpace([string]$balance)){$section.Add(('  Saldo: '+[string]$balance))};$hasCredits=Get-HistoryProperty $Credits 'hasCredits';if($hasCredits -is [bool]){if($hasCredits){$section.Add('  Tiene créditos: sí')}elseif($null -eq $balance){$section.Add('  Tiene créditos: no')}};$unlimited=Get-HistoryProperty $Credits 'unlimited';if($unlimited -is [bool] -and $unlimited){$section.Add('  Sin límite')};$resetCredits=Get-HistoryProperty $Credits 'resetCredits';$available=Format-HistoryPercent (Get-HistoryProperty $resetCredits 'availableCount');if($null -ne $available){$section.Add(('  Reinicios disponibles: '+$available.TrimEnd('%')))};$expiration=Format-HistoryDate (Get-HistoryProperty $Credits 'expiration') $false;if($null -ne $expiration){$section.Add(('  Expiración: '+$expiration))};if($section.Count -gt 1){foreach($line in $section){$Lines.Add($line)};$Lines.Add('')}
}
function Format-HistoryEvent($Event) {
  $lines=[Collections.Generic.List[string]]::new();$observed=Format-HistoryDate (Get-HistoryProperty $Event 'observedAt');$eventLabel=Get-HistoryEventLabel (Get-HistoryProperty $Event 'eventType');$heading=if($null -ne $observed){'{0} · {1}' -f $observed,$eventLabel}else{$eventLabel};$lines.Add($heading);$origin=Get-HistoryOriginLabel (Get-HistoryProperty $Event 'updateSource');if($null -ne $origin){$lines.Add(('Origen: '+$origin))};$lines.Add('')
  $changed=Get-HistoryChangedLimits $Event;$showFive=$changed -contains 'fiveHour';$showWeekly=$changed -contains 'weekly';Add-HistoryLimitSection $lines '5 horas' (Get-HistoryProperty $Event 'fiveHour') ($showFive);Add-HistoryLimitSection $lines 'Semana' (Get-HistoryProperty $Event 'weekly') ($showWeekly);Add-HistoryLimitSection $lines 'GPT Reserve' (Get-HistoryProperty $Event 'gptReserve') $false;Add-HistoryCreditsSection $lines (Get-HistoryProperty $Event 'credits')
  if($changed.Count -gt 0){$labels=@($changed|ForEach-Object{Get-HistoryLimitLabel $_}|Where-Object{$_});if($labels.Count -gt 0){$lines.Add('Cambio detectado:');$lines.Add(('  '+($labels -join ', ')));$lines.Add('')}}
  while($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count-1])){$lines.RemoveAt($lines.Count-1)}; $lines.ToArray()
}
function New-UsageHistoryView($SourcePath, $ViewPath) {
  $directory=Split-Path -Parent $ViewPath;if(-not (Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force|Out-Null};$staging=Join-Path $directory ('usage-history-view-'+[guid]::NewGuid().ToString('N')+'.tmp');$writer=$null
  try {
    $writer=[IO.StreamWriter]::new($staging,$false,[Text.UTF8Encoding]::new($false));$writer.WriteLine('Codex Monitor - Histórico de consumo');$writer.WriteLine('Fuente: usage-history.jsonl');$writer.WriteLine(('Generado: '+(Get-Date).ToString('dd/MM/yyyy HH:mm:ss')));$writer.WriteLine('');$separator='------------------------------------------------------------';$writer.WriteLine($separator);$first=$true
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
  if(-not (Test-UsageHistoryExists $path)) { try{[Windows.Forms.MessageBox]::Show('Todavía no hay histórico disponible.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Information)|Out-Null}catch{};return }
  $viewPath=Join-Path (Join-Path ([IO.Path]::GetTempPath()) 'CodexMonitor') 'usage-history-view.txt'
  try { New-UsageHistoryView $path $viewPath } catch { try{[Windows.Forms.MessageBox]::Show('No se pudo abrir el histórico de consumo.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)|Out-Null}catch{};return }
  try { Start-Process -FilePath $viewPath -ErrorAction Stop }
  catch { try { Start-Process -FilePath 'notepad.exe' -ArgumentList @($viewPath) -ErrorAction Stop } catch { try{[Windows.Forms.MessageBox]::Show('No se pudo abrir el histórico de consumo.','Codex Monitor',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)|Out-Null}catch{} } }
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
  if (-not $script:state.badge.key) {
    $script:alertState.Clear()
    return [pscustomobject]@{alerts=@();historyEvent=$null}
  }
  $changed = @()
  $previous = @{}
  $increased = $cycle = $baseline = $false
  foreach ($kind in 'fiveHour','weekly') {
    $current = $script:state[$kind]
    $last = $script:alertState[$kind]
    $value = Get-Remaining $current
    $script:alertState[$kind] = $null
    if ($null -eq $value) { continue }
    $script:alertState[$kind] = $current
    if ($ResetBaseline -or $null -eq $last) { $baseline = $true; continue }
    $before = 100.0 - $last.used
    $differentCycle = $last.reset -and $current.reset -and $last.reset -ne $current.reset
    if ($differentCycle -or ($last.reset -and $last.reset -le [DateTimeOffset]::Now)) {
      $cycle = $true
      $changed += $kind
      continue
    }
    $previous[$kind] = $last
    if ($current.used -eq $last.used) { continue }
    $changed += $kind
    if ($value -gt $before) { $increased = $true; continue }
    if (Test-AlertTransition $kind (Get-ColorName $last) (Get-ColorName $current)) {
      $title = Get-HistoryLimitLabel $kind
      $alerts += [pscustomobject]@{kind=$kind;text=("$title · $value % restante")}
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
function Is-Stale {
  $time = $script:state.lastSuccessfulRateLimitsUpdate
  if ($null -eq $time) { return $true }
  $age = [DateTime]::UtcNow - $time.ToUniversalTime()
  return $age -ge $script:staleAfter -or $age.Ticks -lt 0
}

function New-StatusIcon($top,$bottom) {
  $colors=@{green=[Drawing.Color]::FromArgb(46,160,67);yellow=[Drawing.Color]::FromArgb(220,170,0);red=[Drawing.Color]::FromArgb(210,55,45);gray=[Drawing.Color]::FromArgb(125,125,125)}
  $bmp=[Drawing.Bitmap]::new(16,16); $g=[Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::Transparent)
  $upper = [Drawing.SolidBrush]::new($colors[$top])
  $lower = [Drawing.SolidBrush]::new($colors[$bottom])
  $g.FillRectangle($upper,1,1,14,6)
  $g.FillRectangle($lower,1,9,14,6)
  $upper.Dispose()
  $lower.Dispose()

  $pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb(60,60,60)); $g.DrawRectangle($pen,1,1,13,13); $g.DrawLine($pen,1,8,14,8); $pen.Dispose(); $g.Dispose()
  $h=$bmp.GetHicon(); $temp=[Drawing.Icon]::FromHandle($h); $icon=[Drawing.Icon]$temp.Clone(); $temp.Dispose(); [CodexMonitorNative]::DestroyIcon($h)|Out-Null; $bmp.Dispose(); return $icon
}
function Get-Icon($top,$bottom) { $key="$top/$bottom"; if(-not $script:icons.ContainsKey($key)){$script:icons[$key]=New-StatusIcon $top $bottom}; $script:icons[$key] }
function Add-MenuLabel($text, $font, $color, $top=2) {
  $item = [Windows.Forms.ToolStripLabel]::new($text)
  $item.TextAlign = 'MiddleLeft'
  $item.Font = $font
  $item.ForeColor = if ($script:contrast) { [Drawing.SystemColors]::MenuText }
                    elseif ($script:dark) {
                      switch ($color) {
                        '#182F4E' { $script:colors.ink }
                        '#B32C3E' { [Drawing.ColorTranslator]::FromHtml('#FF98A5') }
                        '#945500' { [Drawing.ColorTranslator]::FromHtml('#FFD183') }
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
  $row.Fill = [Drawing.ColorTranslator]::FromHtml($(if ($script:dark) { '#16463F' } else { '#DDF3ED' }))
  $row.AutoSize = $false
  $row.Size = [Drawing.Size]::new([int](250*$script:menuHeaderFont.Height/18),($row.Font.Height+10))
  $row.Margin = [Windows.Forms.Padding]::Empty
  $null = $script:menu.Items.Add($row)
}
function Add-LimitBlock($title,$item) {
  $percent = Get-Remaining $item
  $color = if ($script:dim) { 'gray' } else { Get-ColorName $item }
  $palette = @{green='#08745F';yellow='#945500';red='#B32C3E';gray='#586678'}
  $label = if ($null -ne $percent) { "$title   ·   $percent %" } else { "$title   ·   —" }
  if ($null -eq $percent -or $script:contrast) {
    $null = Add-MenuLabel $label $script:menuHeaderFont $palette[$color] 5
  } else {
    $row = [LimitRow]::new()
    $row.Text = $row.AccessibleName = $label
    if ($script:dark) { $palette = @{green='#66DFCA';yellow='#FFD183';red='#FF98A5';gray='#B8C6D9'} }
    $row.CaptionColor = $script:colors.ink
    $row.TrackColor = $script:colors.line
    $row.Caption = $title
    $row.ValueText = "$percent %"
    $row.Fraction = $percent/100
    $row.Font = $script:menuHeaderFont
    $row.ForeColor = [Drawing.ColorTranslator]::FromHtml($palette[$color])
    $row.AutoSize = $false
    $row.Size = [Drawing.Size]::new([int](250*$row.Font.Height/18),[int]($row.Font.Height*1.25 + 13))
    $row.Margin = [Windows.Forms.Padding]::Empty
    $row.Padding = [Windows.Forms.Padding]::new(0,5,0,($row.Font.Height/4 + 6))
    $null = $script:menu.Items.Add($row)
  }
  $null = Add-MenuLabel (Get-ResetText $item.reset) $script:menuDetailFont '#48586F'
}
function Add-Action($text,$handler) {
  $action = $script:menu.Items.Add($text)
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
    $table.Dark = $script:dark
    $script:menu.Renderer = [Windows.Forms.ToolStripProfessionalRenderer]::new($table)
  }
  $script:menu.BackColor = $script:colors.surface
  $script:menu.ForeColor = $script:colors.ink
}

function Set-UpdateInterval {
  $minutes = $script:preferences.intervalMinutes
  # Con el intervalo máximo queda un minuto de margen para recibir la siguiente respuesta.
  $script:staleAfter = [TimeSpan]::FromMinutes([Math]::Max(5,$minutes+1))
  $script:timer.Interval = $minutes*60000
}

function Get-MonitorTip([switch]$Rows) {
  $s = $script:state
  if ($s.rateLimitsError) { return $s.rateLimitsError }
  if (-not $s.lastSuccessfulRateLimitsUpdate) { return 'Actualizando…' }
  if (Is-Stale) { return 'Datos desactualizados' }
  if ($s.restricted) { return 'Uso restringido' }
  $parts = @()
  foreach ($limit in @($s.fiveHour,$s.weekly) + $s.otherRateLimits + @($s.gptReserve)) {
    $remaining = Get-Remaining $limit
    if ($null -eq $remaining) { continue }
    $title = if ($limit -eq $s.gptReserve) { 'Reserva' }
             elseif ($limit.duration -eq 10080) { 'Semana' }
             elseif ($limit.duration) { Format-HistoryDuration $limit.duration }
             else { 'Sin duración' }
    $parts += [pscustomobject]@{ title=$title; remaining=$remaining; level=(Get-ColorName $limit) }
  }
  if (-not $parts.Count) {
    if ($s.hasLimits) { return 'Reinicio por confirmar' }
    return 'Sin límites disponibles'
  }
  $when = 'Actualizado a las ' + $s.lastSuccessfulRateLimitsUpdate.ToLocalTime().ToString('HH:mm')
  if ($Rows) { return @{rows=$parts;when=$when} }
  $labels = @($parts | ForEach-Object { "$($_.title): $($_.remaining) %" })
  $text = $labels -join ' · '
  if ($text.Length + 1 + $when.Length -le 63) { return $text + [char]10 + $when }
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
  $inks = if ($theme -eq 'dark') { @{green='#68D3AE';yellow='#F1BE63';red='#FF98A5'} }
          else { @{green='#08745F';yellow='#945500';red='#B32C3E'} }
  $tip = $script:tipForm = [UsageTip]::new()
  $tip.Font = $script:menuHeaderFont
  $tip.Small = $script:menuDetailFont
  $tip.BackColor = $colors.surface
  $tip.ForeColor = $colors.ink
  $tip.Track = $colors.line
  $tip.Detail = $colors.detail
  $tip.Titles = @($data.rows | ForEach-Object { if ($_.title -eq '5 h') { '5 horas' } else { $_.title } })
  $tip.Percent = @($data.rows | ForEach-Object { $_.remaining })
  $tip.Inks = @($data.rows | ForEach-Object { [Drawing.ColorTranslator]::FromHtml($inks[$_.level]) })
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
  if (-not $s.credits -and -not $summary) { return }
  Add-MenuSeparator
  $balance = if ($s.credits.unlimited) { 'Sin límite' } elseif ($null -ne $s.credits.balance) { $s.credits.balance }
             elseif ($s.credits.hasCredits) { 'Disponibles' } elseif ($s.credits.hasCredits -is [bool]) { 'Sin créditos' }
             elseif ($s.credits) { 'Saldo sin confirmar' }
  if ($balance) {
    $title = if ($script:dim) { "Último saldo · $balance" } else { "Créditos · $balance" }
    $null = Add-MenuLabel $title $script:menuHeaderFont '#182F4E'
  }
  if ($summary) {
    $null = Add-MenuLabel 'REINICIOS ADICIONALES' $script:menuDetailFont '#48586F' 5
    $count = $summary.availableCount
    $first = $summary.credits | Sort-Object expiresAt | Select-Object -First 1
    $date = if ($first) { To-LocalTime $first.expiresAt }
    if ($script:dim -or $summary.expired -or ($date -and $date -le [DateTimeOffset]::Now)) {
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

function Refresh-Ui {
  $s = $script:state
  $stale = Is-Stale
  $script:dim = $stale -or $s.rateLimitsError -or $s.restricted
  $top = if ($script:dim) {'gray'} else {Get-ColorName $s.fiveHour}
  $bottom = if ($script:dim) {'gray'} else {Get-ColorName $s.weekly}
  $script:notify.Icon = Get-Icon $top $bottom
  $when = if ($s.lastSuccessfulRateLimitsUpdate) { $s.lastSuccessfulRateLimitsUpdate.ToLocalTime().ToString('HH:mm') }
  $status = if ($s.rateLimitsError) { $s.rateLimitsError }
            elseif ($script:updating) { 'Actualizando…' }
            elseif (-not $when) { 'Esperando datos…' }
            elseif ($stale) { 'Datos desactualizados' }
            elseif (-not $s.hasLimits) { 'Sin límites válidos de Codex' }
            elseif ($s.partial) { 'Lectura parcial' }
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
    $null = Add-MenuLabel 'Codex Monitor' $script:menuTitleFont '#182F4E' 9
    if ($when -and !$s.rateLimitsError) { Add-AccountRow $s }
    $info = if ($when -and $s.rateLimitsError) { "$status · Última lectura $when" }
            elseif ($when) { "$status · $when" } else { $status }
    $null = Add-MenuLabel $info $script:menuDetailFont '#48586F'
    if ($script:settingsNotice) { $null = Add-MenuLabel 'Revisa la configuración' $script:menuDetailFont '#945500' }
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
    if ($s.hasLimits -or $s.gptReserve) {
      Add-MenuSeparator
      $heading = if ($script:dim) { 'RESTANTE · ÚLTIMA LECTURA' } else { 'CAPACIDAD RESTANTE' }
      $null = Add-MenuLabel $heading $script:menuDetailFont '#48586F'
      if ($s.fiveHour) { Add-LimitBlock '5 horas' $s.fiveHour }
      if ($s.weekly) { Add-LimitBlock 'Semana' $s.weekly }
      foreach ($other in $s.otherRateLimits) {
        $title = if ($other.duration) { Format-HistoryDuration $other.duration } else { 'Sin duración' }
        Add-LimitBlock $title $other
      }
      if ($s.gptReserve) { Add-LimitBlock 'GPT Reserve' $s.gptReserve }
    }
    Add-CreditDetails
    if ($s.historyError) { $null = Add-MenuLabel 'No se pudo guardar el histórico' $script:menuDetailFont '#B32C3E' }
    Add-MenuSeparator
    $refresh = Add-Action '&Actualizar ahora' { Invoke-Update 'manual' }
    $refresh.Enabled = -not $script:updating
    $history = Add-Action 'Ver &histórico' { Open-UsageHistory }
    $history.Enabled = Test-UsageHistoryExists (Get-UsageHistoryPath)
    $pause = if (Test-AlertsPaused) { 'Reanudar avisos · pausa hasta ' + $script:pausedUntil.ToLocalTime().ToString('HH:mm') }
             else { '&Pausar avisos durante 1 h' }
    $null = Add-Action $pause { Toggle-Alerts }
    if ($script:releases.available) {
      $null = Add-Action ("Versión " + $script:releases.available.TrimStart('v','V') + " disponible en GitHub") { Open-ReleasePage }
    }
    $null = Add-Action '&Configuración…' { Show-Settings }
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
  $script:updating = $true
  $script:source = $UpdateSource
  $script:worker.Commands.Clear()
  $script:worker.Streams.Error.Clear()
  # Capturar dentro de la sesión para que una excepción no invalide la siguiente lectura asíncrona.
  $null = $script:worker.AddScript({
    try { Read-MonitorLimits $args[0] }
    catch {
      $reason = $_.Exception.GetBaseException().Message
      if ($reason -notin 'No se encontró Codex Desktop.','No se pudo verificar el aislamiento de SQLite.','Cierre del auxiliar sin confirmar.','Limpieza temporal sin confirmar.') {
        $reason = 'Error de lectura'
      }
      [pscustomobject]@{ failure=$reason }
    }
  }.ToString()).AddArgument(($UpdateSource -eq 'manual'))
  $script:pending = $script:worker.BeginInvoke()
  $script:poll.Start()
  if ($UpdateSource -eq 'manual' -or -not $script:state.lastSuccessfulRateLimitsUpdate -or (Is-Stale)) { Refresh-Ui }
}
function Complete-Update {
  if (-not $script:pending.IsCompleted) { return }
  $script:poll.Stop()
  $alerts = @()
  try {
    $reply = $script:worker.EndInvoke($script:pending)
    if ($script:worker.HadErrors -or $reply.Count -ne 1) { throw 'Lectura incompleta.' }
    if ($reply[0].failure) { throw $reply[0].failure }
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
    $script:state.rateLimitsError = 'Error de lectura'
    $reason = $_.Exception.GetBaseException().Message
    if ($reason -eq 'Sesión sin confirmar') { $script:state.rateLimitsError = $reason }
    if ($reason -in 'No se encontró Codex Desktop.','No se pudo verificar el aislamiento de SQLite.','Cierre del auxiliar sin confirmar.','Limpieza temporal sin confirmar.') {
      $script:state.rateLimitsError = if ($reason -like '*SQLite*') { 'SQLite sin verificar' } elseif ($reason -like '*Desktop*') { 'Codex no detectado' } else { $reason }
    }
  } finally { $script:pending = $null; $script:updating = $false }
  Refresh-Ui
  if ($script:source -eq 'manual' -and $script:state.rateLimitsError) {
    $null = $script:notify.TryShowBalloonTip(3000,'Codex Monitor','Revisa la sesión de Codex y vuelve a intentarlo.',[Windows.Forms.ToolTipIcon]::Warning)
  } elseif ($alerts.Count -and -not (Test-AlertsPaused)) {
    $caption = 'Codex Monitor'
    $null = $script:notify.TryShowBalloonTip(3000,$caption,($alerts.text -join ' · '),[Windows.Forms.ToolTipIcon]::Info)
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
    if ($script:pending) { $script:worker.Stop() }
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
  $script:timer.Add_Tick({ Invoke-Update })
  $script:poll = [Windows.Forms.Timer]::new()
  $script:poll.Interval = 150
  $script:poll.Add_Tick({ Complete-Update })
  $script:displayClock = [Windows.Forms.Timer]::new()
  $script:displayClock.Interval = 15000
  $script:displayClock.Add_Tick({ Refresh-Ui })
  $script:menu.Add_Opening({ Hide-UsageTip; Set-MenuTheme; Refresh-Ui })
  $script:menu.Add_Opened({ $script:displayClock.Start() })
  $script:menu.Add_Closed({ $script:displayClock.Stop() })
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
Initialize-MonitorUi
Initialize-UsageTip
$script:notify.Visible=$true
try {
  Invoke-Update
  $script:timer.Start()
  Initialize-ReleaseChecks
  [Windows.Forms.Application]::Run()
} finally { Close-Monitor }
