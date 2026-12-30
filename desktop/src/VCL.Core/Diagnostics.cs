// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

public enum Health { Good, Note, Bad }
/// <summary>One line of the diagnostics: what, how it is, in words, and what to do.</summary>
public sealed record Finding(string Id, string Name, Health State, string Text, string Help = "");

public static partial class Diagnostics
{
    /// <summary>Looks and changes nothing.</summary>
    public static List<Finding> Run(string program, string payload, AppData data, string? game, string? webView, Func<IReadOnlyList<RunningProgram>>? programs = null)
    {
        var all = new List<Finding>();
        void Add(string id, string name, Health h, string text, string help = "") => all.Add(new(id, name, h, text, help));
        Add("windows", "Windows", Environment.OSVersion.Version.Build >= 17763 ? Health.Good : Health.Bad, $"{(Environment.OSVersion.Version.Build >= 22000 ? "Windows 11" : "Windows 10")} (build {Environment.OSVersion.Version.Build}, {RuntimeInformation.OSArchitecture})");
        Add("webview", "WebView2", webView is null ? Health.Bad : Health.Good, webView is null ? "The component of Microsoft that shows the Studio is not installed." : "Version " + webView, webView is null ? "Install the \"WebView2 Runtime\" from Microsoft's own page, then start VCL again." : "");
        var wrong = Payload(program, payload);
        Add("files", "Files of VCL Desktop", wrong.Count == 0 ? Health.Good : Health.Bad, wrong.Count == 0 ? "Complete, as published" : $"{wrong.Count} missing or changed, the first one is {wrong[0]}", wrong.Count == 0 ? "" : "Install VCL Desktop again: your projects stay.");
        try
        {
            var probe = Path.Combine(data.Root, "write-test.tmp"); File.WriteAllText(probe, "x"); File.Delete(probe);
            var free = new DriveInfo(Path.GetPathRoot(data.Root)!).AvailableFreeSpace;
            Add("storage", "Storage", free > 500L << 20 ? Health.Good : Health.Note, FormattableString.Invariant($"Writable, {free / 1073741824.0:0.#} GB free"), free > 500L << 20 ? "" : "Make some room: copies need it.");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Add("storage", "Storage", Health.Bad, "The folder of VCL Desktop cannot be written: " + Files.Why(e), "Check that you may write in this folder, and that the disk is not full."); }
        if (string.IsNullOrEmpty(game)) { Add("game", "Game", Health.Note, "No game folder is set. The Studio works without it.", "Choose the game folder in Settings to install VCL and to send your homes to the game."); return all; }
        bool bare = !GameFolder.HasVise(game) && data.Text("game.runner") is { Length: > 0 } runner && File.Exists(Path.Combine(game, runner));       // the game is there, VISE is not yet
        if (!bare && GameFolder.Find(game) is { Path: null } f) { Add("game", "Game", Health.Bad, f.Why!, "Choose the folder again in Settings."); return all; }
        try { var busy = GameFolder.FindRunning(game, programs); Add("game", "Game", Health.Good, busy is null ? "Found, closed" : "Found, running", busy is null ? "" : "Close the game to install, restore or send a project."); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Add("game", "Game", Health.Note, "Found, but VCL could not tell whether it is running."); }
        var (fit, text) = GameFolder.JudgeVise(game);
        Add("vise", "VISE", fit switch { GameFolder.ViseFit.Fine => Health.Good, GameFolder.ViseFit.NotTried or GameFolder.ViseFit.Unknown => Health.Note, _ => Health.Bad }, text, fit is GameFolder.ViseFit.TooOld or GameFolder.ViseFit.Missing ? "VCL can put the official VISE there when you ask." : "");
        if (fit is not (GameFolder.ViseFit.Missing or GameFolder.ViseFit.TooOld))
        {
            var m = new ViseMemory(game, null, programs).Check();
            bool ran = ViseMemory.RanOut(game), most = m.Bytes >= ViseMemory.Most;
            Add("memory", "Memory for mods", ran && !most ? Health.Bad : m.Cannot is not null || ran || m.Bytes < ViseMemory.Usual ? Health.Note : Health.Good,
                $"VISE lets each script use {m.Bytes >> 20} MB" + (ran ? ". The last time the game ran, a script asked for more and was stopped" : ""),
                m.Cannot ?? (ran && !most ? "Give mods more memory from here, then start the game again." : ran ? "If it was before you changed the setting, start the game again. If not, tell the author of the mod." : m.Bytes < ViseMemory.Usual ? "VCL needs the usual 16 MB." : ""));
        }
        var c = new ModInstaller(game, null, programs).Check();
        bool held = c.State == ModState.Installed && c.Unread.Count > 0;
        Add("mod", "VCL in the game", held ? Health.Note : c.State switch { ModState.Installed => Health.Good, ModState.NotInstalled or ModState.ByHand => Health.Note, _ => Health.Bad }, c.State switch
        {
            ModState.Installed when held => $"Version {c.Version}: another program uses {c.Unread[0]}" + (c.Unread.Count > 1 ? $" and {c.Unread.Count - 1} more" : "") + ", so not every file could be checked",
            ModState.Installed => $"Version {c.Version}, {c.Files} files, all as installed",
            ModState.NotInstalled => "Not installed",
            ModState.ByHand => "Files of VCL are there, but no installer put them",
            ModState.HalfWay => "An installation was stopped half way: VCL is switched off",
            _ => $"Version {c.Version}: {c.Missing.Count} missing, {c.Changed.Count} changed ({c.Missing.Concat(c.Changed).First()})",
        }, c.State is ModState.Damaged or ModState.HalfWay or ModState.ByHand ? "Repair the installation." : held ? "Close the programs that use the folder of the game, then check again." : "");
        var storage = GameFolder.Storage(game);
        if (!File.Exists(storage)) Add("link", "Link with the game", Health.Note, "The game has written nothing for VCL yet", "Start the game once with VCL, then close it.");
        else
        {
            var bytes = new FileInfo(storage).Length;
            bool read = GameFolder.ReadObject(storage) is not null;
            var copy = read ? null : DataBackups.ExchangeCopies(game).FirstOrDefault(x => x.Readable).Name;
            Add("link", "Link with the game", !read ? Health.Bad : bytes > GameLink.Cap * 9 / 10 ? Health.Note : Health.Good, read ? $"vcl.json is fine, {Files.Size(bytes)} of {Files.Size(GameLink.Cap)}" : "vcl.json is damaged",
                !read ? copy is null ? "Put back a copy from the Backups page." : "The Backups page has copies that can replace it." : bytes > GameLink.Cap * 9 / 10 ? "Import in the game the plans that wait there: the file is almost full." : "");
        }
        return all;
    }

