namespace Pizarra {
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

// Un control hijo dentro de la ventana. No registra otro tooltip en Explorer ni toma el foco.
internal sealed class AyudaActividad : Control {
    Estilo estilo;
    Rectangle titulo, cuerpo;
    const TextFormatFlags ajuste=Estilo.Base|TextFormatFlags.WordBreak;
    public AyudaActividad(){
        Name="ayudaActividad";
        AccessibleRole=AccessibleRole.ToolTip;
        Visible=false;
        TabStop=false;
        SetStyle(ControlStyles.Selectable,false);
        SetStyle(ControlStyles.OptimizedDoubleBuffer|ControlStyles.UserPaint|ControlStyles.AllPaintingInWmPaint|ControlStyles.Opaque,true);
    }
    public void Presentar(Estilo e,Rectangle area,Rectangle origen,string nombre,string texto){
        estilo=e;
        int pad=e.D(13),gap=e.D(7);
        int max=Math.Min(e.D(298),area.Width-2*pad);
        if(max<e.D(120))return;
        Size Medir(string s,Font f,int ancho)=>TextRenderer.MeasureText(s,f,new Size(ancho,int.MaxValue),ajuste);
        int ancho=Math.Min(max,Math.Max(Medir(nombre,e.Letra(14,true),max).Width,Medir(texto,e.Letra(14),max).Width)+e.D(3));
        titulo=new Rectangle(pad,pad,ancho,Medir(nombre,e.Letra(14,true),ancho).Height);
        cuerpo=new Rectangle(pad,titulo.Bottom+e.D(4),ancho,Medir(texto,e.Letra(14),ancho).Height+1);
        int w=ancho+2*pad,h=cuerpo.Bottom+pad;
        if(h>area.Height)return;
        int x=Math.Clamp(origen.Left,area.Left,area.Right-w);
        int y=origen.Bottom+gap;
        if(y+h>area.Bottom)y=origen.Top-gap-h;
        y=Math.Clamp(y,area.Top,area.Bottom-h);
        if(Bounds.Size!=new Size(w,h)||e.Contraste!=(Region==null)){
            if(e.Contraste)Region=null;
            else{
                int d=e.D(18);
                using(var path=new GraphicsPath()){
                    path.AddArc(0,0,d,d,180,90);path.AddArc(w-d,0,d,d,270,90);
                    path.AddArc(w-d,h-d,d,d,0,90);path.AddArc(0,h-d,d,d,90,90);
                    path.CloseFigure();Region=new Region(path);
                }
            }
        }
        AccessibleName=nombre;
        AccessibleDescription=texto;
        SetBounds(x,y,w,h);
        BringToFront();
        Visible=true;
        Invalidate();
        AccessibilityNotifyClients(AccessibleEvents.SystemAlert,-1);
    }
    protected override void OnPaint(PaintEventArgs a){
        var e=estilo;
        var g=a.Graphics;
        g.Clear(e.Seleccion);
        g.SmoothingMode=SmoothingMode.AntiAlias;
        e.Caja(g,0,0,Width/e.Escala,Height/e.Escala,e.Seleccion,e.Contraste?0:9,e.Contraste?e.Tinta:e.Borde);
        TextRenderer.DrawText(g,AccessibleName,e.Letra(14,true),titulo,e.Contraste?e.Tinta:e.Azul,ajuste);
        TextRenderer.DrawText(g,AccessibleDescription,e.Letra(14),cuerpo,e.Tinta,ajuste);
    }
}

public sealed partial class Actividad {
    const string compartida="La cuenta puede incluir actividad de ChatGPT y de Codex. «Actividad de Codex» muestra por separado lo que el Monitor observa en este equipo.";
    const string cuota="Los tokens son unidades de información que el modelo recibe o genera. Su número no indica la cuota consumida ni los créditos cobrados. Consulta «Estado de la cuota» para ver cuánto te queda.";
    const string consultaInfo="Hora local en la que se obtuvo esta lectura del proveedor. Cambiar de periodo conserva la misma lectura.";
    const string coberturaInfo="Compara los días con datos con los días transcurridos del periodo. Un día con cero tokens también cuenta. Si faltan días, la suma es parcial.";
    const string abiertoInfo="El periodo sigue en curso. Los tokens registrados pueden aumentar hasta el cierre.";
    const string ausente="El proveedor no ha facilitado información para esa fecha. Un guion indica que falta el dato. El círculo vacío representa un cero confirmado.";
    const string cero="El proveedor ha comunicado cero tokens en este periodo. En el gráfico se representa con un círculo vacío.";
    const string parcial="Suma de los registros disponibles. El periodo sigue abierto o faltan días, por lo que la cifra puede estar incompleta.";
    const string totalInfo="Suma de los tokens registrados en todos los días del periodo cerrado y completo.";
    static readonly string[] modosInfo={
        "Compara los días para localizar los de mayor actividad. Si aparece hoy, su registro sigue abierto.",
        "Compara la actividad entre semanas naturales. Cada semana comienza el lunes.",
        "Compara meses naturales para observar cómo evoluciona la actividad a largo plazo."
    };
    sealed class Zona {
        public Control Control;
        public Rectangle Rect;
        public string Titulo,Texto;
    }
    readonly List<Zona> zonas=new List<Zona>();
    readonly Timer demora=new Timer{Interval=420};
    AyudaActividad ayuda;
    Zona actual;
    bool teclado;
    int columna=-1;
    Point punteroTeclado;

