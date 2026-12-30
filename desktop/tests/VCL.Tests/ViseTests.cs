// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Buffers.Binary;
using System.Diagnostics;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>VISE put in made-up game folders, from a made-up archive. No file of VISE or of the game is here, and no real folder is used.</summary>
static class ViseTests
{
    static readonly IReadOnlyList<RunningProgram> Nobody = [];
    static string Sha(byte[] b) => Convert.ToHexString(SHA256.HashData(b));
    static byte[] B(string s) => Encoding.UTF8.GetBytes(s);
    static JObj O(object? v) => (JObj)v!;

    // ---- things to work with -------------------------------------------------------------------------------------------------
    /// <summary>The least that Windows would call a 64-bit program: it says which file it loads, and does nothing.</summary>
    static byte[] Exe(string loads, ushort machine = 0x8664)
    {
        var b = new byte[0x400];
        void W2(int at, int v) => BinaryPrimitives.WriteUInt16LittleEndian(b.AsSpan(at), (ushort)v);
        void W4(int at, int v) => BinaryPrimitives.WriteInt32LittleEndian(b.AsSpan(at), v);
        b[0] = (byte)'M'; b[1] = (byte)'Z'; W4(0x3C, 0x80); b[0x80] = (byte)'P'; b[0x81] = (byte)'E';
        W2(0x84, machine); W2(0x86, 1); W2(0x94, 0xF0); W2(0x96, 0x22);
        W2(0x98, 0x20B); W4(0x98 + 32, 0x1000); W4(0x98 + 36, 0x200); W4(0x98 + 56, 0x2000); W4(0x98 + 60, 0x200); W2(0x98 + 68, 3); W4(0x98 + 108, 16);
        W4(0x98 + 112 + 8, 0x1000); W4(0x98 + 112 + 12, 40);
        B(".rdata").CopyTo(b, 0x188); W4(0x188 + 8, 0x200); W4(0x188 + 12, 0x1000); W4(0x188 + 16, 0x200); W4(0x188 + 20, 0x200);
        W4(0x200 + 12, 0x1080); B(loads).CopyTo(b, 0x280);
        return b;
    }

    /// <summary>The files of a small VISE, all of them different from one version to the next.</summary>
    static Dictionary<string, string> Content(string v)
    {
        var o = new Dictionary<string, string>
        {
            ["xinput1_4.dll"] = $"vise_xinput_ proxy {v}", ["vise_core.dll"] = $"core {v}", ["ViceHook.dll"] = $"hook {v}", ["vise-bundle.json"] = $$"""{ "schema": "vise.bundle_manifest.v1", "version": "{{v}}" }""",
            ["vise.ini"] = "[vise]\ntick_hz = 60\nlog_level = info\n", ["profiles/1.0.2.1.json"] = $"profile {v}", ["README.md"] = "read me " + v, ["Install-VISE.cmd"] = "never run", ["licenses/VISE.txt"] = "MIT", ["optional/kerosene.zip"] = "other", ["mods/textures/README.txt"] = "t",
            ["mods/README.txt"] = "mods go here", ["mods/stream/README.txt"] = "streams", ["tools/vise-manage.py"] = $"tool {v}", ["scripts/lib/ui_kit.luau"] = $"-- kit {v}", ["scripts/lib/audio.luau"] = $"-- audio {v}", ["scripts/examples/demo.luau"] = $"-- demo {v}",
            ["scripts/examples/reminder.luau"] = "-- reminder", ["scripts/examples/ui_kit_examples/icon.png"] = $"png {v}",
        };
        foreach (var p in new[] { "vise-luau", "vise-menu", "vise-mnk", "vise-vfs", ".disabled/hello" }) o[$"plugins/{p}.asi"] = $"{p} {v}";
        foreach (var l in new[] { "fr", "vi" }) o[$"plugins/locales/{l}.json"] = $"{{\"{l}\":\"{v}\"}}";
        return o;
    }
    static string SumsOf(IEnumerable<KeyValuePair<string, string>> files) => string.Concat(files.Select(f => Sha(B(f.Value)).ToLowerInvariant() + "  " + f.Key + "\n"));

    const string File120 = "VISE-Runner-Bundle-1.2.0-windows-x64.zip", Top = "VISE-Runner-Bundle-1.2.0-windows-x64/";
    static byte[] Zip(IEnumerable<(string Name, string Text)> entries)
    {
        using var m = new MemoryStream();
        using (var z = new ZipArchive(m, ZipArchiveMode.Create, true)) foreach (var (n, t) in entries) { using var s = z.CreateEntry(n).Open(); s.Write(B(t)); }
        return m.ToArray();
    }
    static byte[] Archive(Dictionary<string, string>? files = null, string? sums = null)
    {
        files ??= Content("1.2.0");
        return Zip([.. files.Select(f => (Top + f.Key, f.Value)), (Top + "SHA256SUMS.txt", sums ?? SumsOf(files))]);
    }
    static ViseSource Source(byte[] zip, HttpMessageHandler? net = null) => new([new("1.2.0", "v1.2.0", File120, zip.Length, Sha(zip), 1000, "made up")], net);

    /// <summary>Some games for tests/vise.mjs, and the archive that the made-up network gives.</summary>
    public static (ViseSource, FakeGitHub) Games(string root)
    {
        var zip = Archive(); var net = new FakeGitHub("""{"tag_name":"v1.2.1"}""", zip);
        void Put(string name, byte[] what) { var f = Path.Combine(root, name.Replace('/', '\\')); Directory.CreateDirectory(Path.GetDirectoryName(f)!); File.WriteAllBytes(f, what); }
        Put("disk/Clean/scarlett.exe", Exe(Launchers.Door)); Put("other/Renamed/mygame.exe", Exe(Launchers.Door)); Put("other/Several/Ignition.exe", Exe(Launchers.Door));
        foreach (var (folder, v) in new[] { ("other/Older/", "0.9.7"), ("other/Newer/", "1.2.1") }) { foreach (var (n, t) in Content(v)) Put(folder + n, B(t)); Put(folder + "scarlett.exe", Exe(Launchers.Door)); }
        Put("other/Older/vise.ini", B("[vise]\ntick_hz = 30\n")); Put("other/Older/plugins/other.asi", B("another mod"));
        return (Source(zip, net), net);
    }

