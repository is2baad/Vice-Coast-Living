// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Web.WebView2.Core;
using Vcl.Core;

namespace Vcl.Desktop;

/// <summary>The window: its frame, its rail, and the two views in it (the pages of the application, and the real VCL Studio).</summary>
public sealed partial class MainWindow : Window
{
    readonly AppData data;
    readonly Host host;
    readonly Dictionary<RadioButton, string> places;
    readonly bool test = Environment.GetEnvironmentVariable("VCL_DESKTOP_TEST") == "1";
    readonly DispatcherTimer watch = new() { Interval = TimeSpan.FromSeconds(15) };
    nint handle;
    bool whole, leaving, inStudio;
    Native.Placement before;
    nint styleBefore;
    string page = "home";
    Button? under, pressed;

    public MainWindow(AppData data, string? file)
    {
        this.data = data;
        InitializeComponent();
        places = new() { [NavHome] = "home", [NavStudio] = "studio", [NavProjects] = "projects", [NavHomes] = "homes", [NavBackups] = "backups", [NavUpdates] = "updates", [NavDiagnostics] = "diagnostics", [NavSettings] = "settings", [NavAbout] = "about" };
        foreach (var (b, name) in places) { b.Click += (_, _) => Go(name); AutomationProperties.SetName(b, (string)b.Content); }
        NavHome.IsChecked = true;
        VersionText.Text = "Version " + Start.Version;
        host = new Host(this, data) { FileToOpen = file };
        if (test) { ShowActivated = false; ShowInTaskbar = false; }
        SourceInitialized += OnSource;
        SizeChanged += (_, _) => Arrange();
        StateChanged += (_, _) => { MaxButton.Content = Geometry.Parse(WindowState == WindowState.Maximized ? "M2.5,2.5 V0.5 H9.5 V7.5 H7.5 M0.5,2.5 H7.5 V9.5 H0.5 Z" : "M0.5,0.5 H9.5 V9.5 H0.5 Z"); AutomationProperties.SetName(MaxButton, WindowState == WindowState.Maximized ? "Restore" : "Maximize"); };
        Loaded += async (_, _) => { await host.Open(); watch.Start(); };
        Activated += (_, _) => host.LookAtGame();
        watch.Tick += (_, _) => { if (IsActive || test) host.LookAtGame(); };
    }

    // ---- what the pages and the Studio ask of the window ------------------------------------------------------------------------
    public Grid ViewsArea => Views;
    public bool InStudio => inStudio;

    /// <summary>Goes to a page; "studio" shows the Studio as it was left.</summary>
    public void Go(string name)
    {
        if (name == "studio") { host.ShowStudio(null, null); return; }
        page = name;
        Mark(name);
        Show(false);
        host.ShowPage(name);
    }
    public void Mark(string name) { if (name == "requirements") name = "about"; foreach (var (b, n) in places) if (n == name) b.IsChecked = true; }

    public void Show(bool studio)
    {
        inStudio = studio;
        Rail.Visibility = studio ? Visibility.Collapsed : Visibility.Visible;
        BackButton.Visibility = studio ? Visibility.Visible : Visibility.Collapsed;
        Mark_.Visibility = studio ? Visibility.Collapsed : Visibility.Visible;
        Arrange();
    }

    public void StudioState(string title, string state)
    {
        if (!inStudio) return;
        BarTitle.Text = title;
        BarState.Text = state;
    }

    public void Game(bool? running, bool set)
    {
        GameDot.Fill = !set ? (Brush)FindResource("Soft") : running switch { true => (Brush)FindResource("Pink"), false => (Brush)FindResource("Teal"), _ => new SolidColorBrush(Color.FromRgb(255, 192, 77)) };
        GameState.Text = !set ? "No game folder" : running switch { true => "Game running", false => "Game closed", _ => "Game state unknown" };
        AutomationProperties.SetName(RailFoot, GameState.Text);
    }

    void Arrange()
    {
        if (whole) return;
        bool slim = ActualWidth < 1120;
        RailColumn.Width = new GridLength(inStudio ? 0 : slim ? 76 : 216);
        GameState.Visibility = slim ? Visibility.Collapsed : Visibility.Visible;
        VersionText.Visibility = GameState.Visibility;
        ((FrameworkElement)RailFoot.Child).HorizontalAlignment = slim ? HorizontalAlignment.Center : HorizontalAlignment.Stretch;
        RailFoot.ToolTip = slim ? GameState.Text : null;
        foreach (var (b, _) in places) { b.ToolTip = slim ? b.Content : null; }
        BarTitle.Text = inStudio ? BarTitle.Text : "Vice Coast Living";
        if (!inStudio) BarState.Text = "";
    }

    public void Ready() => Waiting.Visibility = Visibility.Collapsed;

