// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;

namespace Vcl.Core;

/// <summary>What only the window can do for the pages: Windows' own dialogs, the folders, the Studio.</summary>
public interface IShell
{
    string? PickFolder(string title, string? start);
    IReadOnlyList<string> PickFiles(string title, string filter, bool several);
    string? SaveFile(string title, string name, string filter);
    void OpenFolder(string path);
    /// <summary>One of the pages of the project, in the browser of the player.</summary>
    void OpenPage(string address);
    /// <summary>The player's guide, a page of the program's own folder, in the browser of the player.</summary>
    void OpenGuide(string file);
    /// <summary>Shows the Studio; "name" opens a project of the library, "text" a project file, neither the last one.</summary>
    void OpenStudio(string? name, string? text);
    void Tell(string name, JObj value);
    /// <summary>Closes the window, then starts the new version. Refused while a work goes on.</summary>
    void Update(UpdatePlan plan);
    string? WebView { get; }
}

/// <summary>
/// The calls that the pages of the application may make, and nothing else: each has a name, checks what it is given, and never runs
/// a program or reads a path that came from a page. It works without a window, so that it can be tested.
/// </summary>
public sealed class Desk(string program, string payload, AppData data, StudioService studio, IShell shell, string version, Updates updates, Func<IReadOnlyList<RunningProgram>>? programs = null, IEnumerable<string>? search = null, ViseSource? viseSource = null)
{
    /// <summary>The texts of the credits page: the files that come with the program, by name.</summary>
    public static readonly IReadOnlyDictionary<string, string> Texts = new Dictionary<string, string>
    {
        ["CREDITS.md"] = "CREDITS.md", ["THIRD-PARTY-NOTICES.md"] = "THIRD-PARTY-NOTICES.md", ["DEPENDENCIES.md"] = "DEPENDENCIES.md", ["AUTHORS.md"] = "AUTHORS.md", ["DISCLAIMER.md"] = "DISCLAIMER.md", ["TRADEMARKS.md"] = "TRADEMARKS.md",
        ["PRIVACY.md"] = "PRIVACY.md", ["VCL-DESKTOP-DEPENDENCIES.md"] = "VCL-DESKTOP-DEPENDENCIES.md", ["LICENSE"] = "LICENSE", ["LICENSE-EXCEPTION.txt"] = "LICENSE-EXCEPTION.txt", ["LICENSES/MIT.txt"] = "texts/MIT.txt", ["LICENSES/CC-BY-4.0.txt"] = "texts/CC-BY-4.0.txt", ["LICENSES/CC0-1.0.txt"] = "texts/CC0-1.0.txt",
        ["three.js"] = "third-party/three.js-LICENSE.txt", ["dotnet"] = "third-party/dotnet-runtime-LICENSE.txt", ["dotnet-notices"] = "third-party/dotnet-runtime-THIRD-PARTY-NOTICES.txt", ["dotnet-library"] = "third-party/dotnet-library-LICENSE.txt",
        ["wpf"] = "third-party/dotnet-windowsdesktop-LICENSE.txt", ["webview"] = "third-party/WebView2-LICENSE.txt", ["webview-notices"] = "third-party/WebView2-NOTICE.txt", ["inno"] = "third-party/InnoSetup-LICENSE.txt",
        ["vise"] = "third-party/VISE-LICENSES.txt",
    };
    readonly DataBackups backups = new(Path.Combine(data.Backups, "Game"), data.Log);
    readonly LibraryCopies library = new(data.Library);
    readonly SemaphoreSlim one = new(1, 1);
    List<Release>? releases = Remembered(data, updates, version);
    /// <summary>The list was read from the disk: good enough to tell what is new, never to choose or to judge a file.</summary>
    bool remembered = true;
    string Mod => Path.Combine(payload, "mod");
    public DataBackups GameBackups => backups;

    /// <summary>The folder of the game when it is set and still there.</summary>
    public string? Game => data.Text("game") is { Length: > 0 } g && (GameFolder.HasVise(g) || (data.Text("game.runner") is { Length: > 0 } r && File.Exists(Path.Combine(g, r)))) ? g : null;
    public string Packaged => File.ReadLines(Path.Combine(Mod, "VERSION")).First().Trim();
    ModInstaller Installer(string game) => new(game, data.Log, programs);
    string Need() => Game ?? throw new InstallException("Choose the folder of the game first.");
    SavesFolder? Saves(bool must = false)
    {
        if (data.Text("saves") is not { Length: > 0 } said) return must ? throw new InstallException("Say first where the folder of your story saves is.") : null;
        var (saves, why) = ModInstaller.ReadSaves(said, Game);
        return saves ?? throw new InstallException("The folder of the story saves cannot be used: " + why);
    }

