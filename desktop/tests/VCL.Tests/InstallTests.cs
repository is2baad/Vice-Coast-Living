// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>The installer of the mod on made-up game folders. No real game folder is ever used.</summary>
static class InstallTests
{
    static string Payload => Path.Combine(Path.GetDirectoryName(Program.Here)!, "payload", "mod");
    static readonly IReadOnlyList<RunningProgram> Nobody = [];

    public static string NewGame(Scratch d, string name = "My game é", string? vise = "0.9.7")
    {
        var g = d.At(name);
        d.Write(name + @"\scripts\lib\ui_kit.luau", "-- vise");
        d.Write(name + @"\scripts\other_mod.luau", "other");
        d.Write(name + @"\scripts\lib\other_lib.luau", "other lib");
        d.Write(name + @"\scripts\.data\vcl.json", """{"vcl_remote":{"format":1,"next":2,"homes":[]},"player":"mine"}""");
        d.Write(name + @"\scripts\.data\other_mod.json", "{}");
        d.Write(name + @"\Game.exe", "not a program");
        if (vise is not null) d.Write(name + @"\vise-bundle.json", "{ \"version\": \"" + vise + "\" }");
        return g;
    }
    static ModInstaller For(string game) => new(game, null, () => Nobody);

    /// <summary>A small package of another version, with its own list of hashes.</summary>
    static string NewPackage(Scratch d, string version, params (string Name, string Text)[] files)
    {
        var name = "package " + version;
        var sums = new StringBuilder();
        foreach (var (n, text) in files) { var f = d.Write(Path.Combine(name, "scripts", n), text); sums.Append(Files.Hash(f).ToLowerInvariant()).Append("  scripts/").Append(n.Replace('\\', '/')).Append('\n'); }
        d.Write(Path.Combine(name, "SHA256SUMS.txt"), sums.ToString());
        d.Write(Path.Combine(name, "VERSION"), version + "\n");
        return d.At(name);
    }