    sealed class Bench : IDisposable
    {
        public readonly Scratch D = new();
        public readonly ViseSource From;
        public readonly ViseBundle Bundle;
        public IReadOnlyList<RunningProgram> Running = Nobody;
        public string Game => D.At("My game é");
        public string Work => D.At("work");
        public Bench()
        {
            var zip = Archive(); File.WriteAllBytes(D.At(File120), zip);
            From = Source(zip); Bundle = From.Unpack(D.At(File120), D.At("unpacked"));
            Directory.CreateDirectory(Game); File.WriteAllBytes(Path.Combine(Game, "scarlett.exe"), Exe("xinput1_4.dll"));
            Put("dxgi.dll", "a picture tool"); Put("saves.dat", "mine"); Put(@"mods\car\car.rpf", "a car");
        }
        public ViseInstaller Vise => new(Game, From, null, () => Running);
        public ViseReport Install(bool down = false) => Vise.Install(Bundle, Work, null, down);
        public void Put(string name, string text) => D.Write(Path.Combine("My game é", name.Replace('/', '\\')), text);
        public string? Read(string name) => File.Exists(Path.Combine(Game, name)) ? File.ReadAllText(Path.Combine(Game, name)) : null;
        /// <summary>A VISE of another version, copied by hand, with a player's own things around it.</summary>
        public Bench Old(string v = "0.9.7", bool mods = true)
        {
            var c = Content(v);
            c.Remove("mods/README.txt"); c.Remove("mods/stream/README.txt"); c["scripts/reminder.luau"] = "-- reminder"; c["plugins/hello.asi"] = "hello"; c.Remove("plugins/.disabled/hello.asi");
            foreach (var (n, t) in c) Put(n, t);
            Put("SHA256SUMS.txt", SumsOf(c));
            if (!mods) return this;
            Put("vise.ini", "[vise]\ntick_hz = 30\n"); Put("ViceHook.ini", "[keys]\nreload_key=1\n"); Put("plugins/other.asi", "another mod"); Put("scripts/other_mod.luau", "other"); Put("scripts/lib/other_lib.luau", "other lib"); Put("scripts/.data/vcl.json", "{}");
            File.Delete(Path.Combine(Game, @"plugins\vise-mnk.asi")); Put("plugins/.disabled/vise-mnk.asi", "vise-mnk " + v);
            return this;
        }
        public string Refused(string what) { var was = Tree(Game); var e = Check.Throws<InstallException>(() => Install(), what); Check.Same(was, Tree(Game), what + ": nothing changed"); Check.That(!e.Changed, what); return e.Message; }
        public void Dispose() { Files.BeforeMove = null; D.Dispose(); }
    }
    static string Tree(string of, Func<string, bool>? only = null) => string.Join("\n", Directory.EnumerateFileSystemEntries(of, "*", SearchOption.AllDirectories).Select(f => Path.GetRelativePath(of, f))
        .Where(n => only is null || only(n)).OrderBy(n => n, StringComparer.Ordinal).Select(n => File.Exists(Path.Combine(of, n)) ? n + ":" + Files.Hash(Path.Combine(of, n)) : n + "\\"));

    // ---- where ---------------------------------------------------------------------------------------------------------------------
    [Test] static void A_game_folder_without_VISE_is_recognised()
    {
        using var d = new Scratch();
        Launcher Look(string folder, params (string Name, byte[] What)[] files)
        {
            foreach (var (n, w) in files) { var f = d.At(folder, n); Directory.CreateDirectory(Path.GetDirectoryName(f)!); File.WriteAllBytes(f, w); }
            return Launchers.Judge(d.At(folder));
        }
        byte[] yes = Exe("XINPUT1_4.dll"), no = Exe("kernel32.dll"), text = B("not a program");
        Check.That(Look("a", ("scarlett.exe", yes), ("scarlett-launcher.exe", no)) is { Fit: LauncherFit.Known, Program: "scarlett.exe" }, "the name is known, and it loads the file that starts VISE");
        Check.That(Look("b", ("scarlett-launcher.exe", yes)).Fit == LauncherFit.Nothing, "a launcher, an installer or a tool is not the program");
        Check.That(Look("c", ("scarlett.exe", no)) is { Fit: LauncherFit.Unsure, Program: "scarlett.exe" } c && c.Text.Contains("may never start"), "a known name that does not load it");
        Check.That(Look("d", ("scarlett.exe", text)).Fit == LauncherFit.Nothing, "a file with the right name that is no program");
        Check.That(Look("e", ("scarlett.exe", Exe("xinput1_4.dll", 0x14C))).Fit == LauncherFit.Nothing, "a 32-bit program");
        Check.That(Look("f", ("MyRenamed.exe", yes)) is { Fit: LauncherFit.Unsure } f && f.Text.Contains("does not know MyRenamed.exe"), "an unknown name: said, never assumed");
        Check.That(Look("g", ("notepad.exe", no)).Fit == LauncherFit.Nothing && Look("h").Fit == LauncherFit.Nothing, "any other folder");
        Check.That(Look("i", ("Kelvaroq.exe", yes), ("scarlett.exe", yes)) is { Fit: LauncherFit.Refused } i && i.Text.Contains("another edition"), "needs another package");
        Check.That(Look("j", ("Ignition.exe", yes)).Fit == LauncherFit.Refused && Look("XSEmu", ("larp.exe", yes)).Fit == LauncherFit.Refused, "several programs");
        Check.That(Look("k", ("darner.exe", yes)).Fit == LauncherFit.Refused && Look("l", (@"bin\larp.exe", yes)).Fit == LauncherFit.Refused && Launchers.Judge(d.At(@"l\bin")).Fit == LauncherFit.Refused, "a layout that is left to the installer of VISE");
        Check.That(Look("m", ("bandaid.exe", yes)) is { Fit: LauncherFit.Refused } m && m.Text.Contains("only opens"), "a program that opens another one");
        Check.That(Look("n", ("common.rpf", text), ("gta6.exe", yes)) is { Fit: LauncherFit.Nothing } n && n.Text.Contains("data of the game"), "the data of the game");
        Check.That(Launchers.Judge(d.Path) is { Fit: LauncherFit.Nothing } o && o.Text.Contains("inside it"), "the right folder is one level deeper");
        Check.That(Launchers.Judge(Environment.GetFolderPath(Environment.SpecialFolder.System)).Fit == LauncherFit.Nothing && Launchers.Judge(Path.GetPathRoot(d.Path)!).Fit == LauncherFit.Nothing, "never Windows or a whole drive");
    }

