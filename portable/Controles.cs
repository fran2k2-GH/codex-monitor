using System;
using System.Runtime.InteropServices;
using System.Drawing;
using System.Windows.Forms;
public static class CodexMonitorNative {
  [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern bool DestroyIcon(IntPtr handle);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
}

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
    int width = 12*unit, height = (Titles.Length * 2 + (string.IsNullOrEmpty(Updated)?1:2))*unit + unit/2;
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
    if(string.IsNullOrEmpty(Updated))return;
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
  public Color Surface, Selection, Line;
  public override Color ToolStripDropDownBackground => Surface;
  public override Color MenuItemSelected => Selection;
  public override Color MenuItemBorder => MenuItemSelected;
  public override Color SeparatorLight => Line;
  public override Color SeparatorDark => SeparatorLight;
  public override Color MenuBorder => SeparatorLight;
}