    static string Tree(string of, Func<string, bool>? only = null) => string.Join("\n", Directory.EnumerateFiles(of, "*", SearchOption.AllDirectories)
        .Select(f => Path.GetRelativePath(of, f)).Where(n => only is null || only(n)).OrderBy(n => n, StringComparer.Ordinal).Select(n => n + ":" + Files.Hash(Path.Combine(of, n))));
    static bool Others(string n) => !n.StartsWith("vcl-", StringComparison.Ordinal) && !(n.StartsWith(@"scripts\", StringComparison.Ordinal) && ModInstaller.Ours(n[8..]));
    static bool Mod(string n) => n.StartsWith(@"scripts\", StringComparison.Ordinal) && ModInstaller.Ours(n[8..]);

    [Test] static void Clean_install_reinstall_repair_and_removal()
    {
        using var d = new Scratch();
        var game = NewGame(d);
        string others = Tree(game, Others), before = Tree(game);
        var m = For(game);
        Check.That(m.Check().State == ModState.NotInstalled, "a new game folder has no VCL");
        var more = NewPackage(d, "0.0.1", ("vcl.luau", "a")); d.Write(@"package 0.0.1\scripts\lib\vcl_older.luau", "left by an older version");
        Check.That(ModInstaller.ReadPackage(more).Files.Count == 1, "a file that is not in the list is not part of the package");
        var r = m.Install(Payload);
        Check.That(r is { Version: "0.2.0", Backup: null, Notes.Count: 0 } && r.Files > 80 && r.Written == r.Files, $"a clean installation writes everything ({r})");
        Check.That(m.Check() is { State: ModState.Installed, Version: "0.2.0" }, "checked after the installation");
        Check.Same(others, Tree(game, Others), "nothing else changed");
        var installed = Tree(game);
        r = m.Install(Payload);
        Check.That(r is { Written: 0, Backup: null }, "again: nothing to write and no copy");
        Check.Same(installed, Tree(game), "again: the same files");
        // repair
        File.WriteAllText(Path.Combine(game, @"scripts\lib\vcl_core.luau"), "damaged");
        File.Delete(Path.Combine(game, @"scripts\lib\vcl_doors.luau"));
        var c = m.Check();
        Check.That(c.State == ModState.Damaged && c.Changed.SequenceEqual([@"lib\vcl_core.luau"]) && c.Missing.SequenceEqual([@"lib\vcl_doors.luau"]), "what is damaged is named");
        r = m.Install(Payload);
        Check.That(r is { Written: 3, Backup: not null } && m.Check().State == ModState.Installed, "repaired: two files and the script that starts");
        Check.That(File.ReadAllText(Path.Combine(game, r.Backup!, @"lib\vcl_core.luau")) == "damaged", "what the repair replaced is kept");
        Check.That(File.Exists(Path.Combine(game, r.Backup!, "vcl.json")), "with a copy of the data");
        // removal
        var (copied, left) = m.Uninstall(Payload);
        Check.That(left.Count == 0 && copied is not null && File.Exists(Path.Combine(game, copied, "HOW-TO-PUT-BACK.txt")), "removed, with a copy of the data");
        Check.Same("", Tree(game, Mod), "no file of VCL is left");
        Check.Same(others, Tree(game, Others), "the other mods, VISE and vcl.json are untouched");
        Check.Same(before, Tree(game, n => !n.StartsWith("vcl-", StringComparison.Ordinal)), "the folder is as before the installation");
        Check.Throws<InstallException>(() => m.Uninstall(Payload), "removing twice");
    }

    [Test] static void The_shelves_of_the_garages()
    {
        using var d = new Scratch();
        var game = NewGame(d);
        var m = For(game);
        m.Install(Payload);
        Check.That(Directory.GetFiles(Path.Combine(game, "scripts"), "vcl_garage_shelf_*.luau").Length == 6, "beside vcl.luau");
        var look = Path.Combine(game, @"scripts\.data\vcl_garage_shelf_1.json");
        File.WriteAllText(look, "{\"shelf\":1}");
        File.WriteAllText(Path.Combine(game, @"scripts\lib\vcl_core.luau"), "damaged");
        var r = m.Install(Payload);
        Check.That(File.Exists(Path.Combine(game, r.Backup!, "vcl_garage_shelf_1.json")), "copied before an update");
        var (copied, left) = m.Uninstall(Payload);
        Check.That(left.Count == 0 && File.Exists(Path.Combine(game, copied!, "vcl_garage_shelf_1.json")) && File.Exists(look), "copied before the removal, and left in place");
        Check.Same("", Tree(game, Mod), "the scripts are gone");
    }

    [Test] static void Refusals_change_nothing()
    {
        using var d = new Scratch();
        void Refused(string game, ModInstaller m, string package, string word)
        {
            var t = Tree(game);
            var e = Check.Throws<InstallException>(() => m.Install(package), word);
            Check.That(e.Message.Contains(word, StringComparison.OrdinalIgnoreCase) && !e.Changed, $"the refusal says \"{word}\": {e.Message}");
            Check.Same(t, Tree(game), "nothing changed: " + word);
        }
        d.Write(@"no vise\scripts\x.luau", "x");
        Refused(d.At("no vise"), For(d.At("no vise")), Payload, "VISE was not found");
        var old = NewGame(d, "old", "0.9.6");
        Refused(old, For(old), Payload, "too old");
        var g = NewGame(d);
        Refused(g, new ModInstaller(g, null, () => [new("Game.exe", Path.Combine(g, "Game.exe"))]), Payload, "Close the game");
        Refused(g, new ModInstaller(g, null, () => [new("game.EXE", "")]), Payload, "Close the game");
        var twin = d.At("twin.exe"); File.Copy(Path.Combine(g, "Game.exe"), twin);
        Refused(g, new ModInstaller(g, null, () => [new("Game.exe", twin)]), Payload, "Close the game");
        var bad = NewPackage(d, "9.0.0", ("vcl.luau", "a"), (@"lib\vcl_a.luau", "b"));
        File.WriteAllText(Path.Combine(bad, @"scripts\lib\vcl_a.luau"), "changed");
        Refused(g, For(g), bad, "damaged");
        File.Delete(Path.Combine(bad, @"scripts\lib\vcl_a.luau"));
        Refused(g, For(g), bad, "missing");
        Refused(g, For(g), NewPackage(d, "9.0.1", ("vcl.luau", "a"), (@"lib\ui_kit.luau", "stranger")), "not part of VCL");
        Refused(g, For(g), d.At("nowhere"), "not complete");
        // a file of ours that another program holds
        For(g).Install(Payload);
        using (new FileStream(Path.Combine(g, @"scripts\lib\vcl_core.luau"), FileMode.Open, FileAccess.Read, FileShare.Read))
            Refused(g, For(g), NewPackage(d, "0.3.0", ("vcl.luau", "a"), (@"lib\vcl_core.luau", "b")), "does not let VCL write");
    }

    [Test] static void Update_and_way_back()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        var m = For(g);
        m.Install(Payload);
        var first = Tree(g, Mod);
        File.WriteAllText(Path.Combine(g, @"scripts\lib\vcl_mine.luau"), "made by the player");
        var r = m.Install(NewPackage(d, "0.3.0", ("vcl.luau", "new"), (@"lib\vcl_core.luau", "new core"), (@"vcl_assets\a.png", "x")));
        Check.That(r.Backup is not null && m.Check() is { State: ModState.Installed, Version: "0.3.0", Files: 3 }, "updated");
        Check.That(Tree(g, Mod).Split('\n').Length == 4, "the files of the former version are gone, the player's own stays");
        Check.That(r.Notes.Any(n => n.Contains("vcl_mine.luau")), "and it is named");
        Check.That(m.Backups().SequenceEqual([r.Backup!]) && m.ReadBackup(r.Backup!) is { Version: "0.2.0", Wrong.Count: 0 }, "the former version is kept whole");
        File.Delete(Path.Combine(g, @"scripts\lib\vcl_mine.luau"));
        var back = m.Restore();
        Check.That(back.Version == "0.2.0" && back.Backup is not null, "back to the former version, the newer one kept");
        Check.Same(first, Tree(g, Mod), "exactly as before the update");
        // a damaged copy is refused
        File.AppendAllText(Path.Combine(g, r.Backup!, "vcl.luau"), "x");
        var t = Tree(g);
        Check.Throws<InstallException>(() => m.Restore(r.Backup), "a damaged copy");
        Check.Throws<InstallException>(() => m.Restore(@"..\..\x"), "a name that is not one");
        Check.Same(t, Tree(g), "nothing changed");
    }

    [Test] static void Stopped_half_way_puts_back_or_stays_off()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        var m = For(g);
        m.Install(Payload);
        var first = Tree(g, n => !n.StartsWith("vcl-backup", StringComparison.Ordinal));
        var next = NewPackage(d, "0.3.0", ("vcl.luau", "new"), (@"lib\vcl_core.luau", "new core"), (@"lib\vcl_doors.luau", "new doors"), (@"lib\vcl_new.luau", "one more"));
        // a disk that refuses at each of the files in turn: what was there comes back
        foreach (var at in (string[])["vcl_core.luau", "vcl_doors.luau", "vcl_new.luau", "vcl.luau"])
        {
            bool once = true;
            Files.BeforeMove = to => { if (once && Path.GetFileName(to) == at && !to.Contains("vcl-backup")) { once = false; throw new IOException("the disk is gone"); } };
            try { var e = Check.Throws<InstallException>(() => m.Install(next), at); Check.That(e.Message.Contains("back as it was") && !e.Changed, e.Message); } finally { Files.BeforeMove = null; }
            Check.Same(first, Tree(g, n => !n.StartsWith("vcl-backup", StringComparison.Ordinal)), "rolled back at " + at);
        }
        // the power goes: nothing can be put back. VCL is off, never half new, and the next installation finishes.
        Files.BeforeMove = to => { if (Path.GetFileName(to) == "vcl_doors.luau" && !to.Contains("vcl-backup")) throw new OperationCanceledException("power"); };
        try { Check.Throws<OperationCanceledException>(() => m.Install(next), "power"); } finally { Files.BeforeMove = null; }
        Check.That(!File.Exists(Path.Combine(g, @"scripts\vcl.luau")) && m.Check().State == ModState.HalfWay, "switched off, and it is said");
        int kept = m.Backups().Count;
        var r = m.Install(next);
        Check.That(m.Check() is { State: ModState.Installed, Version: "0.3.0" } && r.Notes.Any(n => n.Contains("half way")) && m.Backups().Count == kept, "finished, with no copy of the half new files");
        Check.That(m.ReadBackup(r.Backup!).Version == "0.2.0", "the copy is the whole former version");
        Check.That(!Directory.EnumerateFiles(g, "*.vcl-new", SearchOption.AllDirectories).Any(), "no temporary file is left");
        // and the other way: back to the former version from a half way state
        Files.BeforeMove = to => { if (Path.GetFileName(to) == "vcl_core.luau" && !to.Contains("vcl-backup")) throw new OperationCanceledException("power"); };
        try { Check.Throws<OperationCanceledException>(() => m.Install(Payload), "power"); } finally { Files.BeforeMove = null; }
        Check.That(m.Restore() is { Version: "0.3.0" } && m.Check().State == ModState.Installed, "back from half way");
    }

    [Test] static void Removal_keeps_what_the_player_changed_and_copies_the_saves()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        var m = For(g);
        m.Install(Payload);
        File.AppendAllText(Path.Combine(g, @"scripts\lib\vcl_core.luau"), "-- mine");
        d.Write(@"saves\slot1.sav", "one"); d.Write(@"saves\deep\slot2.sav", "two");
        Check.That(ModInstaller.ReadSaves(g, g).Saves is null && ModInstaller.ReadSaves(d.Path, g).Saves is null && ModInstaller.ReadSaves(@"G:\", g).Saves is null && ModInstaller.ReadSaves("", g).Saves is null, "folders that are not saves");
        var (saves, why) = ModInstaller.ReadSaves(d.At("saves"), g);
        Check.That(why is null && saves is { Files.Count: 2, Bytes: 6 }, "the folder of the saves");
        var before = Tree(d.At("saves"));
        var (copied, left) = m.Uninstall(Payload, saves);
        Check.That(left.SequenceEqual([@"lib\vcl_core.luau"]), "the changed file stays");
        Check.Same(before, Tree(Path.Combine(g, copied!, "saves")), "the saves are copied");
        Check.Same(before, Tree(d.At("saves")), "and untouched");
        // when the copy fails nothing is removed
        For(g).Install(Payload);
        var all = Tree(g);
        Files.BeforeMove = to => { if (to.Contains("vcl-removed")) throw new IOException("full"); };
        try { Check.Throws<InstallException>(() => m.Uninstall(Payload), "copy"); } finally { Files.BeforeMove = null; }
        Check.Same(all, Tree(g), "nothing was removed");
    }

    [Test] static void A_damaged_record_never_names_a_file_of_others()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        File.WriteAllText(Path.Combine(g, GameFolder.Record), Json.Write(new JObj { ["version"] = "0.1.0", ["files"] = new JObj {
            [@"other_mod.luau"] = Files.Hash(Path.Combine(g, @"scripts\other_mod.luau")), [@"lib\ui_kit.luau"] = Files.Hash(Path.Combine(g, @"scripts\lib\ui_kit.luau")),
            [@"vcl_assets\..\other_mod.luau"] = Files.Hash(Path.Combine(g, @"scripts\other_mod.luau")), [@"..\vise-bundle.json"] = Files.Hash(Path.Combine(g, "vise-bundle.json")), } }));
        var t = Tree(g, Others);
        Check.Throws<InstallException>(() => For(g).Uninstall(null), "nothing of ours in this record");
        Check.Same(t, Tree(g, Others), "the others' files are there");
    }

    [Test] static void The_folder_of_the_game_is_found_from_what_the_player_chose()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        foreach (var s in (string[])[g, g + "\\", $"\"{g}\"", Path.Combine(g, "scripts"), Path.Combine(g, @"scripts\lib"), Path.Combine(g, "Game.exe")]) Check.Same(g, GameFolder.Find(s).Path, "from " + s);
        foreach (var s in (string?[])[null, "", d.At("nothing"), d.Path, @"Q:\none", "a|b"]) Check.That(GameFolder.Find(s) is { Path: null, Why.Length: > 5 }, "refused: " + s);
        Check.That(GameFolder.Find(d.Path).Why!.Contains("My game é"), "the folder inside is named");
        d.Write(@"disk\Games\One\scripts\lib\ui_kit.luau", "x"); d.Write(@"disk\GTA\scripts\lib\ui_kit.luau", "x"); d.Write(@"disk\Other\deep\GTA\scripts\lib\ui_kit.luau", "x");
        Check.That(GameFolder.Candidates([d.At("disk")]).Order().SequenceEqual([d.At("disk", "Games", "One"), d.At("disk", "GTA")]), "the usual places only");
        Check.That(GameFolder.JudgeVise(g).Fit == GameFolder.ViseFit.Fine && GameFolder.JudgeVise(NewGame(d, "n", "1.5.0")).Fit == GameFolder.ViseFit.NotTried && GameFolder.JudgeVise(NewGame(d, "u", null)).Fit == GameFolder.ViseFit.Unknown, "the version of VISE");
        var log = NewGame(d, "log", null); File.WriteAllText(Path.Combine(log, "vise.log"), "x\nvise_core started version=1.1.0; ok\n");
        Check.Same("1.1.0", GameFolder.ViseVersion(log)?.ToString(), "from the log");
    }