    /// <summary>Tells the service of the Studio where the exchange file is.</summary>
    public void Link() { studio.Storage = Game is { } g ? GameFolder.Storage(g) : ""; studio.Kept = data.Sent; }

    static string Str(JObj a, string key, int most = 400) => a.Get(key) is string { Length: > 0 } s && s.Length <= most ? s : throw new ArgumentException(key);
    static JObj Ok() => [];

    /// <summary>One call of a page. A refusal is an answer, never a crash: { ok, value } or { ok: false, error }.</summary>
    public async Task<JObj> Call(string name, JObj args)
    {
        try
        {
            bool alone = !name.StartsWith("window.", StringComparison.Ordinal) && name is not ("studio.open" or "state" or "updates.start" or "updates.cancel" or "vise.cancel");
            if (alone) await one.WaitAsync();
            try { return new JObj { ["ok"] = true, ["value"] = await Task.Run(() => Do(name, args)) }; } finally { if (alone) one.Release(); }
        }
        catch (InstallException e) { data.Log($"{name} refused: {e.Message}"); return new JObj { ["ok"] = false, ["error"] = e.Message }; }
        catch (ArgumentException e) { data.Log($"{name}: bad call ({e.Message})"); return new JObj { ["ok"] = false, ["error"] = "This action is not known." }; }
        catch (Exception e) { data.Log($"{name} error: {e.GetType().Name}: {e.Message}"); return new JObj { ["ok"] = false, ["error"] = Plain(name, e) }; }
    }

    /// <summary>An error that nobody foresaw, said without a guess: vcl.json is only blamed when it is the one.</summary>
    static string Plain(string name, Exception e) => e switch
    {
        LinkException or JsonException => StudioService.PlainError(e),
        IOException or UnauthorizedAccessException => Files.Why(e) + (name.StartsWith("mod.", StringComparison.Ordinal) || name.StartsWith("vise.", StringComparison.Ordinal) || name.StartsWith("memory.", StringComparison.Ordinal)
            ? " Close the game and the programs that use its folder, then try again." : " Try again."),
        _ => "Something went wrong that VCL did not expect. Close VCL, start it again, then try once more. Diagnostics can save a report for help.",
    };

