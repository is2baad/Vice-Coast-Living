// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>Older: an earlier VISE that can be updated. Broken: the version VCL offers, with parts missing or damaged. HalfWay: a change was cut, VISE is switched off.</summary>
public enum ViseState { Missing, Older, Same, Newer, Unknown, Broken, HalfWay }
/// <param name="Ours">VCL Desktop put this VISE here, and it is still that one: it can be taken back.</param>
/// <param name="Before">The version that was there before, null when there was none.</param>
/// <param name="Others">Other mods of this folder that need VISE.</param>
public sealed record ViseCheck(ViseState State, string? Version, bool Ours, string? Before, IReadOnlyList<string> Lost, IReadOnlyList<string> Others);
public sealed record ViseReport(string? Version, int Written, string? Backup, IReadOnlyList<string> Notes);

/// <summary>
/// Puts the official VISE in a game folder as its own installer does, by copying files only: no program or script of VISE is run. All
/// that is replaced is copied first, the file that starts VISE leaves first and comes last, and a change that stops is undone. vise.ini,
/// the settings of the menu, what the player switched off, other plugins, other scripts and other DLLs stay. What the official
/// installer does beyond that (Kerosene, chaining the xinput1_4.dll of another tool, moving mods, special launchers) is left to it.
/// </summary>
public sealed partial class ViseInstaller(string game, ViseSource source, Action<string>? log = null, Func<IReadOnlyList<RunningProgram>>? programs = null)
{
    public const string Record = "vcl-vise-installed.json", Journal = "vcl-vise-installing.json", Manifest = ".vise-install-manifest.json";
    const string Door = Launchers.Door, DoorOff = Door + ".off", Core = "vise_core.dll", Hook = "ViceHook.dll", HookIni = "ViceHook.ini", Ini = "vise.ini", Menu = "plugins/vise-menu.asi", MenuSettings = "plugins/vise-menu-settings.json", Info = "vcl-vise-backup.json";
    static readonly (string Active, string Moved)[] Retired = [("plugins/hello.asi", "plugins/.disabled/hello.asi"), ("scripts/vise_trainer.luau", "scripts/examples/vise_trainer.luau"), ("scripts/reminder.luau", "scripts/examples/reminder.luau")];
    static readonly string[] Heart = [Core, "vise-bundle.json", "plugins/vise-luau.asi", "scripts/lib/ui_kit.luau"];
    static readonly StringComparer Names = StringComparer.OrdinalIgnoreCase;
    [GeneratedRegex(@"\Avcl-vise-backup-[0-9]{8}-[0-9]{6}(-[0-9]+)?\z")] private static partial Regex BackupName();
    [GeneratedRegex(@"\Avcl-vise-backup-[0-9]{8}-[0-9]{6}(-[0-9]+)?\.part\z")] private static partial Regex PartName();
    [GeneratedRegex(@"\A[0-9A-F]{64}\z")] private static partial Regex Sha();

    /// <summary>One file: what VCL put there, what was there before (null: nothing), and the copy that holds it.</summary>
    sealed record Entry(string? Is, string? Was, string? In);
    /// <summary>A file to write from a checked one, or to remove (From: null).</summary>
    sealed record Change(string? From, string? Hash);

    string At(string name) => Path.Combine(game, name.Replace('/', '\\'));
    string? HashOf(string name) => File.Exists(At(name)) ? Files.Hash(At(name)) : null;
    void Say(string text) => log?.Invoke("VISE: " + text);

    /// <summary>Only these may ever be written or removed, whatever a damaged record says.</summary>
    static bool Allowed(string name) => ViseSource.IsPart(name) || name is DoorOff or HookIni or MenuSettings or Manifest or Record || Retired.Any(r => r.Active == name);