    // ---- from where ------------------------------------------------------------------------------------------------------------------
    [Test] static void Only_a_tried_official_archive_is_kept()
    {
        var real = ViseSource.Table;
        Check.That(real.Count > 0 && real.All(k => k.Address.StartsWith("https://github.com/letilav0/VISE/releases/download/v", StringComparison.Ordinal) && k.Sha256.Length == 64 && k.Sha256 == k.Sha256.ToUpperInvariant() && k.Size > 0 && GameFolder.Tried.Contains(k.Version)), "the table: official addresses, a hash each, only versions that were played");
        using var d = new Scratch();
        var zip = Archive();
        var net = new FakeGitHub("", zip);
        var got = Source(zip, net).Download(d.At("in")).GetAwaiter().GetResult();
        Check.That(net.Asked.Single() == "https://github.com/letilav0/VISE/releases/download/v1.2.0/" + File120 && Files.Hash(got) == Sha(zip), "one address, one file");
        string Bad(ViseSource s) { var e = Check.Throws<InstallException>(() => s.Download(d.At("bad")).GetAwaiter().GetResult(), "refused"); Check.That(Directory.GetFiles(d.At("bad")).Length == 0, "nothing is left"); return e.Message; }
        var other = (byte[])zip.Clone(); other[^1] ^= 1;
        Check.That(Bad(Source(zip, new FakeGitHub("", other))).Contains("not the one VCL was tried with"), "one bit is another file");
        Check.That(Bad(Source(zip, new FakeGitHub("", zip[..100]))).Contains("not complete") && Bad(Source(zip, new FakeGitHub("", [.. zip, 0]))).Contains("not complete"), "too short, too long");
        Check.That(Bad(Source(zip, new FakeGitHub("", zip) { Code = HttpStatusCode.NotFound })).Contains("404") && Bad(Source(zip, new FakeNetwork(0, ""))).Contains("could not be reached"), "no answer");
        using var stop = new CancellationTokenSource();
        var slow = Source(zip, new FakeGitHub("", zip) { Slow = new Stuck(stop.Cancel) });
        Check.That(Check.Throws<InstallException>(() => slow.Download(d.At("bad"), null, stop.Token).GetAwaiter().GetResult(), "cancelled").Message.Contains("The download was cancelled"), "cancelled");
        string New(string json) => Source(zip, new FakeGitHub(json, zip)).Newest().GetAwaiter().GetResult();
        Check.That(New("""{"tag_name":"v1.2.1"}""") == "1.2.1", "the newest one is read");
        foreach (var bad in new[] { "[]", "{", """{"tag_name":"<b>"}""" }) Check.Throws<InstallException>(() => New(bad), "an odd answer");
    }

    [Test] static void The_archive_is_checked_entry_by_entry()
    {
        using var d = new Scratch();
        string Why(byte[] zip, byte[]? said = null)
        {
            File.WriteAllBytes(d.At("x.zip"), zip);
            var e = Check.Throws<InstallException>(() => Source(said ?? zip).Unpack(d.At("x.zip"), d.At("out")), "refused");
            Check.That(!Directory.EnumerateFiles(d.Path, "*evil*", SearchOption.AllDirectories).Any() && Directory.GetFileSystemEntries(d.Path).Length <= 2, "nothing is written elsewhere");
            return e.Message;
        }
        (string, string)[] With(params (string, string)[] more) { var c = Content("1.2.0"); return [.. c.Select(f => (Top + f.Key, f.Value)), .. more, (Top + "SHA256SUMS.txt", SumsOf(c.Concat(more.Where(m => m.Item1.StartsWith(Top, StringComparison.Ordinal)).Select(m => KeyValuePair.Create(m.Item1[Top.Length..], m.Item2)))))]; }
        Check.That(Why(Archive(), Archive([])).Contains("not the file that was published"), "checked again when it is opened");
        var twin = Archive(); twin[^1] ^= 1; Check.That(Why(twin, Archive()).Contains("not the file that was published"), "of the same size too");
        foreach (var bad in new[] { "../evil.dll", "/evil.dll", "C:/evil.dll", "other/evil.dll", Top + "../evil.dll", Top + "plugins/../../evil.asi", Top + "scripts/lib/../../evil.luau", Top + @"plugins\evil.asi", Top + "evil.dll", Top + "dxgi.dll", Top + "plugins/evil.exe", Top + "scripts/evil.luau", Top + "scripts/.data/evil.luau",
            Top + "plugins/evil.asi:x.asi", Top + "scripts/lib/vcl_evil.luau", Top + "docs/../evil.md", Top + "licenses/evil.txt/", Top + "profiles/evil.json " })
            Check.That(Why(Zip(With((bad, "evil")))).Contains("unexpected"), "a name that no release has: " + bad);
        Check.That(Why(Zip(With((Top + "plugins/VISE-LUAU.asi", Content("1.2.0")["plugins/vise-luau.asi"])))).Contains("twice"), "the same file twice");
        var c = Content("1.2.0"); var sums = SumsOf(c); c["vise_core.dll"] = "changed";
        Check.That(Why(Archive(c, sums)).Contains("damaged: vise_core.dll"), "a file that is not the one of its list");
        c = Content("1.2.0"); c["plugins/more.asi"] = "x"; Check.That(Why(Archive(c, SumsOf(Content("1.2.0")))).Contains("not in its list"), "a file its list does not know");
        c = Content("1.2.0"); c.Remove("tools/vise-manage.py"); Check.That(Why(Archive(c, SumsOf(Content("1.2.0")))).Contains("missing: tools/vise-manage.py"), "a file that is not there");
        c = Content("1.2.0"); c.Remove("plugins/vise-luau.asi"); Check.That(Why(Archive(c)).Contains("missing: plugins/vise-luau.asi"), "a main file that is not there");
        Check.That(Why(Archive(Content("1.3.0"))).Contains("another version"), "another version under this name");
        Check.That(Why(B("not an archive")).Contains("could not be opened") && Why(Zip([(Top + "a", "b")])).Contains("list of files"), "no archive, no list");
    }