    string trouble = "";
    public void ShowTrouble(string kind, string title, string text, string main)
    {
        trouble = kind;
        Waiting.Visibility = Visibility.Collapsed;
        Trouble.Visibility = Visibility.Visible;
        TroubleTitle.Text = title; TroubleText.Text = text; TroubleMain.Content = main;
        TroubleMain.Focus();
    }
    void OnTroubleMain(object sender, RoutedEventArgs e) { if (trouble == "webview") host.OpenPage(Links.All["webview"]); else host.OpenFolder(data.Logs); }
    async void OnTroubleAgain(object sender, RoutedEventArgs e) { Trouble.Visibility = Visibility.Collapsed; Waiting.Visibility = Visibility.Visible; await host.Open(); }

    public void ComeForward(string? file)
    {
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
        Native.SetForegroundWindow(handle);
        if (file is not null) host.OpenFile(file);
    }

    void OnBack(object sender, RoutedEventArgs e) => Go(page);
    void OnMinimize(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    void OnMaximize(object sender, RoutedEventArgs e) => WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
    void OnClose(object sender, RoutedEventArgs e) => Close();

    // ---- closing: the Studio writes its plan first --------------------------------------------------------------------------------
    protected override async void OnClosing(CancelEventArgs e)
    {
        base.OnClosing(e);
        if (leaving) return;
        if (host.Busy) { e.Cancel = true; host.SayBusy(); return; }
        KeepPlace();
        if (!host.StudioOpen) { host.Dispose(); return; }
        e.Cancel = true;
        leaving = true;
        IsEnabled = false;
        await host.LeaveStudio();
        host.Dispose();
        Close();
    }

    // ---- the place of the window ----------------------------------------------------------------------------------------------------
    void KeepPlace()
    {
        if (whole) FullScreen(false);
        var p = new Native.Placement { Length = Marshal.SizeOf<Native.Placement>() };
        if (!Native.GetWindowPlacement(handle, ref p)) return;
        try { data.Set("window", new JObj { ["x"] = (long)p.Normal.Left, ["y"] = (long)p.Normal.Top, ["w"] = (long)p.Normal.Width, ["h"] = (long)p.Normal.Height, ["max"] = WindowState == WindowState.Maximized }); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    void PutBack()
    {
        if (test)                                                                      // cloaked: Windows paints it and never shows it, behind everything; its size is put back below
        {
            int cloak = 1;
            Native.SetWindowLong(handle, -20, Native.GetWindowLong(handle, -20) | 0x80);       // a tool window: programs that arrange the windows of the player leave it alone
            bool hidden = Native.DwmSetWindowAttribute(handle, 13, ref cloak, 4) == 0;
            Native.SetWindowPos(handle, 1, hidden ? 0 : -20000, hidden ? 0 : -20000, 0, 0, 0x0011);
        }
        if (data.Get("window") is not JObj w || w.Get("x") is not long x || w.Get("y") is not long y || w.Get("w") is not (long and > 200 and < 20000 and var width) || w.Get("h") is not (long and > 200 and < 20000 and var height)) return;
        var r = new Native.Rect { Left = (int)x, Top = (int)y, Right = (int)(x + width), Bottom = (int)(y + height) };
        if (test) { Native.SetWindowPos(handle, 1, 0, 0, r.Width, r.Height, 0x0012); return; }
        if (Native.MonitorFromRect(ref r, 0) == 0) return;                              // the screen it was on is gone: the middle of the first one
        var p = new Native.Placement { Length = Marshal.SizeOf<Native.Placement>(), Show = w.Get("max") is true ? 3 : 1, Normal = r };
        Native.SetWindowPlacement(handle, ref p);
    }

    /// <summary>The whole screen for the Studio, or back.</summary>
    public void FullScreen(bool on)
    {
        if (on == whole) return;
        if (on)
        {
            before = new() { Length = Marshal.SizeOf<Native.Placement>() };
            Native.GetWindowPlacement(handle, ref before);
            var m = new Native.MonitorInfo { Size = Marshal.SizeOf<Native.MonitorInfo>() };
            if (!Native.GetMonitorInfoW(Native.MonitorFromWindow(handle, 2), ref m)) return;
            whole = true;
            BarRow.Height = new GridLength(0); RailColumn.Width = new GridLength(0); Bar.Visibility = Visibility.Collapsed; Rail.Visibility = Visibility.Collapsed;
            styleBefore = Native.GetWindowLong(handle, -16);
            Native.SetWindowLong(handle, -16, styleBefore & ~(nint)0x00CF0000);                 // no caption, no frame
            Native.SetWindowPos(handle, 0, m.Monitor.Left, m.Monitor.Top, m.Monitor.Width, m.Monitor.Height, 0x0020);
        }
        else
        {
            whole = false;
            BarRow.Height = new GridLength(40); Bar.Visibility = Visibility.Visible;
            Native.SetWindowLong(handle, -16, styleBefore);
            Native.SetWindowPlacement(handle, ref before);
            Native.SetWindowPos(handle, 0, 0, 0, 0, 0, 0x0027);
            Show(inStudio);
        }
    }
    public bool IsWhole => whole;

    // ---- the frame: the borders, the shadow and Snap of Windows, without its title bar ------------------------------------------------
    void OnSource(object? sender, EventArgs e)
    {
        handle = new WindowInteropHelper(this).Handle;
        var source = HwndSource.FromHwnd(handle)!;
        source.CompositionTarget.BackgroundColor = Color.FromRgb(18, 9, 36);
        source.AddHook(Hook);
        int on = 1, border = 0x00_70_38_4A;                                                // 0x00BBGGRR: a violet a little lighter than the page
        Native.DwmSetWindowAttribute(handle, 20, ref on, 4);
        Native.DwmSetWindowAttribute(handle, 34, ref border, 4);
        PutBack();
        Native.SetWindowPos(handle, 0, 0, 0, 0, 0, 0x0037);                               // asks for the frame again, with our answer
    }

    int Frame() { var d = Native.GetDpiForWindow(handle); return Native.GetSystemMetricsForDpi(33, d) + Native.GetSystemMetricsForDpi(92, d); }

    nint Hook(nint window, int message, nint w, nint l, ref bool handled)
    {
        switch (message)
        {
            case Native.WM_NCCALCSIZE when w != 0:
            {
                handled = true;
                if (whole) return 0;
                int top = Marshal.ReadInt32(l, 4);
                Native.DefWindowProcW(window, message, w, l);
                bool max = (Native.GetWindowLong(window, -16) & 0x01000000) != 0;
                Marshal.WriteInt32(l, 4, max ? top + Frame() : top);
                return 0;
            }
            case Native.WM_NCHITTEST when !whole:
            {
                var hit = (int)Native.DefWindowProcW(window, message, w, l);
                if (hit != Native.HTCLIENT && hit != Native.HTCAPTION) { handled = true; return hit; }
                int found = Hit((short)(l & 0xFFFF), (short)((l >> 16) & 0xFFFF));
                handled = true;
                return found;
            }
            case Native.WM_NCMOUSEMOVE:
                Over(ButtonOf((int)w));
                if (under is not null) { var t = new Native.Track { Size = Marshal.SizeOf<Native.Track>(), Flags = 0x12, Window = window }; Native.TrackMouseEvent(ref t); handled = true; }
                break;
            case Native.WM_NCMOUSELEAVE: pressed = null; Over(null); break;
            case Native.WM_NCLBUTTONDOWN or Native.WM_NCLBUTTONDBLCLK when ButtonOf((int)w) is { } b:
                pressed = b; Paint(); handled = true; return 0;
            case Native.WM_NCLBUTTONUP when ButtonOf((int)w) is { } b:
                handled = true;
                if (pressed == b) { pressed = null; Over(null); b.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Primitives.ButtonBase.ClickEvent)); }
                return 0;
            case Native.WM_POWERBROADCAST when (int)w is 7 or 18: host.LookAtGame(); break;            // back from sleep
        }
        return 0;
    }

    int Hit(int x, int y)
    {
        var p = PointFromScreen(new Point(x, y));
        if (WindowState != WindowState.Maximized && p.Y < 6) return p.X < 10 ? Native.HTTOPLEFT : p.X > ActualWidth - 26 ? Native.HTTOPRIGHT : Native.HTTOP;
        if (p.Y < 0 || p.Y >= BarRow.ActualHeight) return Native.HTCLIENT;
        bool In(FrameworkElement e) => e.IsVisible && e.TranslatePoint(new Point(), Root) is var o && p.X >= o.X && p.X < o.X + e.ActualWidth;
        return In(CloseButton) ? Native.HTCLOSE : In(MaxButton) ? Native.HTMAXBUTTON : In(MinButton) ? Native.HTMINBUTTON : In(BackButton) ? Native.HTCLIENT : Native.HTCAPTION;
    }
    Button? ButtonOf(int hit) => hit switch { Native.HTCLOSE => CloseButton, Native.HTMAXBUTTON => MaxButton, Native.HTMINBUTTON => MinButton, _ => null };
    void Over(Button? b) { if (under == b) return; under = b; Paint(); }
    void Paint() { foreach (var b in (Button[])[MinButton, MaxButton, CloseButton]) b.Tag = b == pressed && b == under ? b == CloseButton ? "down-close" : "down" : b == under ? b == CloseButton ? "hover-close" : "hover" : null; }
}
