// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;
using Vcl.Core;

namespace Vcl.Tests;

/// <summary>The one setting of VISE that VCL Desktop writes: how much memory a script may use. The games are made up.</summary>
static class MemoryTests
{
    const long MB = 1 << 20;
    static readonly IReadOnlyList<RunningProgram> Nobody = [];

    sealed class Game : IDisposable
    {
        public readonly Scratch D = new();
        public IReadOnlyList<RunningProgram> Running = Nobody;
        public Game(string? ini = null, bool vise = true)
        {
            D.Write("game/scarlett.exe", "the game");
            if (vise) { D.Write("game/scripts/lib/ui_kit.luau", "-- kit"); D.Write("game/vise-bundle.json", """{ "version": "1.2.0" }"""); }
            if (ini is not null) File.WriteAllBytes(Ini, Encoding.Latin1.GetBytes(ini));
        }
        public string Folder => D.At("game");
        public string Ini => D.At("game", "vise.ini");
        public string Copy => D.At("game", ViseMemory.Copy);
        public string? Text => File.Exists(Ini) ? Encoding.Latin1.GetString(File.ReadAllBytes(Ini)) : null;
        public ViseMemory M => new(Folder, null, () => Running);
        public void Dispose() => D.Dispose();
    }

    [Test] static void The_limit_is_read_as_VISE_reads_it()
    {
        foreach (var (text, mb) in new (string, double)[]
        {
            ("", 16), ("[vise]\ntick_hz = 60\n", 16), ("[vise]\nmax_memory_bytes = 33554432\n", 32), ("[LUAU]\r\n Max_Memory_Bytes=25165824 ; more\r\n", 24), ("max_memory_bytes = 8388608", 8),
            ("[vise]\n# max_memory_bytes = 33554432\n", 16), ("[dev_bridge]\nmax_memory_bytes = 33554432\n", 16), ("[vise\nmax_memory_bytes = 33554432\n", 16), ("[vise]\nmax_memory_bytes = 32 MB\n", 16), ("[vise]\nmax_memory_bytes = -1\n", 16),
            ("[vise]\nmax_memory_bytes = 1\n", 8), ("[vise]\nmax_memory_bytes = 99999999999999999999999\n", 32), ("[vise]\nmax_memory_bytes = 33554432\n[luau]\nmax_memory_bytes = 8388608\n", 8), ("\u00EF\u00BB\u00BF[vise]\nmax_memory_bytes = 20971520\n", 20),
        }) Check.That(ViseMemory.Read(text) == (long)(mb * MB), $"{mb} MB from: {text.ReplaceLineEndings("|")} (read {ViseMemory.Read(text) / (double)MB})");
    }

    [Test] static void Given_then_taken_back_the_file_is_the_same_to_the_byte()
    {
        foreach (var ini in new[]
        {
            "[vise]\ntick_hz = 60\nlog_level = info\n", "[vise]\r\ntick_hz = 60\r\n", "[vise]\ntick_hz = 60", "[vise]\r\nx = 1", "", "\n\n", "[vise]\n\n\n", "\u00EF\u00BB\u00BF[vise]\r\n; caf\u00C3\u00A9 \u00E9\r\nplugins_dir = plugins\r\n",
            "[vise]\nmax_memory_bytes = 8388608\n", "[luau]\nmax_scripts = 64\nmax_memory_bytes = 20971520\n[dev_bridge]\nenabled = false", "[tracer]\nmode = 1\r\n\r\n",
        })
        {
            using var g = new Game(ini);
            var had = g.M.Check();
            var c = g.M.Give();
            Check.That(c is { Bytes: 32 * MB, Ours: true, Cannot: null } && g.Text!.StartsWith(ini, StringComparison.Ordinal), "32 MB, and what was there comes first: " + ini.ReplaceLineEndings("|"));
            Check.Same(ini, Encoding.Latin1.GetString(File.ReadAllBytes(g.Copy)), "a copy is kept first");
            var once = g.Text; Check.That(g.M.Give().Bytes == 32 * MB && g.Text == once, "a second click writes nothing");
            Check.That(g.M.TakeBack() == had with { File = g.Ini }, "the former limit"); Check.Same(ini, g.Text, "every byte is back"); Check.That(!File.Exists(g.Copy), "the copy is no longer needed");
            Check.Throws<InstallException>(() => g.M.TakeBack(), "nothing of ours is left"); Check.Same(ini, g.Text, "and nothing moved");
        }
    }

