// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-FileCopyrightText: 2026 letilav0 (VISE)
// SPDX-License-Identifier: GPL-3.0-or-later AND MIT
using System.Globalization;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace Vcl.Core;

/// <summary>
/// A project of VCL as the game and the Studio exchange it: what is refused, its fingerprint, and its short form in the file of
/// the game. Every rule here is the one of tools/studio_bridge.py of VCL 0.1.0; tests/vectors holds what that program answers.
/// </summary>
public static class Projects
{
    public const int MaxItems = 400;

    // ---- small rules, as Python has them -----------------------------------------------------------------------
    static bool IsInt(object? v) => v is long or int or BigInteger;
    static bool IsNumber(object? v) => IsInt(v) || v is double;
    static double Real(object? v) => v switch { long n => n, int n => n, BigInteger n => (double)n, double d => d, _ => double.NaN };
    internal static bool Num(object? v, double most = 1e7) => IsNumber(v) && Math.Abs(Real(v)) < most;
    internal static bool Truthy(object? v) => v switch
    {
        null => false, bool b => b, string s => s.Length > 0, JArr a => a.Count > 0, JObj o => o.Count > 0, _ => Real(v) != 0,
    };
    static object? Or(object? v, object? other) => Truthy(v) ? v : other;
    static bool EmptyObject(object? v) => v is JObj { Count: 0 };

