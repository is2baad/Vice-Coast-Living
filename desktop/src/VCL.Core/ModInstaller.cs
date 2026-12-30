// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>An installation that did not happen, said in plain words. Changed: false when nothing was touched.</summary>
public sealed class InstallException(string message, bool changed = false) : Exception(message) { public bool Changed { get; } = changed; }

public readonly record struct InstallStep(double Part, string Text);
public sealed record InstallReport(string Version, int Files, int Written, string? Backup, IReadOnlyList<string> Notes);
public enum ModState { NotInstalled, Installed, Damaged, HalfWay, ByHand }
public sealed record ModCheck(ModState State, string Version, int Files, IReadOnlyList<string> Missing, IReadOnlyList<string> Changed)
{
    /// <summary>Files that another program holds just now: nothing is known against them.</summary>
    public IReadOnlyList<string> Unread { get; init; } = [];
}

/// <summary>A folder of story saves the player pointed at, as it was read: names, and size.</summary>
public sealed record SavesFolder(string Path, IReadOnlyList<string> Files, long Bytes);

/// <summary>
/// Installs, checks, restores or removes the files of the mod in a game folder where VISE already is. The same rules, the same
/// record, the same copies as install/Install-VCL.ps1 of VCL 0.1.0, so that either can go on after the other. It writes VCL's own
/// files only: vcl.luau, vcl_garage_shelf_*.luau, lib\vcl_*.luau and vcl_assets\*. It never changes VISE, the game, the saves, vcl.json or another mod, and
/// writes nothing while a program runs from that folder. Stopped half way, it leaves VCL switched off, never half new.
/// </summary>
public sealed partial class ModInstaller(string game, Action<string>? log = null, Func<IReadOnlyList<RunningProgram>>? programs = null)
{
    [GeneratedRegex(@"\A(vcl\.luau|vcl_garage_shelf_[1-9]\.luau|lib\\vcl_[A-Za-z0-9_]+\.luau|vcl_assets\\[A-Za-z0-9_-][A-Za-z0-9_.-]*)\z", RegexOptions.IgnoreCase)] private static partial Regex OursText();
    [GeneratedRegex(@"\Avcl-backup-[0-9]{8}-[0-9]{6}(-[0-9]+)?\z")] private static partial Regex BackupName();
    [GeneratedRegex(@"\Avcl-backup-[0-9]{8}-[0-9]{6}(-[0-9]+)?\.part\z")] private static partial Regex PartName();
    [GeneratedRegex(@"\A([0-9a-f]{64})  scripts/(.+)\z")] private static partial Regex SumLine();

    const string Script = "vcl.luau";                                              // the one VISE starts: first to leave, last to come back
    static readonly StringComparer Names = StringComparer.OrdinalIgnoreCase;
    string Scripts => Path.Combine(game, "scripts");
    string In(string name) => Path.Combine(Scripts, name);
    string RecordPath => Path.Combine(game, GameFolder.Record);
    string JournalPath => Path.Combine(game, GameFolder.Journal);

    /// <summary>Only names of ours may ever be written or removed, whatever a damaged record says.</summary>
    public static bool Ours(string name) => OursText().IsMatch(name) && !name.Contains("..", StringComparison.Ordinal);

    static Dictionary<string, string> ReadFiles(JObj? record)
    {
        var o = new Dictionary<string, string>(Names);
        if (record?.Get("files") is JObj files) foreach (var (name, hash) in files) if (Ours(name) && hash is string h) o[name] = h.ToUpperInvariant();
        return o;
    }
    static JObj WriteFiles(IEnumerable<KeyValuePair<string, string>> files)
    {
        var o = new JObj();
        foreach (var (name, hash) in files.OrderBy(f => f.Key, Names)) o[name] = hash;
        return o;
    }
    void Say(string text) => log?.Invoke(text);

