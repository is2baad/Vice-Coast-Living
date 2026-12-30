// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>A refusal said in plain words. Nothing was written.</summary>
public sealed class LinkException(string message) : Exception(message);

/// <summary>An answer: no code when it was done, else why not. Info is what the page is told.</summary>
public readonly record struct LinkAnswer(string? Code, JObj Info)
{
    public static LinkAnswer Done(JObj info) => new(null, info);
    public static LinkAnswer No(string code) => new(code, []);
}

/// <summary>One project kept before it was replaced.</summary>
public sealed record KeptProject(string Id, string At, string Side, string Reason, string Rev, string Property, string Name, int Items, int? Walls, JObj Project);

/// <summary>
/// The exchange with the game: one JSON file, scripts\.data\vcl.json in the folder of the game, read at any time and written
/// only while the game is closed. The same file format, refusals, copies and lock as tools/studio_bridge.py of VCL 0.1.0, so
/// that both can be used on the same computer.
/// </summary>
public static partial class GameLink
{
    public const string Key = "vcl_studio", TrialKey = "vcl_trial", BuildingsKey = "vcl_buildings", StatusKey = "vcl_buildings_status", MethodsKey = "vcl_site_methods",
        RemoteOrdersKey = "vcl_remote_orders", RemoteStatusKey = "vcl_remote_orders_status", RemoteHomesKey = "vcl_remote_homes", RemoteListKey = "vcl_remote";
    public const int Copies = 20, Cap = 64 * 1024, Spare = 2 * 1024, Keep = 10, Nodes = 1024, MaxText = 16 * 1024;
    const string Unit = @"[0-9]+:(?:[0-9]+|c-?[0-9]+_-?[0-9]+_[0-9]+)", Building = "[a-z0-9][a-z0-9_.-]{0,39}", Side = "[1-9][0-9]{2,3}";

    [GeneratedRegex(@"\A1/" + Unit + "(?:," + Unit + @")*/(-?[0-9]+(,-?[0-9]+)*)?\z")] private static partial Regex LayoutText();
    [GeneratedRegex(@"\A" + Building + @"\z")] private static partial Regex BuildingId();
    [GeneratedRegex(@"\A(applied|refused|unknown)\|[\x20-\x7e]{0,160}\z")] private static partial Regex StatusText();
    [GeneratedRegex(@"\A(native|physical|remote|unverified|unsupported)\|[0-9]{1,3}\z")] private static partial Regex MethodText();
    [GeneratedRegex(@"\Aremote\.[1-9][0-9]{0,2}\z")] private static partial Regex RemoteHome();
    [GeneratedRegex(@"\A(" + Building + @")@([1-4])\z")] private static partial Regex RemoteDoor();
    [GeneratedRegex(@"\A(" + Side + ")x(" + Side + @")\z")] private static partial Regex RemoteSize();
    [GeneratedRegex(@"\A(" + Side + ")x(" + Side + @")\|([01])\|(-|" + Building + @")\|([\x20-\x7e]{0,40})\z")] private static partial Regex RemoteHomeText();
    [GeneratedRegex(@"\A(applied|created|refused)\|[\x20-\x7e]{0,80}\z")] private static partial Regex RemoteStatusText();

    /// <summary>While the trial mode of the game is on, the trial game has its own copy of a shared value.</summary>
    public static string KeptKey(JObj data, string key) => TrialOn(data) ? key + "_trial" : key;
    public static bool TrialOn(JObj data) => data.Get(TrialKey) is JObj t && t.Get("on") is true;