    /// <summary>Characters as Python counts them, or -1 when the text holds a control character or half a character.</summary>
    static int Length(string s, bool strict)
    {
        int n = 0;
        for (int i = 0; i < s.Length; i++, n++)
        {
            if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1])) i++;
            else if (strict && (s[i] < ' ' || s[i] == 127 || char.IsSurrogate(s[i]))) return -1;
        }
        return n;
    }
    static bool Text(object? v, int most) => v is string s && Length(s, true) is var n && n >= 0 && n <= most;

    // ---- refusals ----------------------------------------------------------------------------------------------
    /// <summary>
    /// The same refusals as the game (core/vcl_project.luau). Null, or why the project is refused. As in Python, an empty Lua
    /// table ({}) in the place of a list becomes an empty list.
    /// </summary>
    public static string? Check(object? value)
    {
        if (value is not JObj p || p.Get("format") is not "vcl-project") return "not a VCL project";
        var v = p.Get("version");
        if (!Num(v) || Real(v) < 1) return "not a VCL project";
        if (Real(v) > 2) return "made by a newer VCL Studio";
        if (p.Get("property") is not JObj prop || prop.Get("id") is not string { Length: > 0 }) return "no property";
        foreach (var key in (ReadOnlySpan<string>)["models", "items", "zones", "floors", "walls"]) if (EmptyObject(p.Get(key))) p[key] = new JArr();
        var walls = p.Get("walls");
        if (walls is not null)
        {
            if (walls is not JArr { Count: <= 60 } rows) return "damaged (walls)";
            foreach (var row in rows)
            {
                if (row is not JArr w || w.Count < 6 || (w.Count - 6) % 2 != 0 || w[5] is not string) return "damaged (walls)";
                for (int i = 0; i < w.Count; i++) if (i != 5 && !IsNumber(w[i])) return "damaged (walls)";
            }
        }
        if (p.Get("models") is not JArr models || p.Get("items") is not JArr items) return "damaged";
        if (items.Count > MaxItems || models.Count > MaxItems) return $"more than {MaxItems} items";
        foreach (var m in models)
            if (m is not string { Length: > 0 and <= 80 } name || !name.All(c => char.IsAsciiLetterOrDigit(c) || c == '_')) return "a model name is refused";
        foreach (var row in items)
        {
            if (row is not JArr { Count: >= 5 } it) return "damaged";
            if (!Num(it[0]) || Real(it[0]) != Math.Truncate(Real(it[0])) || Real(it[0]) < 1 || Real(it[0]) > models.Count) return "damaged";
            for (int i = 1; i < 5; i++) if (!Num(it[i])) return "damaged";
            if (it.Count > 5 && (!IsInt(it[5]) || Real(it[5]) is < 0 or > 63)) return "damaged";
        }
        return Shape(p, prop);
    }

    static string? Shape(JObj p, JObj prop)
    {
        if (!Text(prop["id"], 80) || !(prop.Get("name") is null || Text(prop.Get("name"), 80))) return "damaged (property)";
        var frame = p.Get("frame");
        if (frame is not null && !(frame is JObj f0 && Array.TrueForAll(["x", "y", "z", "heading"], k => !f0.ContainsKey(k) || Num(f0[k])))) return "damaged (frame)";
        var finish = p.Get("finish");
        if (!(finish is null or JArr { Count: 0 } or JObj { Count: 0 }) && !(finish is JObj fin && fin.All(e => Text(e.Key, 40) && Text(e.Value, 2000)))) return "damaged (finish)";
        JArr? Rows(string key, int most) => p.Get(key) switch { null or JObj { Count: 0 } => [], JArr a when a.Count <= most => a, _ => null };
        if (Rows("zones", 16) is not { } zones || !zones.All(z => z is JObj o && Array.TrueForAll(["x", "y", "hx", "hy", "zmin", "zmax"], k => Num(o.Get(k)))
            && Num(Or(o.Get("angle"), 0L)) && Text(Or(o.Get("kind"), ""), 20))) return "damaged (zones)";
        if (Rows("floors", 16) is not { } floors || !floors.All(z => z is JObj o && Num(o.Get("z")) && Num(Or(o.Get("height"), 2.8)) && Text(Or(o.Get("name"), ""), 80))) return "damaged (floors)";
        if (Rows("natives", 200) is not { } natives || !natives.All(n => n is JArr { Count: >= 4 and <= 7 } a && Text(a[0], 80) && a.Skip(1).Take(4).All(x => Num(x)))) return "damaged (natives)";
        if (Rows("doors", 480) is not { } doors || !doors.All(d => d is JArr { Count: <= 8 } a && a.All(x => Num(x) || Text(x, 40)))) return "damaged (doors)";
        foreach (var row in p.Get("walls") as JArr ?? [])
        {
            var w = (JArr)row!;
            for (int i = 0; i < w.Count; i++) if (i == 5 ? !Text(w[5], 4) : !Num(w[i])) return "damaged (walls)";
        }
        try { if (Json.Write(Or(p.Get("meta"), new JObj()), ascii: true, spaced: true).Length > 2000) return "damaged (meta)"; }
        catch (JsonException) { return "damaged (meta)"; }
        return null;
    }

    /// <summary>A short fingerprint of the content. Two projects with the same revision are the same project.</summary>
    public static string Revision(JObj p) =>
        Convert.ToHexStringLower(SHA1.HashData(Encoding.ASCII.GetBytes(Json.Write(p, ascii: true, sorted: true))))[..16];

    public static string Id(JObj p) => (string)((JObj)p["property"]!)["id"]!;
    public static string Name(JObj p) => ((JObj)p["property"]!).Get("name") is string { Length: > 0 } n ? n : Id(p);
    public static int Count(JObj p, string key) => p.Get(key) is JArr a ? a.Count : 0;

    // ---- the short form in the game's file: the same texts as core/vcl_pack.luau ----------------------------------
    // VISE refuses to read the whole file when one value holds more than 1024 elements: in the file, a project is a short table
    // whose long lists are texts.
    static string Cell(object? v)
    {
        switch (v)
        {
            case null or bool: return "0";
            case double d:
                if (!double.IsFinite(d)) throw new JsonException("a number is not finite");
                return d == Math.Truncate(d) ? new BigInteger(d).ToString(CultureInfo.InvariantCulture) : Json.Repr(Round6(d));
            case string s: return Clean(s);
            case JArr or JObj: return Clean(Json.Write(v));
            default: return Convert.ToString(v, CultureInfo.InvariantCulture)!;
        }
    }
    static string Clean(string s) { s = s.Replace(',', ' ').Replace(';', ' '); return s.Length == 0 ? " " : s; }

    /// <summary>To six decimals, as Python does it: from the exact value of the number, a tie to the even digit.</summary>
    public static double Round6(double d)
    {
        long bits = BitConverter.DoubleToInt64Bits(d);
        int exp = (int)((bits >> 52) & 0x7FF);
        long part = bits & 0xFFFFFFFFFFFFFL;
        if (exp == 0) exp++; else part |= 1L << 52;
        exp -= 1075;
        if (exp >= 0) return d;
        var top = new BigInteger(part) * 1_000_000;
        var unit = BigInteger.One << -exp;
        var n = BigInteger.DivRem(top, unit, out var rest);
        int half = (rest * 2).CompareTo(unit);
        if (half > 0 || (half == 0 && !n.IsEven)) n++;
        return double.Parse((bits < 0 ? "-" : "") + n.ToString(CultureInfo.InvariantCulture) + "e-6", NumberStyles.Float, CultureInfo.InvariantCulture);
    }

    static string Rows(IEnumerable<object?> rows, int most = 100) =>
        string.Join(';', rows.Select(r => string.Join(',', (r as JArr ?? throw new JsonException("a row is damaged")).Take(most).Select(Cell))));

    static object? Need(object? row, string key) => row is JObj o && o.TryGetValue(key, out var v) ? v : throw new JsonException("a row is damaged");

    public static object? Close(object? value)
    {
        if (value is not JObj p || p.ContainsKey("packed") || p.Get("items") is not JArr items || p.Get("models") is not JArr models) return value;
        var q = new JObj(p) { ["packed"] = 1L };
        q["items"] = Rows(items);
        q["models"] = string.Join(',', models.Select(m => m as string ?? throw new JsonException("a model is damaged")));
        if (p.Get("walls") is JArr walls) q["walls"] = Rows(walls);
        if (p.Get("doors") is JArr doors) q["doors"] = Rows(doors);
        if (p.Get("natives") is JArr natives) q["natives"] = Rows(natives, 5);          // names and sizes are the Studio's own
        if (p.Get("zones") is JArr zones)
            q["zones"] = Rows(zones.Select(z => (object?)new JArr { Or((z as JObj)?.Get("kind"), "interior"), Need(z, "x"), Need(z, "y"), Need(z, "hx"), Need(z, "hy"),
                Or((z as JObj)?.Get("angle"), 0L), Need(z, "zmin"), Need(z, "zmax") }));
        if (p.Get("floors") is JArr floors)
            q["floors"] = Rows(floors.Select((f, i) => (object?)new JArr { Need(f, "z"), Or((f as JObj)?.Get("height"), 2.8), Or((f as JObj)?.Get("name"), $"Level {i + 1}") }));
        return q;
    }

    /// <summary>A number of the text, a whole one as a whole number; anything else stays a text.</summary>
    static object? Value(string cell)
    {
        var t = cell.Trim();
        if (t.Length == 0 || !t.Any(char.IsAsciiDigit) || !t.All(c => char.IsAsciiDigit(c) || c is '+' or '-' or '.' or 'e' or 'E')
            || !double.TryParse(t, NumberStyles.Float, CultureInfo.InvariantCulture, out var d) || !double.IsFinite(d)) return cell;
        if (d != Math.Truncate(d)) return d;
        var n = new BigInteger(d);
        return n >= long.MinValue && n <= long.MaxValue ? (long)n : n;
    }

    /// <param name="raw">The place of the cell that is a name or an identifier, kept letter for letter.</param>
    static JArr Read(string text, int raw = -1) =>
        new(text.Split(';').Where(l => l.Length > 0).Select(l => (object?)new JArr(l.Split(',').Where(c => c.Length > 0).Select((c, i) => i == raw ? c : Value(c)))));

    static readonly string[] ZoneKeys = ["kind", "x", "y", "hx", "hy", "angle", "zmin", "zmax"];

    public static object? Open(object? value)
    {
        if (value is not JObj q || !(q.Get("packed") is { } mark && ((IsNumber(mark) && Real(mark) == 1) || mark is true))) return value;
        var p = new JObj(q);
        p.Remove("packed");
        foreach (var k in (ReadOnlySpan<string>)["items", "walls", "natives", "doors"]) if (q.Get(k) is string t) p[k] = Read(t, k == "natives" ? 0 : -1);
        if (p.Get("natives") is JArr natives) foreach (var n in natives) if (n is not JArr { Count: > 0 }) return q;          // damaged: Check refuses it as it stands
        if (q.Get("models") is string models) p["models"] = new JArr(models.Split(',').Where(m => m.Length > 0));
        if (q.Get("zones") is string zones)
            p["zones"] = new JArr(Read(zones).Select(row => { var o = new JObj(); foreach (var (k, v) in ZoneKeys.Zip((JArr)row!)) o[k] = v; return (object?)o; }));
        if (q.Get("floors") is string floors)
        {
            var rows = Read(floors, 2);
            if (rows.Any(r => ((JArr)r!).Count < 3)) return q;
            p["floors"] = new JArr(rows.Select(r => (object?)new JObj { ["name"] = ((JArr)r!)[2], ["z"] = ((JArr)r)[0], ["height"] = ((JArr)r)[1] }));
        }
        return p;
    }
}