    // ---- a clean game ----------------------------------------------------------------------------------------------------------------------
    [Test] static void Installed_in_a_clean_game_and_removed()
    {
        using var b = new Bench();
        string before = Tree(b.Game);
        Check.That(b.Vise.Check() is { State: ViseState.Missing, Ours: false }, "nothing there");
        var r = b.Install();
        var want = Content("1.2.0").Keys.Where(ViseSource.IsPart).ToHashSet();
        foreach (var n in want.Where(n => n != "vise.ini")) Check.Same(Content("1.2.0")[n], b.Read(n), n);
        Check.Same("[vise]\nenable_overlay = true\ntick_hz = 60\nlog_level = info\n\n[luau]\nmax_scripts = 64\n", b.Read("vise.ini"), "the first vise.ini, as the installer of VISE writes it");
        Check.Same("[keys]\r\nreload_key=145\r\n", b.Read("ViceHook.ini"), "and ViceHook.ini");
        Check.That(new[] { "README.md", "Install-VISE.cmd", "optional", "licenses", @"mods\textures", "plugins/vise-menu-settings.json" }.All(n => !Path.Exists(Path.Combine(b.Game, n))), "what the installer of VISE does not copy is not copied");
        var m = GameFolder.ReadObject(Path.Combine(b.Game, ViseInstaller.Manifest))!;
        Check.That(m["schema"] is "vise.installer_manifest.v1" && m["trainer_menu"] is "vise" && ((JArr)m["runner_exes"]!).Single() is "scarlett.exe" && O(m["file_hashes"])["vise_core.dll"] is string h && h == Sha(B("core 1.2.0")).ToLowerInvariant()
            && ((JArr)m["installed_files"]!).OfType<string>().ToHashSet().SetEquals(want.Append("ViceHook.ini")), "the record that VISE's own installer reads");
        Check.That(r.Version == "1.2.0" && r.Notes.Count == 0 && b.Vise.Check() is { State: ViseState.Same, Ours: true, Before: null, Version: "1.2.0" } && GameFolder.HasVise(b.Game), "it is there");
        Check.That(b.Read("dxgi.dll") == "a picture tool" && b.Read(@"mods\car\car.rpf") == "a car", "the rest stays");
        var once = Tree(b.Game); Check.That(b.Install().Written == 0, "again: nothing to do"); Check.Same(once, Tree(b.Game), "again: nothing changed");
        // VCL needs it
        b.Put("scripts/vcl.luau", "vcl");
        Check.That(Check.Throws<InstallException>(() => b.Vise.PutBack(b.Work), "VCL is there").Message.Contains("Remove VCL first"), "VCL leaves first");
        File.Delete(Path.Combine(b.Game, @"scripts\vcl.luau"));
        b.Put("scripts/later.luau", "a mod put later"); Check.That(b.Vise.Check().Others.SequenceEqual(["later.luau"]), "the mods that need VISE are named"); File.Delete(Path.Combine(b.Game, @"scripts\later.luau"));
        b.Vise.PutBack(b.Work);
        Check.Same(before, Tree(b.Game), "removed: the folder is as it was, to the last file and folder");
        Check.That(Check.Throws<InstallException>(() => b.Vise.PutBack(b.Work), "twice").Message.Contains("did not install"), "nothing of ours any more");
    }

    // ---- over an earlier one -----------------------------------------------------------------------------------------------------------------
    [Test] static void An_earlier_VISE_is_updated_and_comes_back()
    {
        foreach (var v in new[] { "0.9.7", "1.0.1", "1.1.0" })
        {
            using var b = new Bench().Old(v);
            string before = Tree(b.Game);
            Check.That(b.Vise.Check() is { State: ViseState.Older, Ours: false } c && c.Version == v && c.Others.Contains("other.asi") && c.Others.Contains("other_mod.luau"), "an earlier one, and the mods that need it");
            var r = b.Install();
            Check.That(r.Backup is not null && b.Vise.Check() is { State: ViseState.Same, Ours: true } s && s.Before == v, "updated from " + v);
            Check.That(b.Read("vise_core.dll") == "core 1.2.0" && b.Read("scripts/lib/audio.luau") == "-- audio 1.2.0", "the new files");
            Check.That(b.Read("vise.ini") == "[vise]\ntick_hz = 30\n" && b.Read("ViceHook.ini") == "[keys]\nreload_key=1\n" && b.Read("plugins/other.asi") == "another mod" && b.Read("scripts/lib/other_lib.luau") == "other lib" && b.Read("scripts/.data/vcl.json") == "{}", "settings and other mods stay");
            Check.That(b.Read("plugins/vise-mnk.asi") is null && b.Read("plugins/.disabled/vise-mnk.asi") == "vise-mnk 1.2.0", "what was switched off stays off, and is the new one");
            Check.That(b.Read("plugins/hello.asi") is null && b.Read("scripts/reminder.luau") is null, "starters that VISE withdrew leave, as with its installer");
            Check.That(b.Read("plugins/vise-menu-settings.json")!.Contains("115"), "the menu keeps its key");
            Check.That(b.Read(Path.Combine(r.Backup!, "vise_core.dll")) == "core " + v, "what was replaced is kept");
            b.Vise.PutBack(b.Work);
            Check.Same(before, Tree(b.Game), $"{v} is back, to the last file");
            Check.That(b.Vise.Check() is { State: ViseState.Older, Ours: false }, "as before");
        }
    }

