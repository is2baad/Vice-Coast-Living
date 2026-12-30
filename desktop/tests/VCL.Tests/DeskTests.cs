// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO.Compression;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>A window that answers what the test says.</summary>
sealed class FakeShell : IShell
{
    public string? Folder, Save; public IReadOnlyList<string> Picked = [];
    public List<string> Did = [];
    public string? PickFolder(string title, string? start) => Folder;
    public IReadOnlyList<string> PickFiles(string title, string filter, bool several) => Picked;
    public string? SaveFile(string title, string name, string filter) { Did.Add("save " + name); return Save; }
    public void OpenFolder(string path) => Did.Add("folder " + path);
    public void OpenPage(string address) => Did.Add("page " + address);
    public void OpenGuide(string file) => Did.Add("guide " + file);
    public void OpenStudio(string? name, string? text) => Did.Add($"studio {name} {text}");
    public void Tell(string name, JObj value) => Did.Add("tell " + name);
    public UpdatePlan? Planned;
    public void Update(UpdatePlan plan) => Planned = plan;
    public string? WebView => "1.2.3";
}

sealed class FakeNetwork(HttpStatusCode code, string text) : HttpMessageHandler
{
    public string? Asked;
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken stop)
    {
        Asked = request.RequestUri + " " + string.Join(",", request.Headers.Select(h => h.Key + "=" + string.Join(" ", h.Value)));
        return code == 0 ? throw new HttpRequestException("no network") : Task.FromResult(new HttpResponseMessage(code) { Content = new StringContent(text) });
    }
}

static partial class DeskTests
{
    static string Payload => Path.Combine(Path.GetDirectoryName(Program.Here)!, "payload");
    const string Releases = """
        [{"tag_name":"v0.3.0-rc1","name":"0.3.0 preview","body":"try","draft":false,"prerelease":true,"published_at":"2027-02-01T10:00:00Z","html_url":"https://github.com/is2baad/Vice-Coast-Living/releases/tag/v0.3.0-rc1","assets":[]},
         {"tag_name":"v0.2.5","name":"","body":"fixes","draft":false,"prerelease":false,"published_at":"2027-01-10T10:00:00Z","html_url":"https://evil.example/x","assets":[{"name":"VCL-Setup.exe","size":5,"digest":"sha256:2CF24DBA5FB0A30E26E83B2AC5B9E29E1B161E5C1FA7425E73043362938B9824"}]},
         {"tag_name":"v0.0.9","draft":false,"prerelease":false,"assets":null},{"tag_name":"v9.9.9","draft":true},{"tag_name":"nightly"},7]
        """;

