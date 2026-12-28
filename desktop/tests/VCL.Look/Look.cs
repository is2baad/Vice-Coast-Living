// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the frame of the window in memory, at several sizes and scales, without showing a window. The page inside is a picture made
// before by tests/ui.mjs: the result is put together from two pictures, not taken from a screen.   VCL.Look OUTPUT-FOLDER [PAGE.png STUDIO.png]
// VCL.Look live OUTPUT-FOLDER: the real window, painted by Windows but cloaked (never shown, never activated), and what it really looks like.
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Interop;
using Vcl.Core;
using Vcl.Desktop;

static class Look
{
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(nint h, int what, ref int value, int size);
    [DllImport("user32.dll")] static extern bool SetWindowPos(nint h, nint after, int x, int y, int w, int t, uint f);
    [DllImport("user32.dll")] static extern bool PrintWindow(nint h, nint dc, uint f);
    [DllImport("user32.dll")] static extern bool GetWindowRect(nint h, out Int32Rect r);
    [DllImport("user32.dll")] static extern nint GetDC(nint h);
    [DllImport("user32.dll")] static extern int ReleaseDC(nint h, nint dc);
    [DllImport("gdi32.dll")] static extern nint CreateCompatibleDC(nint dc);
    [DllImport("gdi32.dll")] static extern nint CreateCompatibleBitmap(nint dc, int w, int h);
    [DllImport("gdi32.dll")] static extern nint SelectObject(nint dc, nint o);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(nint o);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(nint dc);

    static void Shot(nint h, string file)
    {
        GetWindowRect(h, out var r); int w = r.Width - r.X, t = r.Height - r.Y;                   // the four numbers are left, top, right, bottom
        nint screen = GetDC(0), dc = CreateCompatibleDC(screen), map = CreateCompatibleBitmap(screen, w, t), old = SelectObject(dc, map);
        PrintWindow(h, dc, 2); SelectObject(dc, old);
        var png = new PngBitmapEncoder(); png.Frames.Add(BitmapFrame.Create(Imaging.CreateBitmapSourceFromHBitmap(map, 0, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions())));
        using (var f = File.Create(file)) png.Save(f);
        DeleteObject(map); DeleteDC(dc); _ = ReleaseDC(0, screen);
        Console.WriteLine($"{Path.GetFileName(file)} {w} x {t}");
    }

    static void Live(Application app, string to)
    {
        var data = new AppData(Path.Combine(to, "live-data"));
        data.Set("welcome.done", true);
        var window = new MainWindow(data, null) { ShowActivated = false, ShowInTaskbar = false };
        nint h = 0;
        window.SourceInitialized += (_, _) => { h = new WindowInteropHelper(window).Handle; int yes = 1; if (DwmSetWindowAttribute(h, 13, ref yes, 4) != 0) { Console.WriteLine("not cloaked: not shown"); Environment.Exit(3); } };
        window.Loaded += async (_, _) =>
        {
            SetWindowPos(h, 1, 0, 0, 0, 0, 0x13);                                              // behind everything
            await Task.Delay(150); Shot(h, Path.Combine(to, "live-1-opening.png"));
            await Task.Delay(4000); Shot(h, Path.Combine(to, "live-2-home.png"));
            SetWindowPos(h, 1, 0, 0, 940, 600, 0x12); await Task.Delay(1500); Shot(h, Path.Combine(to, "live-3-narrow.png"));
            SetWindowPos(h, 1, 0, 0, 1360, 860, 0x12); window.Go("studio"); await Task.Delay(6000); Shot(h, Path.Combine(to, "live-4-studio.png"));
            window.Go("home"); await Task.Delay(800); Shot(h, Path.Combine(to, "live-5-home-again.png"));
            window.Go("about"); await Task.Delay(1500); Shot(h, Path.Combine(to, "live-6-about.png"));
            window.Close();
        };
        app.ShutdownMode = ShutdownMode.OnMainWindowClose;
        app.Run(window);
    }

    [STAThread]
    static void Main(string[] args)
    {
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        app.Resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("/VCL;component/Theme.xaml", UriKind.Relative) });
        if (args[0] == "live") { Directory.CreateDirectory(args[1]); Live(app, args[1]); return; }
        Directory.CreateDirectory(args[0]);
        foreach (var (name, w, h, scale, studio, state) in new (string, double, double, double, bool, string)[] {
            ("window-home-100", 1360, 860, 1, false, ""), ("window-home-150", 1360, 860, 1.5, false, ""), ("window-home-200", 1000, 700, 2, false, ""),
            ("window-studio-100", 1360, 860, 1, true, ""), ("window-start-100", 1360, 860, 1, false, "start"), ("window-trouble-125", 1360, 860, 1.25, false, "trouble") })
        {
            var window = new MainWindow(new AppData(Path.Combine(args[0], "data")), null);
            var root = (Grid)window.Content;
            window.Content = null;
            window.Show(studio);
            window.Game(false, true);
            if (studio) window.StudioState("Ocean Drive studio", "Modified");
            if (state == "trouble") window.ShowTrouble("webview", "WebView2 is missing", "VCL Desktop shows its pages with WebView2, a part of Windows made by Microsoft. It was not found on this computer.", "Open the page of Microsoft");
            else if (state != "start") window.Ready();
            if (!studio && w >= 1120)
            {
                ((ColumnDefinition)window.FindName("RailColumn")).Width = new GridLength(216);
                foreach (var n in new[] { "GameState", "VersionText" }) ((UIElement)window.FindName(n)).Visibility = Visibility.Visible;
            }
            var picture = studio ? 2 : 1;
            if (state == "" && args.Length > picture)
                window.ViewsArea.Children.Add(new Image { Source = new BitmapImage(new Uri(Path.GetFullPath(args[picture]))), Stretch = Stretch.UniformToFill, VerticalAlignment = VerticalAlignment.Top, HorizontalAlignment = HorizontalAlignment.Left });
            var box = new Border { Background = window.Background, Child = root, Width = w, Height = h, UseLayoutRounding = true };
            System.Windows.Documents.TextElement.SetForeground(box, window.Foreground);
            System.Windows.Documents.TextElement.SetFontFamily(box, window.FontFamily);
            TextOptions.SetTextFormattingMode(box, TextFormattingMode.Display);
            box.Measure(new Size(w, h)); box.Arrange(new Rect(0, 0, w, h)); box.UpdateLayout();
            var pump = new System.Windows.Threading.DispatcherFrame();                       // the short animations of the rail end first
            _ = Task.Delay(600).ContinueWith(_ => pump.Continue = false);
            System.Windows.Threading.Dispatcher.PushFrame(pump);
            var b = new RenderTargetBitmap((int)(w * scale), (int)(h * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            b.Render(box);
            var png = new PngBitmapEncoder(); png.Frames.Add(BitmapFrame.Create(b));
            using var f = File.Create(Path.Combine(args[0], name + ".png")); png.Save(f);
            Console.WriteLine(name);
        }
        Environment.Exit(0);
    }
}