    [Test] static void A_newer_VISE_gives_way_when_the_player_asks()
    {
        foreach (var v in new[] { "1.2.1", "1.2.2", "1.3.0" })
        {
            using var b = new Bench();
            // files that only the newer one has: one as it came, one that somebody changed, one that the player switched off, one that no list names
            var more = Content(v); more["plugins/vise-new.asi"] = "new " + v; more["scripts/lib/fresh.luau"] = "-- fresh " + v; more["plugins/vise-off.asi"] = "off " + v;
            b.Old(v); foreach (var n in new[] { "plugins/vise-new.asi", "scripts/lib/fresh.luau", "plugins/vise-off.asi" }) b.Put(n, more[n]);
            more.Remove("mods/README.txt"); more.Remove("mods/stream/README.txt"); b.Put("SHA256SUMS.txt", SumsOf(more));
            b.Put("scripts/lib/fresh.luau", "changed by hand"); File.Move(Path.Combine(b.Game, @"plugins\vise-off.asi"), Path.Combine(b.Game, @"plugins\.disabled\vise-off.asi")); b.Put("plugins/vise-alone.asi", "from a test build"); b.Put("scripts/vcl.luau", "vcl");
            var before = Tree(b.Game);
            Check.That(b.Refused("not asked").Contains("newer than 1.2.0"), "never by itself");
            var r = b.Install(true);
            Check.That(b.Vise.Check() is { State: ViseState.Same, Ours: true } c && c.Before == v, v + " gave way");
            foreach (var n in new[] { "vise_core.dll", "xinput1_4.dll", "ViceHook.dll", "plugins/vise-luau.asi", "plugins/vise-menu.asi", "scripts/lib/ui_kit.luau", "scripts/lib/audio.luau", "profiles/1.0.2.1.json" }) Check.Same(Content("1.2.0")[n], b.Read(n), n);
            Check.That(b.Read("plugins/vise-new.asi") is null && b.Read("plugins/.disabled/vise-off.asi") is null && b.Read(Path.Combine(r.Backup!, @"plugins\vise-new.asi")) == "new " + v, "a plugin of the newer one does not stay under the older one, and is in the copy");
            Check.That(b.Read("scripts/lib/fresh.luau") == "changed by hand" && b.Read("plugins/vise-alone.asi") == "from a test build" && r.Notes.Any(n => n.Contains("fresh.luau")) && r.Notes.Any(n => n.Contains("vise-alone.asi")), "what cannot be named for sure stays, and is told: " + string.Join(" | ", r.Notes));
            Check.That(b.Read("vise.ini") == "[vise]\ntick_hz = 30\n" && b.Read("plugins/other.asi") == "another mod" && b.Read("scripts/other_mod.luau") == "other" && b.Read("scripts/vcl.luau") == "vcl" && b.Read("scripts/.data/vcl.json") == "{}", "settings, other mods, VCL and its data stay");
            var sums = O(O(Json.Parse(B(b.Read(".vise-install-manifest.json")!)))["file_hashes"]); Check.That(!sums.ContainsKey("plugins/vise-new.asi"), "the record of VISE's own installer does not name what left");
            Check.That(b.Install().Written == 0, "again: nothing to do");
            b.Vise.PutBack(b.Work); Check.Same(before, Tree(b.Game), v + " comes back, to the last file");
        }
        using (var b = new Bench().Old("1.2.1")) { b.Put("darner.exe", "x"); var was = Tree(b.Game); var e = Check.Throws<InstallException>(() => b.Install(true), "a launcher with an arrangement of its own"); Check.That(e.Message.Contains("installer of VISE") && e.Message.Contains("1.2.0"), e.Message); Check.Same(was, Tree(b.Game), "nothing changed"); }
        using (var b = new Bench().Old("1.2.1")) { b.Running = [new("scarlett.exe", Path.Combine(b.Game, "scarlett.exe"))]; Check.That(Check.Throws<InstallException>(() => b.Install(true), "running").Message.Contains("Close the game"), "not while it runs"); }
    }

    [Test] static void Going_down_cut_half_way_can_be_finished()
    {
        // a power cut, then "finish"
        using var x = new Bench().Old("1.2.1"); int k = 0;
        Files.BeforeMove = f => { if (f.EndsWith("vise-luau.asi", StringComparison.Ordinal) && ++k == 2) throw new PowerCut(); }; try { x.Install(true); } catch (PowerCut) { } Files.BeforeMove = null;
        Check.That(x.Vise.Check().State == ViseState.HalfWay && x.Read("xinput1_4.dll") is null, "cut: VISE is off");
        x.Install(); Check.That(x.Vise.Check() is { State: ViseState.Same, Before: "1.2.1" }, "finished");
    }

    [Test] static void A_VISE_too_old_for_VCL_does_not_come_back_under_it()
    {
        using var b = new Bench().Old("0.9.5");
        b.Install(); b.Put("scripts/vcl.luau", "vcl");
        var was = Tree(b.Game);
        var e = Check.Throws<InstallException>(() => b.Vise.PutBack(b.Work), "VCL is there, and does not work with 0.9.5");
        Check.That(e.Message.Contains("0.9.5") && e.Message.Contains("Remove VCL first"), e.Message); Check.Same(was, Tree(b.Game), "nothing changed");
        File.Delete(Path.Combine(b.Game, @"scripts\vcl.luau")); b.Vise.PutBack(b.Work); Check.Same("core 0.9.5", b.Read("vise_core.dll"), "without VCL it comes back");
    }

    [Test] static void Settings_kept_beside_the_scripts_are_not_hidden_by_new_ones()
    {
        using var b = new Bench().Old();
        File.Delete(Path.Combine(b.Game, "vise.ini")); b.Put("scripts/vise.ini", "[vise]\ntick_hz = 30\n");
        b.Install();
        Check.That(b.Read("vise.ini") is null && b.Read("scripts/vise.ini")!.Contains("30"), "VISE reads the one beside the program first: none is made there");
    }

    [Test] static void What_somebody_changed_is_kept()
    {
        using var b = new Bench().Old();
        b.Put("scripts/lib/audio.luau", "my own audio"); b.Put("plugins/vise-luau.asi", "my own build"); b.Put("plugins/locales/vi.json", "my own words"); b.Put("mods/README.txt", "mine"); File.Delete(Path.Combine(b.Game, @"plugins\vise-menu.asi"));
        b.Put("mods/thing.asi", "loaded in another way");
        var r = b.Install();
        Check.That(b.Read("scripts/lib/audio.luau") == "my own audio" && b.Read("plugins/locales/vi.json") == "my own words" && b.Read("mods/README.txt") == "mine", "a script, words, a note");
        Check.That(b.Read("plugins/vise-luau.asi") == "vise-luau 1.2.0" && b.Read(Path.Combine(r.Backup!, @"plugins\vise-luau.asi")) == "my own build", "a plugin of VISE must be of its version: the other one is in the copy");
        Check.That(b.Read("plugins/vise-menu.asi") is null && b.Read("plugins/vise-menu-settings.json") is null, "a player without the menu does not get it");
        Check.That(r.Notes.Any(n => n.Contains("scripts/lib/audio.luau")) && r.Notes.Any(n => n.Contains("plugins/vise-luau.asi")) && r.Notes.Any(n => n.Contains(@"mods\thing.asi")), "and all of it is said: " + string.Join(" | ", r.Notes));
        // changed after the installation
        b.Put("scripts/examples/demo.luau", "played with"); b.Put("vise.ini", "[vise]\ntick_hz = 10\n");
        var back = b.Vise.PutBack(b.Work);
        Check.That(b.Read("scripts/examples/demo.luau") == "played with" && back.Notes.Single().Contains("demo.luau") && b.Read("vise.ini")!.Contains("10") && b.Read("vise_core.dll") == "core 0.9.7", "the way back leaves what was changed since, and names it");
    }

