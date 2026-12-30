// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>The C# exchange with the game against what the Python programs of VCL 0.1.0 answered (tests/make_vectors.py).</summary>
static class LinkTests
{
    const string Origin = "https://studio.vcl.example";
    static JObj Vectors(string name) => (JObj)Json.Parse(File.ReadAllBytes(Path.Combine(Program.Here, "vectors", name + ".json")))!;
    static string S(object? v) => (string)v!;
    static string Studio => Path.Combine(Program.Here, "original", "studio");

    [Test] static void Json_reads_and_writes_like_Python()
    {
        var v = Vectors("rules");
        foreach (var t in (JArr)v["bad"]!) Check.Throws<JsonException>(() => Json.Parse(S(t)), "taken: " + S(t)[..Math.Min(30, S(t).Length)]);
        foreach (var row in (JArr)v["good"]!) { var r = (JArr)row!; Check.Same(S(r[1]), Json.Write(Json.Parse(S(r[0])), ascii: true, sorted: true), "read then written: " + S(r[0])); }
    }

    [Test] static void Numbers_are_written_like_Python()
    {
        foreach (var row in (JArr)Vectors("rules")["numbers"]!)
        {
            var r = (JArr)row!;
            var d = double.Parse(S(r[0]), System.Globalization.CultureInfo.InvariantCulture);
            Check.Same(S(r[0]), Json.Repr(d), "the text of a number");
            var p = new JObj { ["items"] = new JArr { new JArr { d } }, ["models"] = new JArr() };
            Check.Same(S(r[1]), S(((JObj)Projects.Close(p)!)["items"]), "a cell of the game's file, from " + S(r[0]));
        }
    }

    [Test] static void Projects_are_refused_fingerprinted_and_packed_like_Python()
    {
        foreach (var row in (JArr)Vectors("rules")["checked"]!)
        {
            var r = (JObj)row!;
            var about = S(r["text"])[..Math.Min(200, S(r["text"]).Length)];
            var p = Json.Parse(S(r["text"]));
            Check.Same(r["why"] as string, Projects.Check(p), "refusal of " + about);
            if (r["why"] is not null) continue;
            Check.Same(S(r["rev"]), Projects.Revision((JObj)p!), "revision of " + about);
            var closed = Json.Write(Projects.Close(p));
            Check.Same(S(r["closed"]), closed, "packed form of " + about);
            var back = Projects.Open(Json.Parse(closed));
            Check.Same(S(r["opened"]), Json.Write(back), "opened again: " + about);
            Check.Same(S(r["again"]), Projects.Revision((JObj)back!), "revision once opened: " + about);
        }
        foreach (var row in (JArr)Vectors("rules")["packed"]!) { var r = (JObj)row!; Check.Same(Json.Write(Json.Parse(S(r["out"]))), Json.Write(Projects.Open(Json.Parse(S(r["in"])))), "opened: " + S(r["in"])); }
    }

    /// <summary>The words of a refusal may be others than in Python; that there are some is compared, and all the rest.</summary>
    static string Plain(object? v) => Json.Write(v is JObj o ? new JObj(o).With("error", o.ContainsKey("error") ? "(words)" : null) : v, sorted: true);

    [Test] static void A_full_file_loses_the_copies_of_the_homes_he_was_not_in_lately()
    {
        using var d = new Scratch();
        var file = d.At("vcl.json");
        JObj Copy(int n) => new JObj().With("t", new string('x', n));
        var box = new JObj().With("inbox", new JObj().With("home.d", Copy(10)))
            .With("outbox", new JObj().With("home.a", Copy(12000)).With("home.b", Copy(12000)).With("home.c", Copy(12000)).With("home.d", Copy(12000)))
            .With("recent", new JArr(["home.a", "home.d", "home.b"]));
        File.WriteAllBytes(file, Json.Bytes(Json.Write(new JObj().With("mine", new JArr([new string('y', 8700), new string('y', 8700)])).With("vcl_studio", box))));
        var a = GameLink.SetLayout(file, "building.one", "1/0:0/");
        Check.That(a.Code is null, "sent: " + a.Code);
        var left = (JObj)((JObj)GameLink.Load(file)["vcl_studio"]!)["outbox"]!;
        Check.That(new FileInfo(file).Length <= GameLink.Cap, "the file fits");
        Check.That(left.ContainsKey("home.a") && left.ContainsKey("home.d") && !left.ContainsKey("home.c"), "the last home he was in, and the one with a plan on its way");
    }

    [Test] static void The_whole_conversation_with_the_server_is_the_same()
    {
        using var d = new Scratch();
        var talk = Vectors("talk");
        var file = d.At("vcl.json");
        var run = GameRun.Closed;
        var service = new StudioService(Studio, d.At("pages"), Origin) { Storage = file, Kept = d.At("kept"), Running = _ => run };
        int n = 0, second = 0;
        GameLink.Now = () => new DateTime(2026, 12, 27).AddSeconds(second);
        try
        {
        foreach (var row in (JArr)talk["steps"]!)
        {
            n++;
            var s = (JObj)row!;
            if (s.Get("file") is string raw) { File.WriteAllBytes(file, Convert.FromBase64String(raw)); continue; }
            if (s.Get("game") is string game) { run = game switch { "closed" => GameRun.Closed, "running" => GameRun.Running, _ => GameRun.Unknown }; continue; }
            second++;
            var headers = ((JObj)s["headers"]!).ToDictionary(e => e.Key, e => S(e.Value).Replace("ORIGIN", Origin), StringComparer.OrdinalIgnoreCase);
            var body = s["body"] is string b ? Convert.FromBase64String(b) : [];
            var a = service.Handle(new StudioRequest(S(s["method"]), S(s["path"]), h => headers.GetValueOrDefault(h), body));
            var what = $"step {n}, {S(s["method"])} {S(s["path"])} {Encoding.UTF8.GetString(body)[..Math.Min(160, Encoding.UTF8.GetString(body).Length)]}";
            Check.Same(s["status"]!.ToString(), a.Status.ToString(System.Globalization.CultureInfo.InvariantCulture), what + "\nanswer: " + Encoding.UTF8.GetString(a.Body));
            if (s["answer"] is not null) Check.Same(Plain(s["answer"]), Plain(Json.Parse(a.Body)), what);
            Check.Same(s["disk"] is string k ? Encoding.UTF8.GetString(Convert.FromBase64String(k)) : null, File.Exists(file) ? Encoding.UTF8.GetString(File.ReadAllBytes(file)) : null, "the file after " + what);
        }
        }
        finally { GameLink.Now = () => DateTime.Now; }
        Check.That(n > 250, "the conversation is too short");
    }
}
