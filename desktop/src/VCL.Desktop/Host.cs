// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using Microsoft.Win32;
using Vcl.Core;

namespace Vcl.Desktop;

/// <summary>
/// The two browser controls and what they may do. Both show one origin that exists only inside this program: every request is
/// answered here from the files delivered with it, and anything else is refused, so no page ever reaches the network. The pages of
/// the application have the calls of <see cref="Desk"/>; the Studio has only what studio-adapter.js needs.
/// </summary>
sealed class Host : IShell, IDisposable
{
    /// <summary>Never change it: the projects of the players are kept by the browser control under this name.</summary>
    public const string Origin = "https://studio.vcl.example";
    static readonly TimeSpan Patience = TimeSpan.FromSeconds(3);
    static readonly HashSet<string> Editing = ["undo", "redo", "cut", "copy", "paste", "pasteAndMatchStyle", "selectAll"];

    readonly MainWindow window;
    readonly AppData data;
    readonly StudioService service;
    readonly Desk desk;
    readonly string pages = Path.Combine(Start.Program, "ui");
    readonly Dispatcher ui;
    CoreWebView2Environment? browser;
    WebView2? shell, studio;
    bool shellReady, studioReady, gone;
    int working, falls;
    (string? Name, string? Text)? waiting;
    TaskCompletionSource<JObj?>? leaving;
    string page = "home";

    public string? FileToOpen { get; set; }
    public string? WebView { get; private set; }
    public bool Busy => working > 0;
    public bool StudioOpen => studioReady && studio is not null;

    public Host(MainWindow window, AppData data)
    {
        this.window = window; this.data = data; ui = window.Dispatcher;
        var search = Environment.GetEnvironmentVariable("VCL_DESKTOP_SEARCH") is { Length: > 0 } s ? s.Split('|') : null;
        var list = Environment.GetEnvironmentVariable("VCL_DESKTOP_UPDATES") is { Length: > 0 } f && File.Exists(f) ? f : null;
        var files = Answers is not null && Environment.GetEnvironmentVariable("VCL_DESKTOP_UPDATES_FILES") is { Length: > 0 } w ? w : null;
        service = new StudioService(Path.Combine(Start.Payload, "studio"), pages, Origin);
        desk = new Desk(Start.Program, Start.Payload, data, service, this, Start.Version, new Updates(list, null, files), null, search);
        desk.Link();
        service.Sent += () => ui.BeginInvoke(() => Tell("changed", []));
    }

    // ---- opening ---------------------------------------------------------------------------------------------------------------
    public async Task Open()
    {
        try
        {
            try { WebView = CoreWebView2Environment.GetAvailableBrowserVersionString(); } catch (WebView2RuntimeNotFoundException) { WebView = null; }
            if (WebView is null)
            {
                window.ShowTrouble("webview", "One component of Windows is missing", "VCL shows its pages and the Studio with WebView2, a free component of Microsoft that most computers already have. Install the \"Evergreen Bootstrapper\" from Microsoft's own page, then click \"Try again\". VCL downloads nothing by itself.", "Open Microsoft's page");
                return;
            }
            browser ??= await CoreWebView2Environment.CreateAsync(null, data.Browser, new CoreWebView2EnvironmentOptions { Language = "en-US", IsCustomCrashReportingEnabled = true, AreBrowserExtensionsEnabled = false });
            shell = await Make("/desktop/");
            Navigate(shell, "/desktop/index.html#" + page);
            if (FileToOpen is { } file) { FileToOpen = null; OpenFile(file); }
        }
        catch (Exception e) when (e is System.Runtime.InteropServices.COMException or InvalidOperationException or IOException or UnauthorizedAccessException or ArgumentException)
        {
            data.Log("error: the browser control did not start: " + e);
            window.ShowTrouble("start", "The pages of VCL could not be shown", "The WebView2 component did not start. Restarting Windows often repairs this. What went wrong is written in the log.", "Open the log folder");
        }
    }

