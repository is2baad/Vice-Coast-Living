// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;

namespace Vcl.Core;

public sealed record StudioRequest(string Method, string PathAndQuery, Func<string, string?> Header, byte[] Body);
public sealed record StudioResponse(int Status, string ContentType, byte[] Body);

/// <summary>
/// What studio/serve.py answered to the page, inside the application: the files of the Studio and the few calls that link it with
/// the game. No port is opened: the browser control hands each request of the page to <see cref="Handle"/>, and nothing else
/// can reach it. See docs/STUDIO-SERVICE.md for every route and its test.
/// </summary>
public sealed class StudioService(string studioFolder, string pagesFolder, string origin)
{
    public const int Link = 2, MaxBody = 256 * 1024;
    public const string ContentSecurityPolicy = "default-src 'none'; script-src 'self'; style-src 'self'; style-src-attr 'unsafe-inline'; "
        + "img-src 'self' data: blob:; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'";
    public static readonly IReadOnlyList<(string Name, string Value)> Headers =
    [
        ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"), ("Content-Security-Policy", ContentSecurityPolicy), ("X-Frame-Options", "DENY"),
        ("Referrer-Policy", "no-referrer"), ("Cross-Origin-Resource-Policy", "same-origin"), ("Cross-Origin-Opener-Policy", "same-origin"),
    ];
    const string OutOfDate = "vcl.json is damaged. Nothing was changed. Open Diagnostics to see the copies that can replace it";

    readonly Lock writes = new();
    readonly Lazy<Dictionary<string, (int Doors, int Kits)>> known = new(() => ReadBuildings(Path.Combine(studioFolder, "js", "buildings-data.js")));

    /// <summary>The exchange file of the game, empty when nobody said where the game is.</summary>
    public string Storage { get; set; } = "";
    /// <summary>Where the projects replaced by a send are kept.</summary>
    public string Kept { get; set; } = "";
    /// <summary>Replaced by the tests.</summary>
    public Func<string, GameRun> Running { get; set; } = s => Programs.OfStorage(s);
    /// <summary>Something was written for the game.</summary>
    public event Action? Sent;

    // ---- requests ------------------------------------------------------------------------------------------------------
    public StudioResponse Handle(StudioRequest r)
    {
        int q = r.PathAndQuery.IndexOf('?');
        string path = q < 0 ? r.PathAndQuery : r.PathAndQuery[..q], query = q < 0 ? "" : r.PathAndQuery[(q + 1)..];
        return r.Method switch { "GET" => Get(path, query), "HEAD" => Get(path, query, true), "POST" => Post(r, path), _ => Refuse(405) };
    }

    static StudioResponse Refuse(int status) => new(status, "text/plain; charset=utf-8", []);
    static StudioResponse Answer(int status, JObj value) => new(status, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(Json.Write(value)));
    static StudioResponse Answer((int Status, JObj Value) a) => Answer(a.Status, a.Value);

    StudioResponse Get(string path, string query, bool head = false)
    {
        if (!head)
            switch (path)
            {
                case "/api/game": return Answer(200, GameState());
                case "/api/remote": return Answer(200, Read(data => { var o = GameLink.GetRemote(data); o["ok"] = true; o["running"] = Busy() is not null; return o; }));
                case "/api/buildings":
                    return Answer(200, Read(data => new JObj { ["ok"] = true, ["running"] = Busy() is not null, ["layouts"] = GameLink.GetLayouts(data),
                        ["status"] = GameLink.GetLayoutStatus(data), ["methods"] = GameLink.GetSiteMethods(data) }));
                case "/api/backups": return Answer(Argument(query, "id") is { Length: > 0 } id ? OneBackup(id) : Backups());
            }
        return StaticFile(path) ?? path switch
        {
            // what the page asks for and the public edition does not have: an empty one, not an error
            "/models/index.json" => new(200, "application/json", "{\"models\":[]}"u8.ToArray()),
            "/js/edition-local.js" => new(200, "text/javascript", "/* not in this edition */"u8.ToArray()),
            _ => Refuse(404),
        };
    }

