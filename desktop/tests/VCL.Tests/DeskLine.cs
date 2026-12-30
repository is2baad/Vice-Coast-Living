// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>
/// The program behind the pages, without its window: tests/vise.mjs speaks to it line by line and shows the pages in a browser that
/// has no window either. The games, the archive of VISE and the network are made up.  VCL.Tests --desk [an empty folder]
/// </summary>
sealed class DeskLine : IShell
{
    readonly Lock gate = new();
    readonly Stream to = Console.OpenStandardOutput();
    string? folder;
    void Out(JObj line) { lock (gate) { to.Write(Encoding.UTF8.GetBytes(Json.Write(line).ReplaceLineEndings(" ") + "\n")); to.Flush(); } }

    public static int Run(string root)
    {
        var line = new DeskLine();
        var (source, net) = ViseTests.Games(root);
        var data = new AppData(Path.Combine(root, "data"));
        var top = Path.GetDirectoryName(Program.Here)!;
        var payload = Path.Combine(top, "payload");
        IReadOnlyList<RunningProgram> running = [];
        var studio = new StudioService(Path.Combine(payload, "studio"), Path.Combine(top, "src", "ui"), "https://studio.vcl.example") { Running = _ => GameRun.Closed };
        var desk = new Desk(Path.Combine(root, "program"), payload, data, studio, line, "0.2.0", new Updates(null, net), () => running, [Path.Combine(root, "disk")], source);
        using var from = new StreamReader(Console.OpenStandardInput(), Encoding.UTF8);
        while (from.ReadLine() is { } text)
        {
            var m = (JObj)Json.Parse(text)!;
            if (m.Get("get") is string path)
            {
                var r = studio.Handle(new StudioRequest("GET", path, _ => null, []));
                var o = new JObj { ["id"] = m["id"], ["status"] = (long)r.Status, ["type"] = r.ContentType, ["body"] = Convert.ToBase64String(r.Body), ["headers"] = new JArr(StudioService.Headers.Select(h => new JObj { ["name"] = h.Name, ["value"] = h.Value })) };
                line.Out(o);
            }
            else if (m.Get("set") is JObj set)
            {
                if (set.ContainsKey("folder")) line.folder = set.Get("folder") as string;
                if (set.Get("running") is string game) running = game.Length == 0 ? [] : [new("scarlett.exe", Path.Combine(game, "scarlett.exe"))];
                if (set.Get("spoil") is bool spoil) net.File = spoil ? [.. net.Whole[..^1], 0xEE] : net.Whole;
                if (set.Get("full") is bool full) { int n = 0; Files.BeforeMove = full ? _ => { if (++n == 12) throw new IOException("There is not enough space on the disk."); } : null; }
                line.Out(new JObj { ["id"] = m["id"] });
            }
            else _ = Answer(m);
        }
        return 0;

        async Task Answer(JObj m) { var a = await desk.Call((string)m["call"]!, m.Get("args") as JObj ?? []); a["id"] = m["id"]; line.Out(a); }
    }

    public string? PickFolder(string title, string? start) => folder;
    public IReadOnlyList<string> PickFiles(string title, string filter, bool several) => [];
    public string? SaveFile(string title, string name, string filter) => null;
    public void OpenFolder(string path) { }
    public void OpenPage(string address) => Out(new JObj { ["event"] = "opened", ["value"] = new JObj { ["address"] = address } });
    public void OpenGuide(string file) { }
    public void OpenStudio(string? name, string? text) { }
    public void Tell(string name, JObj value) => Out(new JObj { ["event"] = name, ["value"] = value });
    public void Update(UpdatePlan plan) { }
    public string? WebView => "1.2.3";
}