    /// <summary>The PowerShell installer of the ZIP and this one read and finish each other's work.</summary>
    [Test] static void Works_with_the_installer_of_the_ZIP()
    {
        using var d = new Scratch();
        var g = NewGame(d);
        var pack = d.At("zip");
        foreach (var f in Directory.EnumerateFiles(Payload, "*", SearchOption.AllDirectories)) { var to = Path.Combine(pack, Path.GetRelativePath(Payload, f)); Directory.CreateDirectory(Path.GetDirectoryName(to)!); File.Copy(f, to); }
        Directory.CreateDirectory(Path.Combine(pack, "install"));
        foreach (var f in Directory.EnumerateFiles(Path.Combine(Program.Here, "original", "install"))) File.Copy(f, Path.Combine(pack, "install", Path.GetFileName(f)));
        // the ZIP's own check covers its whole list: only what was copied here
        var sums = File.ReadAllLines(Path.Combine(pack, "SHA256SUMS.txt")).Where(l => File.Exists(Path.Combine(pack, l[66..])));
        File.WriteAllText(Path.Combine(pack, "SHA256SUMS.txt"), string.Join("\n", sums) + "\n");
        (int Code, string Text) Run(string script, params string[] more)
        {
            var i = new ProcessStartInfo("powershell") { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true, CreateNoWindow = true };
            foreach (var a in (string[])["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(pack, "install", script), "-Target", g, .. more]) i.ArgumentList.Add(a);
            using var p = Process.Start(i)!;
            var text = p.StandardOutput.ReadToEndAsync(); var err = p.StandardError.ReadToEndAsync();
            p.WaitForExit();
            return (p.ExitCode, text.Result + err.Result);
        }
        var m = For(g);
        m.Install(Payload);
        var c = Run("Check-VCL.ps1");
        Check.That(c.Code == 0, "the check of the ZIP accepts our installation: " + c.Text);
        m.Install(NewPackage(d, "0.3.0", ("vcl.luau", "new"), (@"lib\vcl_core.luau", "new core")));
        var u = Run("Install-VCL.ps1");
        Check.That(u.Code == 0 && m.Check() is { State: ModState.Installed, Version: "0.2.0" }, "the ZIP installs over ours, and we read its record: " + u.Text);
        Check.That(m.Backups().Count == 2 && m.Backups().All(b => m.ReadBackup(b).Wrong.Count == 0), "we read its copies");
        Check.That(m.Restore().Version == "0.3.0", "and restore from them");
        m.Install(Payload);
        var x = Run("Install-VCL.ps1", "-Uninstall", "-Yes");
        Check.That(x.Code == 0 && m.Check().State == ModState.NotInstalled, "the ZIP removes ours: " + x.Text);
    }
}