    // ---- the package ------------------------------------------------------------------------------------------------------
    /// <summary>The files of the mod in a package: name inside "scripts" -> (path, hash). Refused when one is missing or damaged.</summary>
    public static (string Version, Dictionary<string, (string Path, string Hash)> Files) ReadPackage(string package)
    {
        string top = Path.Combine(package, "scripts"), list = Path.Combine(package, "SHA256SUMS.txt"), version = Path.Combine(package, "VERSION");
        if (!File.Exists(Path.Combine(top, Script)) || !File.Exists(list) || !File.Exists(version)) throw new InstallException("The files of VCL are not complete in this copy of VCL Desktop. Install VCL Desktop again. Nothing was changed.");
        var said = new Dictionary<string, string>(Names);
        foreach (var l in File.ReadAllLines(list)) if (SumLine().Match(l) is { Success: true } m) said[m.Groups[2].Value.Replace('/', '\\')] = m.Groups[1].Value.ToUpperInvariant();
        var files = new Dictionary<string, (string, string)>(Names);
        var wrong = new List<string>();
        // the list says what the version is made of: a file left there by an older one is not looked at, and never copied
        foreach (var (name, want) in said)
        {
            var f = Path.Combine(top, name);
            if (!Ours(name)) wrong.Add("not part of VCL: " + name); else if (!File.Exists(f)) wrong.Add("missing: " + name); else if (Files.Hash(f) != want) wrong.Add("damaged: " + name); else files[name] = (f, want);
        }
        if (!said.ContainsKey(Script)) wrong.Add("missing: " + Script);
        if (wrong.Count > 0) throw new InstallException($"The files of VCL in this copy of VCL Desktop are not as they should be ({wrong[0]}). Install VCL Desktop again. Nothing was changed.");
        return (File.ReadLines(version).First().Trim(), files);
    }

    // ---- reading ------------------------------------------------------------------------------------------------------------
    public ModCheck Check()
    {
        var record = GameFolder.ReadObject(RecordPath);
        var files = ReadFiles(record);
        var version = record?.Get("version") as string ?? "";
        List<string> missing = [], changed = [], unread = [];
        foreach (var (name, hash) in files.OrderBy(f => f.Key, Names))
            try { if (!File.Exists(In(name))) missing.Add(name); else if (Files.Hash(In(name)) != hash) changed.Add(name); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { unread.Add(name); }
        var state = File.Exists(JournalPath) ? ModState.HalfWay : files.Count == 0 ? File.Exists(In(Script)) ? ModState.ByHand : ModState.NotInstalled
            : missing.Count + changed.Count > 0 ? ModState.Damaged : ModState.Installed;
        return new ModCheck(state, version, files.Count, missing, changed) { Unread = unread };
    }

    bool IsBackup(string? name) => name is not null && BackupName().IsMatch(name) && File.Exists(Path.Combine(game, name, "vcl-backup.json"));
    /// <summary>The former versions kept in the folder of the game, newest first.</summary>
    public List<string> Backups() => Directory.EnumerateDirectories(game, "vcl-backup-*").Select(d => Path.GetFileName(d)!).Where(IsBackup).OrderByDescending(n => n, StringComparer.Ordinal).ToList();

    /// <summary>What a kept version holds: its version, its files, and the ones that are missing or damaged.</summary>
    public (string Version, IReadOnlyDictionary<string, string> Files, IReadOnlyList<string> Wrong) ReadBackup(string name)
    {
        if (!IsBackup(name)) throw new InstallException("There is no such copy of an earlier version. Nothing was changed.");
        var kept = GameFolder.ReadObject(Path.Combine(game, name, "vcl-backup.json"));
        var files = ReadFiles(kept);
        var wrong = files.Where(f => Path.Combine(game, name, f.Key) is var p && (!File.Exists(p) || Files.Hash(p) != f.Value)).Select(f => f.Key).ToList();
        if (!files.ContainsKey(Script)) wrong.Add(Script);
        return (kept?.Get("version") as string ?? "unknown", files, wrong);
    }

    void RefuseWhenRunning()
    {
        string? busy;
        try { busy = GameFolder.FindRunning(game, programs); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("VCL could not check whether the game is running. Nothing was changed: try again."); }
        if (busy is not null) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
        // held by another program, the record would read as if VCL had never been here
        foreach (var f in (string[])[RecordPath, JournalPath])
            try { if (File.Exists(f)) new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete).Dispose(); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw Held(e); }
    }
    static InstallException Held(Exception e) => new($"A file of VCL in the game could not be read: {Files.Why(e)}\nClose the programs that use the folder of the game, then try again. Nothing was changed.");
    /// <summary>VISE is switched off after a change that was cut, and what comes back may be no VISE at all: VCL waits.</summary>
    void RefuseWhenViseIsCut()
    {
        if (File.Exists(Path.Combine(game, ViseInstaller.Journal))) throw new InstallException("A change of VISE was stopped half way. Finish it first: Settings, then Look at VISE. Nothing was changed.");
    }

