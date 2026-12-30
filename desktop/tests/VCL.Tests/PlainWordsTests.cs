// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;
using System.Text.RegularExpressions;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>
/// When Windows refuses, the player reads plain English: what happened and what to do, never a path nor the text of Windows, which is in
/// the language of the computer. The same for the program and for the scripts of the ZIP. The game folders are made up.
/// </summary>
static class PlainWordsTests
{
    static readonly IReadOnlyList<RunningProgram> Nobody = [];
    static ModInstaller For(string game) => new(game, null, () => Nobody);
    static FileStream Hold(string f, FileShare share = FileShare.None) => new(f, FileMode.Open, FileAccess.Read, share);
    /// <summary>What Windows says of a full disk on a French computer.</summary>
    static IOException Full(string to) => new($"Espace insuffisant sur le disque. : '{to}'", unchecked((int)0x80070070));

    static string Plain(string said, string what)
    {
        Check.That(!Regex.IsMatch(said, @"[A-Za-z]:\\|\\\\|essai") && !said.Contains("Espace") && !said.Contains("Exception") && !said.Contains("vcl.json"), $"{what}: plain words, no path: {said}");
        return said;
    }

    static string Package(Scratch d, string version, params string[] libs)
    {
        var name = "package " + version;
        var sums = "";
        foreach (var n in (string[])["vcl.luau", .. libs.Select(l => $"lib/{l}.luau")]) sums += Files.Hash(d.Write($"{name}/scripts/{n}", $"-- {n} of {version}")).ToLowerInvariant() + "  scripts/" + n + "\n";
        d.Write(name + "/SHA256SUMS.txt", sums); d.Write(name + "/VERSION", version + "\n");
        return d.At(name);
    }

    [Test] static void Why_says_it_without_the_words_of_Windows()
    {
        const string at = @"C:\Users\Jane O'Neil\Games\scripts\lib\vcl_core.luau";
        foreach (var (e, want) in new (Exception, string)[]
        {
            (Full(at), "disk is full"), (new IOException("x '" + at + "' x", unchecked((int)0x80070020)), "Another program is using vcl_core.luau."), (new UnauthorizedAccessException($"Access to the path '{at}' is denied."), "refuses access to vcl_core.luau"),
            (new IOException("x '" + at + ".vcl-new'", unchecked((int)0x80070020)), "using vcl_core.luau."), (new FileNotFoundException("x", at), "vcl_core.luau is not there"), (new DirectoryNotFoundException(@"x 'C:\Users\Jane'"), "A file or a folder is not there"),
            (new IOException(@"x 'C:\Users\Jane'", unchecked((int)0x80070020)), "a file that VCL needs"), (new IOException("x", unchecked((int)0x8007048F)), "disk does not answer"), (new IOException("x", unchecked((int)0x80071234)), "error 4660"),
            (new IOException("the copy of a.luau is not the same as the original"), "The copy of a.luau is not the same as the original."), (new IOException(@"something at C:\Users\Jane\x"), "Windows refused."),
        })
        {
            var said = Files.Why(e);
            Check.That(said.Contains(want) && !said.Contains("Jane") && !said.Contains(":\\") && said[^1] is '.' or '?', $"{e.GetType().Name}: {said}");
        }
    }