    [GeneratedRegex(@"\A([0-9A-F]{64})  (.+)\z")] private static partial Regex Line();
    /// <summary>The files delivered with the program against the list made when it was built (files.sha256).</summary>
    public static List<string> Payload(string program, string payload)
    {
        var list = Path.Combine(program, "files.sha256");
        if (!File.Exists(list)) return Directory.Exists(payload) && File.Exists(Path.Combine(payload, "studio", "index.html")) ? ["files.sha256"] : ["studio"];
        var wrong = new List<string>();
        foreach (var l in File.ReadLines(list))
            if (Line().Match(l) is { Success: true } m && Path.Combine(program, m.Groups[2].Value.Replace('/', '\\')) is var f && (!File.Exists(f) || Files.Hash(f) != m.Groups[1].Value)) wrong.Add(m.Groups[2].Value);
        return wrong;
    }

    /// <summary>The last lines of a log that speak of an error; in VISE's log, only those that name VCL.</summary>
    public static List<string> RecentErrors(string log, bool onlyVcl, int most = 12)
    {
        try
        {
            return GameFolder.Lines(log).Where(l => (l.Contains("error", StringComparison.OrdinalIgnoreCase) || l.Contains("stopped", StringComparison.OrdinalIgnoreCase)) && (!onlyVcl || l.Contains("vcl", StringComparison.OrdinalIgnoreCase)))
                .TakeLast(most).Select(l => l.Length > 300 ? l[..300] + "..." : l).ToList();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return []; }
    }

    // ---- the report for support ------------------------------------------------------------------------------------------
    [GeneratedRegex("""(?:[A-Za-z]:[\\/]|\\\\)[^\s"'|<>*?]*(?: [^\s"'|<>*?:]*[\\/][^\s"'|<>*?]*)*""")] private static partial Regex AnyPath();
    [GeneratedRegex(@"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")] private static partial Regex Mail();
    [GeneratedRegex(@"\b(?:\d{1,3}\.){3}\d{1,3}\b(?!\.)")] private static partial Regex Address();

    /// <summary>Takes out folders, the names of the user and of the computer, e-mail and network addresses. File names stay.</summary>
    public static string Anonymous(string text, params string?[] folders)
    {
        foreach (var f in folders.Where(f => f is { Length: > 3 }).OrderByDescending(f => f!.Length)) text = text.Replace(f!, "<folder>", StringComparison.OrdinalIgnoreCase);
        text = AnyPath().Replace(text, m => "<folder>\\" + m.Value[(m.Value.LastIndexOfAny(['\\', '/']) + 1)..]);
        text = Mail().Replace(text, "<e-mail>");
        text = Address().Replace(text, "<address>");
        foreach (var name in (string[])[Environment.UserName, Environment.MachineName, Environment.UserDomainName])
            if (name.Length > 2) text = Regex.Replace(text, @"(?<![A-Za-z0-9])" + Regex.Escape(name) + "(?![A-Za-z0-9])", "<name>", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        return text;
    }

    public static string Report(string version, IEnumerable<Finding> findings, AppData data, string? game)
    {
        var b = new StringBuilder($"VCL Desktop {version}: report for support\r\nMade on this computer when you asked for it. Nothing was sent. Folders and names were taken out: read it before you share it.\r\n\r\n");
        foreach (var f in findings) b.Append($"[{f.State switch { Health.Good => "ok", Health.Note => "note", _ => "PROBLEM" }}] {f.Name}: {f.Text}\r\n");
        void Part(string title, IEnumerable<string> lines) { b.Append("\r\n").Append(title).Append("\r\n"); int n = 0; foreach (var l in lines) { b.Append("  ").Append(l).Append("\r\n"); n++; } if (n == 0) b.Append("  none\r\n"); }
        if (game is not null)
        {
            try { Part("Scripts of the game (names only)", Directory.EnumerateFiles(GameFolder.Scripts(game), "*.lua*").Select(f => Path.GetFileName(f)!).Order(StringComparer.OrdinalIgnoreCase).Take(100)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            Part("Errors that name VCL in the log of VISE", RecentErrors(Path.Combine(game, "vise.log"), true));
        }
        Part("Errors of VCL Desktop", RecentErrors(data.LogFile, false));
        return Anonymous(b.ToString(), game, data.Root, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
    }
}
