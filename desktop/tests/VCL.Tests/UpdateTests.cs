// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>GitHub as the test wants it: a list, and one file.</summary>
sealed class FakeGitHub(string list, byte[] file) : HttpMessageHandler
{
    public string List = list;
    public byte[] File = file;
    public readonly byte[] Whole = file;
    public List<string> Asked = [];
    public HttpStatusCode Code = HttpStatusCode.OK;
    public Stream? Slow;
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken stop)
    {
        Asked.Add(request.RequestUri!.ToString());
        if (request.RequestUri.Host == "api.github.com") return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(List) });
        return Task.FromResult(new HttpResponseMessage(Code) { Content = Slow is null ? new ByteArrayContent(File) : new StreamContent(Slow) });
    }
}
/// <summary>A connection that gives a little, then nothing until it is cancelled.</summary>
sealed class Stuck(Action begun) : MemoryStream
{
    bool first = true;
    public override async ValueTask<int> ReadAsync(Memory<byte> to, CancellationToken stop = default) { if (first) { first = false; to.Span[..10].Clear(); return 10; } begun(); await Task.Delay(-1, stop); return 0; }
}

static class UpdateTests
{
    static JObj O(object? v) => (JObj)v!;
    static string Sha(byte[] b) => Convert.ToHexString(SHA256.HashData(b));
    static string List(string name, byte[] file, string? hash = null, long? size = null, string version = "0.3.0") => $$"""
        [{"tag_name":"v{{version}}","name":"n","body":"b","draft":false,"prerelease":false,"published_at":"2027-01-10T10:00:00Z","html_url":"https://github.com/is2baad/Vice-Coast-Living/releases/tag/v{{version}}","assets":[{"name":"{{name}}","size":{{size ?? file.Length}}{{(hash == "" ? "" : $",\"digest\":\"sha256:{hash ?? Sha(file)}\"")}}}]}]
        """;

    /// <summary>A small VCL: a program, a folder, the version of the mod, and the list of its files.</summary>
    static Dictionary<string, string> Small(string version, params (string, string)[] more)
    {
        var f = new Dictionary<string, string> { ["VCL.exe"] = "program " + version, ["VCL.Core.dll"] = "core " + version, ["payload/mod/VERSION"] = version + "\n", ["payload/studio/index.html"] = "<p>" + version };
        foreach (var (k, v) in more) f[k] = v;
        f["files.sha256"] = string.Join("\n", f.OrderBy(x => x.Key, StringComparer.Ordinal).Select(x => Sha(Encoding.UTF8.GetBytes(x.Value)) + "  " + x.Key)) + "\n";
        return f;
    }
    static void Put(string folder, Dictionary<string, string> files) { foreach (var (n, t) in files) { var f = Path.Combine(folder, n.Replace('/', '\\')); Directory.CreateDirectory(Path.GetDirectoryName(f)!); File.WriteAllText(f, t); } }
    static byte[] Zip(Dictionary<string, string> files, string top = "VCL/", params (string, string)[] raw)
    {
        using var m = new MemoryStream();
        using (var z = new ZipArchive(m, ZipArchiveMode.Create, true))
            foreach (var (n, t) in files.Select(x => (top + x.Key, x.Value)).Append((top + "portable.txt", "p")).Concat(raw)) { using var w = new StreamWriter(z.CreateEntry(n).Open(), new UTF8Encoding(false)); w.Write(t); }
        return m.ToArray();
    }
    static string Picture(string folder) => string.Join("|", Directory.EnumerateFiles(folder, "*", SearchOption.AllDirectories).Select(f => Path.GetRelativePath(folder, f) + "=" + File.ReadAllText(f)).OrderBy(x => x, StringComparer.Ordinal));