    [Test] static void A_file_that_another_program_holds()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); string one = Package(d, "0.0.1", "vcl_a", "vcl_b"), two = Package(d, "0.0.2", "vcl_a", "vcl_b");
        var m = For(game); m.Install(one);
        string All() => string.Join("|", Directory.EnumerateFiles(game, "*", SearchOption.AllDirectories).Order().Select(f => f + Files.Hash(f)));
        var before = All();
        foreach (var share in new[] { FileShare.None, FileShare.Read })
            foreach (var n in new[] { @"scripts\lib\vcl_a.luau", @"scripts\vcl.luau", "vcl-installed.json" })
            {
                using (Hold(Path.Combine(game, n), share))
                {
                    var e = Check.Throws<InstallException>(() => m.Install(two), n);
                    Check.That(Plain(e.Message, n).Contains("Close the programs") && e.Message.Contains("Nothing was changed") && e.Message.Contains(Path.GetFileName(n)) && !e.Changed, e.Message);
                }
                Check.Same(before, All(), $"{n} held ({share}): nothing changed");
            }
        using (Hold(Path.Combine(game, @"scripts\lib\vcl_a.luau")))
        {
            Check.That(m.Check() is { State: ModState.Installed, Unread: [@"lib\vcl_a.luau"], Missing: [], Changed: [] }, "a held file is not called damaged");
            var f = Diagnostics.Run(d.At("program"), d.At("payload"), new AppData(d.At("data")), game, "1", () => Nobody).Single(x => x.Id == "mod");
            Check.That(f.State == Health.Note && f.Text.Contains("vcl_a.luau") && f.Help.Contains("Close the programs") && !f.Text.Contains("all as installed"), f.Text);
            var e = Check.Throws<InstallException>(() => m.Uninstall(two), "removal"); Check.That(Plain(e.Message, "removal").Contains(@"lib\vcl_a.luau") && e.Message.Contains("remove VCL again") && e.Changed, e.Message);
            Check.That(!File.Exists(Path.Combine(game, @"scripts\vcl.luau")), "VCL no longer starts");
        }
        m.Install(one); before = All();
        using (Hold(Path.Combine(game, @"scripts\vcl.luau"), FileShare.Read))
        {
            var e = Check.Throws<InstallException>(() => m.Uninstall(two), "the file that starts is held"); Check.That(Plain(e.Message, "removal").Contains("using vcl.luau") && e.Message.Contains("Nothing was removed"), e.Message);
            Check.That(m.Check() is { State: ModState.Installed }, "VCL never stays with only the file that starts");
        }
        m.Uninstall(two); Check.That(!File.Exists(Path.Combine(game, "vcl-installed.json")) && !File.Exists(Path.Combine(game, @"scripts\lib\vcl_a.luau")), "removed at the second time");
    }

    [Test] static void A_full_disk()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); var m = For(game); m.Install(Package(d, "0.0.1", "vcl_a", "vcl_b")); var next = Package(d, "0.0.2", "vcl_a", "vcl_b");
        Files.BeforeMove = to => { if (to.EndsWith("vcl_b.luau") && !to.Contains("vcl-backup")) { Files.BeforeMove = null; throw Full(to); } };
        try { var e = Check.Throws<InstallException>(() => m.Install(next), "full"); Check.That(Plain(e.Message, "install").Contains("disk is full") && e.Message.Contains("back as it was") && e.Message.Contains("install again"), e.Message); } finally { Files.BeforeMove = null; }
        Files.BeforeMove = to => throw Full(to);
        try { var e = Check.Throws<InstallException>(() => m.Install(next), "full"); Check.That(Plain(e.Message, "copy").Contains("disk is full") && e.Message.Contains("Nothing was changed"), e.Message); } finally { Files.BeforeMove = null; }
        Check.That(m.Check() is { State: ModState.Installed, Version: "0.0.1" }, "the version that was there");
        Check.That(!Directory.EnumerateFiles(game, "*.vcl-new", SearchOption.AllDirectories).Any(), "no half copy is left");
    }

    [Test] static void While_a_change_of_VISE_is_cut_the_mod_waits()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); var one = Package(d, "0.0.1", "vcl_a"); d.Write("My game é/" + ViseInstaller.Journal, "{}");
        Check.That(Check.Throws<InstallException>(() => For(game).Install(one), "half a VISE").Message.Contains("Look at VISE"), "it says where to go");
        Check.That(!File.Exists(Path.Combine(game, @"scripts\vcl.luau")), "nothing written");
    }

    [Test] static void Garages_need_a_newer_VISE_and_the_player_is_told()
    {
        using var d = new Scratch();
        var (fit, text) = GameFolder.JudgeVise(InstallTests.NewGame(d, "a", "0.9.7"));
        Check.That(fit == GameFolder.ViseFit.Fine && text.Contains("garages") && text.Contains("1.0"), text);
        Check.Same("VISE 1.2.0", GameFolder.JudgeVise(InstallTests.NewGame(d, "b", "1.2.0")).Text, "nothing to say of this one");
    }

    // ---- the scripts of the ZIP ------------------------------------------------------------------------------------------------
    static (int Code, string Said) Script(string pack, string name, string game, params string[] more)
    {
        var i = new ProcessStartInfo("powershell") { UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true, RedirectStandardInput = true, CreateNoWindow = true };
        foreach (var a in (string[])["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(pack, "install", name), "-Target", game, .. more]) i.ArgumentList.Add(a);
        using var p = Process.Start(i)!; p.StandardInput.Close(); var err = p.StandardError.ReadToEndAsync(); var said = p.StandardOutput.ReadToEnd() + err.Result; p.WaitForExit();
        return (p.ExitCode, said);
    }
    static string Zip(Scratch d, string version)
    {
        var pack = Package(d, version, "vcl_a", "vcl_b"); var from = Path.GetFullPath(Path.Combine(Program.Here, "..", "..", "install")); Directory.CreateDirectory(Path.Combine(pack, "install"));
        foreach (var f in Directory.EnumerateFiles(from)) File.Copy(f, Path.Combine(pack, "install", Path.GetFileName(f)));
        return pack;
    }

    [Test] static void The_scripts_say_it_plainly_too()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); string one = Zip(d, "0.0.1"), two = Zip(d, "0.0.2");
        var first = Script(one, "Install-VCL.ps1", game); Check.That(first.Code == 0 && first.Said.Contains("the garages of VCL need VISE 1.0"), first.Said);
        string All() => string.Join("|", Directory.EnumerateFiles(game, "*", SearchOption.AllDirectories).Order().Select(f => f + Files.Hash(f)));
        var before = All();
        foreach (var share in new[] { FileShare.None, FileShare.Read })
            foreach (var n in new[] { @"scripts\lib\vcl_a.luau", "vcl-installed.json" })
            {
                (int Code, string Said) r;
                using (Hold(Path.Combine(game, n), share)) r = Script(two, "Install-VCL.ps1", game);
                Check.That(r.Code == 1 && Plain(r.Said, n).Contains("Another program is using " + Path.GetFileName(n)) && r.Said.Contains("Close the") && r.Said.Contains("Nothing was changed") && !r.Said.Contains("CategoryInfo"), r.Said);
                Check.Same(before, All(), $"{n} held ({share}): nothing changed");
            }
        using (Hold(Path.Combine(game, @"scripts\lib\vcl_a.luau")))
        {
            var r = Script(one, "Check-VCL.ps1", game); Check.That(r.Code == 1 && r.Said.Contains("another program uses them: lib\\vcl_a.luau") && !r.Said.Contains("CategoryInfo") && !r.Said.Contains("changed since"), r.Said);
            r = Script(one, "Install-VCL.ps1", game, "-Check"); Check.That(r.Code == 0 && r.Said.Contains("another program uses it: lib\\vcl_a.luau") && !r.Said.Contains("CategoryInfo"), r.Said);
        }
    }

    [Test] static void The_script_that_removes_takes_all_or_nothing_that_starts()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); var one = Zip(d, "0.0.1"); Script(one, "Install-VCL.ps1", game);
        (int Code, string Said) r;
        using (Hold(Path.Combine(game, @"scripts\vcl.luau"), FileShare.Read)) r = Script(one, "Install-VCL.ps1", game, "-Uninstall", "-Yes");
        Check.That(r.Code == 1 && r.Said.Contains("Another program is using vcl.luau") && r.Said.Contains("Nothing was removed"), r.Said);
        Check.That(For(game).Check() is { State: ModState.Installed }, "VCL is whole");
        r = Script(one, "Install-VCL.ps1", game, "-Uninstall", "-Yes"); Check.That(r.Code == 0 && !File.Exists(Path.Combine(game, @"scripts\vcl.luau")), "then it leaves: " + r.Said);
    }

    [Test] static void The_scripts_after_a_cut_with_a_damaged_note()
    {
        // A power cut can leave a file of the right length with nothing but zeros in it.
        using var d = new Scratch();
        var game = InstallTests.NewGame(d); string one = Zip(d, "0.0.1"), two = Zip(d, "0.0.2");
        Script(one, "Install-VCL.ps1", game); Script(two, "Install-VCL.ps1", game);
        var kept = Directory.GetDirectories(game, "vcl-backup-*").Single();
        File.Delete(Path.Combine(game, @"scripts\vcl.luau")); File.WriteAllText(Path.Combine(game, @"scripts\lib\vcl_b.luau"), "-- lib/vcl_b.luau of 0.0.1");
        File.WriteAllBytes(Path.Combine(game, "vcl-installing.json"), new byte[400]);
        var r = Script(one, "Install-VCL.ps1", game, "-Check"); Check.That(r.Said.Contains("half way"), "said: " + r.Said);
        r = Script(two, "Install-VCL.ps1", game); Check.That(r.Code == 0 && r.Said.Contains("half way"), r.Said);
        Check.That(Directory.GetDirectories(game, "vcl-backup-*").Single() == kept, "half a version is not kept as if it were a whole one");
        r = Script(two, "Install-VCL.ps1", game, "-Restore"); Check.That(r.Code == 0 && For(game).Check() is { State: ModState.Installed, Version: "0.0.1" }, "and the way back still works: " + r.Said);
    }

    [Test] static void The_check_does_not_blame_VCL_for_a_log_from_before()
    {
        using var d = new Scratch();
        var game = InstallTests.NewGame(d, vise: "1.2.0"); var one = Zip(d, "0.0.1"); Script(one, "Install-VCL.ps1", game);
        var log = d.Write("My game é/vise.log", "[INFO] vise_core bootstrap started; version=1.2.0\n[INFO] matched target image: build='x'\n");
        File.SetLastWriteTimeUtc(log, DateTime.UtcNow.AddDays(-1));
        var r = Script(one, "Check-VCL.ps1", game); Check.That(r.Code == 0 && r.Said.Contains("not started since VCL was installed") && !r.Said.Contains("VCL did not start"), "a log from before: " + r.Said);
        File.SetLastWriteTimeUtc(log, DateTime.UtcNow.AddMinutes(5));
        r = Script(one, "Check-VCL.ps1", game); Check.That(r.Code == 1 && r.Said.Contains("VCL did not start"), "a start without VCL is still told: " + r.Said);
    }
}