    [Test] static void What_VCL_does_not_touch()
    {
        using (var b = new Bench().Old("1.2.1")) Check.That(b.Vise.Check().State == ViseState.Newer && b.Refused("newer").Contains("newer than 1.2.0"), "a newer VISE is left alone");
        using (var b = new Bench().Old("1.2.0")) Check.That(b.Vise.Check().State == ViseState.Same && b.Refused("same").Contains("already here"), "the same one too");
        using (var b = new Bench().Old()) { File.Delete(Path.Combine(b.Game, "vise-bundle.json")); Check.That(b.Vise.Check().State == ViseState.Unknown && b.Refused("unknown").Contains("could not be read"), "no version, no guess"); }
        using (var b = new Bench()) { b.Put("xinput1_4.dll", "a tool for gamepads"); Check.That(b.Refused("another door").Contains("Another tool"), "the xinput1_4.dll of another tool"); }
        using (var b = new Bench()) { b.Running = [new("scarlett.exe", Path.Combine(b.Game, "scarlett.exe"))]; Check.That(b.Refused("running").Contains("Close the game"), "while it runs"); }
        using (var b = new Bench().Old())
        {
            b.Install(); b.Running = [new("scarlett.exe", "")];
            Check.That(Check.Throws<InstallException>(() => b.Vise.PutBack(b.Work), "running").Message.Contains("Close the game"), "nor the way back"); b.Running = Nobody;
            b.Put("vise_core.dll", "core 1.2.1"); b.Put("vise-bundle.json", """{"version":"1.2.1"}"""); var was = Tree(b.Game);
            Check.That(b.Vise.Check() is { State: ViseState.Newer, Ours: false } && Check.Throws<InstallException>(() => b.Vise.PutBack(b.Work), "changed").Message.Contains("changed since"), "updated by its own installer since: not ours any more"); Check.Same(was, Tree(b.Game), "nothing changed");
        }
        using (var b = new Bench().Old())
        {
            using (new FileStream(Path.Combine(b.Game, @"plugins\vise-vfs.asi"), FileMode.Open, FileAccess.Read, FileShare.Read)) Check.That(b.Refused("locked").Contains("does not let VCL write"), "a file in use");
            Directory.CreateDirectory(Path.Combine(b.Game, "vcl-write-test.tmp"));
            Check.That(b.Refused("no right to write").Contains("administrator rights"), "a folder that refuses writing is explained");
        }
        using (var b = new Bench())
        {
            Directory.CreateDirectory(b.D.At("elsewhere"));
            Process.Start(new ProcessStartInfo("cmd.exe", $"/c mklink /J \"{Path.Combine(b.Game, "plugins")}\" \"{b.D.At("elsewhere")}\"") { CreateNoWindow = true, UseShellExecute = false, RedirectStandardOutput = true })!.WaitForExit();
            Check.That(Directory.Exists(Path.Combine(b.Game, "plugins")) && b.Refused("a link").Contains("link to another place") && Directory.GetFileSystemEntries(b.D.At("elsewhere")).Length == 0, "nothing is written through a link");
            Directory.Delete(Path.Combine(b.Game, "plugins"));
        }
        using (var b = new Bench().Old()) { File.Move(Path.Combine(b.Game, "xinput1_4.dll"), Path.Combine(b.Game, "xinput1_4.dll.off")); var r = b.Install(); Check.That(b.Read("xinput1_4.dll") is null && b.Read("xinput1_4.dll.off")!.Contains("1.2.0") && r.Notes.Any(n => n.Contains("switched off")), "a VISE that was switched off stays off"); }
    }

    // ---- everything or nothing ----------------------------------------------------------------------------------------------------------------------
    /// <summary>Runs "act" again and again, stopped a file later each time, until it goes to its end.</summary>
    static int CutEverywhere(Func<Bench> make, Action<Bench> act, Func<Exception> fault, Action<Bench, string, Exception> after, int step = 1)
    {
        for (int cut = 1; ; cut += step)
        {
            using var b = make();
            var before = Tree(b.Game);
            int n = 0;
            Files.BeforeMove = _ => { if (++n == cut) throw fault(); };
            try { act(b); return cut - 1; }
            catch (Exception e) when (e is InstallException or PowerCut) { Files.BeforeMove = null; after(b, before, e); }
        }
    }
    sealed class PowerCut : Exception;

    [Test] static void Stopped_at_any_file_everything_is_back()
    {
        void Same(Bench b, string before, Exception e) { Check.That(e is InstallException { Changed: false }, "said as unchanged"); Check.Same(before, Tree(b.Game), "as before: " + e.Message); }
        static Exception Full() => new IOException("There is not enough space on the disk.");
        int first, update, copied;
        using (var b = new Bench()) first = b.Install().Written + 2;                                        // and the two records
        using (var b = new Bench().Old()) { var r = b.Install(); update = r.Written + 2 - 2; copied = Directory.EnumerateFiles(Path.Combine(b.Game, r.Backup!), "*", SearchOption.AllDirectories).Count() - 1; }        // the two starters that leave are not copies, nor is the note of the copy
        Check.Same($"{first}", $"{CutEverywhere(() => new Bench(), b => b.Install(), Full, Same)}", "a first installation, at each file");
        Check.Same($"{update + copied}", $"{CutEverywhere(() => new Bench().Old(), b => b.Install(), Full, Same)}", "an update, at each file and at each copy");
        Check.That(CutEverywhere(() => new Bench().Old("1.2.1"), b => b.Install(true), Full, Same, 3) > 10, "from a newer one too, at one file in three");
        Check.That(CutEverywhere(() => { var b = new Bench().Old(); b.Install(); return b; }, b => b.Vise.PutBack(b.Work), Full, Same, 3) > copied, "the way back too, at one file in three");
    }