    // ---- install, and back to an earlier version --------------------------------------------------------------------------------
    public InstallReport Install(string package, IProgress<InstallStep>? progress = null)
    {
        RefuseWhenViseIsCut();
        if (!GameFolder.HasVise(game)) throw new InstallException("VISE was not found in this folder. Install it first. Nothing was changed.");
        RefuseWhenRunning();
        var (fit, text) = GameFolder.JudgeVise(game);
        if (fit == GameFolder.ViseFit.TooOld) throw new InstallException(text + " Nothing was changed.");
        progress?.Report(new(0.02, "Checking the files of VCL"));
        var (version, files) = ReadPackage(package);
        var report = Put(version, files.ToDictionary(f => f.Key, f => f.Value.Path, Names), files.ToDictionary(f => f.Key, f => f.Value.Hash, Names), false, progress);
        return fit == GameFolder.ViseFit.Fine ? report : report with { Notes = [text, .. report.Notes] };
    }

    /// <param name="from">The name of the copy, or null for the newest.</param>
    public InstallReport Restore(string? from = null, IProgress<InstallStep>? progress = null)
    {
        RefuseWhenRunning();
        RefuseWhenViseIsCut();
        var half = GameFolder.ReadObject(JournalPath)?.Get("backup") as string;
        var all = Backups();
        var pick = from ?? (IsBackup(half) ? half : all.FirstOrDefault());
        if (pick is null || !all.Contains(pick)) throw new InstallException("There is no copy of an earlier version here. Nothing was changed.");
        progress?.Report(new(0.02, "Checking the copy"));
        var (version, files, wrong) = ReadBackup(pick);
        if (wrong.Count > 0) throw new InstallException($"The copy {pick} is damaged or not complete ({wrong[0]}). Nothing was changed.");
        var report = Put(version, files.ToDictionary(f => f.Key, f => Path.Combine(game, pick, f.Key), Names), new Dictionary<string, string>(files, Names), true, progress);
        return report with { Backup = report.Backup == pick ? null : report.Backup,
            Notes = [.. report.Notes, "Before you save the game, keep a copy of the story saves you have now: a save made with an older version may lose what the newer one kept."] };
    }

