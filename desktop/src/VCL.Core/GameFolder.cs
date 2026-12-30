// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>The folder of the game: where it is, which VISE it has, whether something runs from it. It only reads.</summary>
public static partial class GameFolder
{
    public const string Record = "vcl-installed.json", Journal = "vcl-installing.json";
    public static readonly Version Oldest = new(0, 9, 7);
    public static readonly string[] Tried = ["0.9.7", "1.1.0", "1.2.0"];                   // the versions of VISE that VCL was played with

    public static string Scripts(string game) => Path.Combine(game, "scripts");
    public static string Storage(string game) => Path.Combine(game, "scripts", ".data", "vcl.json");
    /// <summary>The files with the looks of the cars kept in the garages (one for each script vcl_garage_shelf_N.luau), those that are there.</summary>
    public static List<string> Shelves(string game) =>
        Enumerable.Range(1, 9).Select(i => Path.Combine(game, "scripts", ".data", $"vcl_garage_shelf_{i}.json")).Where(File.Exists).ToList();
    public static bool HasVise(string folder) => File.Exists(Path.Combine(folder, "scripts", "lib", "ui_kit.luau"));

    /// <summary>The folder that holds the "scripts" folder of VISE, from what the player chose: that folder, one inside it, or a file of it.</summary>
    public static (string? Path, string? Why) Find(string? said)
    {
        var t = (said ?? "").Trim().Trim('"').Trim();
        if (t.Length == 0) return (null, "No folder was given.");
        if (t.Length == 2 && t[1] == ':') t += "\\";
        try
        {
            t = Path.GetFullPath(t);
            if (File.Exists(t)) t = Path.GetDirectoryName(t)!;
            if (!Directory.Exists(t)) return (null, "This folder does not exist.");
            t = Path.TrimEndingDirectorySeparator(t);
            for (int up = 0; up < 2; up++)
                if (!Directory.Exists(Path.Combine(t, "scripts")) && Path.GetFileName(t).ToLowerInvariant() is "scripts" or "lib" && Path.GetDirectoryName(t) is { } parent) t = Path.TrimEndingDirectorySeparator(parent);
            if (HasVise(t)) return (t, null);
            if (File.Exists(Path.Combine(t, "scripts", "vcl.luau")) && File.Exists(Path.Combine(t, "install", "Install-VCL.ps1")))
                return (null, "This is the folder of VCL itself. Choose the folder of the game, the one that holds the \"scripts\" folder of VISE.");
            var inside = Directory.EnumerateDirectories(t).FirstOrDefault(HasVise);
            return (null, inside is not null ? $"VISE is not here, but in the folder \"{Path.GetFileName(inside)}\" inside it: choose that one."
                : "VISE was not found here. Choose the folder that holds the \"scripts\" folder of VISE. If VISE is not installed yet, install it first.");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException) { return (null, "This folder could not be read: " + Files.Why(e)); }
    }

    /// <summary>The folder the player chose, or the folder of the file they chose. Null when there is none.</summary>
    public static string? Folder(string? said)
    {
        var t = (said ?? "").Trim().Trim('"').Trim();
        try { return t.Length < 3 ? null : File.Exists(t) ? Path.GetDirectoryName(Path.GetFullPath(t)) : Directory.Exists(t) ? Path.TrimEndingDirectorySeparator(Path.GetFullPath(t)) : null; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException) { return null; }
    }

    /// <summary>
    /// Folders of the fixed disks where VISE is installed, in the usual places and two levels down at most. They are proposed to the
    /// player, never chosen for them.
    /// </summary>
    /// <param name="fits">Another question than "is VISE there?".</param>
    public static List<string> Candidates(IEnumerable<string>? roots = null, int milliseconds = 2500, Func<string, bool>? fits = null)
    {
        fits ??= HasVise;
        var end = Stopwatch.StartNew();
        var found = new List<string>();
        roots ??= DriveInfo.GetDrives().Where(d => d.DriveType == DriveType.Fixed && d.IsReady).Select(d => d.RootDirectory.FullName);
        string[] shelves = ["games", "jeux", "program files", "program files (x86)", "steamlibrary", "steam", "epic games", "rockstar games", "xboxgames"];
        IEnumerable<string> Folders(string of)
        {
            try { return Directory.EnumerateDirectories(of).Where(d => (File.GetAttributes(d) & (FileAttributes.ReparsePoint | FileAttributes.System)) == 0).ToList(); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return []; }
        }
        void Look(string folder, int depth)
        {
            if (end.ElapsedMilliseconds > milliseconds || found.Count >= 8) return;
            if (fits(folder)) { found.Add(Path.TrimEndingDirectorySeparator(folder)); return; }
            if (depth > 0) foreach (var d in Folders(folder)) Look(d, depth - 1);
        }
        foreach (var root in roots)
            foreach (var d in Folders(root))
            {
                bool shelf = shelves.Contains(Path.GetFileName(d).ToLowerInvariant());
                Look(d, shelf ? 1 : 0);
                if (shelf && Directory.Exists(Path.Combine(d, "steamapps", "common"))) Look(Path.Combine(d, "steamapps", "common"), 1);
            }
        return found.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
    }