    [Test] static void After_a_power_cut_VISE_is_off_and_comes_back()
    {
        int half = 0;
        void Later(Bench b, string before, Exception e)
        {
            if (b.Vise.Check().State != ViseState.HalfWay) { Check.Same(before, Tree(b.Game, n => !n.StartsWith("vcl-vise-backup-", StringComparison.Ordinal)), "cut before the first change"); return; }
            Check.That(b.Read("xinput1_4.dll") is null, "half a VISE never starts");
            if (half++ % 2 == 0) { b.Vise.PutBack(b.Work); Check.Same(before, Tree(b.Game, n => !n.EndsWith(".vcl-new", StringComparison.Ordinal)), "put back"); }
            else { b.Install(); Check.That(b.Vise.Check() is { State: ViseState.Same, Ours: true } && b.Read("vise_core.dll") == "core 1.2.0", "or finished"); b.Vise.PutBack(b.Work); Check.Same(before, Tree(b.Game), "and still able to go back"); }
        }
        CutEverywhere(() => new Bench().Old(), b => b.Install(), () => new PowerCut(), Later, 3);
        Check.That(half >= 6, $"cut at one file in three ({half})");
        half = 0; CutEverywhere(() => new Bench(), b => b.Install(), () => new PowerCut(), Later, 3); Check.That(half >= 6, $"the first time too ({half})");
        // somebody else finished the work since
        using var x = new Bench().Old(); int k = 0;
        Files.BeforeMove = f => { if (f.EndsWith("vise-luau.asi", StringComparison.Ordinal) && ++k == 2) throw new PowerCut(); }; try { x.Install(); } catch (PowerCut) { } Files.BeforeMove = null;
        foreach (var (n, t) in Content("1.2.1")) x.Put(n, t);
        var said = x.Vise.PutBack(x.Work); Check.That(x.Read("vise_core.dll") == "core 1.2.1" && x.Read("xinput1_4.dll")!.Contains("1.2.1") && said.Notes.Single().Contains("left as they are"), "files put by another program since are not touched");
    }

    [Test] static void When_even_the_way_back_is_refused()
    {
        int whole = 0, off = 0;
        for (int from = 1; ; from += 4)
        {
            using var b = new Bench().Old();
            var before = Tree(b.Game); int n = 0, m = from;
            Files.BeforeMove = _ => { if (++n >= m) throw new IOException("The disk is gone."); };                 // from this file on, nothing can be written
            try { b.Install(); break; }
            catch (InstallException e)
            {
                Files.BeforeMove = null;
                if (!e.Changed) { whole++; Check.Same(before, Tree(b.Game), "nothing was changed yet"); continue; }
                off++;
                Check.That(e.Message.Contains("switched off") && e.Message.Contains("Put back what was there") && b.Vise.Check().State == ViseState.HalfWay && b.Read("xinput1_4.dll") is null, "off, known, and said");
                b.Vise.PutBack(b.Work); Check.Same(before, Tree(b.Game), "put back when the disk is there again");
            }
        }
        Check.That(whole > 2 && off > 2, $"both happened ({whole}, {off})");
    }

    [Test] static void A_repair_keeps_the_first_way_back()
    {
        using var b = new Bench().Old();
        var before = Tree(b.Game); b.Install();
        File.Delete(Path.Combine(b.Game, "vise_core.dll")); b.Put("plugins/vise-luau.asi", "damaged");
        Check.That(b.Vise.Check() is { State: ViseState.Broken, Lost: ["vise_core.dll", "plugins/vise-luau.asi"] }, "what is gone is named");
        var r = b.Install(); Check.That(r.Written == 2 && b.Vise.Check() is { State: ViseState.Same, Before: "0.9.7" }, $"two files ({r.Written})");
        b.Vise.PutBack(b.Work);
        Check.Same(before, Tree(b.Game, n => !n.StartsWith("vcl-vise-backup-", StringComparison.Ordinal)), "0.9.7 is still the way back");
    }

    [Test] static void A_damaged_record_never_names_a_file_of_others()
    {
        using var b = new Bench(); b.Install();
        var file = Path.Combine(b.Game, ViseInstaller.Record); var o = GameFolder.ReadObject(file)!;
        foreach (var n in new[] { "saves.dat", "../outside.txt", "dxgi.dll", "scripts/lib/vcl_core.luau", "scarlett.exe" }) O(o["files"])[n] = new JObj { ["is"] = Sha(B(n == "saves.dat" ? "mine" : "a picture tool")), ["was"] = null, ["in"] = null };
        b.D.Write("outside.txt", "a picture tool"); File.WriteAllText(file, Json.Write(o));
        b.Vise.PutBack(b.Work);
        Check.That(b.Read("saves.dat") == "mine" && b.Read("dxgi.dll") == "a picture tool" && File.Exists(b.D.At("outside.txt")) && File.Exists(Path.Combine(b.Game, "scarlett.exe")), "only files of VISE leave");
    }

