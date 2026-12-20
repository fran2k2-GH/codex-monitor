using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

// NotifyIcon no ofrece NIF_SHOWTIP. Con el protocolo 4 el shell solo muestra
// su tooltip si se pide explícitamente, incluso si hay texto de accesibilidad.
public sealed class MonitorTray : NativeWindow, IDisposable {
    const uint Add = 0, Modify = 1, Delete = 2, SetVersion = 4;
    const uint MessageFlag = 1, IconFlag = 2, Tip = 4, Info = 16, ShowTip = 128;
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
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int RegisterWindowMessageW(string message);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    readonly int taskbar = RegisterWindowMessageW("TaskbarCreated");
    bool visible, added, modern, requested;
    Icon icon;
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
    public bool TryShowBalloonTip(int timeout, string title, string body, ToolTipIcon kind) {
        if (!added) return false;
        var data = Packet(Info | (Visual ? 0u : ShowTip));
        data.Title = title;
        data.Body = body;
        data.InfoFlags = (uint)kind;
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
        if (Handle != IntPtr.Zero) DestroyHandle();
    }
}