    // ---- reading -----------------------------------------------------------------------------------------------------------------
    static Dictionary<string, Entry> ReadEntries(JObj? record)
    {
        var o = new Dictionary<string, Entry>(Names);
        if (record?.Get("files") is not JObj files) return o;
        string? Hash(object? v) => v is string s && Sha().IsMatch(s) ? s : null;
        foreach (var (name, v) in files)
            if (Allowed(name) && v is JObj e && (Hash(e.Get("is")), Hash(e.Get("was")), e.Get("in") as string) is var (now, was, at) && (now ?? was) is not null && (at is null || BackupName().IsMatch(at))) o[name] = new(now, was, at);
        return o;
    }
    static JObj Write(IEnumerable<KeyValuePair<string, Entry>> entries)
    {
        var o = new JObj();
        foreach (var (n, e) in entries.OrderBy(x => x.Key, StringComparer.Ordinal)) o[n] = new JObj { ["is"] = e.Is, ["was"] = e.Was, ["in"] = e.In };
        return o;
    }

    /// <summary>The same version, whatever stands after the third number.</summary>
    static Version Short(Version v) => new(v.Major, v.Minor, Math.Max(0, v.Build));
    bool Present => File.Exists(At(Core)) || GameFolder.HasVise(game);
    /// <summary>A plugin that the player moved to ".disabled", or a VISE switched off as a whole: it is changed there, and stays off.</summary>
    string Where(string name)
    {
        if (name == Door) return !File.Exists(At(Door)) && File.Exists(At(DoorOff)) ? DoorOff : Door;
        var off = name.StartsWith("plugins/", StringComparison.Ordinal) && name.EndsWith(".asi", StringComparison.Ordinal) && !name.Contains("/.disabled/", StringComparison.Ordinal) ? "plugins/.disabled/" + name[8..] : name;
        return off != name && !File.Exists(At(name)) && File.Exists(At(off)) ? off : name;
    }

    public ViseCheck Check()
    {
        var record = GameFolder.ReadObject(At(Record));
        var mine = ReadEntries(record);
        bool ours = mine.TryGetValue(Core, out var c) && (HashOf(Core) is not { } core || core == c.Is);
        var before = record?.Get("before") as string is { Length: > 0 } b ? b : null;
        var version = Present ? GameFolder.ViseVersion(game) : null;
        ViseCheck Said(ViseState s, IReadOnlyList<string>? lost = null) => new(s, version?.ToString(), ours, before, lost ?? [], Others(mine));
        if (File.Exists(At(Journal))) return Said(ViseState.HalfWay);
        if (!Present) return Said(ViseState.Missing);
        if (version is null) return Said(ViseState.Unknown);
        int order = Short(version).CompareTo(Version.Parse(source.Offer.Version));
        if (order != 0) return Said(order > 0 ? ViseState.Newer : ViseState.Older);
        var lost = Heart.Append(Door).Where(n => HashOf(Where(n)) is var h && (h is null || (ours && mine.TryGetValue(Where(n), out var e) && e.Is != h))).ToList();
        return Said(lost.Count > 0 ? ViseState.Broken : ViseState.Same, lost);
    }

    List<string> Others(Dictionary<string, Entry> mine)
    {
        IEnumerable<string> In(string folder, string kind) => Directory.Exists(At(folder)) ? Directory.EnumerateFiles(At(folder), kind).Select(f => Path.GetFileName(f)!) : [];
        try
        {
            return [.. In("plugins", "*.asi").Where(n => !n.StartsWith("vise-", StringComparison.OrdinalIgnoreCase) && !mine.ContainsKey("plugins/" + n)),
                .. In("scripts", "*.luau").Where(n => !n.StartsWith("vcl", StringComparison.OrdinalIgnoreCase) && !mine.ContainsKey("scripts/" + n))];
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return []; }
    }