    sealed class Bench : IDisposable
    {
        public readonly Scratch D = new();
        public readonly string Game;
        public readonly AppData Data;
        public readonly FakeShell Shell = new();
        public readonly StudioService Studio;
        public readonly Desk Desk;
        public IReadOnlyList<RunningProgram> Running = [];
        public Bench(Updates? updates = null)
        {
            Game = InstallTests.NewGame(D);
            Data = new AppData(D.At("data"));
            Studio = new StudioService(Path.Combine(Payload, "studio"), D.At("pages"), "https://studio.vcl.example") { Running = _ => GameRun.Closed };
            Desk = new Desk(D.At("program"), Payload, Data, Studio, Shell, "0.2.0", updates ?? new Updates(null, new FakeNetwork(HttpStatusCode.NotFound, "")), () => Running, [D.Path]);
        }
        public JObj Ask(string name, params (string, object?)[] args)
        {
            var a = new JObj(); foreach (var (k, v) in args) a[k] = v;
            return Desk.Call(name, a).GetAwaiter().GetResult();
        }
        public object? Do(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is true, $"{name}: {r.Get("error")}"); return r["value"]; }
        public string Refused(string name, params (string, object?)[] args) { var r = Ask(name, args); Check.That(r["ok"] is false && r["error"] is string { Length: > 5 }, name + " should be refused"); return (string)r["error"]!; }
        public void Dispose() => D.Dispose();
    }
    static JObj O(object? v) => (JObj)v!;

    [Test] static void The_first_minutes_of_a_player()
    {
        using var b = new Bench();
        var s = O(b.Do("state"));
        Check.That(s["game"] is null && O(s["mod"])["state"] is "nogame" && s["ready"] is false && s["backup"] is null, "a new installation");
        b.Refused("mod.install"); b.Refused("backups.create"); b.Refused("folder.open", ("which", "game"));
        Check.That(b.Do("game.find") is JArr { Count: 1 } f && f[0] as string == b.Game, "the game is proposed");
        Check.That(O(b.Do("state"))["game"] is null, "but not chosen");
        Check.That(b.Refused("game.use", ("path", b.D.Path)).Contains("inside it"), "a wrong folder is explained");
        s = O(b.Do("game.use", ("path", b.Game)));
        Check.That(O(s["game"])["path"] as string == b.Game && O(s["mod"])["state"] is "notinstalled" && b.Studio.Storage == GameFolder.Storage(b.Game), "chosen, and the Studio is linked");
        var r = O(b.Do("mod.install"));
        Check.That(r["version"] is "0.2.0" && b.Shell.Did.Contains("tell progress"), "installed, with real progress");
        Check.That(O(b.Do("mod.check"))["state"] is "installed" && O(b.Do("backups.list"))["data"] is JArr { Count: 0 }, "a first installation has nothing to keep");
        File.WriteAllText(Path.Combine(b.Game, @"scripts\lib\vcl_core.luau"), "x");
        b.Do("mod.install");
        var l = O(b.Do("backups.list"));
        Check.That(l["data"] is JArr { Count: 1 } && l["versions"] is JArr { Count: 1 } && O(b.Do("mod.check"))["state"] is "installed", "a repair keeps the data and the files");
        b.Running = [new("Game.exe", Path.Combine(b.Game, "Game.exe"))];
        Check.That(b.Refused("mod.install").Contains("Close the game") && b.Refused("mod.remove").Contains("Close the game") && b.Refused("mod.restore").Contains("Close the game"), "nothing while the game runs");
        b.Running = [];
        b.Do("mod.remove");
        Check.That(O(b.Do("mod.check"))["state"] is "notinstalled", "removed");
        // the folder goes away
        Directory.Move(b.Game, b.Game + " moved");
        s = O(b.Do("state"));
        Check.That(s["game"] is null && s["lost"] as string == b.Game, "a lost folder is said");
    }

    [Test] static void Unknown_calls_and_bad_values_are_refused()
    {
        using var b = new Bench();
        foreach (var n in (string[])["", "run", "game", "file.read", "folder", "eval"]) b.Refused(n);
        b.Refused("folder.open", ("which", @"C:\Windows")); b.Refused("page.open", ("which", "https://example.com")); b.Refused("folder.open");
        b.Refused("settings.set", ("key", "game"), ("value", @"C:\")); b.Refused("settings.set", ("key", "backups.keep"), ("value", 0L)); b.Refused("settings.set", ("key", "updates.auto"), ("value", "yes"));
        b.Refused("backups.verify", ("id", @"..\..")); b.Refused("library.read", ("name", @"..\settings.json")); b.Refused("backups.delete", ("id", "20260101-000000"));
        Check.That(b.Shell.Did.Count == 0, "nothing was opened");
        b.Do("settings.set", ("key", "updates.channel"), ("value", "preview"));
        Check.Same("preview", new AppData(b.Data.Root).Text("updates.channel"), "kept on the disk");
        File.WriteAllText(Path.Combine(b.Data.Root, "settings.json"), "{ damaged");
        Check.Same("", new AppData(b.Data.Root).Text("updates.channel"), "damaged settings start again");
    }

    [Test] static void Copies_of_the_data_come_back_whole()
    {
        using var b = new Bench();
        b.Do("game.use", ("path", b.Game));
        b.D.Write(@"saves\a.sav", "one"); b.D.Write(@"saves\in\b.sav", "two");
        b.Shell.Folder = b.D.At("saves");
        b.Do("saves.pick");
        var id = (string)O(b.Do("backups.create"))["id"]!;
        Check.That(b.Do("backups.verify", ("id", id)) is JArr { Count: 0 }, "whole");
        var storage = GameFolder.Storage(b.Game);
        var was = File.ReadAllText(storage);
        void Spoil() { File.WriteAllText(storage, "{\"later\":1}"); b.D.Write(@"saves\a.sav", "ONE"); b.D.Write(@"saves\c.sav", "new"); }
        Spoil();
        b.Running = [new("Game.exe", "")];
        Check.That(b.Refused("backups.restore", ("id", id), ("data", true), ("saves", true)).Contains("Close the game"), "not while the game runs");
        b.Running = [];
        var r = O(b.Do("backups.restore", ("id", id), ("data", true), ("saves", false)));
        Check.That(File.ReadAllText(storage) == was && File.ReadAllText(b.D.At("saves", "a.sav")) == "ONE", "the data only");
        var safety = (string)r["safety"]!;
        Check.That(File.ReadAllText(Path.Combine(b.Desk.GameBackups.Folder, safety, "vcl.json")) == "{\"later\":1}", "what was replaced is kept");
        b.Do("backups.restore", ("id", id), ("data", true), ("saves", true));
        Check.That(File.ReadAllText(b.D.At("saves", "a.sav")) == "one" && File.ReadAllText(b.D.At("saves", "c.sav")) == "new", "the saves too; a newer one stays");
        // a failure half way brings the present state back
        Spoil();
        Files.BeforeMove = to => { if (to.EndsWith("b.sav", StringComparison.Ordinal) && to.StartsWith(b.D.At("saves"), StringComparison.Ordinal)) throw new IOException("the disk is gone"); };
        try { Check.That(b.Refused("backups.restore", ("id", id), ("data", true), ("saves", true)).Contains("back as it was"), "said"); } finally { Files.BeforeMove = null; }
        Check.That(File.ReadAllText(storage) == "{\"later\":1}" && File.ReadAllText(b.D.At("saves", "a.sav")) == "ONE" && File.ReadAllText(b.D.At("saves", "in", "b.sav")) == "two", "as before the restore");
        Check.That(!Directory.EnumerateFiles(b.D.Path, "*.vcl-new", SearchOption.AllDirectories).Any(), "no temporary file");
        // damaged
        File.AppendAllText(Path.Combine(b.Desk.GameBackups.Folder, id, "saves", "a.sav"), "!");
        Check.That(b.Do("backups.verify", ("id", id)) is JArr { Count: 1 } && b.Refused("backups.restore", ("id", id), ("data", true)).Contains("damaged"), "a damaged copy is refused");
        b.Shell.Save = b.D.At("out.zip");
        b.Refused("backups.export", ("id", id));
        b.Do("backups.export", ("id", safety));
        using (var z = ZipFile.OpenRead(b.D.At("out.zip"))) Check.That(z.Entries.Any(e => e.FullName == "vcl.json") && z.Entries.Any(e => e.FullName == "backup.json"), "exported");
        // a list that names a file outside is not a copy
        var index = Path.Combine(b.Desk.GameBackups.Folder, safety, "backup.json");
        File.WriteAllText(index, File.ReadAllText(index).Replace("\"vcl.json\":", "\"saves/../../../a.sav\":"));
        Check.That(b.Desk.GameBackups.Read(safety) is null, "a name that leads outside");
    }

    [Test] static void The_looks_of_the_cars_are_copied_and_only_put_back_where_they_are_missing()
    {
        using var b = new Bench();
        b.Do("game.use", ("path", b.Game));
        string At(int i) => Path.Combine(Path.GetDirectoryName(GameFolder.Storage(b.Game))!, $"vcl_garage_shelf_{i}.json");
        for (int i = 1; i <= 3; i++) File.WriteAllText(At(i), "{\"shelf\":1,\"n\":" + i + "}");
        var made = b.Desk.GameBackups.Create(b.Game, null, "manual");
        Check.That(made is { HasData: true, Saves: 0 } && b.Desk.GameBackups.Verify(made.Id).Count == 0, "they are no saves");
        File.Delete(At(1)); File.WriteAllText(At(2), "{\"shelf\":1,"); File.WriteAllText(At(3), "{\"shelf\":1,\"n\":33}");
        var safety = b.Desk.GameBackups.Restore(made.Id, b.Game, null, true, false, () => []);
        Check.That(File.ReadAllText(At(1)).Contains(":1}") && File.ReadAllText(At(2)).Contains(":2}"), "the one that was gone and the one that was damaged are back");
        Check.That(File.ReadAllText(At(3)).Contains("33"), "one that is good stays: newer cars are in it");
        Check.That(File.ReadAllText(Path.Combine(b.Desk.GameBackups.Folder, safety!.Id, "vcl_garage_shelf_2.json")) == "{\"shelf\":1,", "what was replaced is kept");
    }

    [Test] static void Automatic_copies_are_limited_and_the_players_own_stay()
    {
        using var b = new Bench();
        var c = b.Desk.GameBackups;
        var mine = c.Create(b.Game, null, "manual").Id;
        for (int i = 0; i < 6; i++) c.Create(b.Game, null, "before-update", 3);
        Check.That(c.List().Count(x => x.Reason != "manual") == 3 && c.Read(mine) is not null, "three automatic ones, and the player's");
    }

    [Test] static void A_damaged_exchange_file_can_be_replaced()
    {
        using var b = new Bench();
        b.Do("game.use", ("path", b.Game));
        var storage = GameFolder.Storage(b.Game);
        File.Copy(storage, storage + ".before-20260101-101010"); File.WriteAllText(storage + ".before-20260102-101010", "{ cut");
        File.WriteAllText(storage, "{ cut");
        var l = O(b.Do("backups.list"));
        Check.That(l["damaged"] is true && l["exchange"] is JArr { Count: 2 }, "the damage and the copies are shown");
        Check.That(((JArr)b.Do("diagnostics.run")!).Any(f => O(f)["id"] is "link" && O(f)["state"] is "bad"), "the diagnostics say it");
        b.Refused("exchange.restore", ("name", "vcl.json.before-20260102-101010")); b.Refused("exchange.restore", ("name", @"..\other_mod.json"));
        b.Do("exchange.restore", ("name", "vcl.json.before-20260101-101010"));
        Check.That(GameFolder.ReadObject(storage) is not null && O(b.Do("backups.list"))["damaged"] is false, "put back");
    }

    [Test] static void The_library_of_the_Studio_is_kept()
    {
        using var d = new Scratch();
        var clock = new DateTime(2026, 3, 4, 5, 6, 7);
        var c = new LibraryCopies(d.At("lib")) { Clock = () => clock };
        JObj Keys(string projects) => new() { ["vcl-studio/projects"] = projects, ["vcl-studio/current"] = "{}" };
        Check.That(c.Save(Keys("{\"A\":1}")) && !c.Save(Keys("{\"A\":1}")) && c.List().Count == 1, "kept once");
        Check.That(c.Save(Keys("{\"A\":2}")) && c.List().Count == 1, "ten minutes of work are one copy");
        var full = c.List()[0];
        Check.That(c.Save(Keys("{}")) && c.List().Count == 2 && c.List()[1] == full, "in the same second, an emptied library does not replace a full one: both are kept, the last one first");
        Check.That(c.Read(full)!["vcl-studio/projects"] is "{\"A\":2}", "the full one is as it was");
        clock = clock.AddMinutes(3);
        Check.That(c.Save(Keys("{\"B\":1}")) && c.List().Count == 2, "a project that is added goes in the last copy");
        Check.That(c.Save(Keys("{\"C\":1}")) && c.List().Count == 3 && !c.Save([]), "a project that is gone starts another copy, and nothing at all is not kept");
        clock = clock.AddMinutes(11);
        Check.That(c.Save(Keys("{\"C\":1,\"D\":1}")) && c.List().Count == 4, "after ten minutes, another copy");
        Check.That(c.Read(full)!["vcl-studio/projects"] is "{\"A\":2}", "the full one is there");
        Check.That(!c.Save(new JObj { ["other"] = "x" }) && !c.Save(new JObj { ["vcl-studio/x"] = 3L }), "only the keys of the Studio");
        for (int i = 0; i < 40; i++) File.WriteAllText(d.At("lib", $"library-20250101-0000{i:00}.json"), "{}");
        clock = clock.AddMinutes(11);
        Check.That(c.Save(Keys("{\"A\":3}")), "one more");
        Check.That(c.List().Count == LibraryCopies.Most, "thirty at most");
    }

    [GeneratedRegex(@"https?://[^\s)|>]*[^\s)|>.,;:]")] private static partial Regex Address();
    [Test] static void Links_are_a_fixed_list_and_open_only_from_it()
    {
        Check.That(Links.All.Values.All(a => a.StartsWith("https://", StringComparison.Ordinal) && Uri.TryCreate(a, UriKind.Absolute, out var u) && u.Port == 443 && u.UserInfo.Length == 0), "https only");
        using var b = new Bench();
        foreach (var (name, address) in Links.All)
        {
            b.Do("page.open", ("which", name)); Check.That(b.Shell.Did[^1] == "page " + address, name);
            b.Do("page.open", ("which", address)); Check.That(b.Shell.Did[^1] == "page " + address, address);
        }
        int n = b.Shell.Did.Count;
        foreach (var no in new[] { "http://github.com/letilav0/VISE", "https://github.com/letilav0/VISE.evil.example", "https://github.com/letilav0", "https://github.com/letilav0/VISE/../x", "file:///C:/Windows/notepad.exe", "vise ", "javascript:alert(1)" }) b.Refused("page.open", ("which", no));
        Check.That(b.Shell.Did.Count == n, "a refusal opens nothing");
        b.Do("guide.open"); Check.That(b.Shell.Did[^1].StartsWith("guide ") && File.Exists(b.Shell.Did[^1][6..]), "the guide is there");
        foreach (var name in Desk.Texts.Keys) Check.That(b.Do("text.read", ("name", name)) is string { Length: > 100 }, name);
        b.Refused("text.read", ("name", "../mod/VERSION")); b.Refused("text.read", ("name", @"C:\Windows\win.ini"));
        // every address and every document that the credits name can be opened
        foreach (var name in new[] { "CREDITS.md", "THIRD-PARTY-NOTICES.md", "DEPENDENCIES.md" })
            foreach (Match m in Address().Matches((string)b.Do("text.read", ("name", name))!)) Check.That(Links.Find(m.Value) is not null, $"{name}: {m.Value}");
    }

    [Test] static void What_is_needed_is_said_as_it_is()
    {
        using var d = new Scratch();
        Requirement One(string id, string? said, string? web = "1.2.3") => Requirement.Look(said, web, [d.At("disk")]).Single(r => r.Id == id);
        Directory.CreateDirectory(d.At("disk"));
        Check.That(One("game", null).State == "missing" && One("vise", null).State == "missing" && One("vise", null).Link == "vise-releases", "nothing there");
        Check.That(One("game", null).Link is null && One("game", null).Name == "Your own copy of the game", "no link for the game");
        Check.That(One("webview", null, null).State == "missing" && One("webview", null).Text == "Version 1.2.3" && One("dotnet", null).State == "included" && One("python", null).State == "unneeded", "the rest");
        var game = InstallTests.NewGame(d, @"disk\Game", "0.9.7");
        Check.That(One("game", null).State == "choose" && One("vise", null).State == "found", "found, not chosen");
        Check.That(One("game", game).State == "found" && One("vise", game).State == "found" && One("vise", game).Text.Contains("0.9.7"), "found, with its version");
        d.Write(@"disk\Game\vise-bundle.json", "{ \"version\": \"0.9.6\" }");
        Check.That(One("vise", game) is { State: "old" } old && old.Text.Contains("0.9.6") && old.Text.Contains("0.9.7"), "too old");
        d.Write(@"disk\Game\vise-bundle.json", "{ \"version\": \"1.7.0\" }"); Check.That(One("vise", game).State == "unsure", "a version nobody tried");
        File.Delete(d.At(@"disk\Game\vise-bundle.json")); Check.That(One("vise", game).State == "unsure", "no version to read");
        Directory.Delete(Path.Combine(game, "scripts"), true); Check.That(One("vise", game).State == "missing" && One("game", game).State == "missing", "gone");
    }

    [Test] static void Homes_say_only_what_the_file_says()
    {
        using var b = new Bench();
        Check.That(O(b.Do("homes"))["state"] is "nogame", "no game");
        b.Do("game.use", ("path", b.Game));
        File.WriteAllText(GameFolder.Storage(b.Game), """{"vcl_remote_homes":{"mode":"real","homes":{"remote.1":"800x650|1|borough|Loft"}},"vcl_studio":{"outbox":{"bad":{"format":"x"}}}}""");
        var h = O(b.Do("homes"));
        Check.That(O(O(h["homes"])["remote.1"])["name"] is "Loft" && O(O(h["places"])["borough"])["name"] is "The Borough" && O(h["exported"]).Count == 0, "one home, its place, and nothing invented");
        File.WriteAllText(GameFolder.Storage(b.Game), "{");
        Check.That(b.Refused("homes").Contains("damaged"), "a damaged file is said");
        File.Delete(GameFolder.Storage(b.Game));
        Check.That(O(b.Do("homes"))["state"] is "nothing", "nothing yet");
    }

    [Test] static void Project_files()
    {
        using var b = new Bench();
        b.Shell.Picked = [b.D.Write("a.vcl", "{}"), b.D.Write("b.exe", "x"), b.D.Write("c.json", new string(' ', (2 << 20) + 1)), b.D.At("gone.vcl")];
        var got = (JArr)b.Do("file.open")!;
        Check.That(O(got[0])["text"] is "{}" && got.Skip(1).All(g => O(g).ContainsKey("error") && !O(g).ContainsKey("text")), "a project is read, the others are explained");
        b.Shell.Save = b.D.At("out é.vcl");
        b.Do("file.save", ("name", @"..\..\Loft: 1/2.vcl"), ("text", "{\"é\":1}"));
        Check.That(b.Shell.Did.Last() is @"save -..-Loft- 1-2.vcl" && File.ReadAllText(b.Shell.Save) == "{\"é\":1}", "saved where the player said, under a safe name: " + b.Shell.Did.Last());
    }

    [Test] static void Versions_are_ordered()
    {
        string[] order = ["0.0.9", "0.1.0-alpha", "0.1.0-alpha.1", "0.1.0-rc.2", "0.1.0-rc.10", "0.1.0", "v0.1.1", "0.3.0", "0.10.0", "1.0.0"];
        for (int i = 0; i < order.Length; i++) for (int j = 0; j < order.Length; j++) Check.That(Math.Sign(Updates.Compare(order[i], order[j])) == Math.Sign(i.CompareTo(j)), $"{order[i]} and {order[j]}");
        Check.That(!Updates.IsVersion("1.2") && !Updates.IsVersion("1.2.3 x") && Updates.IsVersion("v1.2.3-rc1"), "what a version is");
    }

    [Test] static void Updates_only_look()
    {
        var net = new FakeNetwork(HttpStatusCode.OK, Releases);
        using (var b = new Bench(new Updates(null, net)))
        {
            b.Refused("updates.verify");
            var s = O(b.Do("updates.check"));
            Check.That(s["newer"] is "0.2.5" && s["releases"] is JArr { Count: 2 } && s["test"] is false, "the stable channel");
            Check.That(net.Asked!.StartsWith(Updates.Address, StringComparison.Ordinal) && net.Asked.Contains("User-Agent=VCL-Desktop") && !net.Asked.Contains(Environment.UserName, StringComparison.OrdinalIgnoreCase), "what is sent: " + net.Asked);
            b.Do("settings.set", ("key", "updates.channel"), ("value", "preview"));
            Check.That(O(b.Do("updates.state"))["newer"] is "0.3.0-rc1", "the preview channel");
            b.Shell.Picked = [b.D.Write("VCL-Setup.exe", "hello")];
            Check.That(O(b.Do("updates.verify"))["release"] is "0.2.5", "a file that is what was published");
            b.Shell.Picked = [b.D.Write(@"x\VCL-Setup.exe", "hello!")];
            var v = O(b.Do("updates.verify"));
            Check.That(v["release"] is null && v["named"] is true, "the same name, another content");
            Check.That(b.Shell.Did.Count == 0, "nothing was opened or started");
        }
        foreach (var (code, word) in ((HttpStatusCode, string)[])[(0, "could not be reached"), (HttpStatusCode.Forbidden, "wait"), (HttpStatusCode.InternalServerError, "500")])
            using (var b = new Bench(new Updates(null, new FakeNetwork(code, "")))) Check.That(b.Refused("updates.check").Contains(word), word);
        using (var b = new Bench(new Updates(null, new FakeNetwork(HttpStatusCode.OK, "<html>")))) Check.That(b.Refused("updates.check").Contains("could not be read"), "not a list");
        using (var b = new Bench()) Check.That(O(b.Do("updates.check")) is var s && s["checked"] is true && s["published"] is 0L && s["newer"] is null, "the project is not public yet");
        Check.Same(Updates.Pages + "releases", Updates.Read(Encoding.UTF8.GetBytes(Releases)).First(r => r.Version == "0.2.5").Page, "a page elsewhere is never offered");
    }

    [Test] static void The_report_names_nobody()
    {
        using var b = new Bench();
        b.Do("game.use", ("path", b.Game));
        b.Do("mod.install");
        File.WriteAllText(Path.Combine(b.Game, "vise.log"), $"[vcl] error in {b.Game}\\scripts\\vcl.luau for {Environment.UserName}\nother mod error\nvcl error at C:\\Users\\{Environment.UserName}\\My Documents\\x.sav from 192.168.1.20 me@example.com\n");
        b.Data.Log($"x error: D:\\Some One\\Games\\file.txt on {Environment.MachineName}");
        var t = (string)b.Do("report.preview")!;
        foreach (var bad in (string[])[Environment.UserName, Environment.MachineName, b.Game, b.D.Path, "Users", "192.168", "@example", "Some One", "other mod error"]) Check.That(!t.Contains(bad, StringComparison.OrdinalIgnoreCase), $"the report holds \"{bad}\":\n{t}");
        Check.That(t.Contains("vcl.luau") && t.Contains("[ok] VISE"), "and it still helps:\n" + t);
        b.Shell.Save = b.D.At("r.txt"); b.Do("report.save");
        Check.Same(t, File.ReadAllText(b.Shell.Save), "what was shown is what is saved");
    }

    [Test] static void The_files_of_the_page_and_nothing_else()
    {
        using var d = new Scratch();
        d.Write(@"pages\index.html", "home"); d.Write(@"pages\img\a.png", "x"); d.Write(@"pages\secret.txt", "x"); d.Write("outside.html", "x");
        var s = new StudioService(Path.Combine(Payload, "studio"), d.At("pages"), "https://studio.vcl.example");
        StudioResponse Get(string p, string m = "GET") => s.Handle(new StudioRequest(m, p, _ => null, []));
        foreach (var p in (string[])["/", "/index.html", "/studio.css", "/icon.svg", "/js/app.js", "/lib/three.min.js", "/lib/THREE-LICENSE.txt", "/desktop/index.html", "/desktop/", "/desktop/img/a.png", "/?x=1"]) Check.That(Get(p).Status == 200, p);
        foreach (var f in Directory.EnumerateFiles(Path.Combine(Payload, "studio"), "*", SearchOption.AllDirectories))
        { var p = "/" + Path.GetRelativePath(Path.Combine(Payload, "studio"), f).Replace('\\', '/'); Check.That(Get(p).Body.AsSpan().SequenceEqual(File.ReadAllBytes(f)), "byte for byte: " + p); }
        foreach (var p in (string[])["/serve.py", "/README.txt", "/js/", "/js", "/js/none.js", "/backups/x.json.bak", "/desktop/secret.txt", "/desktop/../outside.html", "/..%2foutside.html", "/js/..\\index.html", "/js//app.js", "/.hidden.html", "/desktop/img/../index.html", "/models/x.json", "/C:/x.html", "/index.html:stream", "/index.html ", "/%69ndex.html", "", "index.html", "/" + new string('a', 300) + ".html"])
            Check.That(Get(p).Status == 404, "refused: " + p);
        Check.Same("{\"models\":[]}", Encoding.UTF8.GetString(Get("/models/index.json").Body), "no shapes");
        Check.That(Get("/js/edition-local.js").Status == 200 && Get("/", "PUT").Status == 405 && Get("/", "OPTIONS").Status == 405, "the rest");
    }

    [Test] static void Damaged_files_of_the_program_are_seen()
    {
        using var d = new Scratch();
        d.Write(@"payload\studio\index.html", "a"); d.Write(@"payload\studio\js\x.js", "b");
        d.Write("files.sha256", $"{Files.Hash(d.At("payload", "studio", "index.html"))}  payload/studio/index.html\n{Files.Hash(d.At("payload", "studio", "js", "x.js"))}  payload/studio/js/x.js\n");
        Check.That(Diagnostics.Payload(d.Path, d.At("payload")).Count == 0, "complete");
        d.Write(@"payload\studio\js\x.js", "c"); File.Delete(d.At("payload", "studio", "index.html"));
        Check.That(Diagnostics.Payload(d.Path, d.At("payload")).Count == 2, "missing and changed");
    }
}
