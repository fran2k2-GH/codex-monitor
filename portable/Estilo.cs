namespace Pizarra {
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Collections.Generic;
using Microsoft.Win32;
using System.Linq;
using System.Runtime.InteropServices;

public static class Identidad {
    public const string Tecnica="1.5.0";
    public static readonly string Version=Tecnica.Replace("-rc.", "-RC");
    public static readonly string Cabecera="Codex Monitor · "+Version;
}

public sealed class Estilo {
    public readonly Color Fondo,Panel,Borde,Tinta,Suave,Azul,Serie,Verde,Ambar,Rojo,Neutro,Seleccion,SobreAzul;
    public readonly bool Oscuro,Contraste;
    public readonly float Escala;
    static Color C(string s){return ColorTranslator.FromHtml("#"+s);}
    public Estilo(int tema,float scale){
        Escala=scale;
        Oscuro=tema==2 || tema==0 && Convert.ToInt32(Registry.GetValue(
            @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1))==0;
        Contraste=SystemInformation.HighContrast;
        if(Contraste){
            Fondo=Panel=SystemColors.Window; Borde=Tinta=Suave=Neutro=SystemColors.WindowText;
            Azul=Serie=SystemColors.Highlight;Verde=Ambar=Rojo=Tinta;Seleccion=Fondo;SobreAzul=SystemColors.HighlightText;return;
        }
        Fondo=C(Oscuro?"171D28":"EEF3FA");Panel=C(Oscuro?"222C3B":"FFFFFF");
        Borde=C(Oscuro?"374457":"CBD7E6");Tinta=C(Oscuro?"EEF3FA":"17283F");
        Suave=C(Oscuro?"A7B6CC":"4B607A");Azul=C(Oscuro?"87B7F4":"185BAB");
        Serie=C(Oscuro?"719DD4":"366FB6");Verde=C(Oscuro?"63D9B3":"067153");
        Ambar=C(Oscuro?"FFCA75":"915200");Rojo=C(Oscuro?"FF95A4":"AB273E");
        Neutro=C(Oscuro?"AAB3C1":"526176");Seleccion=C(Oscuro?"2C4361":"E1EEFF");
        SobreAzul=C(Oscuro?"102039":"FFFFFF");
    }
    public Color Estado(double n){return n>50?Verde:n>20?Ambar:Rojo;}
    public int D(float n){return (int)Math.Round(n*Escala,MidpointRounding.AwayFromZero);}
    public Rectangle R(float x,float y,float w,float h){return Rectangle.FromLTRB(D(x),D(y),D(x+w),D(y+h));}
    static Dictionary<int,Font> tipos=new Dictionary<int,Font>();
    public Font Letra(float n=14,bool fuerte=false){
        int k=D(n*10)*2+(fuerte?1:0);Font f;
        if(!tipos.TryGetValue(k,out f))tipos[k]=f=new Font(fuerte?"Segoe UI Semibold":"Segoe UI",D(10*n)/10f,FontStyle.Regular,GraphicsUnit.Pixel);
        return f;
    }
    public static void Liberar(){foreach(var f in tipos.Values)f.Dispose();tipos.Clear();}
    public const TextFormatFlags Base=TextFormatFlags.NoPadding|TextFormatFlags.NoPrefix|TextFormatFlags.PreserveGraphicsClipping|TextFormatFlags.PreserveGraphicsTranslateTransform;
    public void Texto(Graphics g,string txt,float x,float y,float w,float h,Color color,float size=14,bool bold=false,int align=0,bool wrap=false,bool atajos=false){
        var flags=Base|(wrap?TextFormatFlags.WordBreak:TextFormatFlags.VerticalCenter|TextFormatFlags.SingleLine|TextFormatFlags.EndEllipsis)|
            (align==2?TextFormatFlags.Right:align==1?TextFormatFlags.HorizontalCenter:TextFormatFlags.Left);
        if(atajos)flags&=~TextFormatFlags.NoPrefix;
        TextRenderer.DrawText(g,txt,Letra(size,bold),R(x,y,w,h),color,flags);
    }
    public void Caja(Graphics g,float x,float y,float w,float h,Color fill,float radius=10,Color? line=null){
        if(w<=0||h<=0)return;
        var r=R(x,y,w,h);r.Width--;r.Height--;
        if(r.Width<1||r.Height<1)return;
        using(var path=new GraphicsPath()){
            int d=Math.Min(Math.Min(r.Width,r.Height),D(2*radius));
            if(d<2)path.AddRectangle(r);
            else{path.AddArc(r.X,r.Y,d,d,180,90);path.AddArc(r.Right-d,r.Top,d,d,270,90);path.AddArc(r.Right-d,r.Bottom-d,d,d,0,90);path.AddArc(r.Left,r.Bottom-d,d,d,90,90);path.CloseFigure();}
            using(var br=new SolidBrush(fill))g.FillPath(br,path);
            if(line.HasValue)using(var pen=new Pen(line.Value,Math.Max(1f,Escala*.78f)))g.DrawPath(pen,path);
        }
    }
    public void Linea(Graphics g,float x,float y,float x2,float y2,Color color,float stroke=1){
        using(var p=new Pen(color,Math.Max(1,stroke*Escala))){p.StartCap=p.EndCap=LineCap.Round;g.DrawLine(p,D(x),D(y),D(x2),D(y2));}
    }
    public void Barra(Graphics g,float x,float y,float w,double? value,float h=6){
        Caja(g,x,y,w,h,Borde,h);
        if(value.HasValue&&value>0)Caja(g,x,y,(float)Math.Max(h,w*value.Value/100f),h,Estado(value.Value),h);
    }
}
public class Accion : Button {
    public Estilo E; public int Tipo;bool hover,down;
    public Accion(Estilo e,string nombre,int tipo,Color fondo){
        E=e;Tipo=tipo;Text=AccessibleName=nombre;BackColor=fondo;ForeColor=e.Tinta;
        FlatStyle=FlatStyle.Flat;FlatAppearance.BorderSize=0;UseVisualStyleBackColor=false;
        SetStyle(ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.AllPaintingInWmPaint|ControlStyles.Opaque,true);
        Font=e.Letra(14,true);Cursor=Cursors.Hand;
    }
    protected override void OnMouseEnter(EventArgs e){hover=true;base.OnMouseEnter(e);Invalidate();}
    protected override void OnMouseLeave(EventArgs e){hover=down=false;base.OnMouseLeave(e);Invalidate();}
    protected override void OnMouseDown(MouseEventArgs e){down=true;base.OnMouseDown(e);Invalidate();}
    protected override void OnMouseUp(MouseEventArgs e){down=false;base.OnMouseUp(e);Invalidate();}
    protected override void OnPaint(PaintEventArgs ev){
        var g=ev.Graphics;g.Clear(BackColor);g.SmoothingMode=SmoothingMode.AntiAlias;
        float w=Width/E.Escala,h=Height/E.Escala;
        bool active=Enabled&&(hover||down);
        Color fill=!Enabled?BackColor:Tipo==1?E.Azul:Tipo==2||active?E.Seleccion:Tipo==3?BackColor:E.Panel;
        Color ink=!Enabled?E.Neutro:Tipo==1?E.SobreAzul:Tipo==2||active?E.Azul:E.Tinta;
        E.Caja(g,1,1,w-2,h-2,fill,7,active||Focused||Tipo==2?E.Azul:Tipo==3?BackColor:E.Borde);
        bool atajo=UseMnemonic&&ShowKeyboardCues&&Text.Contains('&');
        E.Texto(g,atajo?Text:Text.Replace("&",""),Tipo==3?10:4,0,w-(Tipo==3?34:8),h,ink,14,Tipo!=3,Tipo==3?0:1,atajos:atajo);
        if(Tipo==3){E.Linea(g,w-18,h/2-4,w-14,h/2,E.Suave,1.5f);E.Linea(g,w-14,h/2,w-18,h/2+4,E.Suave,1.5f);}
        if(Focused)ControlPaint.DrawFocusRectangle(g,Rectangle.Inflate(ClientRectangle,-E.D(4),-E.D(4)),ink,fill);
    }
}
public sealed class Selector : ComboBox {
    Estilo e;
    public bool SobrePanel;
    public Selector(Estilo estilo,string label,string[] choices,int index){
        e=estilo;AccessibleName=label;Font=e.Letra(14);ForeColor=e.Tinta;BackColor=e.Fondo;
        if(!e.Contraste)SetStyle(ControlStyles.UserPaint|ControlStyles.Opaque|ControlStyles.OptimizedDoubleBuffer|ControlStyles.AllPaintingInWmPaint|ControlStyles.ResizeRedraw,true);
        DropDownStyle=ComboBoxStyle.DropDownList;FlatStyle=FlatStyle.Flat;DrawMode=DrawMode.OwnerDrawFixed;
        ItemHeight=e.D(30);MaxDropDownItems=10;Items.AddRange(choices);SelectedIndex=index;
        DropDownWidth=e.D(300);IntegralHeight=true;
    }
    protected override void OnDrawItem(DrawItemEventArgs a){
        if(a.Index<0||a.Index>=Items.Count)return;
        bool select=(a.State&DrawItemState.Selected)!=0;
        using(var b=new SolidBrush(select?e.Azul:e.Fondo))a.Graphics.FillRectangle(b,a.Bounds);
        Rectangle r=a.Bounds;r.X+=e.D(8);r.Width-=e.D(12);
        TextRenderer.DrawText(a.Graphics,Items[a.Index].ToString(),Font,r,select?e.SobreAzul:e.Tinta,
            Estilo.Base|TextFormatFlags.SingleLine|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis);
    }
    protected override void OnPaint(PaintEventArgs a){
        var g=a.Graphics;g.SmoothingMode=SmoothingMode.AntiAlias;
        float w=Width/e.Escala,h=Height/e.Escala;
        g.Clear(SobrePanel?e.Panel:e.Fondo);
        e.Caja(g,0,0,w,h,SobrePanel?e.Fondo:e.Panel,8,Focused||DroppedDown?e.Azul:e.Borde);
        e.Texto(g,Text,11,0,w-39,h,e.Tinta);
        int dir=DroppedDown?-1:1;
        e.Linea(g,w-22,h/2-2*dir,w-17,h/2+3*dir,e.Azul,1.6f);e.Linea(g,w-17,h/2+3*dir,w-12,h/2-2*dir,e.Azul,1.6f);
    }
    protected override void OnDropDown(EventArgs a){base.OnDropDown(a);Invalidate();}
    protected override void OnDropDownClosed(EventArgs a){base.OnDropDownClosed(a);Invalidate();}
    protected override void OnSelectedIndexChanged(EventArgs a){base.OnSelectedIndexChanged(a);Invalidate();}
    protected override void OnGotFocus(EventArgs e){base.OnGotFocus(e);Invalidate();}
    protected override void OnLostFocus(EventArgs e){base.OnLostFocus(e);Invalidate();}
}
public sealed class Lienzo : Panel {
    public readonly Estilo E;
    readonly List<string> rotulos=new List<string>();
    public List<Action<Graphics>> Capas=new List<Action<Graphics>>();
    public Lienzo(Estilo estilo){
        E=estilo;BackColor=E.Fondo;ForeColor=E.Tinta;Font=E.Letra();
        SetStyle(ControlStyles.OptimizedDoubleBuffer|ControlStyles.AllPaintingInWmPaint|ControlStyles.UserPaint|ControlStyles.Opaque,true);
    }
    protected override void OnPaint(PaintEventArgs a){
        a.Graphics.Clear(BackColor);a.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
        foreach(var draw in Capas)draw(a.Graphics);
        base.OnPaint(a);
    }
    public void Texto(string txt,int x,int y,int w,int h,Color c,float tam=14,bool fuerte=false,int align=0,bool wrap=false){
        rotulos.Add(txt);
        Capas.Add(g=>E.Texto(g,txt,x,y,w,h,c,tam,fuerte,align,wrap));
    }
    public void Describir(){AccessibleDescription=string.Join(". ",rotulos);}
    public void Caja(int x,int y,int w,int h,Color? color=null,int rad=12){
        Capas.Add(g=>E.Caja(g,x,y,w,h,color??E.Panel,rad,E.Borde));
    }
    public void Linea(int x,int y,int w){Capas.Add(g=>E.Linea(g,x,y,x+w,y,E.Borde));}
    public void Chip(string nombre,int x,int y,int w,Color? tono=null){
        Capas.Add(g=>{E.Caja(g,x,y,w,25,E.Fondo,12,tono??E.Borde);E.Texto(g,nombre,x,y,w,25,tono??E.Azul,12,true,1);});
    }
    public T Poner<T>(T c,string id,int x,int y,int w,int h) where T:Control{
        c.Name=id;c.Bounds=E.R(x,y,w,h);c.TabIndex=Controls.Count;Controls.Add(c);return c;
    }
    public Accion Boton(string id,string titulo,int x,int y,int w,int h,Action fn,int tipo=0,bool panel=true){
        var b=Poner(new Accion(E,titulo,tipo,panel?E.Panel:E.Fondo),id,x,y,w,h);b.Click+=(s,a)=>fn();return b;
    }
    public Selector Combo(string id,string titulo,string[] choices,int index,int x,int y,int w,Action<int> fn){
        var c=Poner(new Selector(E,titulo,choices,index){SobrePanel=true},id,x,y,w,36);
        c.SelectionChangeCommitted+=(s,a)=>{int i=c.SelectedIndex;if(i>=0)fn(i);};return c;
    }
}

public sealed class Tarjeta : Panel {
    public Estilo Estilo;
    public Tarjeta(){DoubleBuffered=true;}
    protected override void OnPaintBackground(PaintEventArgs a){
        if(Estilo==null){base.OnPaintBackground(a);return;}
        var e=Estilo;var g=a.Graphics;
        g.Clear(e.Fondo);g.SmoothingMode=SmoothingMode.AntiAlias;
        e.Caja(g,0,0,Width/e.Escala,Height/e.Escala,e.Panel,12,e.Borde);
    }
}
public class Contenedor:Panel {
    public Contenedor(){AutoScroll=true;Dock=DockStyle.Fill;DoubleBuffered=true;}
}
public abstract class Pantalla:Form {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attr,ref int val,int len);
    public int Tema; public Lienzo Vista;
    public Estilo E;public readonly Contenedor Marco=new Contenedor();
    int objetivoW,objetivoH,minW;bool pendiente,listo;
    public Pantalla(int tema,string titulo,int w,int h,int minimo){
        Tema=tema;Text="Codex Monitor · "+titulo;
        Name=titulo;AutoScaleMode=AutoScaleMode.None;StartPosition=FormStartPosition.CenterScreen;
        objetivoW=w;objetivoH=h;minW=minimo;
        KeyPreview=true;ShowIcon=false;ShowInTaskbar=false;DoubleBuffered=true;Controls.Add(Marco);
        BackColor=Marco.BackColor=new Estilo(tema,1).Fondo;
    }
    public float Escala=>DeviceDpi/96f;
    protected override void OnLoad(EventArgs args){
        base.OnLoad(args);var area=Screen.FromControl(this).WorkingArea;
        MinimumSize=new Size(Math.Min((int)(Escala*minW),area.Width-16),Math.Min((int)(Escala*430),area.Height-50));
        ClientSize=new Size(Math.Min((int)Math.Round(objetivoW*Escala),area.Width-44),Math.Min((int)Math.Round(objetivoH*Escala),area.Height-68));
        CenterToScreen();listo=true;Dibujar();
    }
    protected override void OnResize(EventArgs e){base.OnResize(e);Pedir();}
    protected override void OnDpiChanged(DpiChangedEventArgs e){base.OnDpiChanged(e);MinimumSize=new Size((int)(minW*Escala),(int)(430*Escala));Pedir();}
    protected override void OnSystemColorsChanged(EventArgs e){base.OnSystemColorsChanged(e);Pedir();}
    protected override bool ProcessCmdKey(ref Message msg,Keys key){
        if(key==Keys.Escape && Vista!=null && !Vista.Controls.OfType<ComboBox>().Any(c=>c.DroppedDown)){Close();return true;}
        return base.ProcessCmdKey(ref msg,key);
    }
    public void Pedir(){
        if(!listo||pendiente||IsDisposed||Disposing||!IsHandleCreated||WindowState==FormWindowState.Minimized)return;
        pendiente=true;BeginInvoke((Action)(()=>{pendiente=false;if(!IsDisposed&&!Disposing&&WindowState!=FormWindowState.Minimized)Dibujar();}));
    }
    protected abstract int Componer(Lienzo v,int w);
    protected override void Dispose(bool disposing){if(disposing){listo=false;}base.Dispose(disposing);}
    public void Dibujar(){
        if(!listo)return;
        var anterior=Vista;
        var foco=anterior?.Controls.Cast<Control>().FirstOrDefault(c=>c.ContainsFocus)?.Name??ActiveControl?.Name;
        int offset=-Marco.AutoScrollPosition.Y;
        E=new Estilo(Tema,Escala);
        int oscuro=E.Oscuro&&!E.Contraste?1:0;
        DwmSetWindowAttribute(Handle,20,ref oscuro,4);
        BackColor=Marco.BackColor=E.Fondo;
        int w=Math.Max(minW-48,(int)Math.Floor((ClientSize.Width-SystemInformation.VerticalScrollBarWidth-3)/Escala));
        var v=new Lienzo(E);v.SuspendLayout();
        int h=Componer(v,w);
        v.Size=new Size(E.D(w),E.D(h));
        v.ResumeLayout(false);v.AccessibleName=Text+" · "+Identidad.Version;v.Describir();
        Marco.SuspendLayout();Marco.AutoScrollPosition=Point.Empty;
        if(anterior!=null)Marco.Controls.Remove(anterior);
        Vista=v;Marco.Controls.Add(v);Marco.ResumeLayout(true);
        v.Left=Math.Max(0,(Marco.ClientSize.Width-v.Width)/2);
        if(anterior!=null)anterior.Dispose();
        if(offset>0)Marco.AutoScrollPosition=new Point(0,offset);
        if(foco!=null && v.Controls.ContainsKey(foco) && v.Controls[foco].CanSelect){
            ActiveControl=v.Controls[foco];
            if(Form.ActiveForm==this)ActiveControl.Focus();
        }
        v.Invalidate(true);
    }
    protected void Encabezado(Lienzo v,int w,string s,string sub){
        int anchoVersion=w<400?124:156;
        int inicioVersion=w-19-anchoVersion;
        v.Texto(s,18,10,inicioVersion-26,35,E.Tinta,w<540?19:23,true);
        v.Texto(sub,19,46,w-38,23,E.Suave,13);
        v.Chip("Versión "+Identidad.Version,inicioVersion,17,anchoVersion);
    }
}
}