    // ---- what could refuse, asked first ----------------------------------------------------------------------------------------------
    void RefuseWhenRunning()
    {
        string? busy;
        try { busy = GameFolder.FindRunning(game, programs); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("VCL could not check whether the game is running. Nothing was changed: try again."); }
        if (busy is not null) throw new InstallException($"Close the game and its launcher first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
    }

    /// <summary>Asked before the download too: a refusal then costs nothing.</summary>
    /// <param name="down">The player asked to go back from a newer VISE to the one that was tried with VCL.</param>
    public void Refuse(bool down = false)
    {
        RefuseWhenRunning();
        var c = Check();
        if (c.State == ViseState.Newer && down)
        {
            if (Launchers.Judge(game) is { Fit: LauncherFit.Refused } l) throw new InstallException($"{l.Text}\nVISE {source.Offer.Version} is on that page, among the earlier releases. Nothing was changed.");
        }
        else if (c.State == ViseState.Newer) throw new InstallException($"VISE {c.Version} is here, newer than {source.Offer.Version}. VCL leaves it as it is. Nothing was changed.");
        if (c is { State: ViseState.Same, Ours: false }) throw new InstallException($"VISE {c.Version} is already here, with its main files. Nothing was changed.");
        if (c.State == ViseState.Unknown) throw new InstallException("A VISE is here, but its version could not be read, so VCL does not replace it. Update it from its own page. Nothing was changed.");
        if (File.Exists(At(Door)) && !IsVise(At(Door)))
            throw new InstallException($"Another tool already uses {Door} in this folder. The installer of VISE can make both work together; VCL does not try. Use it from the page of VISE. Nothing was changed.");
        Writable([]);
    }

    /// <summary>By what is written in the file: the way the installer of VISE recognises its own.</summary>
    static bool IsVise(string file)
    {
        if (new FileInfo(file).Length > 64 << 20) return false;
        var bytes = File.ReadAllBytes(file);
        return new[] { "vise_xinput_", "VISE_XINPUT", Core }.Any(m => bytes.AsSpan().IndexOf(Encoding.ASCII.GetBytes(m)) >= 0 || bytes.AsSpan().IndexOf(Encoding.Unicode.GetBytes(m)) >= 0);
    }

    void Writable(IEnumerable<string> names)
    {
        try
        {
            var probe = At("vcl-write-test.tmp");
            File.WriteAllText(probe, "x");
            File.Delete(probe);
            foreach (var n in names)
            {
                for (var d = At(n); d.Length > game.Length; d = Path.GetDirectoryName(d)!)
                    if (Path.Exists(d) && File.ResolveLinkTarget(d, false) is not null) throw new IOException($"{Path.GetRelativePath(game, d)} is a link to another place");
                if (Directory.Exists(At(n))) throw new IOException($"{n} is a folder");
                if (!File.Exists(At(n))) continue;
                var was = File.GetAttributes(At(n));
                if ((was & FileAttributes.ReadOnly) != 0) File.SetAttributes(At(n), FileAttributes.Normal);
                try { new FileStream(At(n), FileMode.Open, FileAccess.ReadWrite, FileShare.None).Dispose(); } finally { File.SetAttributes(At(n), was); }
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            throw new InstallException($"Windows does not let VCL write in the folder of the game: {Files.Why(e)}\nClose the programs that use this folder. If it is a protected place, such as Program Files, move the launcher to a folder of your own: VCL never asks for administrator rights. Nothing was changed.");
        }
    }

    // ---- install, update, repair -----------------------------------------------------------------------------------------------------------
    /// <param name="work">A folder of VCL Desktop for the few files that are written here, such as a first vise.ini.</param>
    /// <param name="down">Also over a newer VISE. Its files that this one does not have leave, when nobody changed them.</param>
    public ViseReport Install(ViseBundle bundle, string work, IProgress<InstallStep>? progress = null, bool down = false)
    {
        var notes = new List<string>();
        if (File.Exists(At(Journal))) { RefuseWhenRunning(); notes.AddRange(Recover()); down = true; }       // "finish" is the same wish, whatever was there
        Refuse(down);
        down &= Check().State == ViseState.Newer;
        progress?.Report(new(0.02, "Looking at what is there"));
        bool present = Present, hadMenu = File.Exists(At(Menu));
        var old = GameFolder.ReadObject(At(Record));
        var mine = ReadEntries(old);
        bool repair = old?.Get("version") as string == bundle.Version && Check().Ours;
        var manifest = GameFolder.ReadObject(At(Manifest));

        // what earlier files of VISE were when they came: a file that is different now was changed by somebody
        var known = ViseSource.SumsOf(game);
        // a record counts only when it speaks of the VISE that is there
        if (manifest?.Get("file_hashes") is JObj hashes && hashes.Get(Core) is string core && core.Equals(HashOf(Core), StringComparison.OrdinalIgnoreCase)) foreach (var (n, h) in hashes) if (h is string s) known[n] = s.ToUpperInvariant();
        if (Check().Ours) foreach (var (n, e) in mine) if (e.Is is { } h) known[n] = h;

        var changes = new Dictionary<string, Change>(Names);
        var final = new Dictionary<string, Entry>(Names);
        var listed = new Dictionary<string, string>(StringComparer.Ordinal);             // the names and hashes for the record of VISE's own installer
        Directory.CreateDirectory(work);
        string Made(string name, string text) { var f = Path.Combine(work, "made-" + name.Replace('/', '-')); File.WriteAllText(f, text, new UTF8Encoding(false)); return f; }
        void Put(string at, string from, string hash)
        {
            var now = HashOf(at);
            if (now != hash) changes[at] = new(from, hash);
            final[at] = new(hash, now, null);
        }
        var yours = new List<string>();
        foreach (var (name, (path, hash)) in bundle.Files.OrderBy(f => f.Key, StringComparer.Ordinal))
        {
            var at = Where(name);
            var now = HashOf(at);
            bool changed = now is not null && now != hash && known.TryGetValue(name, out var came) && came != now;
            if (name == Ini)
            {
                if (now is not null || File.Exists(At("scripts/vise.ini"))) continue;        // one beside the program would hide the one the player has there
                var made = Made(name, FirstIni(File.ReadAllText(path)));
                Put(at, made, listed[name] = Files.Hash(made));
                continue;
            }
            if (name.StartsWith("mods/", StringComparison.Ordinal) && now is not null) continue;
            if (name == Menu && present && now is null) continue;                          // this player does without the menu of VISE
            if (name is "plugins/locales/ko-KR.json" or "plugins/locales/vi.json" or "plugins/locales/zh-CN.json" && now is not null && now != hash && (changed || !known.ContainsKey(name))) { yours.Add(at); continue; }
            if (changed && name.StartsWith("scripts/", StringComparison.Ordinal)) { yours.Add(at); listed[name] = known[name]; continue; }
            if (changed && name.StartsWith("plugins/", StringComparison.Ordinal)) notes.Add($"{at} had been changed by somebody. The one of VISE replaced it; yours is in the copy.");
            if (name == Hook && now is not null && !present) notes.Add($"{Hook} of another tool was replaced by the one of VISE, as its own installer does. Yours is in the copy.");
            Put(at, path, hash);
            listed[name] = hash;
        }
        if (yours.Count > 0) notes.Add($"Changed by you or by a mod, and left as they are: {string.Join(", ", yours.Take(6))}{(yours.Count > 6 ? $" and {yours.Count - 6} more" : "")}. Delete one and repair VISE to have the new one.");
        if (HashOf(HookIni) is null) { var made = Made(HookIni, "[keys]\r\nreload_key=145\r\n"); Put(HookIni, made, listed[HookIni] = Files.Hash(made)); }
        else if (!File.ReadAllText(At(HookIni)).Contains("reload_key", StringComparison.OrdinalIgnoreCase)) notes.Add($"{HookIni} was kept as it is. It names no reload_key; the installer of VISE would add one.");
        if (hadMenu && !repair && !File.Exists(At(MenuSettings)) && !File.Exists(At("plugins/Kerosene.asi")))
        {
            var made = Made(MenuSettings, "{\n  \"version\": 1,\n  \"ui\": {\n    \"toggle_vk\": 115\n  }\n}\n");        // the menu keeps the key it had, F4
            Put(MenuSettings, made, Files.Hash(made));
        }
        foreach (var (active, _) in Retired) if (HashOf(active) is { } h && known.TryGetValue(active, out var k) && k == h) { changes[active] = new(null, null); final[active] = new(null, h, null); }
        if (down)
        {
            foreach (var (n, came) in known.Where(k => ViseSource.IsPart(k.Key) && !bundle.Files.ContainsKey(k.Key)).ToList())
                if (Where(n) is var at && !changes.ContainsKey(at) && HashOf(at) is { } h)
                    if (h == came) { changes[at] = new(null, null); final[at] = new(null, h, null); }
                    else notes.Add($"{at} comes from the newer VISE and was changed by somebody. It was left there.");
            // a plugin of VISE that no list names: it was made for the newer one
            foreach (var n in Directory.Exists(At("plugins")) ? Directory.EnumerateFiles(At("plugins"), "vise-*.asi").Select(f => "plugins/" + Path.GetFileName(f)).ToList() : [])
                if (!bundle.Files.ContainsKey(n) && !changes.ContainsKey(n) && !known.ContainsKey(n)) notes.Add($"{n} is not a part of VISE {bundle.Version}. It was left there: if mods do not start, move it away.");
        }
        if (Where(Door) == DoorOff) notes.Add($"VISE stays switched off, as you left it ({DoorOff}). Give this file its name {Door} again to switch it on.");
        foreach (var (where, kind) in new[] { ("mods", "*.asi"), ("mods", Hook), ("bin", Hook), ("plugins", Hook) })
            if (Directory.Exists(At(where)) && Directory.EnumerateFiles(At(where), kind).FirstOrDefault() is { } f) notes.Add($"{Path.GetRelativePath(game, f)} belongs to another way of loading mods, and may not get along with VISE. It was left there: the page of VISE says what to do.");

        if (repair && changes.Count == 0) return new(bundle.Version, 0, null, notes);

        // the record that VISE's own installer reads, so that it can go on after VCL, or remove VISE
        var official = manifest ?? new JObj { ["schema"] = "vise.installer_manifest.v1", ["backed_up_existing_xinput"] = false, ["backed_up_existing_vicehook"] = false };
        official["installed_at_utc"] = DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);
        official["bundle_name"] = source.Offer.Top.TrimEnd('/');
        official["trainer_menu"] = manifest?.Get("trainer_menu") as string ?? (listed.ContainsKey(Menu) ? "vise" : "none");
        official["runner_exes"] = manifest?.Get("runner_exes") as JArr ?? new JArr(Launchers.Judge(game).Program is { } runner ? [runner] : Array.Empty<object?>());
        var all = new SortedDictionary<string, string>(StringComparer.Ordinal);
        if (manifest?.Get("file_hashes") is JObj had) foreach (var (n, h) in had) if (h is string s) all[n] = s;
        foreach (var (n, h) in listed) all[n] = h.ToLowerInvariant();
        foreach (var (n, c) in changes) if (c.From is null) all.Remove(n);
        var sums = new JObj(); foreach (var (n, h) in all) sums[n] = h;
        official["installed_files"] = new JArr(all.Keys.Concat((manifest?.Get("installed_files") as JArr ?? []).OfType<string>().Where(n => !changes.TryGetValue(n, out var gone) || gone.From is not null)).Distinct(StringComparer.Ordinal));
        official["file_hashes"] = sums;
        var written = Made(Manifest, Json.Write(official));
        Put(Manifest, written, Files.Hash(written));

        var before = repair ? old!.Get("before") as string : present ? GameFolder.ViseVersion(game)!.ToString() : null;
        int count = changes.Count(c => c.Key is not Manifest);
        var backup = Transact(changes, progress, name =>
        {
            foreach (var (n, e) in final.ToList()) final[n] = e with { In = e.Was is not null && e.Was != e.Is ? name : null };
            if (repair) foreach (var (n, e) in mine) final[n] = final.TryGetValue(n, out var f) ? e with { Is = f.Is } : e;     // what was there before the first installation stays the way back
            return new JObj { ["name"] = "VISE", ["by"] = "letilav0", ["version"] = bundle.Version, ["before"] = before, ["backup"] = repair ? old!.Get("backup") : name, ["files"] = Write(final) };
        }, work);
        Say($"{bundle.Version} is in the game, {count} files written");
        progress?.Report(new(1, "Done"));
        return new(bundle.Version, count, backup, notes);
    }

    /// <summary>The first vise.ini, with the two values that the installer of VISE writes in it.</summary>
    internal static string FirstIni(string text)
    {
        var lines = text.TrimEnd('\r', '\n').Split('\n').Select(l => l.TrimEnd('\r')).Where(l => !Regex.IsMatch(l, @"^\s*(enable_overlay|max_scripts)\s*=")).ToList();
        foreach (var (section, value) in new[] { ("[vise]", "enable_overlay = true"), ("[luau]", "max_scripts = 64") })
            if (lines.FindIndex(l => l.Trim() == section) is >= 0 and var i) lines.Insert(i + 1, value); else lines.AddRange(["", section, value]);
        return string.Join("\n", lines) + "\n";
    }

    // ---- one change of many files: all of it, or none ------------------------------------------------------------------------------------------
    /// <param name="record">Gives the new record once the name of the copy is known, or null to remove it.</param>
    string Transact(Dictionary<string, Change> changes, IProgress<InstallStep>? progress, Func<string, JObj?> record, string work, string? formerRecord = null)
    {
        Writable(changes.Keys.Append(Record).Append(Door));
        var name = Files.FreeName(game, "vcl-vise-backup-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
        if (record(name) is { } o)
        {
            formerRecord = Path.Combine(work, "made-" + Record);
            Files.WriteWhole(formerRecord, o);
        }
        changes[Record] = formerRecord is null ? new(null, null) : new(formerRecord, Files.Hash(formerRecord));
        var now = new Dictionary<string, string>(Names);
        foreach (var n in changes.Keys.Append(Door)) if (HashOf(n) is { } h) now[n] = h;
        Room(changes.Values.Where(c => c.From is not null).Sum(c => new FileInfo(c.From!).Length) + now.Keys.Sum(n => new FileInfo(At(n)).Length));

        // the copy, whole, before anything changes
        progress?.Report(new(0.05, "Keeping a copy of what is there"));
        try
        {
            foreach (var d in Directory.EnumerateDirectories(game, "vcl-vise-backup-*.part").Where(d => PartName().IsMatch(Path.GetFileName(d))).ToList()) Directory.Delete(d, true);
            var part = Path.Combine(game, name + ".part");
            foreach (var (n, h) in now) Files.CopyChecked(At(n), Path.Combine(part, n.Replace('/', '\\')), h);
            Files.WriteWhole(Path.Combine(part, Info), new JObj { ["what"] = "Files that VCL Desktop replaced when it changed VISE. VCL Desktop can put them back.", ["vise"] = GameFolder.ViseVersion(game)?.ToString() });
            Directory.Move(part, Path.Combine(game, name));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            try { if (Directory.Exists(Path.Combine(game, name + ".part"))) Directory.Delete(Path.Combine(game, name + ".part"), true); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
            throw new InstallException($"What is there could not be copied first: {Files.Why(e)}\nPut that right, then try again. Nothing was changed.");
        }

        if (!changes.ContainsKey(Door) && now.TryGetValue(Door, out var same)) changes[Door] = new(Path.Combine(game, name, Door), same);        // it leaves and comes back
        var entries = changes.ToDictionary(c => c.Key, c => new Entry(c.Value.Hash, now.GetValueOrDefault(c.Key), null), Names);
        var folders = changes.Where(c => c.Value.From is not null).SelectMany(c => Parents(c.Key)).Distinct(Names).Where(d => !Directory.Exists(At(d))).ToList();
        try
        {
            Files.WriteWhole(At(Journal), new JObj { ["backup"] = name, ["files"] = Write(entries), ["folders"] = new JArr(folders) });
            Files.Remove(At(Door));
            int done = 0;
            foreach (var (n, c) in changes.OrderBy(c => c.Key == Record).ThenBy(c => c.Key, StringComparer.Ordinal).Where(c => !Names.Equals(c.Key, Door)))
            {
                if (c.From is null) Files.Remove(At(n)); else Files.CopyChecked(c.From, At(n), c.Hash!);
                progress?.Report(new(0.2 + 0.75 * ++done / changes.Count, "Copying " + Path.GetFileName(n)));
            }
            if (changes.TryGetValue(Door, out var door) && door.From is not null) Files.CopyChecked(door.From, At(Door), door.Hash!);
            Files.Remove(At(Journal));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Say("stopped: " + e.Message);
            progress?.Report(new(0.5, "Putting back what was there"));
            Undo(entries, name, folders, Files.Why(e));
            throw new InstallException($"It stopped: {Files.Why(e)}\nWhat was there is back as it was. Put that right, then try again.");
        }
        return name;
    }

    static IEnumerable<string> Parents(string name) { for (int i = name.LastIndexOf('/'); i > 0; i = name.LastIndexOf('/', i - 1)) yield return name[..i]; }

    void Room(long bytes)
    {
        long free;
        try { free = new DriveInfo(Path.GetPathRoot(Path.GetFullPath(game))!).AvailableFreeSpace; } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException) { return; }
        if (free < bytes + (50L << 20)) throw new InstallException($"There is not enough room on the disk of the game: about {Files.Size(bytes + (50L << 20))} are needed. Nothing was changed.");
    }

    /// <summary>Everything as the copy says. A file that is neither the old one nor the new one was put by somebody since: it stays, and is named.</summary>
    List<string> Undo(Dictionary<string, Entry> entries, string backup, IEnumerable<string> folders, string why)
    {
        var left = new List<string>();
        try
        {
            if (entries.TryGetValue(Door, out var first) && HashOf(Door) == first.Is) Files.Remove(At(Door));
            foreach (var (n, e) in entries.OrderBy(x => Names.Equals(x.Key, Door)))
            {
                Files.Remove(At(n) + ".vcl-new");
                var now = HashOf(n);
                if (now == e.Was) continue;
                if (now is not null && now != e.Is) { left.Add(n); continue; }
                if (e.Was is null) Files.Remove(At(n)); else Files.CopyChecked(Path.Combine(game, backup, n.Replace('/', '\\')), At(n), e.Was);
            }
            Prune(folders);
            Files.Remove(At(Journal));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            throw new InstallException($"It stopped: {why}\nWhat was there could not all be put back: {Files.Why(e)}\nVISE is switched off for now, and mods do not start. The copy is safe in \"{backup}\". Close the programs that use the folder of the game, or make room on the disk, then press \"Put back what was there\" on the page of VISE.", true);
        }
        Say("what was there is back as it was");
        if (left.Count == 0) Drop(backup);
        return left;
    }

    void Prune(IEnumerable<string> folders)
    {
        foreach (var d in folders.OrderByDescending(d => d.Length)) if (Directory.Exists(At(d)) && !Directory.EnumerateFileSystemEntries(At(d)).Any()) Directory.Delete(At(d));
    }

    /// <summary>A copy leaves only when each file of it is in the game folder again, byte for byte, unless "sure".</summary>
    void Drop(string? backup, bool sure = false)
    {
        if (backup is null || !BackupName().IsMatch(backup)) return;
        var root = Path.Combine(game, backup);
        try
        {
            if (!Directory.Exists(root)) return;
            if (sure || Directory.EnumerateFiles(root, "*", SearchOption.AllDirectories).Select(f => (f, n: Path.GetRelativePath(root, f))).All(x => x.n == Info || (File.Exists(At(x.n)) && Files.Hash(At(x.n)) == Files.Hash(x.f)))) Directory.Delete(root, true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Say("the copy " + backup + " stays: " + e.Message); }
    }

    /// <summary>After a cut in the middle of a change: back to what was there before it.</summary>
    List<string> Recover()
    {
        var half = GameFolder.ReadObject(At(Journal));
        var entries = ReadEntries(half);
        if (half?.Get("backup") is not string backup || !BackupName().IsMatch(backup) || entries.Count == 0) throw new InstallException($"A change of VISE was stopped half way, and its notes ({Journal}) cannot be read. Install VISE again with its own installer, then delete that file. Nothing was changed.");
        var gone = entries.Where(e => e.Value.Was is { } w && HashOf(e.Key) != w).FirstOrDefault(e => Path.Combine(game, backup, e.Key.Replace('/', '\\')) is var f && (!File.Exists(f) || Files.Hash(f) != e.Value.Was)).Key;
        if (gone is not null) throw new InstallException($"The copy in \"{backup}\" is not complete any more ({gone}). Install VISE again with its own installer. Nothing was changed.");
        var folders = (half.Get("folders") as JArr ?? []).OfType<string>().Where(d => d.Split('/')[0] is "profiles" or "plugins" or "scripts" or "tools" or "mods" && !d.Contains("..", StringComparison.Ordinal)).ToList();
        var left = Undo(entries, backup, folders, "a change was cut half way");
        return left.Count == 0 ? [] : [$"Changed by another program since, and left as they are: {string.Join(", ", left.Take(6))}."];
    }

    // ---- the way back --------------------------------------------------------------------------------------------------------------------------------
    /// <summary>Puts back the VISE that was there before, or removes the one VCL Desktop put when there was none. Files changed since stay.</summary>
    public ViseReport PutBack(string work, IProgress<InstallStep>? progress = null)
    {
        RefuseWhenRunning();
        if (File.Exists(At(Journal))) { var said = Recover(); return new(Present ? GameFolder.ViseVersion(game)?.ToString() : null, 0, null, said); }
        var record = GameFolder.ReadObject(At(Record));
        var mine = ReadEntries(record);
        if (!mine.TryGetValue(Core, out var core)) throw new InstallException("VCL Desktop did not install the VISE of this folder, so it does not remove it. Use the installer of VISE. Nothing was changed.");
        if (HashOf(Core) is { } now && now != core.Is) throw new InstallException("VISE was changed since VCL Desktop installed it, by its own installer or by hand. VCL leaves it as it is. Nothing was changed.");
        var before = record!.Get("before") as string;
        bool vcl = File.Exists(At(GameFolder.Record)) || File.Exists(At(GameFolder.Journal)) || File.Exists(At("scripts/vcl.luau"));
        if (before is null && vcl) throw new InstallException("VCL is still in this game, and it needs VISE. Remove VCL first: its page tells you how to keep your homes. Nothing was changed.");
        if (vcl && Version.TryParse(before, out var earlier) && Short(earlier) < GameFolder.Oldest) throw new InstallException($"VCL is still in this game, and it does not work with VISE {before}: it needs {GameFolder.Oldest} or later. Remove VCL first: its page tells you how to keep your homes. Nothing was changed.");
        progress?.Report(new(0.02, "Checking the copy"));
        var changes = new Dictionary<string, Change>(Names);
        var left = new List<string>();
        foreach (var (n, e) in mine)
        {
            var h = HashOf(n);
            if (h == e.Was || (h is null && e.Was is null)) continue;
            if (h is not null && h != e.Is) { left.Add(n); continue; }
            if (e.Was is null) { changes[n] = new(null, null); continue; }
            var copy = Path.Combine(game, e.In ?? "", n.Replace('/', '\\'));
            if (e.In is null || !File.Exists(copy) || Files.Hash(copy) != e.Was) throw new InstallException($"The copy of the VISE you had is damaged or gone ({n}). Nothing was changed.");
            changes[n] = new(copy, e.Was);
        }
        var kept = record.Get("backup") as string is { } b && BackupName().IsMatch(b) ? b : null;
        var former = kept is not null && File.Exists(Path.Combine(game, kept, Record)) ? Path.Combine(game, kept, Record) : null;
        Directory.CreateDirectory(work);
        var gone = changes.Where(c => c.Value.From is null).SelectMany(c => Parents(c.Key)).Distinct(Names).ToList();
        int count = changes.Count;
        var copyOfNow = Transact(changes, progress, _ => null, work, former);
        try { Prune(gone); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Say("an empty folder stays: " + e.Message); }
        Drop(copyOfNow, true);                                                    // files of the official archive, as they came
        Drop(kept);
        Say(before is null ? "removed" : $"{before} is back");
        progress?.Report(new(1, "Done"));
        return new(before, count, null, left.Count == 0 ? [] : [$"Changed since the installation, and left as they are: {string.Join(", ", left.Take(8))}{(left.Count > 8 ? $" and {left.Count - 8} more" : "")}."]);
    }
}