    [Test] static void The_way_back_keeps_what_is_easily_lost()
    {
        // an empty file hides the one of the folder of the scripts: without it, another limit would come back
        using (var g = new Game("")) { g.D.Write("game/scripts/vise.ini", "[vise]\nmax_memory_bytes = 8388608\n"); var had = g.M.Check(); g.M.Give(); Check.That(g.M.TakeBack() == had && g.Text == "", "the empty file is there again, with its limit"); }
        foreach (var ini in new[] { "[vise]\ntick_hz = 60\r", "\r", "[vise]\r\nx = 1\r" }) using (var g = new Game(ini)) { g.M.Give(); g.M.TakeBack(); Check.Same(ini, g.Text, "an end of line of an old Mac stays"); Check.That(!File.Exists(g.Copy), "no copy is left"); }
        using (var g = new Game("[vise]\n"))
        {
            File.SetAttributes(g.Ini, FileAttributes.ReadOnly | FileAttributes.Hidden); g.M.Give(); Check.That(File.GetAttributes(g.Ini).HasFlag(FileAttributes.ReadOnly | FileAttributes.Hidden), "read-only and hidden, as before");
            g.M.TakeBack(); Check.That(File.GetAttributes(g.Ini).HasFlag(FileAttributes.ReadOnly | FileAttributes.Hidden), "and after the way back"); File.SetAttributes(g.Ini, FileAttributes.Normal);
        }
        using (var g = new Game("")) { g.M.Give(); File.Delete(g.Ini); g.M.Give(); g.M.TakeBack(); Check.That(g.Text is null, "a copy of another day does not come back"); }
    }

    [Test] static void Held_by_another_program_nothing_is_left_behind()
    {
        const string ini = "[vise]\ntick_hz = 60\n";
        foreach (var share in new[] { FileShare.None, FileShare.Read, FileShare.ReadWrite })
        {
            using var g = new Game(ini); var before = Directory.GetFileSystemEntries(g.Folder).Order().ToArray();
            using (new FileStream(g.Ini, FileMode.Open, FileAccess.Read, share))
            {
                var said = Check.Throws<InstallException>(() => g.M.Give(), "held").Message;
                Check.That(said.Contains("Nothing was changed") && said.Contains("vise.ini") && !said.Contains(":\\"), said);
            }
            Check.That(Directory.GetFileSystemEntries(g.Folder).Order().SequenceEqual(before), "no copy and no half file: " + string.Join(", ", Directory.GetFileSystemEntries(g.Folder).Select(Path.GetFileName))); Check.Same(ini, g.Text, "whole");
        }
    }

    [Test] static void Without_a_file_one_is_made_and_leaves_again()
    {
        using var g = new Game();
        Check.That(g.M.Check() is { Bytes: 16 * MB, Ours: false }, "the usual limit");
        Check.That(g.M.Give() is { Bytes: 32 * MB, Ours: true } && !File.Exists(g.Copy), "made"); g.M.TakeBack(); Check.That(!File.Exists(g.Ini), "gone");
        // VISE reads the one of the folder of the scripts when none is beside the program: a new file there would hide it.
        var inside = g.D.Write("game/scripts/vise.ini", "[luau]\nmax_storage_bytes = 131072\n");
        g.M.Give(); Check.That(!File.Exists(g.Ini) && File.ReadAllText(inside).StartsWith("[luau]\nmax_storage_bytes = 131072\n"), "the file VISE reads is the one that changes");
        g.M.TakeBack(); Check.Same("[luau]\nmax_storage_bytes = 131072\n", File.ReadAllText(inside), "back");
    }

    [Test] static void What_the_player_changes_afterwards_stays()
    {
        using var g = new Game("[vise]\ntick_hz = 60");
        g.M.Give(); File.AppendAllText(g.Ini, "log_level = debug\n"); g.M.TakeBack();
        Check.Same("[vise]\ntick_hz = 60\n[vise]\nlog_level = debug\n", g.Text, "a line written below stays, in its section"); Check.That(File.Exists(g.Copy), "the copy stays, the file is another one");
        File.WriteAllText(g.Ini, "[vise]\n"); g.M.Give(); File.AppendAllText(g.Ini, "[dev_bridge]\nenabled = false\n"); g.M.TakeBack();
        Check.Same("[vise]\n[dev_bridge]\nenabled = false\n", g.Text, "a section too");
        File.WriteAllText(g.Ini, "[vise]\n"); g.M.Give(); var own = g.Text!.Replace("33554432", "25165824"); File.WriteAllText(g.Ini, own);
        Check.That(g.M.Check() is { Bytes: 24 * MB, Ours: false }, "another number is the player's"); Check.Throws<InstallException>(() => g.M.TakeBack(), "and is not taken out"); Check.Same(own, g.Text, "nothing moved");
        Check.That(g.M.Give().Bytes == 32 * MB, "more, once more"); g.M.TakeBack(); Check.Same(own, g.Text, "and back to the player's number");
        File.WriteAllText(g.Ini, "[vise]\nmax_memory_bytes = 33554432\n"); Check.That(g.M.Check() is { Bytes: 32 * MB, Ours: false }, "the player did it by hand"); var by = g.Text; g.M.Give(); Check.Same(by, g.Text, "nothing to do");
    }