    // ---- as the pages do it ---------------------------------------------------------------------------------------------------------------------------
    [Test] static void The_pages_install_VISE_then_VCL()
    {
        using var d = new Scratch();
        var zip = Archive(); var net = new FakeGitHub("""{"tag_name":"v1.2.1"}""", zip); var shell = new FakeShell(); var data = new AppData(d.At("data")); IReadOnlyList<RunningProgram> running = Nobody;
        var payload = Path.Combine(Path.GetDirectoryName(Program.Here)!, "payload");
        var desk = new Desk(d.At("program"), payload, data, new StudioService(Path.Combine(payload, "studio"), d.At("pages"), "https://studio.vcl.example"), shell, "0.2.0", new Updates(null, net), () => running, [d.At("disk")], Source(zip, net));
        JObj Ask(string name, params (string, object?)[] args) { var a = new JObj(); foreach (var (k, v) in args) a[k] = v; return desk.Call(name, a).GetAwaiter().GetResult(); }
        object? Do(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is true, $"{name}: {r.Get("error")}"); return r["value"]; }
        string Refused(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is false, name + " should be refused"); return (string)r["error"]!; }

        var game = d.At(@"disk\My game"); Directory.CreateDirectory(game); File.WriteAllBytes(Path.Combine(game, "renamed.exe"), Exe("xinput1_4.dll"));
        Check.That(O(Do("vise.state"))["state"] is "nogame" && Refused("vise.install").Contains("Choose the folder"), "no game yet");
        var u = O(O(Do("game.use", ("path", game)))["unsure"]);
        Check.That(u["program"] is "renamed.exe" && data.Text("game") == "", "not sure: it asks, and keeps nothing");
        Check.That(O(O(Do("game.use", ("path", game), ("sure", true)))["game"])["viseState"] is "missing", "the player is sure");
        Do("game.forget"); File.Move(Path.Combine(game, "renamed.exe"), Path.Combine(game, "scarlett.exe"));
        Check.That(((JArr)Do("game.find")!).Count == 0 && ((JArr)Do("game.launchers")!).Single() is string found && found == game, "found on the disk, apart from the folders that have VISE");
        Check.That(Refused("game.use", ("path", d.At("data"))).Contains("VISE was not found here"), "any other folder is refused as before");
        Do("game.use", ("path", Path.Combine(game, "scarlett.exe")));
        var needs = ((JArr)Do("requirements")!).Select(O).ToList(); Check.That(needs.Single(n => n["id"] is "game")["state"] is "found" && needs.Single(n => n["id"] is "vise")["state"] is "missing", "the game is there, VISE is not");
        Check.That(((JArr)Do("diagnostics.run")!).Select(O).Any(f => f["id"] is "vise" && f["state"] is "bad") && Refused("mod.install").Contains("VISE was not found"), "VCL waits for VISE");
        var s = O(Do("vise.state")); Check.That(s["can"] is "install" && s["undo"] is null && s["offer"] is "1.2.0" && s["newest"] is null && net.Asked.Count == 0, "offered, and nothing was asked of the network");
        running = [new("scarlett.exe", Path.Combine(game, "scarlett.exe"))]; Check.That(Refused("vise.install").Contains("Close the game") && net.Asked.Count == 0, "refused before the download"); running = Nobody;
        var r = O(Do("vise.install")); Check.That(r["version"] is "1.2.0" && net.Asked.Count == 1 && !Directory.Exists(data.Vise) && shell.Did.Contains("tell vise"), "installed, and what was downloaded is deleted");
        Check.That(O(O(Do("state"))["game"])["viseState"] is "fine" && O(Do("vise.state"))["undo"] is "remove", "known");
        Do("mod.install"); Check.That(Refused("vise.undo").Contains("Remove VCL first"), "VCL is installed on it");
        s = O(Do("vise.latest")); Check.That(s["newest"] is "1.2.1" && s["newer"] is true && s["offer"] is "1.2.0", "a newer one is told, never taken");
        Do("mod.remove"); Do("vise.undo"); Check.That(O(Do("vise.state"))["can"] is "install" && O(Do("state"))["game"] is not null, "removed; the game folder is still the one that was chosen");
        // stopped by the player
        var cancelled = new FakeGitHub("", zip) { Slow = new Stuck(() => { }) }; var other = new Desk(d.At("program"), payload, data, new StudioService(Path.Combine(payload, "studio"), d.At("pages"), "https://studio.vcl.example"), shell, "0.2.0", new Updates(null, net), () => running, [d.At("disk")], Source(zip, cancelled));
        var going = other.Call("vise.install", []); while (cancelled.Asked.Count == 0) Thread.Sleep(5); other.Call("vise.cancel", []).GetAwaiter().GetResult();
        Check.That(((string)going.GetAwaiter().GetResult()["error"]!).Contains("cancelled") && !File.Exists(Path.Combine(game, "vise_core.dll")) && !Directory.Exists(data.Vise), "cancelled: nothing is left");
    }

    /// <summary>Only when it is asked for: VCL_TEST_VISE is "download", or the path of the official archive on this disk; VCL_TEST_VISE_OLD, a folder that holds the files of an earlier VISE; VCL_TEST_VISE_GAME, a real game folder, only looked at.</summary>
    [Test] static void The_real_archive_when_it_is_asked_for()
    {
        if (Environment.GetEnvironmentVariable("VCL_TEST_VISE") is not { Length: > 0 } said) return;
        using var b = new Bench();
        var source = new ViseSource();
        var file = said == "download" ? source.Download(b.D.At("real")).GetAwaiter().GetResult() : said;
        Check.That(new FileInfo(file).Length == source.Offer.Size && Files.Hash(file) == source.Offer.Sha256, "the published archive");
        var bundle = source.Unpack(file, b.D.At("unpacked real"));
        Console.WriteLine($"      {(said == "download" ? "downloaded from " + source.Offer.Address : "read from the disk")}: {bundle.Files.Count} files for the game, {Files.Size(bundle.Files.Values.Sum(f => new FileInfo(f.Path).Length))}");
        void Round(string what)
        {
            var v = new ViseInstaller(b.Game, source, null, () => Nobody);
            var before = Tree(b.Game); var t = Stopwatch.StartNew(); var r = v.Install(bundle, b.Work); var took = t.ElapsedMilliseconds;
            Check.That(v.Check() is { State: ViseState.Same, Ours: true } && GameFolder.JudgeVise(b.Game).Fit == GameFolder.ViseFit.Fine, what + ": there");
            Console.WriteLine($"      {what}: {r.Written} files written in {took} ms, {r.Notes.Count} notes{string.Concat(r.Notes.Select(n => "\n        - " + n))}");
            v.PutBack(b.Work); Check.Same(before, Tree(b.Game), what + ": and back, to the last file");
        }
        Check.Same($"{bundle.Files.Values.Sum(f => new FileInfo(f.Path).Length)}", $"{source.Offer.Placed}", "what the page says of its weight");
        if (Environment.GetEnvironmentVariable("VCL_TEST_VISE_GAME") is { Length: > 0 } real) Console.WriteLine($"      {Launchers.Judge(real)} / {new ViseInstaller(real, source).Check() with { Others = [] }}");
        Round("a game without VISE");
        if (Environment.GetEnvironmentVariable("VCL_TEST_VISE_OLD") is not { Length: > 0 } old) return;
        foreach (var f in Directory.EnumerateFiles(old, "*", SearchOption.AllDirectories)) { var to = Path.Combine(b.Game, Path.GetRelativePath(old, f)); Directory.CreateDirectory(Path.GetDirectoryName(to)!); File.Copy(f, to, true); }
        Round("over VISE " + GameFolder.ViseVersion(b.Game));
    }
}