    /// <summary>
    /// The name of a program that runs from the folder, or null. The same folder can have two names (another drive letter, a link):
    /// a program with another path counts when it is, by name, size and date, the one of this folder.
    /// </summary>
    public static string? FindRunning(string game, Func<IReadOnlyList<RunningProgram>>? listing = null)
    {
        var own = new Dictionary<string, (long, DateTime)>(StringComparer.OrdinalIgnoreCase);
        foreach (var f in new DirectoryInfo(game).EnumerateFiles("*.exe")) own[f.Name] = (f.Length, f.LastWriteTimeUtc);
        var roots = new[] { game.TrimEnd('\\') + "\\", Programs.RealPath(game).TrimEnd('\\') + "\\" };
        foreach (var p in (listing ?? Programs.List)())
        {
            if (p.Path.Length > 0 && roots.Any(r => p.Path.StartsWith(r, StringComparison.OrdinalIgnoreCase))) return p.Name;
            if (!own.TryGetValue(p.Name, out var mine)) continue;
            if (p.Path.Length == 0) return p.Name;
            var other = new FileInfo(p.Path);
            if (!other.Exists || (other.Length, other.LastWriteTimeUtc) == mine) return p.Name;
        }
        return null;
    }

    // ---- VISE ----------------------------------------------------------------------------------------------------------
    [GeneratedRegex(@"^\s*v?([0-9]+\.[0-9]+(?:\.[0-9]+){0,2})")] private static partial Regex VersionText();
    [GeneratedRegex(@"vise_core .*version=(\S+)")] private static partial Regex LogVersion();
    static Version? ReadVersion(string? text) => text is not null && VersionText().Match(text) is { Success: true } m && Version.TryParse(m.Groups[1].Value, out var v) ? v : null;

    /// <summary>From the file VISE is delivered with, else from the first lines of its log. Null when neither says it.</summary>
    public static Version? ViseVersion(string game)
    {
        if (ReadObject(Path.Combine(game, "vise-bundle.json"))?.Get("version") is string s && ReadVersion(s) is { } v) return v;
        try { foreach (var line in Lines(Path.Combine(game, "vise.log")).Take(40)) if (LogVersion().Match(line) is { Success: true } m) return ReadVersion(m.Groups[1].Value.TrimEnd(';')); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return null;
    }

    public enum ViseFit { Fine, NotTried, Unknown, TooOld, Missing }
    /// <summary>VCL runs on this VISE, but not its garages.</summary>
    public static bool NoGarages(string game) => ViseVersion(game) is { Major: < 1 };

    public static (ViseFit Fit, string Text) JudgeVise(string game)
    {
        if (!HasVise(game)) return (ViseFit.Missing, "VISE is not installed in this folder.");
        if (ViseVersion(game) is not { } v) return (ViseFit.Unknown, $"The version of VISE could not be read. VCL needs {Oldest} or later.");
        var w = new Version(v.Major, v.Minor, Math.Max(0, v.Build));
        if (w < Oldest) return (ViseFit.TooOld, $"VISE {v} is too old: VCL needs {Oldest} or later.");
        return Tried.Contains(w.ToString()) ? (ViseFit.Fine, $"VISE {v}" + (NoGarages(game) ? ". The garages of VCL need VISE 1.0 or newer; the rest works" : "")) : (ViseFit.NotTried, $"VISE {v}. VCL was played with {string.Join(" and ", Tried)}; another version may work.");
    }

    // ---- files read while another program may use them --------------------------------------------------------------------
    public static IEnumerable<string> Lines(string path)
    {
        if (!File.Exists(path)) yield break;
        using var r = new StreamReader(new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete), Encoding.UTF8);
        while (r.ReadLine() is { } line) yield return line;
    }

    /// <summary>A JSON object, or null when the file is not there or is not one. A byte order mark is accepted: Windows' own tools write one.</summary>
    public static JObj? ReadObject(string path)
    {
        try
        {
            if (!File.Exists(path) || new FileInfo(path).Length > 8 << 20) return null;
            using var r = new StreamReader(new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete), Encoding.UTF8);
            return Json.Parse(r.ReadToEnd()) as JObj;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }
}
