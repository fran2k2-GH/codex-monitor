namespace Pizarra {
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Windows.Forms;
using System.Globalization;
using static Pizarra.Periodos;

public sealed class Perfil {
    public DateTime Hoy;
    public DateTime Consulta;
    public long? Total,Pico,Racha,MaxRacha,Turno;
    public string SerieVacia="Histórico no disponible";
    public readonly List<string> Ausentes=new List<string>();
    public string Valor(string campo,long? valor,string unidad=""){
        if(!valor.HasValue)return Ausentes.Contains(campo)?"No disponible":"Sin dato";
        return Num(valor)+(unidad==" días"&&valor.Value==1?" día":unidad);
    }
    public string Duracion(){
        if(!Turno.HasValue||Turno.Value<60)return Valor("Turno",Turno," s");
        long s=Turno.Value;
        if(s>=3600000)return Num(s)+" s";
        return (s>=3600?s/3600+" h ":"")+(s%3600)/60+" min "+s%60+" s";
    }
    public readonly SortedDictionary<DateTime,long> Dias=new SortedDictionary<DateTime,long>();
    long suma;
    public void Agregar(string fecha,long valor){
        DateTime dia;
        if(valor<0||!DateTime.TryParseExact(fecha,"yyyy-MM-dd",CultureInfo.InvariantCulture,DateTimeStyles.None,out dia)||
           dia.Year<1970||dia>Hoy.AddDays(1)||Dias.ContainsKey(dia))throw new FormatException("Serie diaria inválida.");
        suma=checked(suma+valor);
        Dias.Add(dia,valor);
    }
}
public sealed class Grupo {
    public DateTime Inicio,Fin;
    public int Esperados,Presentes;
    public bool Abierto;
    public long? Tokens;
    public bool Parcial {get{return Presentes<Esperados||Abierto;}}
    public string Marca;
}
public static class Periodos {
    public static readonly string[] Modos={"Día","Semana natural","Mes natural","Últimos 7 días","Últimos 30 días","Últimos 90 días"};
    public static readonly CultureInfo ES=CultureInfo.GetCultureInfo("es-ES");
    public static string Num(long? n){return n.HasValue?n.Value.ToString("N0",ES):"—";}
    public static string Fecha(DateTime t){return t.ToString("d MMM",ES).Replace(".","");}
    public static string Rango(DateTime a,DateTime b){return a==b?Fecha(b)+" "+b.Year:Fecha(a)+(a.Year==b.Year?"":" "+a.Year)+" – "+Fecha(b)+" "+b.Year;}
    public static List<Grupo> Serie(Perfil m,int modo,int pagina){
        var lista=new List<Grupo>();var hoy=m.Hoy;
        int n=new[]{14,8,6,7,30,90}[modo];
        DateTime lunes=hoy.AddDays(-(((int)hoy.DayOfWeek+6)%7)),mes=new DateTime(hoy.Year,hoy.Month,1);
        for(int i=n-1;i>=0;i--){
            int indice=pagina*n+i;
            DateTime a=modo==1?lunes.AddDays(-7*indice):modo==2?mes.AddMonths(-indice):hoy.AddDays(-indice-(modo>=3?1:0));
            DateTime fin=modo==1?a.AddDays(6):modo==2?a.AddMonths(1).AddDays(-1):a;
            var g=new Grupo{Inicio=a,Fin=fin>hoy?hoy:fin,Abierto=fin>=hoy,
                Marca=modo==1?Fecha(a):modo==2?a.ToString("MMM",ES).Replace(".",""):a.Day.ToString()};
            for(DateTime t=a;t<=g.Fin;t=t.AddDays(1)){
                g.Esperados++;
                long valor;if(!m.Dias.TryGetValue(t,out valor)||valor<0)continue;
                g.Presentes++;g.Tokens=checked(g.Tokens.GetValueOrDefault()+valor);
            }
            lista.Add(g);
        }
        return lista;
    }
    public static bool Anterior(Perfil m,int modo,int pag){
        return m.Dias.Count>0 && Serie(m,modo,pag+1).Last().Fin>=m.Dias.Keys.First();
    }
    public static bool Admite90(Perfil m){
        return m.Dias.Count>0 && m.Dias.Keys.First()<=m.Hoy.AddDays(-90);
    }
}

public sealed class Grafico : Control {
    Estilo e;
    public List<Grupo> Datos;
    public int Seleccion;
    int modo;
    const int margen=68;
    public Grafico(Estilo estilo,List<Grupo> datos,int seleccionado,int tipo){
        e=estilo;Datos=datos;modo=tipo;Seleccion=seleccionado;
        SetStyle(ControlStyles.AllPaintingInWmPaint|ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer|ControlStyles.Opaque|ControlStyles.Selectable,true);
        BackColor=e.Panel;ForeColor=e.Tinta;TabStop=true;Font=e.Letra();
        AccessibleRole=AccessibleRole.Chart;AccessibleName="Tokens de la cuenta. Usa las flechas para explorar e Inicio y Fin para ir a los extremos.";
        Cursor=Cursors.Hand;ActualizarDescripcion();
    }
    void ActualizarDescripcion(){AccessibleDescription=Detalle();}
    string Detalle(){
        var x=Datos[Seleccion];
        return Rango(x.Inicio,x.Fin)+"   ·   "+(x.Tokens==null?"Sin registro":Num(x.Tokens)+" tokens")
            +(x.Abierto?"   ·   Abierto":x.Parcial&&x.Tokens.HasValue?"   ·   Parcial":"");
    }
    public void Elegir(int n){
        n=Math.Clamp(n,0,Datos.Count-1);if(n==Seleccion)return;
        Seleccion=n;ActualizarDescripcion();AccessibilityNotifyClients(AccessibleEvents.DescriptionChange,-1);Invalidate();
    }
    public void Pulsar(Keys k){
        switch(k){
            case Keys.Left:Elegir(Seleccion-1);break;
            case Keys.Right:Elegir(Seleccion+1);break;
            case Keys.Home:Elegir(0);break;
            case Keys.End:Elegir(Datos.Count-1);break;
        }
    }
    protected override bool IsInputKey(Keys k){return k==Keys.Left||k==Keys.Right||k==Keys.Home||k==Keys.End||base.IsInputKey(k);}
    protected override void OnKeyDown(KeyEventArgs a){Pulsar(a.KeyCode);base.OnKeyDown(a);}
    protected override void OnGotFocus(EventArgs a){base.OnGotFocus(a);Invalidate();}
    protected override void OnLostFocus(EventArgs a){base.OnLostFocus(a);Invalidate();}
    public int Indice(int x){return Math.Clamp((int)((x/e.Escala-margen)*Datos.Count/(Width/e.Escala-margen-12)),0,Datos.Count-1);}
    protected override void OnMouseDown(MouseEventArgs a){base.OnMouseDown(a);Focus();Elegir(Indice(a.X));}
    protected override void OnPaint(PaintEventArgs a){
        var g=a.Graphics;g.Clear(e.Panel);g.SmoothingMode=SmoothingMode.AntiAlias;
        int w=(int)(Width/e.Escala),h=(int)(Height/e.Escala);
        float fondo=h-113,alto=fondo-31,espacio=(w-margen-12f)/Datos.Count;
        long tope=Datos.Max(x=>x.Tokens??0);
        double paso=Math.Max(1,Math.Pow(10,Math.Floor(Math.Log10(Math.Max(1,tope/4d)))));
        double max=4*Math.Max(1,Math.Ceiling(tope/(paso*4)))*paso;
        double unidad=max>=1e10?Math.Pow(10,Math.Floor(Math.Log10(max))):max>=1000000?1000000:max>=1000?1000:1;
        string unidadTxt=unidad==1?"Tokens":unidad==1000?"Miles de tokens":unidad==1e6?"Millones de tokens":"Tokens × 10^"+Math.Round(Math.Log10(unidad));
        e.Texto(g,unidadTxt,4,0,w-8,20,e.Suave,12,true);
        for(int i=0;i<5;i++){
            float y=fondo-alto*i/4;
            e.Texto(g,(max*i/(4*unidad)).ToString("0.##",ES),0,y-10,margen-10,20,e.Suave,12,false,2);
            e.Linea(g,margen,y,w-12,y,e.Borde);
        }
        int cada=Math.Max(1,(int)Math.Ceiling((modo==1||modo>=4?56:modo==2?42:23)/espacio));
        for(int i=0;i<Datos.Count;i++){
            var x=Datos[i];float centro=margen+(i+.5f)*espacio;
            float ancho=Math.Max(1,Math.Min(62,espacio*.73f)),left=centro-ancho/2;
            bool sel=i==Seleccion;
            float pixels=(float)((x.Tokens??0)/max*alto);
            if(x.Tokens==null){
                float r=Math.Min(ancho*.38f,6);
                e.Linea(g,centro-r,fondo-3,centro+r,fondo-3,e.Neutro,2);
            }else if(x.Tokens==0){
                float radio=Math.Min(4,espacio*.42f);
                using(var pen=new Pen(e.Azul,e.Escala*1.6f))g.DrawEllipse(pen,e.R(centro-radio,fondo-radio*2,radio*2,radio*2));
            }else{
                pixels=Math.Max(2,pixels);
                e.Caja(g,left,fondo-pixels,ancho,pixels,sel?e.Azul:e.Serie,Math.Min(4,ancho/4));
                if(x.Parcial){
                    using(var brush=new HatchBrush(HatchStyle.LightUpwardDiagonal,e.Fondo,Color.Transparent))
                        g.FillRectangle(brush,e.R(left,fondo-pixels,ancho,pixels));
                }
            }
            if(sel){
                float anchor=fondo-Math.Max(pixels,9)-6;
                e.Linea(g,centro-2,anchor-3,centro,anchor,e.Azul,2);e.Linea(g,centro,anchor,centro+2,anchor-3,e.Azul,2);
            }
            if(i%cada==0){
                string marca=modo>=4?Fecha(x.Inicio):x.Marca;
                float labelX=Math.Min(w-54,centro-27);
                e.Texto(g,marca,labelX,fondo+5,54,21,sel?e.Azul:e.Suave,12,sel,1);
            }
        }
        e.Texto(g,"—  Sin dato      ○  Cero      ▨  Parcial o abierto",5,fondo+29,w-10,21,e.Suave,12);
        e.Caja(g,1,h-57,w-2,55,e.Fondo,9);
        e.Texto(g,Detalle(),12,h-55,w-24,25,e.Tinta,w<500?12:14,true);
        var item=Datos[Seleccion];
        string info=item.Esperados==1?(item.Presentes==1?"Fecha con registro":"Dato desconocido"):item.Presentes+" de "+item.Esperados+" días informados";
        e.Texto(g,info+"   ·   Clic o flechas para explorar",12,h-30,w-24,24,e.Suave,12);
        if(Focused)e.Caja(g,0,0,w,h,Color.Transparent,6,e.Azul);
    }
}
public sealed partial class Actividad:Pantalla {
    public int Modo,Pagina;
    public Grafico Chart;
    int sel=-1;
    Perfil M;
    string mensaje="Consulta desactivada",detalle="En Configuración → General, activa «Permitir consultar las estadísticas de la cuenta».";
    public bool PuedeLeer;
    public event EventHandler Solicitar;
    public event EventHandler Configurar;
    public Actividad(int tema):base(tema,"Estadísticas de la cuenta",978,758,495){PrepararAyudas();}
    public void Mostrar(Perfil datos,string titulo,string info,bool habilitar){
        OcultarAyuda();
        if(!ReferenceEquals(M,datos)){
            Reiniciar();
            if(datos==null&&Vista!=null){zonas.Clear();Vista.Visible=false;Vista.Dispose();Vista=null;}
        }
        M=datos;mensaje=titulo;detalle=info;PuedeLeer=habilitar;Pedir();
    }
    public void Reiniciar(){Modo=Pagina=0;sel=-1;Chart=null;}
    public void Cambiar(int modo,int pagina){
        if(M==null||modo<0||modo>5||modo==5&&!Admite90(M))return;
        if(pagina<0||pagina>0&&!Anterior(M,modo,pagina-1))return;
        OcultarAyuda();
        Modo=modo;Pagina=pagina;sel=-1;Chart=null;Pedir();
    }
    void Dato(Lienzo v,int x,int y,int w,string label,string valor){
        v.Texto(label,x,y,w,21,E.Suave,13);
        int tam=valor.Length>18?12:valor.Length>12?15:19;
        bool ajustar=TextRenderer.MeasureText(valor,E.Letra(tam,true),Size.Empty,Estilo.Base).Width>E.D(w);
        v.Texto(valor,x,y+21,w,36,E.Tinta,ajustar?12:tam,true,0,ajustar);
    }
    protected override int Componer(Lienzo v,int w){
        OcultarAyuda();
        zonas.Clear();
        if(Chart!=null&&!Chart.IsDisposed)sel=Chart.Seleccion;
        Chart=null;
        bool estrecho=w<795;
        Encabezado(v,w,"Estadísticas de la cuenta","Tokens y rachas · Puede incluir actividad de ChatGPT");
        v.Boton("ajustes","Configuración",18,77,160,38,()=>Configurar?.Invoke(this,EventArgs.Empty),0,false);
        var guia=v.Boton("ayudas","Ayuda · F1",w-254,77,98,38,()=>Recorrer(1),0,false);
        guia.AccessibleDescription=AccessibleDescription;
        var actualizar=v.Boton("refrescar","Actualizar",w-147,77,129,38,()=>Solicitar?.Invoke(this,EventArgs.Empty),1,false);
        actualizar.Enabled=PuedeLeer;
        actualizar.AccessibleDescription="Solicita el resumen y las fechas disponibles de esta cuenta";
        int y=128,an=w-36;
        Registrar(v,E.R(18,43,Math.Min(360,w-36),27),"Actividad de la cuenta",compartida);
        Registrar(v,E.R(18,7,w-177,36),"Tokens y cuota",cuota);
        if(M==null){
            v.Caja(18,y,an,207);
            v.Texto(mensaje,36,y+42,an-36,65,E.Tinta,19,true,1,true);
            v.Texto(detalle,42,y+111,an-48,82,E.Suave,14,false,1,true);
            return y+223;
        }
        int columnas=w>=935?5:estrecho?2:3;
        int alto=23+((5+columnas-1)/columnas)*62;
        v.Caja(18,y,an,alto);
        int col=(an-32)/columnas;
        void Indicador(int i,string nombre,string valor,string info){
            int x=34+col*(i%columnas),t=y+11+62*(i/columnas);
            Dato(v,x,t,col-8,nombre,valor);
            Registrar(v,E.R(x-2,t-2,col-2,60),nombre,info);
        }
        Indicador(0,"Tokens acumulados",M.Valor("Total",M.Total),"Suma comunicada para la cuenta. Puede incluir ChatGPT y Codex y abarcar más días de los que muestra el gráfico.");
        Indicador(1,"Pico diario de tokens",M.Valor("Pico",M.Pico),"Mayor cantidad de tokens registrada en un solo día según el proveedor. Puede quedar fuera del intervalo visible.");
        Indicador(2,"Racha actual",M.Valor("Racha",M.Racha," días"),"Número actual de días consecutivos con actividad según el criterio del proveedor.");
        Indicador(3,"Racha máxima",M.Valor("MaxRacha",M.MaxRacha," días"),"Mayor número de días consecutivos con actividad registrado por el proveedor.");
        Indicador(4,"Turno más largo",M.Duracion(),"Duración máxima registrada de un turno de interacción. Una conversación puede incluir varios turnos.");
        y+=alto+9;
        var consulta="Consulta · "+M.Consulta.ToString("dd/MM HH:mm");
        if(M.Dias.Count==0){
            v.Caja(18,y,an,162);
            v.Texto(M.SerieVacia,36,y+23,an-36,33,E.Tinta,18,true,1);
            v.Texto("No se han recibido días de actividad. La ausencia de registro no equivale a cero.",42,y+63,an-48,54,E.Suave,14,false,1,true);
            v.Texto(consulta,35,y+121,an-34,24,E.Suave,13,false,1);
            Registrar(v,E.R(34,y+19,an-32,92),"Dato ausente",ausente);
            Registrar(v,E.R(35,y+117,an-34,34),"Fecha de consulta",consultaInfo);
            return y+180;
        }
        string fechas=Num(M.Dias.Count)+(M.Dias.Count==1?" día con datos   ·   ":" días con datos   ·   ")+Rango(M.Dias.Keys.First(),M.Dias.Keys.Last());
        v.Texto(fechas,21,y,an-6,23,E.Suave,13,true);
        Registrar(v,E.R(21,y,estrecho?an-6:an-205,23),"Días informados","Fechas para las que el proveedor ha enviado un registro. Entre la primera y la última puede haber días sin datos.");
        if(estrecho)y+=23;
        v.Texto(consulta,21,y,an-6,23,E.Suave,13,false,estrecho?0:2);
        Registrar(v,E.R(estrecho?21:w-202,y,estrecho?an-6:184,23),"Fecha de consulta",consultaInfo);
        y+=32;
        var serie=Serie(M,Modo,Pagina);
        long suma=serie.Sum(x=>x.Tokens??0);
        int n=serie.Sum(x=>x.Esperados),k=serie.Sum(x=>x.Presentes);
        bool abierto=serie.Any(x=>x.Abierto);
        int inicial=y;
        int fila=estrecho?80:42;
        int grafAlto=estrecho?293:Math.Clamp((int)(ClientSize.Height/Escala)-y-fila-160,256,450);
        int panelAlto=fila+grafAlto+98;
        v.Caja(18,y,an,panelAlto);
        int anchoModo=estrecho?an-30:202;
        var modos=Modos.Take(Admite90(M)?6:5).ToArray();
        var selector=v.Combo("periodo","Periodo de actividad",modos,Modo,33,y+13,anchoModo,i=>Cambiar(i,0));
        string explicar=Modo<3?modosInfo[Modo]:"Compara la actividad día a día en un intervalo de días cerrados. La vista inicial termina ayer.";
        selector.AccessibleDescription=explicar;
        selector.DropDown+=(s,a)=>OcultarAyuda();
        Registrar(selector,selector.ClientRectangle,Modos[Modo],explicar);
        int nav=estrecho?y+55:y+12;
        v.Boton("prev","‹",w-113,nav,34,37,()=>Cambiar(Modo,Pagina+1)).Enabled=Anterior(M,Modo,Pagina);
        v.Controls["prev"].AccessibleName="Periodo anterior";
        v.Boton("next","›",w-72,nav,39,37,()=>Cambiar(Modo,Pagina-1)).Enabled=Pagina>0;
        v.Controls["next"].AccessibleName="Periodo siguiente";
        int xx=estrecho?34:247;
        v.Texto(Rango(serie[0].Inicio,serie.Last().Fin),xx,nav,w-xx-125,35,E.Tinta,14,true);
        Registrar(v,E.R(xx,nav,w-xx-125,35),"Periodo seleccionado",explicar);
        y+=fila+23;
        v.Texto(k==0?"Sin subtotal":(k<n||abierto?"Subtotal · ":"Total · ")+Num(suma)+" tokens",34,y,an-32,26,E.Tinta,17,true);
        string dias="Cobertura · "+k+"/"+n+" días";
        string hastaAbierto=dias+(abierto?"   ·   Abierto":"");
        string cobertura=hastaAbierto+(k<n?"   ·   Parcial":"");
        v.Texto(cobertura,34,y+26,an-32,21,k<n||abierto?E.Azul:E.Verde,13,true);
        bool completo=k==n&&!abierto;
        Registrar(v,E.R(34,y,an-32,26),k==0?"Sin subtotal":completo?"Total":"Subtotal",k==0?ausente:completo?totalInfo:parcial);
        int Ancho(string texto,Font letra)=>(int)Math.Ceiling(TextRenderer.MeasureText(texto,letra,Size.Empty,Estilo.Base).Width/E.Escala);
        var fuente=E.Letra(13,true);
        int finDias=Ancho(dias,fuente)+8, finAbierto=Ancho(hastaAbierto,fuente)+8;
        Registrar(v,E.R(34,y+26,finDias,24),"Cobertura",coberturaInfo);
        if(abierto)Registrar(v,E.R(34+finDias,y+26,finAbierto-finDias,24),"Periodo abierto",abiertoInfo);
        if(k<n)Registrar(v,E.R(34+finAbierto,y+26,Ancho(cobertura,fuente)+8-finAbierto,24),"Periodo parcial","Faltan registros de uno o más días. No se cuenta como cero un día sin datos.");
        if(sel<0||sel>=serie.Count)sel=serie.Count-1;
        Chart=v.Poner(new Grafico(E,serie,sel,Modo),"grafico",33,y+58,an-30,grafAlto);
        Registrar(Chart,E.R(0,0,an-30,grafAlto-85),Modos[Modo],explicar);
        var leyenda=E.Letra(12);
        int xCero=5+Ancho("—  Sin dato   ",leyenda);
        int xParcial=5+Ancho("—  Sin dato      ○  Cero   ",leyenda);
        Registrar(Chart,E.R(0,grafAlto-85,xCero,28),"Dato ausente",ausente);
        Registrar(Chart,E.R(xCero,grafAlto-85,xParcial-xCero,28),"Cero confirmado",cero);
        Registrar(Chart,E.R(xParcial,grafAlto-85,Ancho("      ▨  Parcial o abierto",leyenda),28),"Parcial o abierto","Las franjas indican que faltan días o que el periodo todavía no ha terminado.");
        Registrar(Chart,E.R(0,grafAlto-57,an-30,57),"Tokens y cuota",cuota);
        int fin=inicial+panelAlto;
        string nota=M.Dias.ContainsKey(M.Hoy)?"Hoy sigue abierto":"Sin registro de hoy";
        if(M.Dias.Keys.Last()>M.Hoy){
            var ultimo=M.Dias.Keys.Last();
            nota="Fecha adelantada del proveedor · "+Rango(ultimo,ultimo)+" · "+Num(M.Dias[ultimo])+" tokens. Fuera del gráfico local.";
        } else if(!Admite90(M))nota+="   ·   Sin histórico para 90 días";
        int h=estrecho?44:23;
        v.Texto(nota,20,fin+7,an-4,h,E.Suave,13,false,0,true);
        v.Texto("Fechas y rachas del proveedor · Zona de corte sin confirmar.",20,fin+h+8,an-4,38,E.Suave,12,false,0,true);
        return fin+h+(estrecho?49:37);
    }
}
}
