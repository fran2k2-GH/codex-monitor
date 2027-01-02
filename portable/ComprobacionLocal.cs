using System;
using System.Drawing;
using System.Windows.Forms;

namespace Pizarra
{
    // Las tres vistas comparten una sola consulta. Cambiar de vista nunca vuelve a leer los archivos.
    public sealed class ComprobacionLocal : Form
    {
        readonly Font propia = new Font("Segoe UI", 10);
        readonly Font destacada = new Font("Segoe UI", 12, FontStyle.Bold);
        public Label Titular { get; } = new Label();
        public TextBox Resultado { get; } = new TextBox();
        public Button Ayuda { get; } = new Button();
        public Button Tecnica { get; } = new Button();
        public bool Detalle { get; private set; }
        string titulo, resumen, guia, datos;
        bool tecnico;

        public ComprobacionLocal(Color fondo, Color panel, Color tinta)
        {
            SuspendLayout();
            Text = "Diagnóstico del Monitor";
            ShowInTaskbar = ShowIcon = false;
            StartPosition = FormStartPosition.CenterScreen;
            Font = propia;
            BackColor = fondo;
            ForeColor = tinta;
            double k = Font.Height / 19.0;
            var espacio = Screen.FromPoint(Cursor.Position).WorkingArea;
            ClientSize = new Size(Math.Min((int)(660*k), espacio.Width-60),
                                  Math.Min((int)(552*k), espacio.Height-80));
            Padding = new Padding((int)(16*k));
            MinimumSize = SizeFromClientSize(new Size(
                Math.Min(ClientSize.Width, (int)Math.Ceiling(340*k)),
                Math.Min(ClientSize.Height, (int)Math.Ceiling(304*k))));
            Titular.Dock = DockStyle.Top;
            Titular.Font = destacada;
            Titular.AutoSize = true;
            Titular.UseMnemonic = false;
            Titular.Padding = new Padding(0, 0, 0, (int)(10*k));
            Titular.Text = "Diagnóstico del Monitor";
            ClientSizeChanged += (_, __) => AjustarTitular();
            AjustarTitular();
            Resultado.Multiline = Resultado.ReadOnly = true;
            Resultado.ScrollBars = ScrollBars.Vertical;
            Resultado.Dock = DockStyle.Fill;
            Resultado.TabIndex = 0;
            Resultado.AccessibleName = Titular.Text;
            Resultado.Text = "Comprobando los archivos locales…";
            Resultado.BackColor = panel;
            Resultado.ForeColor = tinta;

            var pie = new FlowLayoutPanel {
                Dock = DockStyle.Bottom, FlowDirection = FlowDirection.RightToLeft, TabIndex = 1,
                AutoSize = true, Padding = new Padding(0, (int)(10*k), 0, 0)
            };
            var cerrar = new Button { Text = "&Cerrar", DialogResult = DialogResult.Cancel, TabIndex = 2 };
            CancelButton = cerrar;
            Tecnica.TabIndex = 0;
            Ayuda.TabIndex = 1;
            Tecnica.Visible = Ayuda.Visible = false;
            Tecnica.Click += (_, __) => CambiarVista(!tecnico, false);
            Ayuda.Click += (_, __) => CambiarVista(false, !Detalle);
            foreach (var boton in new[] { cerrar, Ayuda, Tecnica })
            {
                boton.AutoSize = true;
                boton.BackColor = panel;
                boton.ForeColor = tinta;
                boton.FlatStyle = FlatStyle.Flat;
                pie.Controls.Add(boton);
            }
            Controls.Add(Resultado);
            Controls.Add(Titular);
            Controls.Add(pie);
            ResumeLayout(true);
        }

        void AjustarTitular() => Titular.MaximumSize = new Size(Math.Max(1, ClientSize.Width - Padding.Horizontal), 0);

        void CambiarVista(bool verDatos, bool verGuia)
        {
            tecnico = verDatos && !string.IsNullOrEmpty(datos);
            Detalle = verGuia && !string.IsNullOrEmpty(guia);
            Titular.Text = tecnico ? "Datos técnicos" : Detalle ? "Guía de recuperación" : titulo;
            Resultado.AccessibleName = Titular.Text;
            Resultado.Text = tecnico ? datos : Detalle ? guia : resumen;
            Resultado.Select(0, 0);
            Resultado.ScrollToCaret();
            Tecnica.Text = tecnico ? "Volver al &resumen" : "Datos &técnicos";
            Ayuda.Text = Detalle ? "Volver al &resumen" : "&Guía de recuperación";
            if (Visible) Resultado.Focus();
        }

        public void Presentar(string conclusion, string mensaje, string informacion, string pasos)
        {
            titulo = conclusion;
            resumen = mensaje;
            datos = informacion;
            guia = pasos;
            CambiarVista(false, false);
            Tecnica.Visible = !string.IsNullOrEmpty(datos);
            Ayuda.Visible = !string.IsNullOrEmpty(guia);
        }

        protected override void Dispose(bool liberar)
        {
            base.Dispose(liberar);
            if (liberar) { propia.Dispose(); destacada.Dispose(); }
        }
    }
}