    static string? Argument(string query, string name)
    {
        foreach (var part in query.Split('&'))
            if (part.StartsWith(name + "=", StringComparison.Ordinal)) return Uri.UnescapeDataString(part[(name.Length + 1)..].Replace('+', ' '));
        return null;
    }

    static readonly Dictionary<string, string> Kinds = new(StringComparer.Ordinal)
    {
        [".html"] = "text/html; charset=utf-8", [".css"] = "text/css; charset=utf-8", [".js"] = "text/javascript; charset=utf-8", [".svg"] = "image/svg+xml", [".txt"] = "text/plain; charset=utf-8",
        [".png"] = "image/png", [".jpg"] = "image/jpeg", [".webp"] = "image/webp",
    };

    /// <summary>The files of the page only, by first folder and extension, under plain names: no encoded, hidden or odd name ever reaches the disk.</summary>
    StudioResponse? StaticFile(string path)
    {
        if (path.Length > 200 || !path.StartsWith('/')) return null;
        var parts = (path.EndsWith('/') ? path + "index.html" : path)[1..].Split('/');
        if (parts.Any(p => p.Length == 0 || p[0] == '.' || !p.All(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-' or '_'))) return null;
        var ext = Path.GetExtension(parts[^1]).ToLowerInvariant();
        string root;
        if (parts is ["desktop", _] or ["desktop", "img", _]) { if (ext is not (".html" or ".css" or ".js" or ".svg" or ".png" or ".jpg" or ".webp")) return null; root = pagesFolder; parts = parts[1..]; }
        else
        {
            bool served = parts switch { [_] => ext is ".html" or ".css" or ".svg", ["js", _] => ext is ".js", ["lib", _] => ext is ".js" or ".txt", _ => false };
            if (!served) return null;
            root = studioFolder;
        }
        var file = Path.Combine([root, .. parts]);
        if (!File.Exists(file) || File.ResolveLinkTarget(file, true) is not null) return null;
        try { return new(200, Kinds[ext], File.ReadAllBytes(file)); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }

    StudioResponse Post(StudioRequest r, string path)
    {
        if (r.PathAndQuery is not ("/api/game" or "/api/restore" or "/api/buildings" or "/api/remote")) return Refuse(405);
        // The browser control may leave the origin out of what it shows us; when it is there, it is ours or it is refused.
        if (r.Header("Origin") is { Length: > 0 } from && from != origin) return Refuse(403);
        if (r.Header("X-VCL-Studio") != "1" || (r.Header("Content-Type") ?? "").Split(';')[0].Trim().ToLowerInvariant() != "application/json") return Refuse(403);
        if (r.Body.Length is 0 or > MaxBody) return Refuse(413);
        object? p;
        try { p = Json.Parse(r.Body); } catch (JsonException) { return Answer(400, No("refused", "not JSON")); }
        try
        {
            (int Status, JObj Value) a;
            lock (writes) a = Change(path, p);
            if (a.Status == 200) Sent?.Invoke();
            return Answer(a);
        }
        catch (Exception e) { return Answer(500, No("write_failed", e.GetType().Name)); }          // nothing was written, and it is said
    }

    (int, JObj) Change(string path, object? value)
    {
        var p = value as JObj;
        switch (path)
        {
            case "/api/restore":
                return GameLink.GetKept(Kept, p?.Get("id") as string) is { } b ? Send(b.Project, null, false, "restore") : (404, No("unknown"));
            case "/api/buildings":
                return p is null ? (400, No("refused")) : SendLayout(p.Get("building") as string, p.Get("layout"));
            case "/api/remote":
                return p is null ? (400, No("refused")) : SendRemote(p.Get("target"), p.Get("size"), p.Get("project"));
            default:
                return p is not null && !p.ContainsKey("format") && p.TryGetValue("project", out var inner) ? Send(inner, p.Get("base") as string, p.Get("force") is true, "send") : Send(value, null, false, "send");
        }
    }

    // ---- answers ---------------------------------------------------------------------------------------------------------
    static JObj No(string code, string? error = null) { var o = new JObj { ["ok"] = false, ["code"] = code }; if (error is not null) o["error"] = error; return o; }

    /// <summary>Null when the game is known to be closed, else the code of the refusal.</summary>
    string? Busy() => Running(Storage) switch { GameRun.Closed => null, GameRun.Running => "running", _ => "unknown" };

    /// <summary>What the page is told of a failure: never a path.</summary>
    public static string PlainError(Exception e) => e switch
    {
        LinkException => e.Message,
        JsonException => OutOfDate,
        UnauthorizedAccessException => "Windows does not allow it (is vcl.json read-only?)",
        FileNotFoundException or DirectoryNotFoundException => "No such file or directory",
        IOException io => (io.HResult & 0xFFFF) switch { 32 or 33 => "Another program is using vcl.json", 39 or 112 => "The disk is full", _ => "vcl.json could not be read or written" },
        _ => e.GetType().Name,
    };
    static bool Expected(Exception e) => e is LinkException or JsonException or IOException or UnauthorizedAccessException;

    JObj Read(Func<JObj, JObj> of)
    {
        try { return of(GameLink.Load(Storage)); }
        catch (Exception e) when (Expected(e)) { return new JObj { ["ok"] = false, ["error"] = PlainError(e) }; }
    }

    /// <summary>What the Studio shows of the game: the projects it exported, and what waits for it.</summary>
    public JObj GameState() => Read(data =>
    {
        var b = GameLink.Box(data);
        JObj projects = [], skipped = [], rev = [], waitingRev = [];
        foreach (var (id, p) in GameLink.Outbox(b))
        {
            if (Projects.Check(p) is { } why) { skipped[id] = why; continue; }
            rev[id] = Projects.Revision((JObj)p!);
            projects[id] = p;
        }
        foreach (var (id, p) in GameLink.Inbox(b)) if (Projects.Check(p) is null) waitingRev[id] = Projects.Revision((JObj)p!);
        bool present = Storage.Length > 0 && File.Exists(Storage);
        return new JObj
        {
            ["ok"] = true, ["link"] = (long)Link, ["present"] = present, ["place"] = present ? "ok" : Storage.Length > 0 ? "missing" : "unset", ["running"] = Busy() is not null,
            ["projects"] = projects, ["skipped"] = skipped, ["waiting"] = new JArr(GameLink.Inbox(b).Keys.OrderBy(k => k, Json.CodePoints)), ["rev"] = rev, ["waiting_rev"] = waitingRev,
        };
    });

    (int, JObj) Write(Func<LinkAnswer> change, int refused = 400)
    {
        try
        {
            var a = change();
            a.Info["ok"] = a.Code is null;
            if (a.Code is not null) { a.Info["code"] = a.Code; return (refused, a.Info); }
            return (200, a.Info);
        }
        catch (Exception e) when (Expected(e)) { return (500, No("write_failed", PlainError(e))); }
    }

    (int, JObj) Send(object? p, string? basis, bool force, string reason)
    {
        if (Busy() is { } busy) return (409, No(busy));
        if (Projects.Check(p) is { } why) return (400, No("refused", why));
        return Write(() => GameLink.Put(Storage, (JObj)p!, Kept, reason, basis, force), 409);
    }

    (int, JObj) SendLayout(string? building, object? text)
    {
        if (Busy() is { } busy) return (409, No(busy));
        if (LayoutRefusal(building, text) is { } refused) return (400, No(refused));
        return Write(() => GameLink.SetLayout(Storage, building!, text));
    }

    /// <summary>What can be told of a layout without geometry; the rest is the page's and the game's.</summary>
    string? LayoutRefusal(string? building, object? text)
    {
        if (building is null || !known.Value.TryGetValue(building, out var b)) return "unknown_building";
        if (text is null) return null;
        if (GameLink.LayoutParts(text) is not { } parts) return "bad_layout";
        var (units, parties) = parts;
        if (units.Any(u => u.Door < 1 || u.Door > b.Doors)) return "bad_door";
        int custom = units.Count(u => u.Room is null);
        if (custom > 0 && custom < units.Count) return "mixed";
        if (units.Any(u => u.Room is { } room && (room < 1 || room > b.Kits))) return "bad_kit";
        if (units.Select(u => u.Door).Distinct().Count() != units.Count || units.Count > b.Doors) return "twice";
        return parties != (custom > 0 ? 0 : units.Count - 1) ? "parties" : null;
    }

    (int, JObj) SendRemote(object? target, object? size, object? project)
    {
        if (Busy() is { } busy) return (409, No(busy));
        if (GameLink.RemoteTarget(target) is not { } t) return (400, No("bad_target"));
        if (size is not null && !GameLink.RoomSize(size)) return (400, No("bad_size"));
        try
        {
            if (size is not null)
            {
                if (t.Door == 0)
                {
                    if (((JObj)GameLink.GetRemote(GameLink.Load(Storage))["homes"]!).Get(t.Id) is not JObj home) return (400, No("unknown_home"));
                    if (home["owned"] is true) return (400, No("owned"));
                }
                else if (!known.Value.TryGetValue(t.Id, out var b)) return (400, No("unknown_building"));
                else if (t.Door > b.Doors) return (400, No("bad_door"));
            }
        }
        catch (Exception e) when (Expected(e)) { return (500, No("write_failed", PlainError(e))); }
        if (project is null || size is null) return Write(() => GameLink.SetRemoteOrder(Storage, (string)target!, size as string));
        if (Projects.Check(project) is { } why) return (400, No("refused", why));
        return Write(() => GameLink.SetRemotePlan(Storage, (string)target!, (string)size, (JObj)project));
    }

    static JObj Card(KeptProject b) => new()
    {
        ["id"] = b.Id, ["at"] = b.At, ["side"] = b.Side, ["reason"] = b.Reason, ["rev"] = b.Rev, ["property"] = b.Property, ["name"] = b.Name, ["items"] = (long)b.Items, ["walls"] = b.Walls is { } w ? (long)w : null,
    };
    (int, JObj) Backups()
    {
        try { return (200, new JObj { ["ok"] = true, ["backups"] = new JArr(GameLink.ListKept(Kept).Select(Card)) }); }
        catch (Exception e) when (Expected(e)) { return (500, new JObj { ["ok"] = false, ["error"] = PlainError(e) }); }
    }
    (int, JObj) OneBackup(string id) => GameLink.GetKept(Kept, id) is { } b ? (200, Card(b).With("project", b.Project).With("ok", true)) : (404, No("unknown"));

    /// <summary>{ building id: how many doors and ready-made rooms }: the only buildings a layout or an order may name.</summary>
    static Dictionary<string, (int, int)> ReadBuildings(string path)
    {
        var found = new Dictionary<string, (int, int)>(StringComparer.Ordinal);
        try
        {
            var text = File.ReadAllText(path, Encoding.UTF8);
            int at = text.IndexOf('=', text.IndexOf("window.VCL_BUILDINGS", StringComparison.Ordinal));
            if (Json.Parse(text[(at + 1)..].Trim().TrimEnd(';')) is JArr all)
                foreach (var row in all) if (row is JObj b && b.Get("id") is string id) found[id] = (Projects.Count(b, "doors"), Projects.Count(b, "kits"));
        }
        catch (Exception e) when (Expected(e) || e is ArgumentException) { found.Clear(); }
        return found;
    }

    /// <summary>The name and the place of each building of the list, for the page of the properties.</summary>
    public IReadOnlyDictionary<string, (string Name, string District)> BuildingNames()
    {
        var found = new Dictionary<string, (string, string)>(StringComparer.Ordinal);
        try
        {
            var text = File.ReadAllText(Path.Combine(studioFolder, "js", "buildings-data.js"), Encoding.UTF8);
            int at = text.IndexOf('=', text.IndexOf("window.VCL_BUILDINGS", StringComparison.Ordinal));
            if (Json.Parse(text[(at + 1)..].Trim().TrimEnd(';')) is JArr all)
                foreach (var row in all) if (row is JObj b && b.Get("id") is string id) found[id] = (b.Get("name") as string ?? id, b.Get("district") as string ?? "");
        }
        catch (Exception e) when (Expected(e) || e is ArgumentException) { found.Clear(); }
        return found;
    }
}
