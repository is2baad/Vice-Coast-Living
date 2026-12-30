// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO;
using System.IO.Pipes;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Windows;
using System.Windows.Threading;
using Vcl.Core;

namespace Vcl.Desktop;

/// <summary>One window for each player, and the few things the installer asks without a window.</summary>
static class Start
{
    public static string Program { get; } = Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory);
    public static string Payload { get; } = Path.Combine(Program, "payload");
    public static string Version { get; } = Assembly.GetExecutingAssembly().GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;

    /// <summary>The new version to start once the window is closed and its locks are gone.</summary>
    public static UpdatePlan? After { get; set; }

    [STAThread]
    static int Main(string[] args)
    {
        if (args.Length > 0 && args[0].StartsWith("--", StringComparison.Ordinal) && (Relay.Run(args) ?? Headless.Run(args)) is { } done) return done;
        AppData data;
        try { data = AppData.Usual(Program); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            MessageBox.Show("VCL Desktop cannot write in its own folder.\n" + Files.Why(e) + "\nClose the programs that use this folder, or move VCL Desktop to a folder you may write in, then start it again.", "VCL Desktop", MessageBoxButton.OK, MessageBoxImage.Error);
            return 1;
        }
        int code = Window(data, args);
        if (code == 0 && After is { } plan) Relay.Begin(plan, data);
        return code;
    }

    static int Window(AppData data, string[] args)
    {
        var file = args.FirstOrDefault(a => !a.StartsWith("--", StringComparison.Ordinal));
        if (file is not null) file = Path.GetFullPath(file);
        // the same data folder is used by one window at a time
        var id = "VCL-Desktop-" + Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(data.Root.ToUpperInvariant())))[..16];
        using var only = new Mutex(true, @"Local\" + id, out var first);
        if (!first) { TellFirst(id, file); return 0; }
        using var open = new Mutex(false, @"Local\VCL-Desktop-Open");                  // the installer waits for it before it changes a file

        var app = new Application { ShutdownMode = ShutdownMode.OnMainWindowClose };
        app.DispatcherUnhandledException += (_, e) => { data.Log("error: " + e.Exception); e.Handled = app.MainWindow is { IsLoaded: true }; };
        AppDomain.CurrentDomain.UnhandledException += (_, e) => data.Log("fatal error: " + e.ExceptionObject);
        TaskScheduler.UnobservedTaskException += (_, e) => { data.Log("error: " + e.Exception.GetBaseException()); e.SetObserved(); };
        app.Resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("/VCL;component/Theme.xaml", UriKind.Relative) });
        var window = new MainWindow(data, file);
        _ = Listen(id, app.Dispatcher, window);
        app.Run(window);
        return 0;
    }

    /// <summary>A second start brings the first window forward, with the file that was double-clicked.</summary>
    static void TellFirst(string id, string? file)
    {
        try
        {
            using var pipe = new NamedPipeClientStream(".", id, PipeDirection.Out, PipeOptions.CurrentUserOnly);
            pipe.Connect(3000);
            Native.AllowSetForegroundWindow(-1);
            pipe.Write(Encoding.UTF8.GetBytes(file ?? ""));
        }
        catch (Exception e) when (e is IOException or TimeoutException or UnauthorizedAccessException) { }
    }

    static async Task Listen(string id, Dispatcher ui, MainWindow window)
    {
        while (true)
        {
            try
            {
                using var pipe = new NamedPipeServerStream(id, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
                await pipe.WaitForConnectionAsync().ConfigureAwait(false);
                var bytes = new byte[32 * 1024];
                using var stop = new CancellationTokenSource(3000);
                int n = await pipe.ReadAtLeastAsync(bytes, bytes.Length, false, stop.Token).ConfigureAwait(false);
                var file = Encoding.UTF8.GetString(bytes, 0, n);
                _ = ui.BeginInvoke(() => window.ComeForward(file.Length > 0 && Path.IsPathFullyQualified(file) ? file : null));
            }
            catch (Exception e) when (e is IOException or OperationCanceledException or UnauthorizedAccessException) { await Task.Delay(500).ConfigureAwait(false); }
        }
    }
}