    [Test] static void Refused_and_nothing_is_written()
    {
        const string ini = "[vise]\ntick_hz = 60\n";
        using (var g = new Game(ini))
        {
            g.Running = [new("scarlett.exe", Path.Combine(g.Folder, "scarlett.exe"))];
            Check.That(Check.Throws<InstallException>(() => g.M.Give(), "the game runs").Message.Contains("Close the game"), "it says why"); Check.Same(ini, g.Text, "nothing written"); Check.That(!File.Exists(g.Copy), "no copy");
            g.Running = Nobody; g.M.Give(); var with = g.Text; g.Running = [new("scarlett.exe", Path.Combine(g.Folder, "scarlett.exe"))];
            Check.Throws<InstallException>(() => g.M.TakeBack(), "the way back too"); Check.Same(with, g.Text, "nothing written");
        }
        using (var g = new Game(ini, vise: false)) { Check.Throws<InstallException>(() => g.M.Give(), "no VISE"); Check.Same(ini, g.Text, "nothing written"); }
        using (var g = new Game(ini)) { g.D.Write("game/" + ViseInstaller.Journal, "{}"); Check.Throws<InstallException>(() => g.M.Give(), "a change of VISE stopped half way"); Check.Same(ini, g.Text, "nothing written"); }
        using (var g = new Game("[\0v\0i\0s\0e\0]\0")) { Check.That(g.M.Check().Cannot is not null, "two bytes a letter"); Check.Throws<InstallException>(() => g.M.Give(), "not a plain text"); }
        using (var g = new Game(ini + new string('#', 256 << 10))) Check.Throws<InstallException>(() => g.M.Give(), "larger than what VISE reads");
        using (var g = new Game(ini))
        {
            using (new FileStream(g.Ini, FileMode.Open, FileAccess.Read, FileShare.Read)) Check.That(Check.Throws<InstallException>(() => g.M.Give(), "held by another program").Message.Contains("Nothing was changed"), "it says so");
            Check.Same(ini, g.Text, "whole");
        }
        using (var g = new Game(ini)) { File.SetAttributes(g.Ini, FileAttributes.ReadOnly); Check.That(g.M.Give().Bytes == 32 * MB, "read-only is no obstacle"); g.M.TakeBack(); Check.Same(ini, g.Text, "back"); }
    }

    [Test] static void The_pages_and_the_diagnostics()
    {
        using var g = new Game("[vise]\ntick_hz = 60\n");
        var payload = Path.Combine(Path.GetDirectoryName(Program.Here)!, "payload"); var data = new AppData(g.D.At("data"));
        var desk = new Desk(g.D.At("program"), payload, data, new StudioService(Path.Combine(payload, "studio"), g.D.At("pages"), "https://studio.vcl.example"), new FakeShell(), "0.2.0", new Updates(null, new FakeNetwork(System.Net.HttpStatusCode.NotFound, "")), () => g.Running, [g.D.At("none")]);
        JObj Ask(string name) => desk.Call(name, []).GetAwaiter().GetResult();
        Check.That(Ask("memory.state")["ok"] is false, "no game yet");
        data.Set("game", g.Folder);
        JObj Do(string name) { var r = Ask(name); Check.That(r["ok"] is true, $"{name}: {r.Get("error")}"); return (JObj)r["value"]!; }
        string Line() { var f = Diagnostics.Run(g.D.At("program"), payload, data, g.Folder, "1", () => g.Running).Single(x => x.Id == "memory"); return f.State + " " + f.Text + " " + f.Help; }
        Check.That(Do("memory.state") is { } a && a["mb"] is 16L && a["full"] is false && a["ours"] is false, "16 MB"); Check.That(Line().StartsWith("Good") && Line().Contains("16 MB"), Line());
        g.D.Write("game/vise.log", "[ERROR] vcl.luau: Luau VM memory budget exceeded (16384 KiB; vise.ini max_memory_bytes sets it, 8..32 MiB)\n"); Check.That(Line().StartsWith("Bad") && Line().Contains("more memory"), Line());
        Check.That(Do("memory.give") is { } b && b["mb"] is 32L && b["full"] is true && b["ours"] is true, "32 MB"); Check.That(Line().StartsWith("Note") && Line().Contains("start the game again"), Line());
        Check.That(Do("memory.back")["mb"] is 16L, "back"); File.Delete(g.D.At("game", "vise.log")); File.WriteAllText(g.Ini, "[vise]\nmax_memory_bytes = 8388608\n"); Check.That(Line().StartsWith("Note") && Line().Contains("VCL needs"), Line());
    }
}