    void PrepararAyudas(){
        AccessibleDescription="Pulsa F1 para consultar las explicaciones. Usa las flechas para recorrerlas y Esc para volver.";
        demora.Tick+=(s,a)=>{
            demora.Stop();
            if(actual==null||actual.Control.IsDisposed||Form.ActiveForm!=this){OcultarAyuda();return;}
            var punto=actual.Control.PointToClient(Cursor.Position);
            if(!actual.Rect.Contains(punto)||actual.Control is ComboBox lista&&lista.DroppedDown){OcultarAyuda();return;}
            PresentarAyuda();
        };
        Marco.Scroll+=(s,a)=>OcultarAyuda();
        Marco.MouseWheel+=(s,a)=>OcultarAyuda();
        Deactivate+=(s,a)=>OcultarAyuda();
        Resize+=(s,a)=>OcultarAyuda();
        VisibleChanged+=(s,a)=>{if(!Visible)OcultarAyuda();};
    }
    protected override void Dispose(bool disposing){
        if(disposing){demora.Dispose();zonas.Clear();actual=null;}
        base.Dispose(disposing);
    }
    void OcultarAyuda(){
        if(demora.Enabled)demora.Stop();
        actual=null;
        columna=-1;
        teclado=false;
        if(ayuda!=null&&!ayuda.IsDisposed)ayuda.Visible=false;
    }
    void Registrar(Control c,Rectangle r,string titulo,string texto){
        if(!zonas.Exists(z=>z.Control==c)){
            c.MouseMove+=SobreElemento;
            c.MouseLeave+=(s,a)=>{if(!teclado&&actual?.Control==s)OcultarAyuda();};
            c.MouseDown+=(s,a)=>OcultarAyuda();
            c.LostFocus+=(s,a)=>OcultarAyuda();
            c.MouseWheel+=(s,a)=>OcultarAyuda();
        }
        zonas.Add(new Zona{Control=c,Rect=r,Titulo=titulo,Texto=texto});
    }
    void SobreElemento(object sender,MouseEventArgs ev){
        if(Form.ActiveForm!=this||ev.Button!=MouseButtons.None)return;
        if(teclado){
            if(Cursor.Position==punteroTeclado)return;
            OcultarAyuda();
        }
        if(sender is ComboBox combo&&combo.DroppedDown)return;
        Zona nueva=null;
        foreach(var z in zonas){
            if(z.Control==sender&&z.Rect.Contains(ev.Location)){nueva=z;break;}
        }
        int indice=sender==Chart&&nueva!=null&&nueva.Rect.Top==0?Chart.Indice(ev.X):-1;
        if(actual==nueva&&indice==columna)return;
        OcultarAyuda();
        if(nueva==null)return;
        actual=nueva;
        columna=indice;
        demora.Start();
    }
    void PresentarAyuda(){
        if(actual==null||actual.Control.IsDisposed||WindowState==FormWindowState.Minimized)return;
        var r=RectangleToClient(actual.Control.RectangleToScreen(actual.Rect));
        string titulo=actual.Titulo,texto=actual.Texto;
        if(actual.Control==Chart&&actual.Rect.Top==0){
            int i=teclado?Chart.Seleccion:Chart.Indice(Chart.PointToClient(Cursor.Position).X);
            var dia=Chart.Datos[i];
            if(!dia.Tokens.HasValue){titulo="Dato ausente";texto=ausente;}
            else if(dia.Abierto){titulo="Periodo abierto";texto=abiertoInfo;}
            else if(dia.Parcial){titulo="Subtotal";texto=parcial;}
            else if(dia.Tokens==0){titulo="Cero confirmado";texto=cero;}
            r=teclado?new Rectangle(r.X,r.Top,r.Width,E.D(20)):new Rectangle(PointToClient(Cursor.Position),new Size(1,E.D(12)));
        }
        var area=Rectangle.Intersect(ClientRectangle,RectangleToClient(Screen.FromControl(this).WorkingArea));
        area.Inflate(-E.D(8),-E.D(8));
        if(ayuda==null){ayuda=new AyudaActividad();Controls.Add(ayuda);}
        ayuda.Presentar(E,area,r,titulo,texto);
    }
    void Recorrer(int paso){
        if(zonas.Count==0)return;
        int i=actual==null?(paso>0?0:zonas.Count-1):(zonas.IndexOf(actual)+paso+zonas.Count)%zonas.Count;
        var z=zonas[i];
        OcultarAyuda();
        var r=Marco.RectangleToClient(z.Control.RectangleToScreen(z.Rect));
        if(r.Top<0||r.Bottom>Marco.ClientSize.Height){
            Marco.AutoScrollPosition=new Point(0,-Marco.AutoScrollPosition.Y+r.Top-E.D(20));
        }
        actual=z;
        teclado=true;
        punteroTeclado=Cursor.Position;
        PresentarAyuda();
    }
    protected override bool ProcessCmdKey(ref Message msg,Keys key){
        if(Vista?.Controls["periodo"] is ComboBox combo&&combo.DroppedDown)return base.ProcessCmdKey(ref msg,key);
        if(key==Keys.F1||key==(Keys.Shift|Keys.F1)){Recorrer(key==Keys.F1?1:-1);return true;}
        if(teclado&&(key==Keys.Right||key==Keys.Down||key==Keys.Left||key==Keys.Up)){
            Recorrer(key==Keys.Right||key==Keys.Down?1:-1);return true;
        }
        if(actual!=null){
            bool visible=ayuda!=null&&ayuda.Visible;
            OcultarAyuda();
            if(key==Keys.Escape&&visible)return true;
        }
        return base.ProcessCmdKey(ref msg,key);
    }
}
}
