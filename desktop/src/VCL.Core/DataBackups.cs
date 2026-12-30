// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.IO.Compression;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>One copy of what VCL keeps for the player: vcl.json, and the story saves when their folder is known.</summary>
public sealed record DataBackup(string Id, string At, string Reason, string Vcl, string Vise, bool HasData, int Saves, long Bytes);

/// <summary>
/// Copies of vcl.json, of the looks of the cars (vcl_garage_shelf_N.json) and of the story saves, kept in the folder of VCL Desktop, away from the game. A copy counts only once it is
/// complete; it is compared with its own hashes before it is put back; and what it replaces is copied first.
/// </summary>
public sealed partial class DataBackups(string folder, Action<string>? log = null)
{
    [GeneratedRegex(@"\A[0-9]{8}-[0-9]{6}(-[0-9]+)?\z")] private static partial Regex IdText();
    [GeneratedRegex(@"\Avcl\.json\.before-[0-9]{8}-[0-9]{6}(-[0-9]+)?\z")] private static partial Regex ExchangeCopy();
    [GeneratedRegex(@"\Avcl_garage_shelf_[1-9]\.json\z")] private static partial Regex ShelfName();
    const string Index = "backup.json";
    public string Folder => folder;

    static Dictionary<string, string>? ReadFiles(JObj index)
    {
        if (index.Get("files") is not JObj all) return null;
        var o = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var (name, hash) in all)
        {
            // a name of the list never leads out of the copy
            if (hash is not string h || name.Split('/') is not { Length: > 0 } parts || parts.Any(p => p.Length == 0 || p.Trim('.').Length == 0 || p.IndexOfAny([':', '\\']) >= 0) || !(name == "vcl.json" || ShelfName().IsMatch(name) || parts[0] == "saves" && parts.Length > 1)) return null;
            o[name] = h;
        }
        return o;
    }
    string PathOf(string id) => IdText().IsMatch(id) ? Path.Combine(folder, id) : throw new InstallException("There is no such copy.");

    public DataBackup? Read(string id)
    {
        if (!IdText().IsMatch(id) || GameFolder.ReadObject(Path.Combine(folder, id, Index)) is not { } i || i.Get("format") is not "vcl-desktop-backup" || ReadFiles(i) is not { } files) return null;
        return new DataBackup(id, i.Get("at") as string ?? "", i.Get("reason") as string ?? "manual", i.Get("vcl") as string ?? "", i.Get("vise") as string ?? "", files.ContainsKey("vcl.json"), files.Count(f => f.Key.StartsWith("saves/", StringComparison.Ordinal)), i.Get("bytes") as long? ?? 0);
    }
    public List<DataBackup> List() => !Directory.Exists(folder) ? [] : Directory.EnumerateDirectories(folder).Select(d => Path.GetFileName(d)!).OrderDescending(StringComparer.Ordinal).Select(Read).OfType<DataBackup>().ToList();

    /// <param name="keep">How many automatic copies stay; the ones the player made are never removed by themselves.</param>
    public DataBackup Create(string game, SavesFolder? saves, string reason, int keep = 10)
    {
        var data = GameFolder.Storage(game);
        bool has = File.Exists(data);
        if (!has && saves is null) throw new InstallException("There is nothing to copy yet: VCL has written nothing for this game, and the folder of the story saves is not set.");
        Directory.CreateDirectory(folder);
        foreach (var d in Directory.EnumerateDirectories(folder, "*.part")) if (IdText().IsMatch(Path.GetFileNameWithoutExtension(d))) Directory.Delete(d, true);
        var id = Files.FreeName(folder, DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
        var part = Path.Combine(folder, id + ".part");
        try
        {
            Directory.CreateDirectory(part);
            var files = new JObj();
            long bytes = 0;
            void Add(string from, string name)
            {
                // the file must not change while it is copied: read, copied, and read again
                var hash = Files.Hash(from);
                var to = Path.Combine(part, name.Replace('/', '\\'));
                Files.CopyChecked(from, to, hash);
                files[name] = hash; bytes += new FileInfo(to).Length;
            }
            if (has) Add(data, "vcl.json");
            foreach (var f in GameFolder.Shelves(game)) Add(f, Path.GetFileName(f));
            foreach (var f in saves?.Files ?? []) Add(Path.Combine(saves!.Path, f), "saves/" + f.Replace('\\', '/'));
            Files.WriteWhole(Path.Combine(part, Index), new JObj
            {
                ["format"] = "vcl-desktop-backup", ["version"] = 1L, ["at"] = DateTime.Now.ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture), ["reason"] = reason,
                ["vcl"] = GameFolder.ReadObject(Path.Combine(game, GameFolder.Record))?.Get("version") as string ?? "", ["vise"] = GameFolder.ViseVersion(game)?.ToString() ?? "", ["bytes"] = bytes, ["files"] = files,
            });
            Directory.Move(part, Path.Combine(folder, id));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            try { Directory.Delete(part, true); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
            throw new InstallException("The copy could not be made: " + Files.Why(e) + "\nPut that right, then try again. Nothing was changed.");
        }
        log?.Invoke($"copy {id} made ({reason})");
        if (reason != "manual")
            foreach (var old in List().Where(b => b.Reason != "manual" && b.Id != id).Skip(Math.Max(1, keep) - 1).ToList())
                try { Directory.Delete(Path.Combine(folder, old.Id), true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return Read(id)!;
    }

    /// <summary>The files of a copy that are missing or changed; empty when it is whole.</summary>
    public List<string> Verify(string id)
    {
        if (GameFolder.ReadObject(Path.Combine(PathOf(id), Index)) is not { } i || ReadFiles(i) is not { } files) return [Index];
        return files.Where(f => Path.Combine(PathOf(id), f.Key.Replace('/', '\\')) is var p && (!File.Exists(p) || Files.Hash(p) != f.Value)).Select(f => f.Key).ToList();
    }

    /// <summary>
    /// Puts a copy back while the game is closed. What is there now is copied first, and comes back if something fails. Saves that
    /// exist now and are not in the copy stay where they are.
    /// </summary>
    public DataBackup? Restore(string id, string game, SavesFolder? saves, bool withData, bool withSaves, Func<IReadOnlyList<RunningProgram>>? programs = null)
    {
        if (Read(id) is not { } b) throw new InstallException("There is no such copy. Nothing was changed.");
        if (Verify(id) is { Count: > 0 } wrong) throw new InstallException($"This copy is damaged ({wrong[0]}): it cannot be put back. Nothing was changed.");
        if (GameFolder.FindRunning(game, programs) is { } busy) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
        withData &= b.HasData; withSaves &= b.Saves > 0;
        if (!withData && !withSaves) throw new InstallException("Nothing was chosen to put back.");
        if (withSaves && saves is null) throw new InstallException("Say first where the folder of your story saves is. Nothing was changed.");
        var files = ReadFiles(GameFolder.ReadObject(Path.Combine(PathOf(id), Index))!)!;
        // A look never changes and the save names it: the files of now are at least as good, unless one is gone or cannot be read.
        string Kept(string name) => Path.Combine(Path.GetDirectoryName(GameFolder.Storage(game))!, name);
        var work = files.Where(f => f.Key == "vcl.json" ? withData : ShelfName().IsMatch(f.Key) ? GameFolder.ReadObject(Kept(f.Key)) is null : withSaves).Select(f => (From: Path.Combine(PathOf(id), f.Key.Replace('/', '\\')), Hash: f.Value,
            To: f.Key == "vcl.json" || ShelfName().IsMatch(f.Key) ? Kept(f.Key) : Path.Combine(saves!.Path, f.Key["saves/".Length..].Replace('/', '\\')))).ToList();
        if (withData && !Directory.Exists(Path.GetDirectoryName(GameFolder.Storage(game)))) throw new InstallException("The game has not made the folder of vcl.json yet. Start it once with VCL, close it, then try again. Nothing was changed.");
        // the state of now, whole: it is also what comes back if a copy fails half way
        DataBackup? safety = File.Exists(GameFolder.Storage(game)) || saves is not null ? Create(game, saves, "before-restore") : null;
        PutBack(work, safety is null ? null : Path.Combine(folder, safety.Id), game, saves);
        log?.Invoke($"copy {id} put back");
        return safety;
    }

    static void PutBack(List<(string From, string Hash, string To)> work, string? safety, string game, SavesFolder? saves)
    {
        var done = new List<string>();
        try { foreach (var (from, hash, to) in work) { done.Add(to); Files.CopyChecked(from, to, hash); } }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            try
            {
                foreach (var to in done)
                {
                    Files.Remove(to + ".vcl-new");
                    var was = safety is null ? null : Path.GetDirectoryName(to) == Path.GetDirectoryName(GameFolder.Storage(game)) ? Path.Combine(safety, Path.GetFileName(to)) : Path.Combine(safety, "saves", Path.GetRelativePath(saves!.Path, to));
                    if (was is not null && File.Exists(was)) { if (!File.Exists(to) || Files.Hash(to) != Files.Hash(was)) Files.CopyChecked(was, to, Files.Hash(was)); } else Files.Remove(to);
                }
            }
            catch (Exception x) when (x is IOException or UnauthorizedAccessException)
            { throw new InstallException($"The copy could not be put back: {Files.Why(e)}\nWhat was there is kept in the copy \"{Path.GetFileName(safety)}\": restore it before you play.", true); }
            throw new InstallException($"The copy could not be put back: {Files.Why(e)}\nWhat was there is back as it was. Put that right, then try again.");
        }
    }

    public void Export(string id, string zip)
    {
        if (Read(id) is null) throw new InstallException("There is no such copy.");
        if (Verify(id) is { Count: > 0 } wrong) throw new InstallException($"This copy is damaged ({wrong[0]}).");
        var part = zip + ".part";
        try { Files.Remove(part); ZipFile.CreateFromDirectory(PathOf(id), part, CompressionLevel.Optimal, false); Files.MoveOver(part, zip); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("The file could not be written: " + Files.Why(e) + " Put that right, or choose another folder, then try again."); }
    }

    /// <summary>To the recycle bin of Windows, so that a mistake can be undone.</summary>
    public void Delete(string id)
    {
        if (Read(id) is null) throw new InstallException("There is no such copy.");
        Microsoft.VisualBasic.FileIO.FileSystem.DeleteDirectory(PathOf(id), Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs, Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin);
        log?.Invoke($"copy {id} moved to the recycle bin");
    }

    // ---- the copies made beside vcl.json at each send --------------------------------------------------------------------
    /// <summary>The copies that VCL makes beside vcl.json before it changes it, newest first, and whether each can be read.</summary>
    public static List<(string Name, long Bytes, bool Readable)> ExchangeCopies(string game)
    {
        var d = Path.GetDirectoryName(GameFolder.Storage(game))!;
        return !Directory.Exists(d) ? [] : Directory.EnumerateFiles(d, "vcl.json.before-*").Select(f => Path.GetFileName(f)!).Where(n => ExchangeCopy().IsMatch(n)).OrderDescending(StringComparer.Ordinal)
            .Select(n => (n, new FileInfo(Path.Combine(d, n)).Length, GameFolder.ReadObject(Path.Combine(d, n)) is not null)).ToList();
    }
    public DataBackup? RestoreExchange(string game, string name, Func<IReadOnlyList<RunningProgram>>? programs = null)
    {
        var data = GameFolder.Storage(game);
        var from = Path.Combine(Path.GetDirectoryName(data)!, name);
        if (!ExchangeCopy().IsMatch(name) || GameFolder.ReadObject(from) is null) throw new InstallException("This copy is not there or cannot be read. Nothing was changed.");
        if (GameFolder.FindRunning(game, programs) is { } busy) throw new InstallException($"Close the game first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
        var safety = File.Exists(data) ? Create(game, null, "before-restore") : null;
        PutBack([(from, Files.Hash(from), data)], safety is null ? null : Path.Combine(folder, safety.Id), game, null);
        log?.Invoke(name + " put back");
        return safety;
    }
}

/// <summary>Copies of the projects kept by the Studio (its own storage in the browser control), so that they survive it.</summary>
public sealed partial class LibraryCopies(string folder)
{
    [GeneratedRegex(@"\Alibrary-[0-9]{8}-[0-9]{6}\.json\z")] private static partial Regex Name();
    public const int Most = 30, MaxBytes = 32 << 20;
    internal Func<DateTime> Clock = () => DateTime.Now;

    public List<string> List() => !Directory.Exists(folder) ? [] : Directory.EnumerateFiles(folder, "library-*.json").Select(f => Path.GetFileName(f)!).Where(n => Name().IsMatch(n)).OrderDescending(StringComparer.Ordinal).ToList();
    public JObj? Read(string name) => Name().IsMatch(name) && Path.Combine(folder, name) is var f && File.Exists(f) && new FileInfo(f).Length <= MaxBytes ? Json.Parse(File.ReadAllBytes(f)) as JObj : null;

    static HashSet<string> ProjectsOf(JObj? keys)
    {
        try { return keys?.Get("vcl-studio/projects") is string p && Json.Parse(p) is JObj all ? [.. all.Keys] : []; } catch (JsonException) { return []; }
    }

    /// <summary>Keeps what the Studio holds when it changed: one file for ten minutes of work, thirty files.</summary>
    /// <param name="keys">Every key of the Studio's storage and its text.</param>
    public bool Save(JObj keys) { lock (One) return SaveOne(keys); }                  // the Studio and the pages may both ask
    static readonly Lock One = new();
    bool SaveOne(JObj keys)
    {
        if (keys.Any(k => !k.Key.StartsWith("vcl-studio/", StringComparison.Ordinal) || k.Value is not string)) return false;
        if (Json.Write(keys, sorted: true) is var text && text.Length > MaxBytes) return false;
        var all = List();
        var now = Clock();
        if (keys.Get("vcl-studio/projects") is not string && keys.Get("vcl-studio/current") is not string) return false;            // nothing was made yet
        var bytes = Json.Bytes(text);
        if (all.Count > 0 && File.ReadAllBytes(Path.Combine(folder, all[0])).AsSpan().SequenceEqual(bytes)) return false;
        // the last copy is written again only while it is recent and nothing it holds is gone: what was deleted stays in it
        bool again = all.Count > 0 && DateTime.TryParseExact(all[0][8..23], "yyyyMMdd-HHmmss", CultureInfo.InvariantCulture, DateTimeStyles.None, out var t) && now - t is { TotalMinutes: > -1 and < 10 }
            && ProjectsOf(Read(all[0])).All(ProjectsOf(keys).Contains);
        string New() => "library-" + now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) + ".json";
        while (!again && all.Contains(New())) now = now.AddSeconds(1);                // twice in one second: both are kept, in their order
        var to = Path.Combine(folder, again ? all[0] : New());
        Files.WriteWhole(to, bytes);
        foreach (var old in List().Skip(Most)) try { File.Delete(Path.Combine(folder, old)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return true;
    }
}