    async Task<object?> Do(string name, JObj a)
    {
        switch (name)
        {
            case "state": return State();
            // ---- the game ----
            case "game.find": return new JArr(GameFolder.Candidates(search));
            case "game.launchers": return new JArr(GameFolder.Candidates(search, fits: d => !GameFolder.HasVise(d) && Launchers.Judge(d, false).Fit == LauncherFit.Known));
            case "game.pick": return shell.PickFolder("Choose the folder of the game (the one of the program you start)", data.Text("game")) is { } picked ? UseGame(picked) : null;
            case "game.use": return UseGame(Str(a, "path"), a.Get("sure") is true);
            case "game.forget": data.Set("game", null); data.Set("game.runner", null); Link(); return State();
            // ---- VISE ----
            case "vise.state": return ViseInfo();
            case "vise.latest": newestVise = await vise.Newest(); return ViseInfo();
            case "vise.install": return await InstallVise(a.Get("down") is true);
            case "vise.cancel": viseStop?.Cancel(); return Ok();
            case "vise.undo":
            {
                try { return Report(Vise(Need()).PutBack(data.Vise, ViseProgress())); } finally { Link(); Clean(data.Vise); }
            }
            case "memory.state": return Memory(MemoryOf(Need()).Check());
            case "memory.give": return Memory(MemoryOf(Need()).Give());
            case "memory.back": return Memory(MemoryOf(Need()).TakeBack());
            case "saves.pick":
                if (shell.PickFolder("Choose the folder of your story saves", data.Text("saves")) is not { } s) return null;
                var (saves, why) = ModInstaller.ReadSaves(s, Game);
                if (saves is null) throw new InstallException(why!);
                data.Set("saves", saves.Path);
                return State();
            case "saves.forget": data.Set("saves", null); return State();
            // ---- the mod ----
            case "mod.check": return ModState();
            case "mod.install": return Install();
            case "mod.restore": { var g = Need(); Keep(g, "before-restore"); return Report(Installer(g).Restore(a.Get("name") as string, Progress())); }
            case "mod.remove":
            {
                var g = Need();
                var (copied, left) = Installer(g).Uninstall(Mod, a.Get("saves") is true ? Saves(true) : null, Progress());
                return new JObj { ["copied"] = copied, ["left"] = new JArr(left) };
            }
            // ---- copies ----
            case "backups.list": return BackupsList();
            case "backups.create": return Card(backups.Create(Need(), Saves(), "manual"));
            case "backups.verify": return new JArr(backups.Verify(Str(a, "id")));
            case "backups.restore":
            {
                var g = Need();
                bool withSaves = a.Get("saves") is true;
                var safety = backups.Restore(Str(a, "id"), g, withSaves ? Saves(true) : null, a.Get("data") is true, withSaves, programs);
                return new JObj { ["safety"] = safety?.Id };
            }
            case "backups.delete": backups.Delete(Str(a, "id")); return Ok();
            case "backups.export":
            {
                var id = Str(a, "id");
                if (backups.Read(id) is null) throw new InstallException("There is no such copy.");
                if (shell.SaveFile("Export this copy", $"VCL-backup-{id}.zip", "ZIP archive (*.zip)|*.zip") is not { } to) return null;
                backups.Export(id, to);
                return Ok();
            }
            case "exchange.restore": return new JObj { ["safety"] = backups.RestoreExchange(Need(), Str(a, "name"), programs)?.Id };
            case "library.save": return a.Get("keys") is JObj keys && library.Save(keys);
            case "library.read": return library.Read(Str(a, "name")) ?? throw new InstallException("This copy cannot be read.");
            // ---- homes ----
            case "homes": return Homes();
            // ---- projects: files the player chooses ----
            case "file.open":
            {
                var o = new JArr();
                foreach (var f in shell.PickFiles("Import projects", "Projects of VCL Studio (*.vcl;*.json)|*.vcl;*.json", true)) o.Add(ReadProject(f));
                return o;
            }
            case "file.save":
            {
                var text = Str(a, "text", 4 << 20);
                if (shell.SaveFile("Export the project", SafeName(Str(a, "name")), "Project of VCL Studio (*.vcl)|*.vcl|Project file (*.json)|*.json") is not { } to) return null;
                Files.WriteWhole(to, Encoding.UTF8.GetBytes(text));
                return Ok();
            }
            // ---- updates ----
            case "updates.check":
                await Look();
                return UpdateState();
            case "updates.state": return UpdateState();
            case "updates.start": return await PrepareUpdate();
            case "updates.cancel": cancel?.Cancel(); return Ok();
            case "updates.apply":
            {
                if (prepared is not { } p) throw new InstallException("The new version is not ready. Start the update again.");
                if (p.Plan.Game is { } g && GameFolder.FindRunning(g, programs) is { } busy) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
                if (Files.Hash(p.Plan.File) != p.Hash) { prepared = null; throw new InstallException("The file of the new version changed after it was checked. It is not used. Start the update again."); }
                data.Set("updates.failed", null);
                data.Set("updates.pending", p.Plan.Version);
                try { shell.Update(p.Plan); } catch (InstallException) { data.Set("updates.pending", null); throw; }
                data.Log($"update to {p.Plan.Version}: the window closes");
                return Ok();
            }
            case "updates.result": return UpdateResult();
            case "updates.verify":
            {
                if (releases is null || remembered) throw new InstallException("Check for updates first: the list of what was published is needed to compare.");
                if (shell.PickFiles("Choose the file you downloaded", "All files (*.*)|*.*", false).FirstOrDefault() is not { } file) return null;
                var (from, hash, named) = Updates.Verify(file, releases);
                return new JObj { ["file"] = Path.GetFileName(file), ["hash"] = hash, ["release"] = from?.Version, ["named"] = named };
            }
            // ---- diagnostics ----
            case "diagnostics.run": return new JArr(Findings().Select(f => new JObj { ["id"] = f.Id, ["name"] = f.Name, ["state"] = f.State.ToString().ToLowerInvariant(), ["text"] = f.Text, ["help"] = f.Help }));
            case "report.preview": return Diagnostics.Report(version, Findings(), data, Game);
            case "report.save":
            {
                if (shell.SaveFile("Save the report", "VCL-support-report.txt", "Text (*.txt)|*.txt") is not { } to) return null;
                Files.WriteWhole(to, Encoding.UTF8.GetBytes(Diagnostics.Report(version, Findings(), data, Game)));
                return Ok();
            }
            // ---- the rest ----
            case "settings.set": return Set(Str(a, "key"), a.Get("value"));
            case "folder.open":
                shell.OpenFolder(Str(a, "which") switch { "game" => Need(), "backups" => Made(data.Backups), "logs" => Made(data.Logs), "data" => data.Root, "licences" => Path.Combine(payload, "licences"), var w => throw new ArgumentException(w) });
                return Ok();
            case "page.open":
                shell.OpenPage(Links.Find(Str(a, "which")) ?? throw new ArgumentException("which"));
                return Ok();
            case "guide.open": shell.OpenGuide(Path.Combine(payload, "guide", "PLAYER-GUIDE.html")); return Ok();
            case "text.read": return File.ReadAllText(Path.Combine(payload, "licences", Texts.TryGetValue(Str(a, "name"), out var t0) ? t0 : throw new ArgumentException("name")));
            case "links": return new JArr(Links.All.Values);
            case "requirements":
                return new JArr(Requirement.Look(data.Text("game"), shell.WebView, search, data.Text("game.runner")).Select(r => new JObj { ["id"] = r.Id, ["name"] = r.Name, ["what"] = r.What, ["state"] = r.State, ["text"] = r.Text, ["link"] = r.Link, ["linkText"] = r.LinkText }));
            case "studio.open":
                shell.OpenStudio(a.Get("name") is string { Length: <= 200 } n ? n : null, a.Get("text") is string { Length: <= 4 << 20 } t ? t : null);
                return Ok();
            default: throw new ArgumentException(name);
        }
    }