    // ---- the file ------------------------------------------------------------------------------------------------
    /// <summary>The whole file, its projects opened; an empty object when there is no file yet.</summary>
    public static JObj Load(string? path)
    {
        if (string.IsNullOrEmpty(path) || !File.Exists(path)) return [];
        byte[] bytes;
        using (var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        {
            bytes = new byte[f.Length];
            f.ReadExactly(bytes);
        }
        return Json.Parse(bytes) is JObj data ? Each(data, Projects.Open) : throw new LinkException("The exchange file of the game (vcl.json) is not a JSON object: nothing was changed.");
    }

    static JObj Each(JObj data, Func<object?, object?> turn)
    {
        var all = new JObj(data);
        foreach (var key in (ReadOnlySpan<string>)[Key, Key + "_trial"])
        {
            if (data.Get(key) is not JObj b) continue;
            var box = new JObj();
            foreach (var (k, v) in b)
            {
                if (k is "inbox" or "outbox" && v is JObj side) { var o = new JObj(); foreach (var (id, p) in side) o[id] = turn(p); box[k] = o; }
                else box[k] = v;
            }
            all[key] = box;
        }
        return all;
    }

    static int CountNodes(object? v) => v switch { JObj o => 1 + o.Sum(e => CountNodes(e.Value)), JArr a => 1 + a.Sum(CountNodes), _ => 1 };

    static string? Unreadable(JObj data)
    {
        foreach (var (key, v) in data) if (CountNodes(v) > Nodes) return $"\"{key}\" holds more than {Nodes} elements";
        bool Long(object? v) => v switch { string s => Encoding.UTF8.GetByteCount(s) > MaxText, JObj o => o.Any(e => Long(e.Value)), JArr a => a.Any(Long), _ => false };
        return data.Any(e => Long(e.Value)) ? $"a text is longer than {MaxText} bytes" : null;
    }

    /// <summary>For the tests: called between the writing of the new file and its move into place.</summary>
    internal static Action? BeforeReplace { get; set; }
    /// <summary>For the tests: another clock.</summary>
    internal static Func<DateTime> Now { get; set; } = () => DateTime.Now;

    /// <summary>The file is full: the copies the game made of the homes it was not in lately go, one by one, until it fits. The game makes
    /// each again at the next visit. A home with a plan on its way keeps its copy. (make_room in tools/studio_bridge.py)</summary>
    static bool MakeRoom(JObj data)
    {
        var gone = false;
        foreach (var key in new[] { Key, Key + "_trial" })
        {
            if (data.Get(key) is not JObj box || box.Get("outbox") is not JObj all) continue;
            var copies = new JObj(all);
            var waiting = box.Get("inbox") as JObj ?? [];
            var recent = box.Get("recent") is JArr r ? r.OfType<string>().Where(copies.ContainsKey).ToList() : [];
            var order = copies.Keys.Where(id => !recent.Contains(id)).OrderBy(id => id, StringComparer.Ordinal).Concat(recent.Skip(1).Reverse()).ToList();
            foreach (var id in order)
            {
                if (Json.Bytes(Json.Write(data)).Length <= Cap - Spare) break;
                if (waiting.ContainsKey(id)) continue;
                copies.Remove(id);
                gone = true;
                box = new JObj(box).With("outbox", copies);
                if (recent.Count > 0) box["recent"] = new JArr(recent.Where(copies.ContainsKey));
                data[key] = box;
            }
        }
        return gone;
    }

    static void Save(string path, JObj data)
    {
        data = Each(data, Projects.Close);
        var bytes = Json.Bytes(Json.Write(data));
        if (bytes.Length > Cap && MakeRoom(data)) bytes = Json.Bytes(Json.Write(data));
        if (bytes.Length > Cap) throw new LinkException($"The file the game shares with the Studio has reached its limit ({Cap / 1024} KB): nothing was written. Import in the game the plans that wait for it, then send again.");
        if (Unreadable(data) is { } why) throw new LinkException($"The game could not read the file back ({why}): nothing was written.");
        var folder = string.IsNullOrEmpty(path) ? null : Path.GetDirectoryName(Path.GetFullPath(path));
        if (folder is null || !Directory.Exists(folder)) throw new LinkException("The folder of the exchange file does not exist: nothing was written. Start the game once with VCL, or check the game folder in Settings.");
        if (File.Exists(path))
        {
            var stamp = Now().ToString("'.before-'yyyyMMdd-HHmmss", CultureInfo.InvariantCulture);
            var copy = path + stamp;
            for (int n = 1; Path.Exists(copy); n++) copy = $"{path}{stamp}-{n}";
            File.Copy(path, copy);
            foreach (var old in Directory.EnumerateFiles(folder, Path.GetFileName(path) + ".before-*").Select(f => Path.GetFileName(f)!).OrderByDescending(f => f, Json.CodePoints).Skip(Copies).ToList())
                try { File.Delete(Path.Combine(folder, old)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
        WriteWhole(path, bytes);
    }

    /// <summary>The new content is complete on the disk before it takes the place of the old one: never a file cut in the middle.</summary>
    static void WriteWhole(string path, byte[] bytes)
    {
        var tmp = path + ".tmp";
        try
        {
            using (var f = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None)) { f.Write(bytes); f.Flush(true); }
            BeforeReplace?.Invoke();
            File.Move(tmp, path, true);
        }
        catch
        {
            try { File.Delete(tmp); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            throw;
        }
    }

    /// <summary>One program changes the file at a time. The lock is the one of the Python tools: a file of the user's temporary folder.</summary>
    static T Locked<T>(string path, Func<T> change, int wait = 10_000)
    {
        var key = Convert.ToHexStringLower(SHA1.HashData(Encoding.UTF8.GetBytes(Programs.RealPath(path).Replace('/', '\\').ToLowerInvariant())))[..16];
        using var f = new FileStream(Path.Combine(Path.GetTempPath(), $"vcl-studio-{key}.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.ReadWrite | FileShare.Delete);
        var end = Environment.TickCount64 + wait;
        while (true)
        {
            try { f.Lock(0, 1); break; }
            catch (IOException)
            {
                if (Environment.TickCount64 > end) throw new LinkException("Another VCL tool is changing the exchange file: nothing was written. Try again.");
                Thread.Sleep(50);
            }
        }
        try { return change(); } finally { f.Unlock(0, 1); }
    }

    /// <summary>The two sides of the exchange, always there: "inbox" (waiting for the game) and "outbox" (what the game exported).</summary>
    public static JObj Box(JObj data)
    {
        var b = data.Get(KeptKey(data, Key)) as JObj ?? [];
        foreach (var side in (ReadOnlySpan<string>)["inbox", "outbox"]) if (b.Get(side) is not JObj) b[side] = new JObj();
        return b;
    }
    public static JObj Inbox(JObj box) => (JObj)box["inbox"]!;
    public static JObj Outbox(JObj box) => (JObj)box["outbox"]!;

    // ---- kept projects ---------------------------------------------------------------------------------------------
    static string Safe(string id)
    {
        var b = new StringBuilder();
        int n = 0;
        foreach (var r in id.EnumerateRunes()) { if (n++ == 60) break; if (Alnum(r) || r.Value is '.' or '_' or '-') b.Append(r.ToString()); else b.Append('_'); }
        return b.ToString();
    }
    static bool Alnum(Rune r) => Rune.IsLetter(r) || Rune.GetUnicodeCategory(r) is UnicodeCategory.DecimalDigitNumber or UnicodeCategory.LetterNumber or UnicodeCategory.OtherNumber;

    static KeptProject? ReadKept(string path)
    {
        object? value;
        try { value = Json.Parse(File.ReadAllBytes(path)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
        if (value is not JObj b || b.Get("format") is not "vcl-backup" || b.Get("side") is not string side || side is not ("inbox" or "outbox")) return null;
        if (Projects.Check(b.Get("project")) is not null) return null;
        var p = (JObj)b["project"]!;
        return new KeptProject(Path.GetFileName(path)[..^".json.bak".Length], b.Get("at") as string ?? "", side, b.Get("reason") as string ?? "", Projects.Revision(p),
            Projects.Id(p), Projects.Name(p), Projects.Count(p, "items"), p.Get("walls") is JArr w ? w.Count : null, p);
    }

    /// <summary>The kept projects, newest first: the names start with the date, then a counter.</summary>
    public static List<KeptProject> ListKept(string folder) => !Directory.Exists(folder) ? [] :
        Directory.EnumerateFiles(folder).Select(f => Path.GetFileName(f)!).Where(n => n.EndsWith(".json.bak", StringComparison.Ordinal)).OrderByDescending(n => n, Json.CodePoints)
            .Select(n => ReadKept(Path.Combine(folder, n))).OfType<KeptProject>().ToList();

    /// <summary>The id is a plain file name: nothing outside the folder is read.</summary>
    public static KeptProject? GetKept(string folder, string? id)
    {
        if (string.IsNullOrEmpty(id) || id.Length > 120 || id.Contains("..", StringComparison.Ordinal) || !id.EnumerateRunes().All(r => Alnum(r) || r.Value is '.' or '_' or '-')) return null;
        var path = Path.Combine(folder, id + ".json.bak");
        return File.Exists(path) ? ReadKept(path) : null;
    }

    static string? KeepProject(string folder, string side, JObj p, string reason)
    {
        string pid = Projects.Id(p), rev = Projects.Revision(p);
        var mine = ListKept(folder).Where(b => b.Property == pid).ToList();
        if (mine.FirstOrDefault(b => b.Side == side) is { } last && last.Rev == rev) return null;
        Directory.CreateDirectory(folder);
        var now = Now();
        var stamp = now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture);
        // the next number of that second, even when an older one was removed since: the names must stay in the order of time
        int n = Directory.EnumerateFileSystemEntries(folder, stamp + "-*").Select(f => Path.GetFileName(f)[(stamp.Length + 1)..])
            .Aggregate(0, (most, rest) => rest.IndexOf('.') is var dot and > 0 && int.TryParse(rest[..dot], NumberStyles.None, CultureInfo.InvariantCulture, out var k) ? Math.Max(most, k + 1) : most);
        var id = $"{stamp}-{n:00}.{side}.{Safe(pid)}";
        var path = Path.Combine(folder, id + ".json.bak");
        WriteWhole(path, Json.Bytes(Json.Write(new JObj
        {
            ["format"] = "vcl-backup", ["version"] = 1L, ["at"] = now.ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture), ["side"] = side, ["reason"] = reason, ["project"] = p,
        })));
        foreach (var old in mine.Skip(Keep - 1)) try { File.Delete(Path.Combine(folder, old.Id + ".json.bak")); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return id;
    }

    /// <summary>
    /// Puts a checked project in the game's inbox, keeping first what it replaces. <paramref name="basis"/>: the revision of the
    /// game's export the project was started from; when the game exported that home again since, "stale" and nothing is written,
    /// unless <paramref name="force"/>. Whether the game runs is the caller's business.
    /// </summary>
    public static LinkAnswer Put(string storage, JObj p, string kept, string reason = "send", string? basis = null, bool force = false) => Locked(storage, () =>
    {
        var pid = Projects.Id(p);
        var data = Load(storage);
        var b = Box(data);
        var hasOut = Outbox(b).TryGetValue(pid, out var was);
        var hasIn = Inbox(b).TryGetValue(pid, out var waiting);
        hasOut &= was is not null; hasIn &= waiting is not null;
        bool outOk = hasOut && Projects.Check(was) is null, inOk = hasIn && Projects.Check(waiting) is null;
        if (!string.IsNullOrEmpty(basis) && outOk && !force && Projects.Revision((JObj)was!) is var rev && rev != basis) return new LinkAnswer("stale", new JObj { ["rev"] = rev });
        var ids = new JArr();
        if (inOk && Projects.Revision((JObj)waiting!) != Projects.Revision(p) && KeepProject(kept, "inbox", (JObj)waiting!, reason) is { } one) ids.Add(one);
        if (outOk && KeepProject(kept, "outbox", (JObj)was!, reason) is { } two) ids.Add(two);
        Inbox(b)[pid] = p;
        data[KeptKey(data, Key)] = b;
        Save(storage, data);
        return LinkAnswer.Done(new JObj { ["id"] = pid, ["items"] = (long)Projects.Count(p, "items"), ["kept"] = ids, ["replaced"] = hasIn });
    });

    // ---- building layouts --------------------------------------------------------------------------------------------
    public static bool LayoutOk(object? text) => text is string { Length: <= 120 } s && LayoutText().IsMatch(s);

    /// <summary>A room: the number of a ready-made one, or null for a custom room.</summary>
    public static (List<(BigInteger Door, BigInteger? Room)> Units, int Parties)? LayoutParts(object? text)
    {
        if (!LayoutOk(text)) return null;
        var part = ((string)text!).Split('/');
        var units = part[1].Split(',').Select(u =>
        {
            var c = u.Split(':');
            return (BigInteger.Parse(c[0], CultureInfo.InvariantCulture), c[1][0] == 'c' ? (BigInteger?)null : BigInteger.Parse(c[1], CultureInfo.InvariantCulture));
        }).ToList();
        return (units, part[2].Length == 0 ? 0 : part[2].Split(',').Length);
    }

    static JObj Texts(object? value, Func<string, bool> key, Func<string, bool> text)
    {
        var o = new JObj();
        if (value is JObj all) foreach (var (k, v) in all) if (v is string s && key(k) && text(s)) o[k] = s;
        return o;
    }
    public static JObj GetLayouts(JObj data) => Texts(data.Get(BuildingsKey), BuildingId().IsMatch, s => LayoutOk(s));
    public static JObj GetLayoutStatus(JObj data) => Texts(data.Get(KeptKey(data, StatusKey)), BuildingId().IsMatch, StatusText().IsMatch);
    public static JObj GetSiteMethods(JObj data) => Texts(data.Get(MethodsKey), BuildingId().IsMatch, MethodText().IsMatch);

    /// <summary>Sets the layout of one building for the game, or removes it (null: the game uses its default).</summary>
    public static LinkAnswer SetLayout(string storage, string building, object? text) => Locked(storage, () =>
    {
        if (!BuildingId().IsMatch(building)) return LinkAnswer.No("bad_building");
        if (text is not null && !LayoutOk(text)) return LinkAnswer.No("bad_layout");
        var data = Load(storage);
        var value = data.Get(BuildingsKey) as JObj ?? [];
        var previous = LayoutOk(value.Get(building)) ? value.Get(building) as string : null;
        bool changed = previous != text as string || (text is null && value.ContainsKey(building));
        var info = new JObj { ["building"] = building, ["layout"] = text, ["previous"] = previous, ["changed"] = changed };
        if (!changed) return LinkAnswer.Done(info);
        if (text is null) value.Remove(building); else value[building] = text;
        if (value.Count > 0) data[BuildingsKey] = value; else data.Remove(BuildingsKey);
        Save(storage, data);
        return LinkAnswer.Done(info);
    });

    // ---- homes at doors -------------------------------------------------------------------------------------------------
    /// <summary>A size the game builds: 3 to 25 m each way, on the half metre.</summary>
    public static bool RoomSize(object? text)
    {
        if (text is not string s || RemoteSize().Match(s) is not { Success: true } m) return false;
        for (int i = 1; i <= 2; i++) { int v = int.Parse(m.Groups[i].ValueSpan, CultureInfo.InvariantCulture); if (v is < 300 or > 2500 || v % 50 != 0) return false; }
        return true;
    }

    /// <summary>("remote.3", 0): a home; ("building", 2): a door of a building; null: nothing an order may name.</summary>
    public static (string Id, int Door)? RemoteTarget(object? target)
    {
        if (target is not string s) return null;
        if (RemoteHome().IsMatch(s)) return (s, 0);
        return RemoteDoor().Match(s) is { Success: true } m ? (m.Groups[1].Value, m.Groups[2].ValueSpan[0] - '0') : null;
    }

    static string? Mode(JObj data) => data.Get(KeptKey(data, RemoteHomesKey)) is JObj told && told.Get("mode") is "real" or "trial" ? (string)told["mode"]! : null;
    static JObj Orders(JObj data, string? mode)
    {
        var raw = mode is not null && data.Get(KeptKey(data, RemoteOrdersKey)) is JObj left && left.Get("mode") as string == mode ? left.Get("orders") : null;
        return Texts(raw, k => RemoteTarget(k) is not null, s => RoomSize(s));
    }

    /// <summary>What the file holds about the homes at doors. Damaged entries are left out.</summary>
    public static JObj GetRemote(JObj data)
    {
        var homes = new JObj();
        if (data.Get(KeptKey(data, RemoteHomesKey)) is JObj told && told.Get("homes") is JObj raw)
            foreach (var (k, v) in raw)
                if (RemoteHome().IsMatch(k) && v is string s && RemoteHomeText().Match(s) is { Success: true } m)
                    homes[k] = new JObj { ["w"] = long.Parse(m.Groups[1].ValueSpan, CultureInfo.InvariantCulture), ["d"] = long.Parse(m.Groups[2].ValueSpan, CultureInfo.InvariantCulture),
                        ["owned"] = m.Groups[3].Value == "1", ["site"] = m.Groups[4].Value == "-" ? null : m.Groups[4].Value, ["name"] = m.Groups[5].Value };
        if (data.Get(KeptKey(data, RemoteListKey)) is JObj own && own.Get("homes") is JArr list)
            foreach (var row in list)
            {
                if (row is not JObj h || h.Get("n") is not (string or long) || homes.Get("remote." + h.Get("n")) is not JObj home) continue;
                if (Array.TrueForAll(["x", "y", "z"], k => Projects.Num(h.Get(k), 1e6))) foreach (var k in (ReadOnlySpan<string>)["x", "y", "z"]) home[k] = h[k];
            }
        var mode = Mode(data);
        var waiting = data.Get(KeptKey(data, Key)) is JObj b && b.Get("inbox") is JObj inbox ? inbox : [];
        return new JObj
        {
            ["mode"] = mode, ["homes"] = homes, ["orders"] = Orders(data, mode),
            ["status"] = Texts(data.Get(KeptKey(data, RemoteStatusKey)), k => RemoteTarget(k) is not null, RemoteStatusText().IsMatch),
            ["plans"] = new JArr(waiting.Keys.Where(k => RemoteTarget(k) is not null).OrderBy(k => k, Json.CodePoints)),
        };
    }

    /// <summary>Leaves one order for the game (a size), or takes it back (null).</summary>
    public static LinkAnswer SetRemoteOrder(string storage, string target, string? size) => Locked(storage, () =>
    {
        if (RemoteTarget(target) is not { } t) return LinkAnswer.No("bad_target");
        if (size is not null && !RoomSize(size)) return LinkAnswer.No("bad_size");
        var data = Load(storage);
        if (Mode(data) is not { } mode) return LinkAnswer.No("no_report");
        var orders = Orders(data, mode);
        var previous = orders.Get(target) as string;
        var info = new JObj { ["target"] = target, ["size"] = size, ["previous"] = previous, ["changed"] = previous != size, ["mode"] = mode };
        if (previous == size) return LinkAnswer.Done(info);
        if (size is null)
        {
            orders.Remove(target);
            var b = Box(data);
            if (t.Door > 0 && Inbox(b).Remove(target)) data[KeptKey(data, Key)] = b;          // the plan left with the order goes with it
        }
        else orders[target] = size;
        if (orders.Count > 0) data[KeptKey(data, RemoteOrdersKey)] = new JObj { ["mode"] = mode, ["orders"] = orders }; else data.Remove(KeptKey(data, RemoteOrdersKey));
        Save(storage, data);
        return LinkAnswer.Done(info);
    });

    /// <summary>Leaves an order and the plan to put in that room, in one write.</summary>
    public static LinkAnswer SetRemotePlan(string storage, string target, string size, JObj p) => Locked(storage, () =>
    {
        if (RemoteTarget(target) is null) return LinkAnswer.No("bad_target");
        if (!RoomSize(size)) return LinkAnswer.No("bad_size");
        if (Projects.Check(p) is not null) return LinkAnswer.No("refused");
        if (Projects.Id(p) != target) return LinkAnswer.No("other_property");
        var data = Load(storage);
        if (Mode(data) is not { } mode) return LinkAnswer.No("no_report");
        var orders = Orders(data, mode);
        var previous = orders.Get(target);
        orders[target] = size;
        data[KeptKey(data, RemoteOrdersKey)] = new JObj { ["mode"] = mode, ["orders"] = orders };
        var b = Box(data);
        bool replaced = Inbox(b).ContainsKey(target);
        Inbox(b)[target] = p;
        data[KeptKey(data, Key)] = b;
        Save(storage, data);
        return LinkAnswer.Done(new JObj { ["target"] = target, ["size"] = size, ["previous"] = previous, ["changed"] = true, ["mode"] = mode,
            ["items"] = (long)Projects.Count(p, "items"), ["walls"] = (long)Projects.Count(p, "walls"), ["replaced"] = replaced });
    });
}
