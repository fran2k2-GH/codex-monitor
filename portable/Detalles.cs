namespace Pizarra {
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

public sealed class Ventana {
    public string Nombre, Renovacion, Duracion;
    public bool Reserva, Extra;
    public double? Queda;
    public string Valor => Queda.HasValue?Queda.Value.ToString("0.##")+" %":"—";
}

public sealed class Capacidad {
    public string Cuenta, Plan, Hora, Estado, Motivo, Reinicios, Caducidad;
    public string Saldo, Edad;
    public string Creditos => "Créditos adicionales · "+(Restringida?"Último saldo ":"")+Saldo;
    public string[] Restricciones=Array.Empty<string>(), OtrosVencimientos=Array.Empty<string>();
    public bool MostrarHora;
    public bool Restringida, Vigente, Parcial;
    public readonly List<Ventana> Ventanas=new List<Ventana>();
}

// La vista previa se alimenta de la última instantánea de capacidad, nunca del perfil.
public sealed class VistaPrevia : Control {
    public Estilo E;
    public Capacidad Datos;
    public bool Cuenta,Plan,Reinicios,Motivo,Hora,Visual,Acceso,Local;
    public VistaPrevia(){
        DoubleBuffered=true;TabStop=false;
        AccessibleName="Vista previa del menú y del panel compacto";
        AccessibleRole=AccessibleRole.Graphic;
    }
    IEnumerable<string> Acciones(){
        yield return "Estado de la cuota…";
        if(Acceso)yield return "Estadísticas de la cuenta…";
        if(Local)yield return "Actividad de Codex…";
        yield return "Diagnóstico del Monitor…";
        yield return "Actualizar cuota ahora";
        yield return "Configuración…";
    }
    int Fila(Ventana v)=>string.IsNullOrEmpty(v.Renovacion)?36:55;
    int AltoMenu(){
        var m=Datos;
        int n=40+(Cuenta&&!string.IsNullOrEmpty(m.Cuenta)?21:0)+25+(Motivo&&m.Restringida?37:0)+
            (m.Restricciones.Length>0?24:0)+6;
        n+=m.Ventanas.Where(v=>!v.Extra).Sum(Fila);
        if(m.Ventanas.Any(v=>v.Extra))n+=24;
        if(!string.IsNullOrEmpty(m.Saldo))n+=24;
        if(Reinicios&&m.Reinicios!=null)n+=24+(m.Caducidad!=null?21:0);
        return n+5+21*Acciones().Count()+13;
    }
    int AltoPanel(){
        int n=Datos.Restringida?0:Datos.Ventanas.Count(v=>!v.Extra&&v.Queda.HasValue);
        return n==0?50:14+n*(Visual&&!E.Contraste?37:25)+(Hora?30:0);
    }
    public int AltoNecesario()=>E.D(AltoMenu()+14+AltoPanel());
    public string Descripcion(){
        var m=Datos;
        var lineas=new List<string>{Identidad.Cabecera,m.Estado};
        if(Plan)lineas.Add(m.Plan);
        if(Cuenta)lineas.Add(m.Cuenta);
        if(Motivo&&m.Restringida)lineas.Add(m.Motivo);
        if(m.Restricciones.Length>0)lineas.Add("Restricción adicional");
        foreach(var v in m.Ventanas.Where(v=>!v.Extra)){
            lineas.Add(v.Nombre+" · "+v.Valor);
            lineas.Add(v.Renovacion);
        }
        int extras=m.Ventanas.Count(v=>v.Extra);
        if(extras>0)lineas.Add("Otras ventanas en Estado de la cuota · "+extras);
        if(!string.IsNullOrEmpty(m.Saldo))lineas.Add(m.Creditos);
        if(Reinicios){lineas.Add(m.Reinicios);lineas.Add(m.Caducidad);}
        lineas.AddRange(Acciones());
        return string.Join(". ",lineas.Where(s=>!string.IsNullOrEmpty(s)));
    }
    protected override void OnPaint(PaintEventArgs a){
        var e=E;var m=Datos;if(e==null||m==null)return;
        var g=a.Graphics;g.Clear(e.Fondo);g.SmoothingMode=SmoothingMode.AntiAlias;
        int w=(int)(Width/e.Escala);
        int h=AltoMenu();
        e.Caja(g,0,0,w,h,e.Panel,12,e.Borde);
        e.Texto(g,Identidad.Cabecera,15,10,w-125,28,e.Tinta,17,true);
        if(Plan&&!string.IsNullOrEmpty(m.Plan)){
            e.Caja(g,w-109,12,95,24,e.Fondo,12);
            e.Texto(g,m.Plan,w-109,12,95,24,e.Azul,12,true,1);
        }
        int y=40;
        if(Cuenta&&!string.IsNullOrEmpty(m.Cuenta)){e.Texto(g,m.Cuenta,15,y,w-30,20,e.Suave,13);y+=21;}
        e.Texto(g,m.Estado,15,y,w-30,22,m.Restringida?e.Rojo:e.Suave,13,true);y+=25;
        if(Motivo&&m.Restringida){e.Texto(g,m.Motivo,15,y,w-30,37,e.Suave,12,false,0,true);y+=37;}
        if(m.Restricciones.Length>0){e.Texto(g,"Restricción adicional · Estado de la cuota",15,y,w-30,22,e.Ambar,13);y+=24;}
        e.Linea(g,15,y,w-15,y,e.Borde);y+=6;
        var visibles=m.Ventanas.Where(v=>!v.Extra).ToArray();
        foreach(var v in visibles){
            e.Texto(g,v.Nombre,15,y,w-100,21,e.Tinta,14,true);
            e.Texto(g,v.Valor,15,y,w-30,21,v.Queda.HasValue&&!m.Restringida?e.Estado(v.Queda.Value):e.Neutro,14,true,2);
            e.Barra(g,15,y+25,w-30,m.Restringida?null:v.Queda);
            if(v.Renovacion!=null)e.Texto(g,v.Renovacion,15,y+33,w-30,19,e.Suave,12);
            y+=Fila(v);
        }
        int extras=m.Ventanas.Count-visibles.Length;
        if(extras>0){e.Texto(g,"Estado de la cuota · Otras ventanas ("+extras+")",15,y,w-30,22,e.Suave,13);y+=24;}
        if(!string.IsNullOrEmpty(m.Saldo)){e.Texto(g,m.Creditos,15,y,w-30,22,e.Tinta,13,true);y+=24;}
        if(Reinicios&&m.Reinicios!=null){
            e.Texto(g,m.Reinicios,15,y,w-30,22,e.Suave,13);y+=24;
            if(m.Caducidad!=null){e.Texto(g,m.Caducidad,15,y,w-30,21,e.Suave,12);y+=21;}
        }
        e.Linea(g,15,y,w-15,y,e.Borde);y+=5;
        foreach(string accion in Acciones()){e.Texto(g,accion,15,y,w-30,21,e.Tinta,13);y+=21;}
        int x=(w-216)/2;
        y=h+12;
        bool barras=Visual&&!e.Contraste;
        e.Caja(g,x,y,216,AltoPanel(),e.Panel,10,e.Borde);y+=7;
        if(m.Restringida||!visibles.Any(v=>v.Queda.HasValue)){
            string txt=!m.Vigente||m.Restringida?m.Estado:visibles.Length>0?"Reinicio por confirmar":"Sin ventanas visibles";
            e.Texto(g,txt,x+10,y,196,37,e.Suave,13,false,1,true);
            return;
        }
        foreach(var v in visibles){
            if(!v.Queda.HasValue)continue;
            e.Texto(g,v.Reserva?"Reserva":v.Nombre,x+13,y,120,21,e.Tinta,14,barras);
            e.Texto(g,v.Valor,x+13,y,190,21,barras?e.Estado(v.Queda.Value):e.Tinta,14,barras,2);
            if(barras)e.Barra(g,x+13,y+25,190,v.Queda,5);
            y+=barras?37:25;
        }
        if(Hora)e.Texto(g,"Actualizado a las "+m.Hora,x+13,y,190,26,e.Suave,12);
    }
}

public sealed class Detalles : Pantalla {
    public Capacidad Datos;
    public bool MostrarReinicios,MostrarMotivo;
    public Detalles(int tema):base(tema,"Estado de la cuota",762,492,395){}
    protected override void OnLoad(EventArgs args){
        base.OnLoad(args);
        int alto=Math.Min(Screen.FromControl(this).WorkingArea.Height-68,Vista.Height+E.D(6));
        ClientSize=new Size(ClientSize.Width,alto);
        CenterToScreen();
    }
    int Alto(string txt,int ancho,int tam,bool fuerte=false){
        var size=TextRenderer.MeasureText(txt,E.Letra(tam,fuerte),new Size(E.D(ancho),int.MaxValue),Estilo.Base|TextFormatFlags.WordBreak);
        return (int)Math.Ceiling(size.Height/E.Escala)+4;
    }
    int Tarjeta(Lienzo v,int x,int y,int an,string titulo,string valor,IEnumerable<string> notas,Color color){
        int a=an-32;
        var lineas=notas.Where(n=>!string.IsNullOrEmpty(n)).ToArray();
        int hv=Alto(valor,a,15,true);
        int h=53+hv+lineas.Sum(n=>Alto(n,a,13)+5);
        v.Caja(x,y,an,h);
        v.Texto(titulo,x+16,y+11,a,23,E.Suave,14,true);
        int t=y+39;
        v.Texto(valor,x+16,t,a,hv,color,15,true,0,true);
        t+=hv;
        foreach(string nota in lineas){
            int alto=Alto(nota,a,13);
            v.Texto(nota,x+16,t+5,a,alto,E.Suave,13,false,0,true);
            t+=alto+5;
        }
        return y+h+12;
    }
    protected override int Componer(Lienzo v,int w){
        var m=Datos;
        string edad=m.Edad==null?"Sin lectura confirmada":m.MostrarHora&&m.Hora!=null?"Lectura de las "+m.Hora+" · "+m.Edad:"Última lectura · "+m.Edad;
        Encabezado(v,w,"Estado de la cuota",edad);
        bool doble=w>=682&&m.Ventanas.Count>0;
        int an=doble?(w-50)/2:w-36,a=an-32;
        int y=81;
        foreach(bool reserva in new[]{false,true}){
            var filas=m.Ventanas.Where(f=>f.Reserva==reserva).ToArray();
            if(filas.Length==0)continue;
            string Etiqueta(Ventana f)=>f.Reserva?(string.IsNullOrEmpty(f.Duracion)?"Disponible":"Disponible · "+f.Duracion):f.Nombre;
            int Altura(Ventana f)=>Alto(Etiqueta(f),a-80,15,true)+24+(f.Renovacion==null?0:Alto(f.Renovacion,a,13)+4);
            string guia=reserva?"":"Cada porcentaje indica lo que queda en ese periodo. Los porcentajes no se suman.";
            if(!reserva&&filas.Any(f=>f.Renovacion!=null))guia+=" El reinicio indica cuándo se renueva ese límite.";
            if(filas.Any(f=>!f.Queda.HasValue))guia=(guia+" Un guion indica que el dato está por confirmar.").Trim();
            int hg=guia.Length==0?0:Alto(guia,a,13)+6;
            int alto=56+hg+filas.Sum(Altura);
            v.Caja(18,y,an,alto);
            v.Texto(reserva?"Reserva GPT":"Capacidad restante",34,y+12,a,26,E.Tinta,17,true);
            if(hg>0)v.Texto(guia,34,y+42,a,hg,E.Suave,13,false,0,true);
            int q=y+47+hg;
            foreach(var f in filas){
                int hc=Alto(Etiqueta(f),a-80,15,true);
                v.Texto(Etiqueta(f),34,q,a-80,hc,E.Tinta,15,true,0,true);
                v.Texto(f.Valor,34,q,a,hc,f.Queda.HasValue&&!m.Restringida?E.Estado(f.Queda.Value):E.Neutro,15,true,2);
                int bar=q+hc+4;
                v.Capas.Add(g=>E.Barra(g,34,bar,a,m.Restringida?null:f.Queda));
                if(f.Renovacion!=null)v.Texto(f.Renovacion,34,bar+13,a,Alto(f.Renovacion,a,13),E.Suave,13,false,0,true);
                q+=Altura(f);
            }
            y+=alto+12;
        }
        int x=doble?32+an:18,t=doble?81:y;
        var notas=new List<string>();
        string estado=m.Estado;
        if(m.Restringida)notas.Add(MostrarMotivo?m.Motivo:"Consulta los ajustes de uso de Codex.");
        else if(!m.Vigente)notas.Add("Usa «Actualizar cuota ahora» en el menú. Si sigue sin haber datos, abre «Diagnóstico del Monitor».");
        else if(!m.Parcial&&m.Ventanas.Count>0&&m.Estado.StartsWith("Actualizado"))estado="Sin restricciones informadas";
        else if(!m.Parcial&&m.Estado.StartsWith("Actualizado")){
            estado="Sin ventanas seleccionadas";
            notas.Add("Elige los periodos en Configuración → Avanzada → Capacidad restante.");
        }
        if(m.Restricciones.Length>0){
            if(!m.Restringida)estado="Restricción adicional";
            if(MostrarMotivo)notas.AddRange(m.Restricciones);
        }
        if(m.Parcial&&estado!="Lectura parcial")notas.Add("La lectura es parcial.");
        if(m.Restringida||m.Parcial)notas.Add("Comprueba la disponibilidad antes de usar estos valores.");
        t=Tarjeta(v,x,t,an,"Estado de uso",estado,notas,m.Restringida?E.Rojo:m.Restricciones.Length>0||m.Parcial||!m.Vigente?E.Ambar:E.Tinta);
        if(!string.IsNullOrEmpty(m.Saldo))
            t=Tarjeta(v,x,t,an,"Créditos adicionales",m.Saldo,m.Restringida?new[]{"Último saldo. Disponibilidad por confirmar."}:Array.Empty<string>(),E.Azul);
        if(MostrarReinicios&&m.Reinicios!=null){
            var fechas=new List<string>();
            if(m.Caducidad!=null)fechas.Add(m.Caducidad);
            else if(!m.Reinicios.StartsWith("0 "))fechas.Add("Fecha de vencimiento no facilitada");
            fechas.AddRange(m.OtrosVencimientos.Select(d=>"Vence · "+d));
            t=Tarjeta(v,x,t,an,"Reinicios adicionales",m.Reinicios,fechas,E.Azul);
        }
        int fin=Math.Max(y,t);
        const string diferencia="La cuota es el uso incluido en tu suscripción. Los créditos adicionales son un saldo aparte.";
        int h=Alto(diferencia,w-44,13);
        v.Texto(diferencia,22,fin,w-44,h,E.Suave,13,false,0,true);
        fin+=h+8;
        v.Boton("cerrar","Cerrar",w-140,fin,122,38,Close,0,false);
        return fin+54;
    }
}
}