    sealed class Bench : IDisposable
    {
        public readonly Scratch D = new(); public readonly FakeShell Shell = new(); public readonly AppData Data; public Desk Desk; public readonly string Program, Game; public IReadOnlyList<RunningProgram> Running = [];
        public Bench(HttpMessageHandler net, bool installed)
        {
            Game = InstallTests.NewGame(D); Data = new AppData(D.At("data")); Program = D.At("program");
            Put(Program, Small("0.1.1"));
            File.WriteAllText(Path.Combine(Program, installed ? "unins000.exe" : "portable.txt"), "x");
            var payload = Path.Combine(Path.GetDirectoryName(Tests.Program.Here)!, "payload");
            Open = v => Desk = new Desk(Program, payload, Data, new StudioService(Path.Combine(payload, "studio"), D.At("pages"), "https://studio.vcl.example"), Shell, v, new Updates(null, net), () => Running, [D.Path]);
            Desk = Open("0.1.1");
        }
        /// <summary>VCL closed and opened again, on the same data.</summary>
        public readonly Func<string, Desk> Open;
        public JObj Ask(string name, params (string, object?)[] args) { var a = new JObj(); foreach (var (k, v) in args) a[k] = v; return Desk.Call(name, a).GetAwaiter().GetResult(); }
        public object? Do(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is true, $"{name}: {r.Get("error")}"); return r["value"]; }
        public string Refused(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is false, name + " should be refused"); return (string)r["error"]!; }
        public void Dispose() => D.Dispose();
    }

    [Test] static void An_installed_copy_gets_the_checked_setup()
    {
        var file = Encoding.UTF8.GetBytes("a setup"); var net = new FakeGitHub(List("VCL-Setup.exe", file), file);
        using var b = new Bench(net, true);
        Check.That(b.Refused("updates.start").Contains("Check for updates first") && b.Refused("updates.apply").Contains("not ready") && net.Asked.Count == 0, "nothing without a check, and nothing is asked of the network");
        var s = O(b.Do("updates.check"));
        Check.That(s["newer"] is "0.3.0" && s["ready"] is "7 bytes", "offered");
        Check.That(net.Asked.Count == 1, "a check downloads no program");
        var r = O(b.Do("updates.start"));
        Check.That(r["version"] is "0.3.0" && r["game"] is false && b.Shell.Planned is null, "ready, and not started");
        Check.Same("https://github.com/is2baad/Vice-Coast-Living/releases/download/v0.3.0/VCL-Setup.exe", net.Asked[1], "from the page of the project");
        Check.That(b.Shell.Did.Contains("tell updating"), "with its progress");
        b.Do("updates.apply");
        Check.That(b.Shell.Planned is { Setup: true, Version: "0.3.0", Game: null } p && File.ReadAllText(p.File) == "a setup" && p.File.StartsWith(b.Data.Updates), "started from the folder of the data");
        Check.Same("0.3.0", b.Data.Text("updates.pending"), "remembered for the next start");
        var after = O(b.Do("updates.result"));
        Check.That(after["done"] is false && after["version"] is "0.3.0" && b.Do("updates.result") is null, "an update that did not happen is said once");
    }

    [Test] static void A_new_version_is_still_told_after_a_restart()
    {
        var file = Encoding.UTF8.GetBytes("a setup"); var net = new FakeGitHub(List("VCL-Setup.exe", file), file);
        using var b = new Bench(net, true);
        b.Open("0.1.1");
        Check.That(O(b.Do("updates.state"))["checked"] is false, "nothing is known before the first check");
        b.Do("updates.check"); b.Open("0.1.1");
        var s = O(b.Do("updates.state"));
        Check.That(s["newer"] is "0.3.0" && s["ready"] is "7 bytes" && s["checked"] is true && net.Asked.Count == 1, "told again, and GitHub was not asked");
        Check.That(b.Refused("updates.verify").Contains("Check for updates first"), "a file is never judged with a list of the disk");
        // the list on the disk chooses nothing: it is asked again when the player presses Update
        File.WriteAllText(b.Data.Releases, File.ReadAllText(b.Data.Releases).Replace(Sha(file), Sha([1])).Replace("0.3.0", "0.9.0")); b.Open("0.1.1");
        Check.That(O(b.Do("updates.state"))["newer"] is "0.9.0", "the trial is right");
        Check.That(O(b.Do("updates.start"))["version"] is "0.3.0" && net.Asked.Count == 3 && net.Asked[1].StartsWith(Updates.Address) && net.Asked[2].Contains("/v0.3.0/"), "the version and the fingerprint are those of GitHub");
        net.List = List("VCL-Setup.exe", file, version: "0.4.0"); b.Open("0.1.1");
        Check.That(O(b.Do("updates.start"))["version"] is "0.4.0", "a version published meanwhile is the one that is taken");
        // up to date: it stays said for a day, then VCL no longer claims to know
        b.Open("0.4.0");
        Check.That(O(b.Do("updates.state")) is { } now && now["newer"] is null && now["checked"] is true, "up to date");
        foreach (var last in (string[])["2026-01-01 10:00", "2999-01-01 10:00", "?"]) { b.Data.Set("updates.last", last); b.Open("0.4.0"); Check.That(O(b.Do("updates.state"))["checked"] is false, "no longer known: " + last); b.Open("0.1.1"); Check.That(O(b.Do("updates.state"))["newer"] is "0.4.0", "a newer version is still one: " + last); }
        foreach (var bad in (string[])["", "{", "{}", "[1]"]) { File.WriteAllText(b.Data.Releases, bad); b.Open("0.1.1"); Check.That(O(b.Do("updates.state"))["newer"] is null, "a damaged list is nothing: " + bad); }
        b.Do("updates.check"); b.Open("0.1.1");
        Check.That(O(b.Do("updates.state"))["newer"] is "0.4.0", "and the next check repairs it");
    }

    [Test] static void Only_the_published_file_is_kept()
    {
        byte[] file = Encoding.UTF8.GetBytes("a setup"), other = Encoding.UTF8.GetBytes("a setuq");
        void Bad(string what, FakeGitHub net, string words)
        {
            using var b = new Bench(net, true);
            b.Do("updates.check");
            var said = b.Refused("updates.start");
            Check.That(said.Contains(words), what + ": " + said);
            Check.That(!Directory.Exists(b.Data.Updates) || !Directory.EnumerateFiles(b.Data.Updates).Any(), what + ": nothing is left");
            b.Refused("updates.apply");
            Check.That(b.Shell.Planned is null, what + ": nothing is started");
        }
        Bad("another content", new(List("VCL-Setup.exe", file), other), "not the one GitHub published");
        Bad("cut", new(List("VCL-Setup.exe", file), file[..4]), "not complete");
        Bad("longer than announced", new(List("VCL-Setup.exe", file), [.. file, .. new byte[200000]]), "not complete");
        Bad("no fingerprint", new(List("VCL-Setup.exe", file, ""), file), "no fingerprint");
        Bad("too big", new(List("VCL-Setup.exe", file, null, Updates.Most + 1), file), "fingerprint");
        Bad("another file", new(List("Other.exe", file), file), "has no file");
        Bad("not there", new(List("VCL-Setup.exe", file), file) { Code = HttpStatusCode.NotFound }, "404");
    }

    [Test] static void A_download_can_be_cancelled()
    {
        var file = new byte[1000]; Bench? b = null;
        var net = new FakeGitHub(List("VCL-Setup.exe", file), file); net.Slow = new Stuck(() => b!.Do("updates.cancel"));
        using (b = new Bench(net, true))
        {
            b.Do("updates.check");
            Check.That(b.Refused("updates.start").Contains("cancelled") && !Directory.EnumerateFiles(b.Data.Updates).Any(), "cancelled, and nothing is left");
            net.Slow = null;
            b.Do("updates.start");
        }
    }

    [Test] static void The_game_goes_along_only_when_it_can()
    {
        var file = Encoding.UTF8.GetBytes("a setup"); using var b = new Bench(new FakeGitHub(List("VCL-Setup.exe", file), file), true);
        b.Do("game.use", ("path", b.Game)); b.Do("updates.check");
        Check.That(O(b.Do("updates.start"))["game"] is false, "no mod in the game: only the program");
        b.Do("mod.install");
        b.Running = [new("Game.exe", Path.Combine(b.Game, "Game.exe"))];
        Check.That(b.Refused("updates.start").Contains("Close the game"), "not while the game runs");
        b.Running = [];
        Check.That(O(b.Do("updates.start"))["game"] is true, "the mod goes along");
        b.Running = [new("Game.exe", Path.Combine(b.Game, "Game.exe"))];
        Check.That(b.Refused("updates.apply").Contains("Close the game") && b.Shell.Planned is null, "the game was started meanwhile");
        b.Running = [];
        File.AppendAllText(Path.Combine(b.Data.Updates, "VCL-Setup.exe"), "!");
        Check.That(b.Refused("updates.apply").Contains("changed after it was checked") && b.Shell.Planned is null, "a file changed after the check is not used");
        b.Do("updates.start"); b.Do("updates.apply");
        Check.Same(b.Game, b.Shell.Planned?.Game, "the folder of the game");
        File.WriteAllText(Path.Combine(b.Game, @"scripts\lib\vcl_core.luau"), "mine");
        Check.That(O(b.Do("updates.start"))["game"] is false, "files changed by hand are left to the player");
    }

    [Test] static void A_copy_from_the_archive_is_unpacked_and_checked()
    {
        var zip = Zip(Small("0.3.0")); var net = new FakeGitHub(List("VCL-Desktop-Portable.zip", zip), zip);
        using (var b = new Bench(net, false))
        {
            b.Do("updates.check"); b.Do("updates.start"); b.Do("updates.apply");
            Check.That(net.Asked[1].EndsWith("/v0.3.0/VCL-Desktop-Portable.zip") && b.Shell.Planned is { Setup: false } p && File.ReadAllText(p.File) == "program 0.3.0", "the new VCL.exe is ready");
            Check.That(File.ReadAllText(Path.Combine(b.Program, "VCL.exe")) == "program 0.1.1", "the old one is as it was");
        }
        void Bad(string what, byte[] file, string words)
        {
            using var b = new Bench(new FakeGitHub(List("VCL-Desktop-Portable.zip", file), file), false);
            var before = Picture(b.Program);
            b.Do("updates.check");
            var said = b.Refused("updates.start");
            Check.That(said.Contains(words) && b.Shell.Planned is null && Picture(b.Program) == before, what + ": " + said);
            Check.That(!File.Exists(b.D.At("evil.txt")) && !File.Exists(b.D.At("data", "evil.txt")), what + ": nothing outside");
        }
        Bad("another version", Zip(Small("0.4.0")), "another version");
        Bad("a name that leaves the folder", Zip(Small("0.3.0"), "VCL/", ("VCL/../../evil.txt", "x")), "not as expected");
        Bad("a name outside", Zip(Small("0.3.0"), "VCL/", ("evil.txt", "x")), "not as expected");
        Bad("one file too many", Zip(Small("0.3.0"), "VCL/", ("VCL/extra.dll", "x")), "not complete");
        var spoiled = Small("0.3.0"); spoiled["VCL.Core.dll"] = "x"; Bad("a spoiled file", Zip(spoiled), "not complete");
        Bad("not an archive", Encoding.UTF8.GetBytes("hello"), "unpacked");
    }

    [Test] static void The_new_version_takes_its_place_and_the_player_keeps_theirs()
    {
        using var d = new Scratch(); string from = d.At("new"), to = d.At("VCL é"), aside = d.At("previous");
        Put(from, Small("0.3.0", ("only/new.txt", "n"))); Put(to, Small("0.1.1", ("gone/deep/old.txt", "o")));
        Put(to, new() { ["portable.txt"] = "p", ["Data/settings.json"] = "{}", ["my notes.txt"] = "mine", ["payload/mine.txt"] = "mine too" });
        File.SetAttributes(Path.Combine(to, "VCL.Core.dll"), FileAttributes.ReadOnly);
        SelfUpdate.Swap(from, to, aside);
        Check.That(SelfUpdate.ReadList(to).All(x => Files.Hash(Path.Combine(to, x.Key)) == x.Value) && File.ReadAllText(Path.Combine(to, "VCL.exe")) == "program 0.3.0" && File.Exists(Path.Combine(to, @"only\new.txt")), "every new file is there");
        Check.That(!Directory.Exists(Path.Combine(to, "gone")), "what only the old version had is gone");
        Check.That(File.ReadAllText(Path.Combine(to, "my notes.txt")) == "mine" && File.Exists(Path.Combine(to, @"payload\mine.txt")) && File.Exists(Path.Combine(to, @"Data\settings.json")) && File.Exists(Path.Combine(to, "portable.txt")), "what the player keeps there stays");
    }

    [Test] static void A_failure_at_any_file_brings_the_old_version_back()
    {
        using var d = new Scratch(); string from = d.At("new"), to = d.At("VCL"), aside = d.At("previous");
        Put(from, Small("0.3.0", ("only/new.txt", "n"))); Put(to, Small("0.1.1", ("gone/old.txt", "o"))); Put(to, new() { ["Data/x"] = "x" });
        var before = Picture(to); int all = SelfUpdate.ReadList(from).Count + 1;
        try
        {
            for (int k = 0; k < all; k++)
            {
                int n = 0; Files.BeforeMove = _ => { if (n++ == k) throw new IOException("the disk is full"); };
                Check.That(Check.Throws<InstallException>(() => SelfUpdate.Swap(from, to, aside), "file " + k) is { Changed: false } e && e.Message.Contains("put back"), "said");
                Check.Same(before, Picture(to), "as before, at file " + k);
            }
            Files.BeforeMove = null;
            using (new FileStream(Path.Combine(to, "VCL.Core.dll"), FileMode.Open, FileAccess.Read, FileShare.Read)) Check.Throws<InstallException>(() => SelfUpdate.Swap(from, to, aside), "a file in use");
            Check.Same(before, Picture(to), "as before, with a file in use");
        }
        finally { Files.BeforeMove = null; }
        File.WriteAllText(Path.Combine(from, "VCL.Core.dll"), "spoiled");
        Check.That(Check.Throws<InstallException>(() => SelfUpdate.Swap(from, to, aside), "spoiled").Message.Contains("not complete"), "a spoiled new version is not used"); Check.Same(before, Picture(to), "untouched");
    }

    [Test] static void Bad_lists_are_refused()
    {
        using var d = new Scratch();
        foreach (var bad in (string[])["../x", "a/../x", "/x", "C:/x", @"a\x", "a//x", "x.", "x ", "a/ /x", ".."]) { d.Write("files.sha256", new string('A', 64) + "  VCL.exe\n" + new string('A', 64) + "  " + bad + "\n"); Check.Throws<InstallException>(() => SelfUpdate.ReadList(d.Path), bad); }
        d.Write("files.sha256", new string('A', 64) + "  other.exe\n"); Check.Throws<InstallException>(() => SelfUpdate.ReadList(d.Path), "without VCL.exe");
    }
}