    static string Made(string folder) { Directory.CreateDirectory(folder); return folder; }
    static string SafeName(string name)
    {
        var s = new string(name.Select(c => c < ' ' || Path.GetInvalidFileNameChars().Contains(c) ? '-' : c).ToArray()).Trim(' ', '.');
        return s.Length == 0 ? "project.vcl" : s.Length > 100 ? s[..100] : s;
    }

    /// <summary>A project file that the player chose or double-clicked: its name and its text, never more than 2 MB.</summary>
    public static JObj ReadProject(string file)
    {
        var o = new JObj { ["file"] = Path.GetFileName(file) };
        if (Path.GetExtension(file).ToLowerInvariant() is not (".vcl" or ".json")) return o.With("error", "This is not a project of the Studio (.vcl or .json).");
        try
        {
            if (new FileInfo(file).Length > 2 << 20) return o.With("error", "This file is too big to be a project.");
            return o.With("text", File.ReadAllText(file, Encoding.UTF8));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return o.With("error", "This file could not be read."); }
    }

    /// <summary>A folder with VISE, or one where VISE can be put. When VCL is not sure, it asks the player: { unsure } and nothing is kept.</summary>
    object? UseGame(string said, bool sure = false)
    {
        var (path, why) = GameFolder.Find(said);
        string? runner = null;
        if (path is null)
        {
            if (GameFolder.Folder(said) is not { } folder) throw new InstallException(why!);
            var l = Launchers.Judge(folder);
            // what Find says is better when it knows where VISE is, or that this is another folder of ours
            if (l.Fit == LauncherFit.Refused) throw new InstallException(l.Text);
            if (l.Fit == LauncherFit.Nothing) throw new InstallException(l.Text.StartsWith("VISE was not found", StringComparison.Ordinal) ? why! : l.Text);
            if (l.Fit == LauncherFit.Unsure && !sure) return new JObj { ["unsure"] = new JObj { ["path"] = folder, ["program"] = l.Program, ["text"] = l.Text } };
            (path, runner) = (folder, l.Program);
        }
        data.Set("game.runner", runner);
        data.Set("game", path);
        Link();
        data.Log("game folder set");
        return State();
    }

    IProgress<InstallStep> Progress() => new Direct(s => shell.Tell("progress", new JObj { ["part"] = s.Part, ["text"] = s.Text }));
    sealed class Direct(Action<InstallStep> to) : IProgress<InstallStep> { public void Report(InstallStep value) => to(value); }

    /// <summary>What the player has is copied before the files of the mod change. When there is nothing to copy, there is nothing to keep.</summary>
    void Keep(string game, string reason)
    {
        if (GameFolder.FindRunning(game, programs) is { } busy) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
        var saves = data.Text("saves").Length > 0 ? ModInstaller.ReadSaves(data.Text("saves"), game).Saves : null;
        if (File.Exists(GameFolder.Storage(game)) || saves is not null) backups.Create(game, saves, reason, data.Number("backups.keep", 10, 1, 100));
    }

    JObj Install()
    {
        var g = Need();
        var c = Installer(g).Check();
        if (c.State != Core.ModState.NotInstalled) Keep(g, c.State == Core.ModState.Installed && c.Version != Packaged ? "before-update" : "before-repair");
        return Report(Installer(g).Install(Mod, Progress()));
    }