    InstallReport Put(string version, Dictionary<string, string> source, Dictionary<string, string> hashes, bool restoring, IProgress<InstallStep>? progress)
    {
        var old = GameFolder.ReadObject(RecordPath);
        var known = ReadFiles(old);
        var half = File.Exists(JournalPath) ? GameFolder.ReadObject(JournalPath) ?? [] : null;
        var coming = ReadFiles(half);
        bool Known(string n, string h) => (known.TryGetValue(n, out var a) && a == h) || (coming.TryGetValue(n, out var b) && b == h);

        var now = new Dictionary<string, string>(Names);
        try { foreach (var n in hashes.Keys.Concat(known.Keys).Concat(coming.Keys).Distinct(Names)) if (File.Exists(In(n))) now[n] = Files.Hash(In(n)); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw Held(e); }
        var write = hashes.Keys.Where(n => !now.TryGetValue(n, out var h) || h != hashes[n]).OrderBy(n => n, Names).ToList();
        var drop = now.Keys.Where(n => !hashes.ContainsKey(n) && Known(n, now[n])).OrderBy(n => n, Names).ToList();
        string? backup = null;
        var notes = new List<string>();

        if (write.Count > 0 || drop.Count > 0 || half is not null)
        {
            Probe(write.Concat(drop), now);
            if (half is not null)
            {
                // what was there before is already in its copy, and half new files are not worth one
                if (IsBackup(half.Get("backup") as string)) backup = (string)half["backup"]!;
                if (!restoring) notes.Add("The last installation was stopped half way. This one finished the work.");
            }
            else if (now.Count > 0) { progress?.Report(new(0.08, "Keeping a copy of the version that is there")); backup = KeepVersion(now, old?.Get("version") as string ?? "unknown"); }

            var all = new Dictionary<string, string>(hashes, Names);
            foreach (var (n, h) in coming) all.TryAdd(n, h);
            try
            {
                Files.WriteWhole(JournalPath, new JObj { ["version"] = version, ["backup"] = backup ?? "", ["files"] = WriteFiles(all) });
                if (write.Concat(drop).Any(n => !Names.Equals(n, Script))) { Files.Remove(In(Script)); if (!write.Contains(Script, Names)) write.Add(Script); }
                int done = 0;
                foreach (var n in write.Where(n => !Names.Equals(n, Script)))
                {
                    Files.CopyChecked(source[n], In(n), hashes[n]);
                    Say("written: " + n);
                    progress?.Report(new(0.2 + 0.7 * ++done / Math.Max(1, write.Count), "Copying " + Path.GetFileName(n)));
                }
                foreach (var n in drop) { Files.Remove(In(n)); Say("removed (not part of this version): " + n); }
                foreach (var n in all.Keys) Files.Remove(In(n) + ".vcl-new");
                if (write.Contains(Script, Names)) { Files.CopyChecked(source[Script], In(Script), hashes[Script]); Say("written: " + Script); }
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                Say("stopped: " + e.Message);
                if (half is not null) throw new InstallException($"The installation stopped again: {Files.Why(e)}\nVCL does not start for now: do not save the game until it is installed again. Close the programs that use this folder, then install again.", true);
                progress?.Report(new(0.5, "Putting back what was there"));
                Undo(write.Concat(drop), now, backup, Files.Why(e));
            }
        }
        progress?.Report(new(0.95, "Finishing"));
        try
        {
            Files.WriteWhole(RecordPath, new JObj { ["name"] = "Vice Coast Living", ["version"] = version, ["files"] = WriteFiles(hashes) });
            Files.Remove(JournalPath);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        { throw new InstallException($"The files of VCL are in place, but the note that says so could not be written: {Files.Why(e)}\nClose the programs that use the folder of the game, then install again to finish.", true); }
        var extra = Directory.Exists(In("lib")) ? Directory.EnumerateFiles(In("lib"), "vcl_*.luau").Select(f => Path.GetFileName(f)!).Where(n => !hashes.ContainsKey("lib\\" + n)).ToList() : [];
        if (extra.Count > 0) notes.Add("Not part of this version, left where they are in scripts\\lib: " + string.Join(", ", extra));
        progress?.Report(new(1, "Done"));
        return new InstallReport(version, hashes.Count, write.Count, backup, notes);
    }

    /// <summary>Everything that could refuse is asked before anything is changed.</summary>
    void Probe(IEnumerable<string> names, Dictionary<string, string> now)
    {
        try
        {
            var probe = In("vcl-write-test.tmp");
            File.WriteAllText(probe, "x");
            File.Delete(probe);
            foreach (var f in (string[])[RecordPath, JournalPath])
                if (Directory.Exists(f)) throw new IOException($"{Path.GetFileName(f)} is a folder");
                else if (File.Exists(f) && (File.GetAttributes(f) & FileAttributes.ReadOnly) == 0) new FileStream(f, FileMode.Open, FileAccess.ReadWrite, FileShare.None).Dispose();
            foreach (var n in names)
            {
                if (Directory.Exists(In(n))) throw new IOException($"scripts\\{n} is a folder");
                if (!now.ContainsKey(n)) continue;
                var was = File.GetAttributes(In(n));
                if ((was & FileAttributes.ReadOnly) != 0) File.SetAttributes(In(n), FileAttributes.Normal);
                try { new FileStream(In(n), FileMode.Open, FileAccess.ReadWrite, FileShare.None).Dispose(); } finally { File.SetAttributes(In(n), was); }
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        { throw new InstallException($"Windows does not let VCL write in the \"scripts\" folder of the game: {Files.Why(e)}\nClose the programs that use this folder, or check that you may write in it. Nothing was changed."); }
    }

    /// <summary>The whole version that is there, so that it can be put back; under another name until it is complete.</summary>
    string KeepVersion(Dictionary<string, string> now, string version)
    {
        try
        {
            foreach (var d in Directory.EnumerateDirectories(game, "vcl-backup-*.part").Where(d => PartName().IsMatch(Path.GetFileName(d))).ToList()) Directory.Delete(d, true);
            var name = Files.FreeName(game, "vcl-backup-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
            var part = Path.Combine(game, name + ".part");
            foreach (var (n, h) in now) Files.CopyChecked(In(n), Path.Combine(part, n), h);
            if (File.Exists(GameFolder.Storage(game))) File.Copy(GameFolder.Storage(game), Path.Combine(part, "vcl.json"), true);        // to be safe; never put back by the installer
            foreach (var f in GameFolder.Shelves(game)) File.Copy(f, Path.Combine(part, Path.GetFileName(f)), true);
            Files.WriteWhole(Path.Combine(part, "vcl-backup.json"), new JObj { ["name"] = "Vice Coast Living", ["version"] = version, ["files"] = WriteFiles(now) });
            Directory.Move(part, Path.Combine(game, name));
            Say("the version that was there is kept in " + name);
            return name;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException($"The version that is there could not be copied first: {Files.Why(e)}\nPut that right, then try again. Nothing was changed."); }
    }

    void Undo(IEnumerable<string> touched, Dictionary<string, string> now, string? backup, string why)
    {
        try
        {
            foreach (var n in touched.Where(n => !Names.Equals(n, Script)).Append(Script).ToList())
            {
                Files.Remove(In(n) + ".vcl-new");
                if (!now.TryGetValue(n, out var h)) Files.Remove(In(n));
                else if (!File.Exists(In(n)) || Files.Hash(In(n)) != h) Files.CopyChecked(Path.Combine(game, backup!, n), In(n), h);
            }
            Files.Remove(JournalPath);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        { throw new InstallException($"The installation stopped: {why}\nWhat was there could not be put back: {Files.Why(e)}\nVCL will not start: do not save the game until it is installed again. Restart Windows, then install again.", true); }
        Say("what was there is back as it was");
        throw new InstallException($"The installation stopped: {why}\nWhat was there is back as it was. Put that right, then install again.");
    }

    // ---- removal ----------------------------------------------------------------------------------------------------------------
    /// <summary>
    /// Removes the files of VCL that are as they were installed. Before that, vcl.json, and the folder of story saves when the player
    /// gave it, are copied to a new folder of the game folder; a copy that fails stops everything.
    /// </summary>
    public (string? CopiedTo, IReadOnlyList<string> Left) Uninstall(string? package, SavesFolder? saves = null, IProgress<InstallStep>? progress = null)
    {
        RefuseWhenRunning();
        var known = ReadFiles(GameFolder.ReadObject(RecordPath));
        var coming = ReadFiles(GameFolder.ReadObject(JournalPath));
        if (package is not null)
        {
            // Copied by hand, or the record is gone or damaged, and it is this version: what is the same as in this package is ours.
            var (_, files) = ReadPackage(package);
            if (known.Count > 0 || coming.Count > 0 || (File.Exists(In(Script)) && Same(Script, files[Script].Hash)))
                foreach (var (n, f) in files) if (File.Exists(In(n)) && Same(n, f.Hash)) coming[n] = f.Hash;
        }
        if (known.Count == 0 && coming.Count == 0) throw new InstallException("VCL is not installed here. Nothing was changed.");
        progress?.Report(new(0.1, "Copying what VCL keeps"));
        var copied = CopyBefore(saves);
        List<string> left = [], stuck = [];
        foreach (var n in known.Keys.Concat(coming.Keys).Distinct(Names).OrderBy(n => Names.Equals(n, Script) ? 0 : 1).ThenBy(n => n, Names))
        {
            try
            {
                Files.Remove(In(n) + ".vcl-new");
                if (!File.Exists(In(n))) continue;
                var h = Files.Hash(In(n));
                if (!(known.TryGetValue(n, out var a) && a == h) && !(coming.TryGetValue(n, out var b) && b == h)) { left.Add(n); continue; }        // changed since: the player's
                Files.Remove(In(n));
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                // VISE would still start it, without the files it needs: then the others stay too
                if (Names.Equals(n, Script)) throw new InstallException($"VCL could not be removed: {Files.Why(e)}\nClose the programs that use the folder of the game, then remove VCL again. Nothing was removed.");
                stuck.Add(n);
            }
        }
        try { if (Directory.Exists(In("vcl_assets")) && !Directory.EnumerateFileSystemEntries(In("vcl_assets")).Any()) Directory.Delete(In("vcl_assets")); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Say("an empty folder stays: " + e.Message); }
        if (stuck.Count > 0) throw new InstallException($"Some files could not be removed because another program uses them, or Windows refuses: {string.Join(", ", stuck.Take(4))}. Close that program, then remove VCL again.", true);
        try
        {
            Files.Remove(JournalPath);
            if (left.Count == 0) Files.Remove(RecordPath);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        { throw new InstallException($"The files of VCL are removed, but not the note that named them: {Files.Why(e)}\nClose the programs that use the folder of the game, then remove VCL again.", true); }
        Say($"VCL is removed; {left.Count} file(s) changed since the installation were left");
        progress?.Report(new(1, "Done"));
        return (copied, left);
    }

    /// <summary>A file that cannot be read now is not known to be the same: it is looked at again, and named, when its turn comes.</summary>
    bool Same(string name, string hash) { try { return Files.Hash(In(name)) == hash; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; } }

    string? CopyBefore(SavesFolder? saves)
    {
        var data = GameFolder.Storage(game);
        var looks = GameFolder.Shelves(game);
        if (!File.Exists(data) && looks.Count == 0 && saves is null) return null;
        var name = Files.FreeName(game, "vcl-removed-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
        var to = Path.Combine(game, name);
        try
        {
            var how = new StringBuilder("Copies made by VCL Desktop before it removed Vice Coast Living from this game.\r\n\r\nTo play again with your homes:\r\n\r\n- Install VCL again.\r\n- Close the game, and the program that starts it, before you copy anything.\r\n");
            if (File.Exists(data))
            {
                Files.CopyChecked(data, Path.Combine(to, "vcl.json"), Files.Hash(data));
                how.Append($"- vcl.json: the real one was left in place. If it is gone or damaged, copy this one to\r\n    {data}\r\n");
            }
            foreach (var f in looks) Files.CopyChecked(f, Path.Combine(to, Path.GetFileName(f)), Files.Hash(f));
            if (looks.Count > 0) how.Append($"- vcl_garage_shelf_*.json, the looks of the cars in your garages: the same. If one of the real ones is gone or damaged, copy it to\r\n    {Path.GetDirectoryName(data)}\r\n");
            if (saves is not null)
            {
                foreach (var f in saves.Files) Files.CopyChecked(Path.Combine(saves.Path, f), Path.Combine(to, "saves", f), Files.Hash(Path.Combine(saves.Path, f)));
                how.Append($"- Story saves: the folder\r\n    {saves.Path}\r\n  Add \"-old\" to its name: what you played since stays in it. Then copy this folder beside it\r\n    {Path.Combine(to, "saves")}\r\n  and give the copy the former name: {Path.GetFileName(saves.Path)}\r\n");
            }
            else how.Append("- Your story saves are NOT here: they were not copied.\r\n");
            how.Append("- Then load a save made BEFORE VCL was removed. A story loaded and saved without VCL can lose its homes.\r\n\r\nNothing here is used by the game: delete this folder when you no longer need it.\r\n");
            Files.WriteWhole(Path.Combine(to, "HOW-TO-PUT-BACK.txt"), Encoding.UTF8.GetBytes(how.ToString()));
            return name;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            try { if (Directory.Exists(to)) Directory.Delete(to, true); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
            throw new InstallException($"The copy could not be made: {Files.Why(e)}\nPut that right, then try again. Nothing was removed.");
        }
    }

    // ---- the folder of the story saves ---------------------------------------------------------------------------------------------
    public const long MostBytes = 300L << 20;
    public const int MostFiles = 5000;

    /// <summary>The folder of the story saves, as the player gives it: where they are is never guessed, and nothing in it is changed.</summary>
    public static (SavesFolder? Saves, string? Why) ReadSaves(string? said, string? game)
    {
        var t = (said ?? "").Trim().Trim('"').Trim();
        try
        {
            if (t.Length == 0 || !Directory.Exists(t)) return (null, "There is no such folder.");
            var top = new DirectoryInfo(Path.TrimEndingDirectorySeparator(Path.GetFullPath(t)));
            if (top.Parent is null) return (null, "This is a whole drive, not the folder of your saves.");
            if (GameFolder.HasVise(top.FullName) || (game is not null && (game.TrimEnd('\\') + "\\").StartsWith(top.FullName + "\\", StringComparison.OrdinalIgnoreCase)))
                return (null, "This is the folder of the game, or one that holds it, not the folder of your saves.");
            var files = new List<string>();
            long bytes = 0;
            var todo = new Queue<DirectoryInfo>([top]);
            while (todo.TryDequeue(out var d))
            {
                if ((d.Attributes & FileAttributes.ReparsePoint) != 0) return (null, "This folder is a link to another one, or holds one.");
                foreach (var x in d.EnumerateFileSystemInfos())
                {
                    if (x is DirectoryInfo inner) todo.Enqueue(inner); else { files.Add(Path.GetRelativePath(top.FullName, x.FullName)); bytes += ((FileInfo)x).Length; }
                    if (bytes > MostBytes || files.Count + todo.Count > MostFiles) return (null, $"This folder is too big to be copied here (more than {MostBytes >> 20} MB or {MostFiles} files).");
                }
            }
            return files.Count == 0 ? (null, "This folder is empty.") : (new SavesFolder(top.FullName, files, bytes), null);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException) { return (null, "This folder could not be read: " + Files.Why(e)); }
    }
}
