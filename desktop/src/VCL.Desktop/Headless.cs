// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO;
using System.Text;
using Vcl.Core;

namespace Vcl.Desktop;

/// <summary>
/// What VCL-Setup.exe asks, without a window: the same installer of the mod as the application. The answer is a text file, first
/// line "ok" or "error", then what to show. Exit code 0 when it was done.
///   VCL.exe --find-game --answer FILE            the folders where VISE is, one a line
///   VCL.exe --where --answer FILE                the folder of the game in the settings, and the version of VCL there; both can be empty
///   VCL.exe --check-game DIR --answer FILE       the folder that will be used, VISE, what is installed there
///   VCL.exe --install-mod DIR --answer FILE [--progress FILE]
///   VCL.exe --remove-mod DIR --answer FILE [--progress FILE]
/// </summary>
static class Headless
{
    public static int? Run(string[] args)
    {
        string? After(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
        if (args[0] is not ("--find-game" or "--where" or "--check-game" or "--install-mod" or "--remove-mod")) return null;
        var answer = After("--answer");
        if (answer is null) return 2;
        var data = AppData.Usual(Start.Program);
        int Say(bool ok, params string[] lines) { File.WriteAllText(answer, (ok ? "ok" : "error") + "\r\n" + string.Join("\r\n", lines).ReplaceLineEndings("\r\n") + "\r\n", new UTF8Encoding(true)); return ok ? 0 : 1; }
        try
        {
            var search = Environment.GetEnvironmentVariable("VCL_DESKTOP_SEARCH") is { Length: > 0 } s ? s.Split('|') : null;
            if (args[0] == "--find-game") return Say(true, [.. GameFolder.Candidates(search)]);
            if (args[0] == "--where")
            {
                var known = data.Text("game");
                bool there = known.Length > 0 && GameFolder.HasVise(known);
                return Say(true, there ? known : "", there && new ModInstaller(known).Check() is { State: not ModState.NotInstalled } m ? m.Version.Length > 0 ? m.Version : "unknown" : "");
            }
            var (game, why) = GameFolder.Find(After(args[0]));
            if (game is null) return Say(false, why!);
            var progress = After("--progress");
            var steps = progress is null ? null : new Steps(progress);
            var installer = new ModInstaller(game, data.Log);
            var mod = Path.Combine(Start.Payload, "mod");
            switch (args[0])
            {
                case "--check-game":
                    var c = installer.Check();
                    var (fit, text) = GameFolder.JudgeVise(game);
                    if (fit == GameFolder.ViseFit.TooOld) return Say(false, text);
                    var busy = GameFolder.FindRunning(game);
                    return busy is not null ? Say(false, $"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running).") : Say(true, game, text, c.State.ToString(), c.Version);
                case "--install-mod":
                    var r = PutMod(game, mod, data, steps);
                    data.Set("game", game);
                    return Say(true, [r.Version, r.Backup ?? "", .. r.Notes]);
                default:
                    var (copied, left) = installer.Uninstall(mod, null, steps);
                    return Say(true, [copied ?? "", .. left]);
            }
        }
        catch (InstallException e) { data.Log($"{args[0]} refused: {e.Message}"); return Say(false, e.Message); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { data.Log($"{args[0]} error: {e.Message}"); return Say(false, Files.Why(e) + "\r\nClose the game and the programs that use its folder, then try again."); }
    }

    /// <summary>The mod of this version in the game. What was there is copied first.</summary>
    public static InstallReport PutMod(string game, string mod, AppData data, IProgress<InstallStep>? steps = null)
    {
        var installer = new ModInstaller(game, data.Log);
        if (installer.Check().State != ModState.NotInstalled && File.Exists(GameFolder.Storage(game)) && GameFolder.FindRunning(game) is null) new DataBackups(Path.Combine(data.Backups, "Game"), data.Log).Create(game, null, "before-update");
        return installer.Install(mod, steps);
    }

    /// <summary>The progress for the window of the installer: "42|Copying x", the last line counts.</summary>
    sealed class Steps(string file) : IProgress<InstallStep>
    {
        public void Report(InstallStep value)
        {
            try { File.WriteAllText(file, $"{(int)(value.Part * 100)}|{value.Text}"); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
    }
}