    // ---- VISE, by letilav0: the official release, copied into the game on a click ----
    readonly ViseSource vise = viseSource ?? new();
    CancellationTokenSource? viseStop;
    string? newestVise;
    ViseInstaller Vise(string game) => new(game, vise, data.Log, programs);
    IProgress<InstallStep> ViseProgress() => new Direct(s => shell.Tell("vise", new JObj { ["part"] = s.Part, ["text"] = s.Text }));
    ViseMemory MemoryOf(string game) => new(game, data.Log, programs);
    static JObj Memory(MemoryCheck c) => new() { ["mb"] = c.Bytes >> 20, ["usual"] = ViseMemory.Usual >> 20, ["most"] = ViseMemory.Most >> 20, ["full"] = c.Bytes >= ViseMemory.Most, ["ours"] = c.Ours, ["cannot"] = c.Cannot, ["copy"] = ViseMemory.Copy };
    void Clean(string folder) { try { if (Directory.Exists(folder)) Directory.Delete(folder, true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { data.Log("not deleted: " + e.Message); } }
    static JObj Report(ViseReport r) => new() { ["version"] = r.Version, ["written"] = (long)r.Written, ["backup"] = r.Backup, ["notes"] = new JArr(r.Notes) };

    JObj ViseInfo()
    {
        var o = new JObj { ["offer"] = vise.Offer.Version, ["size"] = Files.Size(vise.Offer.Size), ["placed"] = Files.Size(vise.Offer.Placed), ["tried"] = vise.Offer.Tried, ["sha256"] = vise.Offer.Sha256, ["address"] = vise.Offer.Address, ["newest"] = newestVise, ["newer"] = newestVise is { } n && Updates.Compare(n, vise.Offer.Version) > 0 };
        if (Game is not { } g) return o.With("state", "nogame");
        var c = Vise(g).Check();
        o["state"] = c.State.ToString().ToLowerInvariant(); o["version"] = c.Version; o["path"] = g; o["lost"] = new JArr(c.Lost); o["others"] = new JArr(c.Others);
        o["can"] = c.State switch { ViseState.Missing => "install", ViseState.Older => "update", ViseState.Broken => "repair", ViseState.HalfWay => "finish", ViseState.Newer => "down", ViseState.Same when c.Ours => "again", _ => null };
        o["undo"] = c.State == ViseState.HalfWay ? "cut" : !c.Ours ? null : c.Before is null ? "remove" : "back";
        o["before"] = c.Before;
        o["vcl"] = Installer(g).Check().State != Core.ModState.NotInstalled;
        return o;
    }

    async Task<JObj> InstallVise(bool down)
    {
        var g = Need();
        var at = Vise(g);
        at.Refuse(down);
        using var stop = viseStop = new CancellationTokenSource();
        var folder = data.Vise;
        try
        {
            Clean(folder);
            Directory.CreateDirectory(folder);
            if (new DriveInfo(Path.GetPathRoot(folder)!).AvailableFreeSpace < vise.Offer.Size * 5) throw new InstallException($"There is not enough room on the disk of VCL Desktop: about {Files.Size(vise.Offer.Size * 5)} are needed for a moment. Nothing was changed.");
            void Say(double part, string text, bool cut) => shell.Tell("vise", new JObj { ["part"] = part, ["text"] = text, ["cut"] = cut });
            Say(0, "Downloading from the page of VISE on GitHub", true);
            long last = 0;
            var file = await vise.Download(folder, new Now<(long Done, long All)>(p =>
            {
                if (p.Done != p.All && Environment.TickCount64 - last < 120) return;
                last = Environment.TickCount64;
                Say(0.6 * p.Done / p.All, $"Downloading: {Files.Size(p.Done)} of {Files.Size(p.All)}", true);
            }), stop.Token);
            viseStop = null;                                                                            // from here on it goes to its end, or back
            Say(0.62, "Checking every file", false);
            var bundle = vise.Unpack(file, folder);
            if (at.Check().State is ViseState.Older or ViseState.Newer) Keep(g, "before-vise");
            var r = at.Install(bundle, folder, new Direct(s => Say(0.65 + 0.35 * s.Part, s.Text, false)), down);
            data.Log($"VISE {r.Version} installed in the game");
            return Report(r);
        }
        finally { viseStop = null; Clean(folder); Link(); }
    }

    static JObj Report(InstallReport r) => new() { ["version"] = r.Version, ["files"] = (long)r.Files, ["written"] = (long)r.Written, ["backup"] = r.Backup, ["notes"] = new JArr(r.Notes) };

    JObj ModState()
    {
        if (Game is not { } g) return new JObj { ["state"] = "nogame" };
        var c = Installer(g).Check();
        return new JObj { ["state"] = c.State.ToString().ToLowerInvariant(), ["version"] = c.Version, ["files"] = (long)c.Files, ["wrong"] = new JArr(c.Missing.Concat(c.Changed).Take(20)), ["packaged"] = Packaged,
            ["newer"] = c.Version.Length > 0 && Updates.Compare(c.Version, Packaged) > 0, ["update"] = c.Version.Length > 0 && Updates.Compare(c.Version, Packaged) < 0 };
    }

    public JObj State()
    {
        var said = data.Text("game");
        var g = Game;
        bool? running = null;
        if (g is not null) try { running = GameFolder.FindRunning(g, programs) is not null; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        JObj? game = null;
        if (g is not null)
        {
            var (fit, text) = GameFolder.JudgeVise(g);
            game = new JObj { ["path"] = g, ["vise"] = text, ["viseState"] = fit.ToString().ToLowerInvariant(), ["running"] = running, ["linked"] = File.Exists(GameFolder.Storage(g)),
                ["viseBad"] = fit is GameFolder.ViseFit.TooOld or GameFolder.ViseFit.Missing, ["viseCut"] = File.Exists(Path.Combine(g, ViseInstaller.Journal)), ["noGarages"] = fit == GameFolder.ViseFit.Fine && GameFolder.NoGarages(g),
                ["viseUpdate"] = fit is not (GameFolder.ViseFit.Missing or GameFolder.ViseFit.Unknown) && GameFolder.ViseVersion(g) is { } v && v < Version.Parse(vise.Offer.Version) ? vise.Offer.Version : null,
                ["viseDown"] = GameFolder.ViseVersion(g) is { } w && new Version(w.Major, w.Minor, Math.Max(0, w.Build)) > Version.Parse(vise.Offer.Version) ? vise.Offer.Version : null };
        }
        return new JObj
        {
            ["version"] = version, ["packaged"] = Packaged, ["webview"] = shell.WebView, ["game"] = game, ["lost"] = g is null && said.Length > 0 ? said : null, ["mod"] = ModState(), ["saves"] = data.Text("saves") is { Length: > 0 } sv ? sv : null,
            ["backup"] = backups.List().FirstOrDefault() is { } b ? Card(b) : null, ["ready"] = data.Flag("welcome.done"), ["updates"] = UpdateState(), ["portable"] = File.Exists(Path.Combine(program, "portable.txt")),
            ["settings"] = new JObj { ["updates.auto"] = data.Flag("updates.auto"), ["updates.asked"] = data.Flag("updates.asked"), ["updates.channel"] = Channel, ["backups.keep"] = (long)data.Number("backups.keep", 10, 1, 100), ["motion.calm"] = data.Flag("motion.calm"), ["projects.view"] = data.Text("projects.view", "grid") },
        };
    }
    // ---- the new version ----
    (UpdatePlan Plan, string Hash)? prepared;
    CancellationTokenSource? cancel;
    int preparing;

    async Task Look(CancellationToken stop = default)
    {
        releases = await updates.Check(stop, came =>
        {
            try { Files.WriteWhole(data.Releases, came); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { data.Log("the list of the releases was not kept: " + e.Message); }
        });
        remembered = false;
        data.Set("updates.last", DateTime.Now.ToString("yyyy-MM-dd HH:mm", System.Globalization.CultureInfo.InvariantCulture));
    }

    /// <summary>The last list, so that a new version is still told when VCL is opened again. Without a newer version, it says something for a day only.</summary>
    static List<Release>? Remembered(AppData data, Updates updates, string version)
    {
        if (updates.Test) return null;
        try
        {
            if (new FileInfo(data.Releases) is not { Exists: true, Length: < 4 << 20 }) return null;
            var all = Updates.Read(File.ReadAllBytes(data.Releases));
            bool recent = DateTime.TryParse(data.Text("updates.last"), System.Globalization.CultureInfo.InvariantCulture, out var last) && DateTime.Now - last is { TotalHours: >= 0 and < 24 };
            return recent || all.Any(r => Updates.Compare(r.Version, version) > 0) ? all : null;
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return null; }
    }

    Release? Newest() => releases?.FirstOrDefault(r => Channel == "preview" || !r.Preview) is { } top && Updates.Compare(top.Version, version) > 0 ? top : null;
    string UpdateFile => SelfUpdate.Installed(program) ? SelfUpdate.SetupName : SelfUpdate.ArchiveName;

    /// <summary>The mod goes along when it is in the game, in order and older. A mod that needs a decision of the player is left as it is.</summary>
    string? GameToUpdate(string to) => Game is { } g && Installer(g).Check() is { State: Core.ModState.Installed } c && Updates.Compare(c.Version, to) < 0 && GameFolder.JudgeVise(g).Fit != GameFolder.ViseFit.TooOld ? g : null;

    /// <summary>Downloads the newest version of the chosen channel, checks it, and has it ready. A page never says which file or which version.</summary>
    async Task<JObj> PrepareUpdate()
    {
        if (Interlocked.Exchange(ref preparing, 1) == 1) throw new InstallException("The new version is already being prepared.");
        using var stop = cancel = new CancellationTokenSource();
        try
        {
            prepared = null;
            if (releases is not null && remembered) await Look(stop.Token);                        // the player pressed "Update": the list of now, not the one of this morning
            var release = Newest() ?? throw new InstallException("Check for updates first: there is no newer version in the list.");
            var game = GameToUpdate(release.Version);
            if (game is not null && GameFolder.FindRunning(game, programs) is { } busy) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
            bool setup = SelfUpdate.Installed(program);
            if (!setup) SelfUpdate.NeedsToWrite(program);
            var folder = data.Updates;
            Directory.CreateDirectory(folder);
            var size = release.Files.FirstOrDefault(f => f.Name == UpdateFile)?.Size ?? 0;
            if (new DriveInfo(Path.GetPathRoot(folder)!).AvailableFreeSpace < size * 6) throw new InstallException($"There is not enough room on the disk: the update needs about {Files.Size(size * 6)} for a moment.");
            long last = 0;
            void Say(double part, string text) => shell.Tell("updating", new JObj { ["part"] = part, ["text"] = text });
            Say(0, "Downloading from GitHub");
            var file = await updates.Download(release, UpdateFile, folder, new Now<(long Done, long All)>(p =>
            {
                if (p.Done != p.All && Environment.TickCount64 - last < 120) return;
                last = Environment.TickCount64;
                Say(p.Done / (double)p.All, $"{Files.Size(p.Done)} of {Files.Size(p.All)}");
            }), stop.Token);
            Say(1, "Checking the files");
            if (!setup) { var root = SelfUpdate.Unpack(file, folder, release.Version); Files.Remove(file); file = Path.Combine(root, SelfUpdate.Exe); }
            stop.Token.ThrowIfCancellationRequested();
            prepared = (new UpdatePlan(release.Version, setup, file, game), Files.Hash(file));
            data.Log($"update to {release.Version}: downloaded and checked");
            return new JObj { ["version"] = release.Version, ["game"] = game is not null };
        }
        catch (OperationCanceledException) { throw new InstallException("The update was cancelled. Nothing was changed."); }
        finally { cancel = null; preparing = 0; }
    }
    sealed class Now<T>(Action<T> to) : IProgress<T> { public void Report(T value) => to(value); }

    /// <summary>What became of an update, told once after the restart; then what was downloaded is deleted.</summary>
    JObj? UpdateResult()
    {
        var pending = data.Text("updates.pending");
        var failed = data.Text("updates.failed");
        if (pending.Length > 0) data.Set("updates.pending", null);
        if (failed.Length > 0) data.Set("updates.failed", null);
        if (preparing == 0 && prepared is null && Directory.Exists(data.Updates)) _ = Task.Run(async () =>
        {
            for (int i = 0; i < 20 && preparing == 0; i++)                                       // the setup, or the new copy, may still be closing
                try { Directory.Delete(data.Updates, true); return; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { await Task.Delay(1500); }
        });
        if (pending.Length == 0) return null;
        bool done = pending == version;
        data.Log(done ? $"update to {pending}: done" : $"update to {pending}: not done, still {version}");
        return new JObj { ["version"] = pending, ["done"] = done, ["why"] = failed.Length > 0 ? failed : null };
    }

    string Channel => data.Text("updates.channel") == "preview" ? "preview" : "stable";

    JObj UpdateState()
    {
        var inGame = Game is { } g ? GameFolder.ReadObject(Path.Combine(g, GameFolder.Record))?.Get("version") as string : null;
        var seen = releases?.Where(r => Channel == "preview" || !r.Preview).ToList();
        return new JObj
        {
            ["installed"] = version, ["game"] = inGame, ["channel"] = Channel, ["last"] = data.Text("updates.last") is { Length: > 0 } l ? l : null, ["test"] = updates.Test, ["checked"] = releases is not null, ["published"] = (long)(releases?.Count ?? 0),
            ["newer"] = Newest()?.Version, ["ready"] = Newest()?.Files.FirstOrDefault(f => f.Name == UpdateFile) is { Sha256: not null } offered ? Files.Size(offered.Size) : null,
            ["releases"] = new JArr((seen ?? []).Take(10).Select(r => new JObj { ["version"] = r.Version, ["title"] = r.Title, ["notes"] = r.Notes.Length > 6000 ? r.Notes[..6000] + "\n..." : r.Notes, ["preview"] = r.Preview, ["date"] = r.Date,
                ["files"] = new JArr(r.Files.Select(f => new JObj { ["name"] = f.Name, ["size"] = Files.Size(f.Size), ["known"] = f.Sha256 is not null })) })),
        };
    }

    List<Finding> Findings() => Diagnostics.Run(program, payload, data, data.Text("game"), shell.WebView, programs);

    static JObj Card(DataBackup b) => new() { ["id"] = b.Id, ["at"] = b.At, ["reason"] = b.Reason, ["vcl"] = b.Vcl, ["vise"] = b.Vise, ["data"] = b.HasData, ["saves"] = (long)b.Saves, ["size"] = Files.Size(b.Bytes) };
    JObj BackupsList()
    {
        var g = Game;
        var mods = new JArr();
        if (g is not null)
        {
            var i = Installer(g);
            foreach (var n in i.Backups()) { var (v, files, wrong) = i.ReadBackup(n); mods.Add(new JObj { ["name"] = n, ["version"] = v, ["files"] = (long)files.Count, ["whole"] = wrong.Count == 0 }); }
        }
        return new JObj
        {
            ["data"] = new JArr(backups.List().Select(Card)), ["versions"] = mods,
            ["library"] = new JArr(library.List().Select(n => new JObj { ["name"] = n, ["size"] = Files.Size(new FileInfo(Path.Combine(data.Library, n)).Length) })),
            ["exchange"] = new JArr(g is null ? [] : DataBackups.ExchangeCopies(g).Select(x => new JObj { ["name"] = x.Name, ["size"] = Files.Size(x.Bytes), ["readable"] = x.Readable })),
            ["damaged"] = g is not null && File.Exists(GameFolder.Storage(g)) && GameFolder.ReadObject(GameFolder.Storage(g)) is null,
        };
    }

    /// <summary>What the exchange file says of the homes. Rents, values and tenants live in the story saves, which are not read.</summary>
    JObj Homes()
    {
        if (Game is not { } g) return new JObj { ["state"] = "nogame" };
        var file = GameFolder.Storage(g);
        if (!File.Exists(file)) return new JObj { ["state"] = "nothing" };
        var all = GameLink.Load(file);
        var remote = GameLink.GetRemote(all);
        var box = GameLink.Box(all);
        var names = studio.BuildingNames();
        JObj Plain(JObj side) { var o = new JObj(); foreach (var (id, p) in side) if (Projects.Check(p) is null) o[id] = p; return o; }
        JObj places = [];
        void Place(string id) { if (names.TryGetValue(id, out var n)) places[id] = new JObj { ["name"] = n.Name, ["district"] = n.District }; }
        foreach (var (_, h) in (JObj)remote["homes"]!) if (((JObj)h!).Get("site") is string site) Place(site);
        foreach (var id in GameLink.GetLayouts(all).Keys) Place(id);
        foreach (var id in GameLink.Outbox(box).Keys.Concat(GameLink.Inbox(box).Keys)) Place(id.Split('@')[0]);
        return new JObj
        {
            ["state"] = "ok", ["trial"] = GameLink.TrialOn(all), ["changed"] = File.GetLastWriteTime(file).ToString("yyyy-MM-dd'T'HH:mm:ss", System.Globalization.CultureInfo.InvariantCulture), ["homes"] = remote["homes"], ["orders"] = remote["orders"], ["status"] = remote["status"],
            ["exported"] = Plain(GameLink.Outbox(box)), ["waiting"] = Plain(GameLink.Inbox(box)), ["layouts"] = GameLink.GetLayouts(all), ["places"] = places,
        };
    }

    JObj Set(string key, object? value)
    {
        bool fine = key switch
        {
            "updates.auto" or "updates.asked" or "motion.calm" or "welcome.done" => value is bool,
            "updates.channel" => value is "stable" or "preview",
            "projects.view" => value is "grid" or "list",
            "backups.keep" => value is long and >= 1 and <= 100,
            _ => false,
        };
        if (!fine) throw new ArgumentException(key);
        data.Set(key, value);
        return State();
    }
}
