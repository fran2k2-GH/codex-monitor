using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

// NotifyIcon no ofrece NIF_SHOWTIP. Con el protocolo 4 el shell solo muestra
// su tooltip si se pide explícitamente, incluso si hay texto de accesibilidad.
public sealed class MonitorTray : NativeWindow, IDisposable {
    const uint Add = 0, Modify = 1, Delete = 2, SetVersion = 4;
    const uint MessageFlag = 1, IconFlag = 2, Tip = 4, Info = 16, ShowTip = 128;
    const uint UserIcon = 0x04, LargeIcon = 0x20;
    const int Callback = 0x8001, PopupClose = 0x407, KeySelect = 0x401;
    const int Context = 0x7b, Move = 0x200, LeftDown = 0x201, RightDown = 0x204, RightUp = 0x205;
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct Data {
        public uint Size;
        public IntPtr Window;
        public uint Id, Flags, CallbackMessage;
        public IntPtr IconHandle;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string TipText;
        public uint State, StateMask;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string Body;
        public uint Version;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string Title;
        public uint InfoFlags;
        public Guid GuidItem;
        public IntPtr BalloonIcon;
    }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern bool Shell_NotifyIconW(uint action, ref Data data);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
    public static void SetNotificationIdentity() {
        // Windows puede mostrar el identificador literal. Si rechaza el espacio,
        // probar el nombre compacto y dejar que el Shell decida si ambos fallan.
        if (SetCurrentProcessExplicitAppUserModelID("Codex Monitor") < 0)
            SetCurrentProcessExplicitAppUserModelID("CodexMonitor");
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int RegisterWindowMessageW(string message);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    readonly int taskbar = RegisterWindowMessageW("TaskbarCreated");
    bool visible, added, modern, requested;
    Icon icon;
    Icon amberAlert, redAlert;
    string text = "";
    public ContextMenuStrip ContextMenuStrip { get; set; }
    public event EventHandler MouseMove, MouseDown, PopupClosed;
    public bool Visual => requested && (!visible || (added && modern));
    public string Text => Visual ? "" : text;
    public bool Registered => added;
    public bool Version4 => modern;
    public bool Visible {
        get => visible;
        set {
            visible = value;
            if (value) {
                if (Handle == IntPtr.Zero) CreateHandle(new CreateParams());
                if (!added && icon != null) Register();
            } else if (added) {
                var data = Packet(0);
                Shell_NotifyIconW(Delete, ref data);
                added = modern = false;
            }
        }
    }
    public Icon Icon {
        get => icon;
        set {
            if (icon == value && added) return;
            icon = value;
            if (!visible || icon == null) return;
            if (!added) Register();
            else UpdateIcon(IconFlag);
        }
    }
    public void SetTip(string value, bool visual) {
        if (value == text && requested == visual) return;
        // Al ocultar la ayuda nativa, Windows puede conservar su último texto
        // como nombre accesible del icono anclado, incluso si era un error.
        if (added && modern && visual && !requested) {
            text = "Codex Monitor";
            UpdateIcon(0);
        }
        text = value;
        requested = visual;
        if (added) UpdateIcon(0);
    }
    Data Packet(uint flags) => new Data {
        Size = (uint)Marshal.SizeOf<Data>(), Window = Handle, Id = 1, Flags = flags,
        CallbackMessage = Callback, IconHandle = icon == null ? IntPtr.Zero : icon.Handle,
        TipText = text
    };
    void Register() {
        var data = Packet(IconFlag | MessageFlag);
        added = Shell_NotifyIconW(Add, ref data);
        if (!added) return;
        data.Version = 4;
        modern = Shell_NotifyIconW(SetVersion, ref data);
        UpdateIcon(0);
    }
    void UpdateIcon(uint flags) {
        var data = Packet(flags | Tip | (Visual ? 0u : ShowTip));
        if (!Shell_NotifyIconW(Modify, ref data)) {
            // Si Explorer ha perdido el icono, no esperar al siguiente cambio de color.
            added = modern = false;
            PopupClosed?.Invoke(this, EventArgs.Empty);
        }
    }
    // Dibujar directamente a 40 px para evitar ampliar el icono pequeño de la bandeja.
    static Icon CreateCapacityIcon(bool critical) {
        using var bitmap = new Bitmap(40, 40);
        using var g = Graphics.FromImage(bitmap);
        g.Clear(Color.Transparent);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.PixelOffsetMode = PixelOffsetMode.Half;
        var green = Color.FromArgb(29, 208, 86);
        var amber = Color.FromArgb(255, 185, 10);
        var red = Color.FromArgb(255, 65, 48);
        var edge = Color.FromArgb(29, 31, 34);
        using var ring = new Pen(critical ? red : amber, 5);
        using var arc = new Pen(green, 5);
        ring.StartCap = ring.EndCap = LineCap.Round;
        g.DrawArc(ring, 3.5f, 3.5f, 35, 33, 42, 276);
        g.DrawArc(arc, 10.5f, 10.5f, 23, 23, 183, 48);
        arc.Color = amber;
        g.DrawArc(arc, 10.5f, 10.5f, 23, 23, 246, 48);
        arc.Color = red;
        g.DrawArc(arc, 10.5f, 10.5f, 23, 23, 309, 48);

        using var rim = new Pen(edge, 4);
        using var hand = new Pen(Color.White, 2);
        using var hub = new SolidBrush(edge);
        rim.StartCap = rim.EndCap = hand.StartCap = hand.EndCap = LineCap.Round;
        var tip = critical ? new PointF(31, 16) : new PointF(22, 11);
        g.FillEllipse(hub, 18, 18, 8, 8);
        g.DrawLine(rim, 22, 22, tip.X, tip.Y);
        g.FillEllipse(Brushes.White, 19, 19, 6, 6);
        g.DrawLine(hand, 22, 22, tip.X, tip.Y);

        var handle = bitmap.GetHicon();
        try {
            using var borrowed = Icon.FromHandle(handle);
            return (Icon)borrowed.Clone();
        } finally { CodexMonitorNative.DestroyIcon(handle); }
    }
    Icon CapacityIcon(bool critical) {
        if (critical) return redAlert ??= CreateCapacityIcon(true);
        return amberAlert ??= CreateCapacityIcon(false);
    }
    public bool TryShowCapacityAlert(string title, string body, bool critical) {
        if (!added) return false;
        Icon dial;
        try { dial = CapacityIcon(critical); }
        catch (ExternalException) { dial = null; }
        return TryShowBalloonTip(3000, title, body, ToolTipIcon.Info, dial);
    }
    public bool TryShowBalloonTip(int timeout, string title, string body, ToolTipIcon kind, Icon customIcon = null) {
        if (!added) return false;
        var data = Packet(Info | (Visual ? 0u : ShowTip));
        data.Title = title;
        data.Body = body;
        data.InfoFlags = customIcon == null ? (uint)kind : UserIcon | LargeIcon;
        data.BalloonIcon = customIcon?.Handle ?? IntPtr.Zero;
        data.Version = (uint)timeout;
        return Shell_NotifyIconW(Modify, ref data);
    }
    void OnMouseMove(MouseEventArgs e) => MouseMove?.Invoke(this, e);
    protected override void WndProc(ref Message m) {
        if (m.Msg == taskbar && visible && icon != null) {
            PopupClosed?.Invoke(this, EventArgs.Empty);
            added = modern = false;
            Register();
        } else if (m.Msg == Callback && added) {
            int code = (int)(m.LParam.ToInt64() & 0xffff);
            if (code == Move) OnMouseMove(null);
            if (code == PopupClose) PopupClosed?.Invoke(this, EventArgs.Empty);
            if (code == RightDown || code == LeftDown) MouseDown?.Invoke(this, EventArgs.Empty);
            if (modern ? (code == Context || code == KeySelect) : code == RightUp) {
                PopupClosed?.Invoke(this, EventArgs.Empty);
                if (ContextMenuStrip != null && !ContextMenuStrip.Visible) {
                    var pt = Cursor.Position;
                    if (code == KeySelect) {
                        long pos = m.WParam.ToInt64();
                        pt = new Point((short)pos, (short)(pos >> 16));
                    }
                    SetForegroundWindow(Handle);
                    ContextMenuStrip.Show(pt, ToolStripDropDownDirection.AboveLeft);
                }
            }
        }
        base.WndProc(ref m);
    }
    public void Dispose() {
        Visible = false;
        amberAlert?.Dispose();
        redAlert?.Dispose();
        if (Handle != IntPtr.Zero) DestroyHandle();
    }
}