    async Task<WebView2> Make(string home)
    {
        var view = new WebView2 { DefaultBackgroundColor = System.Drawing.Color.FromArgb(18, 9, 36), Visibility = Visibility.Hidden, AllowExternalDrop = true };
        window.ViewsArea.Children.Add(view);
        await view.EnsureCoreWebView2Async(browser);
        var c = view.CoreWebView2;
        var s = c.Settings;
        s.AreHostObjectsAllowed = false; s.AreDefaultScriptDialogsEnabled = true; s.IsStatusBarEnabled = false; s.IsBuiltInErrorPageEnabled = false; s.IsZoomControlEnabled = false; s.IsPinchZoomEnabled = false;
        s.IsSwipeNavigationEnabled = false; s.IsGeneralAutofillEnabled = false; s.IsPasswordAutosaveEnabled = false; s.AreBrowserAcceleratorKeysEnabled = false;
#if !DEBUG
        s.AreDevToolsEnabled = false;
#endif
        c.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All, CoreWebView2WebResourceRequestSourceKinds.All);
        c.WebResourceRequested += OnRequest;
        c.NavigationStarting += (_, e) => { if (!Mine(e.Uri, home)) { e.Cancel = true; data.Log("a page asked to go elsewhere: refused"); } };
        c.FrameNavigationStarting += (_, e) => { if (!Mine(e.Uri, "/") && e.Uri != "about:blank") e.Cancel = true; };
        c.NewWindowRequested += (_, e) => e.Handled = true;
        c.LaunchingExternalUriScheme += (_, e) => e.Cancel = true;
        c.PermissionRequested += (_, e) => { e.State = CoreWebView2PermissionState.Deny; e.Handled = true; e.SavesInProfile = false; };
        c.ContextMenuRequested += OnMenu;
        c.DownloadStarting += OnDownload;
        c.ProcessFailed += (_, e) => OnFall(view, e);
        c.ContainsFullScreenElementChanged += (_, _) => { if (view == studio) window.FullScreen(c.ContainsFullScreenElement); };
        c.WebMessageReceived += (_, e) => { if (!Mine(e.Source, home)) return; string text; try { text = e.WebMessageAsJson; } catch (ArgumentException) { return; } if (view == shell) FromShell(text); else FromStudio(text); };
        return view;
    }

    static void Navigate(WebView2 view, string path) => view.CoreWebView2.Navigate(Origin + path);

    /// <summary>The Studio is at "/", the pages of the application under "/desktop/": neither view goes to the other.</summary>
    static bool Mine(string address, string home) => Uri.TryCreate(address, UriKind.Absolute, out var u) && u.GetLeftPart(UriPartial.Authority) == Origin
        && (home == "/" ? !u.AbsolutePath.StartsWith("/desktop/", StringComparison.Ordinal) : u.AbsolutePath.StartsWith(home, StringComparison.Ordinal));

    async void OnRequest(object? sender, CoreWebView2WebResourceRequestedEventArgs e)
    {
        var later = e.GetDeferral();
        try
        {
            StudioResponse a;
            if (!Uri.TryCreate(e.Request.Uri, UriKind.Absolute, out var u) || u.GetLeftPart(UriPartial.Authority) != Origin) a = new(403, "text/plain", []);
            else
            {
                byte[] body = [];
                if (e.Request.Content is { } content)
                {
                    using var m = new MemoryStream();
                    var part = new byte[16384];
                    for (int n; m.Length <= StudioService.MaxBody && (n = content.Read(part, 0, part.Length)) > 0;) m.Write(part, 0, n);
                    body = m.ToArray();
                }
                var h = e.Request.Headers;
                var headers = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);
                foreach (var name in (string[])["Origin", "X-VCL-Studio", "Content-Type"]) headers[name] = h.Contains(name) ? h.GetHeader(name) : null;
                var ask = new StudioRequest(e.Request.Method, u.AbsolutePath + u.Query, name => headers.GetValueOrDefault(name), body);
                a = await Task.Run(() => service.Handle(ask));
            }
            if (gone || browser is null) return;
            var all = string.Join("\r\n", StudioService.Headers.Select(x => $"{x.Name}: {x.Value}").Append("Content-Type: " + a.ContentType));
            e.Response = browser.CreateWebResourceResponse(new MemoryStream(a.Body), a.Status, a.Status switch { 200 => "OK", 400 => "Bad Request", 403 => "Forbidden", 404 => "Not Found", 405 => "Method Not Allowed", 409 => "Conflict", 413 => "Payload Too Large", _ => "Error" }, all);
        }
        catch (Exception x) when (x is System.Runtime.InteropServices.COMException or InvalidOperationException or ObjectDisposedException) { if (!gone) data.Log("error: a request was not answered: " + x.Message); }
        finally { later.Complete(); }
    }

    static void OnMenu(object? sender, CoreWebView2ContextMenuRequestedEventArgs e)
    {
        for (int i = e.MenuItems.Count - 1; i >= 0; i--) if (!Editing.Contains(e.MenuItems[i].Name)) e.MenuItems.RemoveAt(i);
        if (!e.ContextMenuTarget.IsEditable && !e.ContextMenuTarget.HasSelection || e.MenuItems.Count == 0) e.Handled = true;
    }

    /// <summary>What the Studio exports goes where the player says, with Windows' own dialog.</summary>
    void OnDownload(object? sender, CoreWebView2DownloadStartingEventArgs e)
    {
        e.Handled = true;
        if (!e.DownloadOperation.Uri.StartsWith("blob:" + Origin, StringComparison.Ordinal) && !e.DownloadOperation.Uri.StartsWith("data:", StringComparison.Ordinal)) { e.Cancel = true; return; }
        var later = e.GetDeferral();
        ui.BeginInvoke(() =>
        {
            try
            {
                var name = Path.GetFileName(e.ResultFilePath);
                var ext = Path.GetExtension(name).ToLowerInvariant();
                if (SaveFile("Save", name, ext switch { ".vcl" => "Project of VCL Studio (*.vcl)|*.vcl", ".json" => "Project file (*.json)|*.json", ".png" => "Picture (*.png)|*.png", ".svg" => "Picture (*.svg)|*.svg", _ => "All files (*.*)|*.*" }) is { } to) e.ResultFilePath = to; else e.Cancel = true;
            }
            finally { later.Complete(); }
        });
    }

    /// <summary>A part of the browser stopped: the view starts again. The Studio finds its plan as it was last kept.</summary>
    async void OnFall(WebView2 view, CoreWebView2ProcessFailedEventArgs e)
    {
        if (gone) return;
        data.Log($"error: {(view == studio ? "the Studio" : "a page")} stopped: {e.ProcessFailedKind} {e.Reason}");
        if (e.ProcessFailedKind is CoreWebView2ProcessFailedKind.GpuProcessExited or CoreWebView2ProcessFailedKind.UtilityProcessExited or CoreWebView2ProcessFailedKind.RenderProcessUnresponsive) return;       // it recovers by itself
        if (++falls > 6) { window.Show(false); window.ShowTrouble("fall", "VCL stopped several times", "The component that shows the pages keeps stopping. Your projects are safe. Restart VCL; if it goes on, update the driver of your graphics card. What went wrong is written in the log.", "Open the log folder"); return; }
        if (e.ProcessFailedKind != CoreWebView2ProcessFailedKind.BrowserProcessExited) { if (view == studio) studioReady = false; view.Reload(); return; }
        bool was = window.InStudio;
        Close(ref shell); Close(ref studio);
        browser = null; shellReady = studioReady = false;
        await Task.Delay(400);
        await Open();
        if (was) ShowStudio(null, null);
    }
    void Close(ref WebView2? view) { if (view is null) return; window.ViewsArea.Children.Remove(view); view.Dispose(); view = null; }

    // ---- the pages -----------------------------------------------------------------------------------------------------------------
    void FromShell(string text)
    {
        if (Json.Parse(text) is not JObj m || m.Get("call") is not string name) return;
        if (name == "ready")
        {
            shellReady = true;
            window.Ready();
            if (!window.InStudio) shell!.Visibility = Visibility.Visible;
            LookAtGame();
            Tell("page", new JObj { ["name"] = page });
            return;
        }
        if (name == "go") { if (m.Get("args") is JObj a && a.Get("page") is string to && to is "home" or "projects" or "homes" or "backups" or "updates" or "diagnostics" or "settings" or "about" or "requirements") window.Go(to); return; }
        if (name == "drop.settled") return;
        _ = Answer(m.Get("id"), name, m.Get("args") as JObj ?? []);
    }

    async Task Answer(object? id, string name, JObj args)
    {
        bool heavy = name.StartsWith("mod.", StringComparison.Ordinal) || name is "backups.create" or "backups.restore" or "exchange.restore" or "vise.install" or "vise.undo";
        if (heavy) working++;
        try
        {
            // the plan open in the Studio is part of what is kept before anything changes
            var a = await desk.Call(name, args);
            a["id"] = id;
            Post(shell, a);
        }
        finally { if (heavy) { working--; LookAtGame(); } }
    }

    static void Post(WebView2? view, JObj value) { try { view?.CoreWebView2?.PostWebMessageAsJson(Json.Write(value)); } catch (Exception e) when (e is InvalidOperationException or System.Runtime.InteropServices.COMException) { } }

    public void ShowPage(string name)
    {
        page = name;
        if (studio is not null) studio.Visibility = Visibility.Hidden;
        if (shellReady) { shell!.Visibility = Visibility.Visible; Tell("page", new JObj { ["name"] = name }); shell.Focus(); }
    }
    public void SayBusy() => Tell("busy", []);

    int looking;
    public async void LookAtGame()
    {
        if (gone || Interlocked.Exchange(ref looking, 1) == 1) return;
        try
        {
            var g = await Task.Run(() => { var game = desk.Game; if (game is null) return ((bool?)null, false); try { return (GameFolder.FindRunning(game) is not null, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return ((bool?)null, true); } });
            window.Game(g.Item1, g.Item2);
            Tell("game", new JObj { ["running"] = g.Item1, ["set"] = g.Item2 });
        }
        finally { looking = 0; }
    }

    // ---- the Studio -------------------------------------------------------------------------------------------------------------------
    public async void ShowStudio(string? name, string? text)
    {
        if (browser is null) return;
        window.Mark("studio");
        window.Show(true);
        if (shell is not null) shell.Visibility = Visibility.Hidden;
        if (name is not null || text is not null) waiting = (name, text);
        if (studio is null)
        {
            var clock = Stopwatch.StartNew();
            window.StudioState("VCL Studio", "Opening");
            try
            {
                studio = new WebView2();                                     // holds the place while it is made: a second click makes no second one
                studio = await Make("/");
                await studio.CoreWebView2.AddScriptToExecuteOnDocumentCreatedAsync(await File.ReadAllTextAsync(Path.Combine(pages, "studio-adapter.js")));
                studioClock = clock;
                Navigate(studio, "/");
            }
            catch (Exception e) when (e is System.Runtime.InteropServices.COMException or InvalidOperationException or IOException) { data.Log("error: the Studio did not open: " + e); studio = null; window.Go("diagnostics"); }
            return;
        }
        if (!studioReady) return;
        studio.Visibility = Visibility.Visible;
        studio.Focus();
        SendWaiting();
        Post(studio, new JObj { ["do"] = "state" });
    }
    Stopwatch? studioClock;

    void SendWaiting()
    {
        if (waiting is not { } w) return;
        waiting = null;
        Post(studio, w.Text is not null ? new JObj { ["do"] = "import", ["text"] = w.Text } : new JObj { ["do"] = "open", ["name"] = w.Name });
    }

    void FromStudio(string text)
    {
        if (Json.Parse(text) is not JObj m || m.Get("tell") is not string what) return;
        switch (what)
        {
            case "ready":
                studioReady = true;
                if (studioClock is { } t) { data.Log($"the Studio opened in {t.ElapsedMilliseconds} ms"); studioClock = null; }
                if (window.InStudio) { studio!.Visibility = Visibility.Visible; studio.Focus(); }
                SendWaiting();
                break;
            case "state":
                static string Cut(object? v, int most) => v is string s ? s.Length > most ? s[..most] + "..." : s : "";
                window.StudioState(Cut(m.Get("title"), 80), Cut(m.Get("state"), 60));
                break;
            case "keys":
                if (m.Get("keys") is JObj keys) _ = Task.Run(() => { try { library.Save(keys); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { data.Log("error: the library was not copied: " + e.Message); } });
                if (shellReady) Tell("library", []);
                break;
            case "left": leaving?.TrySetResult(m.Get("keys") as JObj); break;
            case "full": window.FullScreen(!window.IsWhole); break;
            case "say": if (m.Get("text") is string { Length: < 600 } said) { window.Go("projects"); Tell("say", new JObj { ["text"] = said }); } break;
        }
    }
    LibraryCopies library => field ??= new LibraryCopies(data.Library);

    /// <summary>Before the window closes: the Studio writes its plan, and a copy of its projects is kept.</summary>
    public async Task LeaveStudio()
    {
        leaving = new(TaskCreationOptions.RunContinuationsAsynchronously);
        Post(studio, new JObj { ["do"] = "leave" });
        var done = await Task.WhenAny(leaving.Task, Task.Delay(Patience));
        if (done != leaving.Task) { data.Log("the Studio did not answer before closing: its last automatic copy is used"); return; }
        if (await leaving.Task is { } keys) try { library.Save(keys); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { data.Log("error: the library was not copied: " + e.Message); }
    }

    /// <summary>A .vcl file that was double-clicked: its text goes to the Studio, which checks it as any other file.</summary>
    public void OpenFile(string file)
    {
        var p = Desk.ReadProject(file);
        if (p.Get("text") is string text) ShowStudio(null, text);
        else { window.Go("projects"); Tell("say", new JObj { ["text"] = p.Get("error") }); }
    }

    // ---- IShell: called from the work of a page, on any thread ---------------------------------------------------------------------------
    /// <summary>For tests/ui.mjs only (VCL_DESKTOP_TEST=1): the dialogs of Windows are answered by the lines of a file, so that none opens.</summary>
    static readonly string? Answers = Environment.GetEnvironmentVariable("VCL_DESKTOP_TEST") == "1" ? Environment.GetEnvironmentVariable("VCL_DESKTOP_TEST_ANSWERS") ?? "" : null;
    static string[] Told() => Answers is { Length: > 0 } && File.Exists(Answers) ? File.ReadAllLines(Answers) : [];
    T OnUi<T>(Func<T> run) => ui.CheckAccess() ? run() : ui.Invoke(run);
    public string? PickFolder(string title, string? start) => Answers is not null ? Told().FirstOrDefault() : OnUi(() =>
    {
        var d = new OpenFolderDialog { Title = title };
        if (start is { Length: > 0 } && Directory.Exists(start)) d.InitialDirectory = start;
        return d.ShowDialog(window) == true ? d.FolderName : null;
    });
    public IReadOnlyList<string> PickFiles(string title, string filter, bool several) => Answers is not null ? Told() : OnUi<IReadOnlyList<string>>(() => { var d = new OpenFileDialog { Title = title, Filter = filter, Multiselect = several }; return d.ShowDialog(window) == true ? d.FileNames : []; });
    public string? SaveFile(string title, string name, string filter) => Answers is not null ? Told().FirstOrDefault() : OnUi(() => { var d = new SaveFileDialog { Title = title, FileName = name, Filter = filter, OverwritePrompt = true, AddExtension = true }; return d.ShowDialog(window) == true ? d.FileName : null; });
    /// <summary>Only folders that <see cref="Desk"/> names, never an address or a file.</summary>
    public void OpenFolder(string path) { if (Answers is null && Directory.Exists(path)) using (Process.Start(new ProcessStartInfo("explorer.exe") { ArgumentList = { path }, UseShellExecute = false })) { } }
    /// <summary>Only the few addresses that <see cref="Desk"/> names.</summary>
    public void OpenPage(string address) { if (Answers is null && address.StartsWith("https://", StringComparison.Ordinal)) using (Process.Start(new ProcessStartInfo(address) { UseShellExecute = true })) { } }
    public void OpenGuide(string file) { if (Answers is null && File.Exists(file) && file.StartsWith(Start.Payload, StringComparison.OrdinalIgnoreCase) && Path.GetExtension(file) == ".html") using (Process.Start(new ProcessStartInfo(file) { UseShellExecute = true })) { } }
    public void Update(UpdatePlan plan)
    {
        if (Busy) throw new InstallException("VCL is still working. Wait for the end, then try again.");
        Start.After = plan;
        ui.BeginInvoke(window.Close);
    }
    public void OpenStudio(string? name, string? text) => ui.BeginInvoke(() => ShowStudio(name, text));
    public void Tell(string name, JObj value) { if (ui.CheckAccess()) Post(shell, new JObj { ["event"] = name, ["value"] = value }); else ui.BeginInvoke(() => Tell(name, value)); }

    public void Dispose()
    {
        if (gone) return;
        gone = true;
        Close(ref shell); Close(ref studio);
    }
}
