// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using Vcl.Core;

namespace Vcl.Desktop;

/// <summary>
/// The moment when one version takes the place of the other: this program is closed, and either VCL-Setup.exe or the new VCL.exe goes
/// on. Whatever happens, VCL opens again and says what became of the update.
///   VCL.exe --finish-update DIR [--game DIR]     started from the folder of the data, by the version that is in DIR
/// </summary>
static class Relay
{
    /// <summary>The tests start the same files without a window, and without the questions of Windows.</summary>
    static readonly bool Test = Environment.GetEnvironmentVariable("VCL_DESKTOP_TEST") == "1";

    public static void Begin(UpdatePlan plan, AppData data)
    {
        try
        {
            if (!Test) SelfUpdate.MarkAsDownloaded(plan.File);
            var p = new ProcessStartInfo(plan.File) { UseShellExecute = !Test, WorkingDirectory = data.Updates };
            if (plan.Setup)
            {
                foreach (var a in Test ? (string[])["/VERYSILENT", "/SUPPRESSMSGBOXES"] : ["/SILENT"]) p.ArgumentList.Add(a);
                p.ArgumentList.Add("/SP-"); p.ArgumentList.Add("/NORESTART"); p.ArgumentList.Add("/update=1"); p.ArgumentList.Add("/DIR=" + Start.Program);
                if (plan.Game is not null) p.ArgumentList.Add("/game=" + plan.Game);
            }
            else
            {
                p.ArgumentList.Add("--finish-update"); p.ArgumentList.Add(Start.Program);
                if (plan.Game is not null) { p.ArgumentList.Add("--game"); p.ArgumentList.Add(plan.Game); }
            }
            using var started = Process.Start(p);
        }
        catch (Exception e) when (e is Win32Exception or IOException or UnauthorizedAccessException or InvalidOperationException)
        {
            data.Log("error: the update was not started: " + e.Message);
            data.Set("updates.failed", "Windows did not start the new version" + (e is Win32Exception ? "." : ": " + Files.Why(e)) + " Your version is still there.");
            Open(Start.Program);
        }
    }

    public static int? Run(string[] args)
    {
        if (args[0] != "--finish-update") return null;
        string? After(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
        if (After(args[0]) is not { } said || !Path.IsPathFullyQualified(said)) return 2;
        var to = Path.TrimEndingDirectorySeparator(Path.GetFullPath(said));
        // only a copy of VCL from the archive is replaced this way, and never the folder this runs from
        if (!File.Exists(Path.Combine(to, SelfUpdate.Exe)) || !File.Exists(Path.Combine(to, "payload", "mod", "VERSION")) || SelfUpdate.Installed(to) || to.Equals(Start.Program, StringComparison.OrdinalIgnoreCase)) return 2;
        var data = AppData.Usual(to);
        int code = 1;
        try
        {
            if (!SelfUpdate.WaitFree(to, TimeSpan.FromSeconds(30))) throw new InstallException("VCL was still open, so its files could not be replaced. Nothing was changed.");
            SelfUpdate.Swap(Start.Program, to, Path.Combine(data.Updates, "previous"));
            code = 0;
            if (After("--game") is { } game)
                try { Headless.PutMod(game, Path.Combine(to, "payload", "mod"), data); }
                catch (Exception e) when (e is InstallException or IOException or UnauthorizedAccessException) { data.Log("error: the mod in the game was not updated: " + e.Message); data.Set("updates.failed", "VCL Desktop is up to date, but not VCL in the game: " + Files.Why(e)); }
        }
        catch (Exception e) when (e is InstallException or IOException or UnauthorizedAccessException) { data.Log("error: the update stopped: " + e.Message); data.Set("updates.failed", Files.Why(e)); }
        Open(to);
        return code;
    }

    static void Open(string program)
    {
        try { using var p = Process.Start(new ProcessStartInfo(Path.Combine(program, SelfUpdate.Exe)) { UseShellExecute = false, WorkingDirectory = program }); }
        catch (Exception e) when (e is Win32Exception or IOException or InvalidOperationException) { }
    }
}
