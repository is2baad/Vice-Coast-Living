// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.Numerics;
using System.Security.Cryptography;
using System.Text;

namespace Vcl.Core;

/// <summary>A JSON object that keeps the order of its keys.</summary>
public sealed class JObj : OrderedDictionary<string, object?>
{
    public JObj() : base(StringComparer.Ordinal) { }
    public JObj(JObj from) : base(from, StringComparer.Ordinal) { }
    /// <summary>The value, or null when the key is not there.</summary>
    public object? Get(string key) => TryGetValue(key, out var v) ? v : null;
    public JObj With(string key, object? value) { this[key] = value; return this; }
}

/// <summary>A JSON list.</summary>
public sealed class JArr : List<object?>
{
    public JArr() { }
    public JArr(IEnumerable<object?> from) : base(from) { }
}

/// <summary>This text is not JSON, or cannot be written as JSON.</summary>
public sealed class JsonException(string message) : Exception(message);

/// <summary>
/// The JSON of the exchange with the game, read and written exactly as the Python tools of the mod do it: a whole number stays
/// a whole number, a decimal one stays decimal, the order of the keys is kept. A project then has the same fingerprint whichever
/// program computed it. Values: null, bool, long, BigInteger, double, string, JArr, JObj.
/// </summary>
public static class Json
{
    const int MaxDepth = 500;
    static readonly UTF8Encoding Utf8 = new(false, true);

    public static object? Parse(ReadOnlySpan<byte> utf8)
    {
        string text;
        try { text = Utf8.GetString(utf8); } catch (DecoderFallbackException) { throw new JsonException("not UTF-8"); }
        return Parse(text);
    }

    /// <summary>NaN and Infinity are refused: they would make the game's file unreadable.</summary>
    public static object? Parse(string text)
    {
        var r = new Reader(text);
        var v = r.Value(0);
        r.Space();
        if (!r.End) throw new JsonException("text after the value");
        return v;
    }

    ref struct Reader(string text)
    {
        int i;
        readonly string s = text;
        public readonly bool End => i >= s.Length;
        public void Space() { while (i < s.Length && s[i] is ' ' or '\t' or '\n' or '\r') i++; }
        readonly char Now => i < s.Length ? s[i] : '\0';

        public object? Value(int depth)
        {
            if (depth > MaxDepth) throw new JsonException("lists inside lists, too deep");
            Space();
            if (End) throw new JsonException("the text ends too early");
            switch (s[i])
            {
                case '{':
                    {
                        i++;
                        var o = new JObj();
                        Space();
                        if (Now == '}') { i++; return o; }
                        while (true)
                        {
                            Space();
                            if (Now != '"') throw new JsonException("a key is missing");
                            var k = Text();
                            Space();
                            if (Now != ':') throw new JsonException("a colon is missing");
                            i++;
                            o[k] = Value(depth + 1);
                            Space();
                            if (Now == ',') { i++; continue; }
                            if (Now == '}') { i++; return o; }
                            throw new JsonException("an object is not closed");
                        }
                    }
                case '[':
                    {
                        i++;
                        var a = new JArr();
                        Space();
                        if (Now == ']') { i++; return a; }
                        while (true)
                        {
                            a.Add(Value(depth + 1));
                            Space();
                            if (Now == ',') { i++; continue; }
                            if (Now == ']') { i++; return a; }
                            throw new JsonException("a list is not closed");
                        }
                    }
                case '"': return Text();
                case 't': Word("true"); return true;
                case 'f': Word("false"); return false;
                case 'n': Word("null"); return null;
                default: return Number();
            }
        }

        void Word(string w)
        {
            if (string.CompareOrdinal(s, i, w, 0, w.Length) != 0) throw new JsonException("an unknown word");
            i += w.Length;
        }

        object Number()
        {
            int from = i;
            if (Now == '-') i++;
            if (Now == '0') i++;
            else if (Now is >= '1' and <= '9') { while (char.IsAsciiDigit(Now)) i++; }
            else throw new JsonException("an unknown value");
            bool real = false;
            if (Now == '.' && i + 1 < s.Length && char.IsAsciiDigit(s[i + 1])) { real = true; i++; while (char.IsAsciiDigit(Now)) i++; }
            if (Now is 'e' or 'E')
            {
                int j = i + 1;
                if (j < s.Length && s[j] is '+' or '-') j++;
                if (j < s.Length && char.IsAsciiDigit(s[j])) { real = true; i = j; while (char.IsAsciiDigit(Now)) i++; }
            }
            var t = s.AsSpan(from, i - from);
            if (real) return double.Parse(t, NumberStyles.Float, CultureInfo.InvariantCulture);
            if (long.TryParse(t, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out var n)) return n;
            if (t.Length > 4300) throw new JsonException("a number is too long");
            return BigInteger.Parse(t, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture);
        }

        string Text()
        {
            i++;
            int from = i;
            while (i < s.Length && s[i] != '"' && s[i] != '\\' && s[i] >= ' ') i++;
            if (Now == '"' && i < s.Length) return s[from..i++];
            var b = new StringBuilder().Append(s, from, i - from);
            while (true)
            {
                if (End) throw new JsonException("a text is not closed");
                char c = s[i++];
                if (c == '"') return b.ToString();
                if (c < ' ') throw new JsonException("a control character in a text");
                if (c != '\\') { b.Append(c); continue; }
                if (End) throw new JsonException("a text is not closed");
                c = s[i++];
                switch (c)
                {
                    case '"' or '\\' or '/': b.Append(c); break;
                    case 'b': b.Append('\b'); break;
                    case 'f': b.Append('\f'); break;
                    case 'n': b.Append('\n'); break;
                    case 'r': b.Append('\r'); break;
                    case 't': b.Append('\t'); break;
                    case 'u':
                        if (i + 4 > s.Length || !IsHex(s.AsSpan(i, 4))) throw new JsonException("a wrong \\u in a text");
                        b.Append((char)ushort.Parse(s.AsSpan(i, 4), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture));
                        i += 4;
                        break;
                    default: throw new JsonException("a wrong \\ in a text");
                }
            }
        }

        static bool IsHex(ReadOnlySpan<char> t) { foreach (var c in t) if (!char.IsAsciiHexDigit(c)) return false; return true; }
    }

    // ---- writing --------------------------------------------------------------------------------------------------

    /// <param name="ascii">Everything outside plain ASCII as \uXXXX.</param>
    /// <param name="sorted">Keys in the order of their code points, at every level.</param>
    /// <param name="spaced">", " and ": " in place of "," and ":".</param>
    public static string Write(object? value, bool ascii = false, bool sorted = false, bool spaced = false)
    {
        var b = new StringBuilder();
        Put(b, value, ascii, sorted, spaced ? ", " : ",", spaced ? ": " : ":", 0);
        return b.ToString();
    }

    /// <summary>The UTF-8 bytes; a text with half a character is refused.</summary>
    public static byte[] Bytes(string text)
    {
        try { return Utf8.GetBytes(text); } catch (EncoderFallbackException) { throw new JsonException("half a character in a text"); }
    }

    static void Put(StringBuilder b, object? v, bool ascii, bool sorted, string comma, string colon, int depth)
    {
        if (depth > MaxDepth + 10) throw new JsonException("lists inside lists, too deep");
        switch (v)
        {
            case null: b.Append("null"); break;
            case bool t: b.Append(t ? "true" : "false"); break;
            case string s: Quote(b, s, ascii); break;
            case int n: b.Append(n.ToString(CultureInfo.InvariantCulture)); break;
            case long n: b.Append(n.ToString(CultureInfo.InvariantCulture)); break;
            case BigInteger n: b.Append(n.ToString(CultureInfo.InvariantCulture)); break;
            case double d:
                if (!double.IsFinite(d)) throw new JsonException("a number is not finite");
                b.Append(Repr(d));
                break;
            case JObj o:
                {
                    b.Append('{');
                    IEnumerable<KeyValuePair<string, object?>> pairs = sorted ? o.OrderBy(p => p.Key, CodePoints) : o;
                    bool first = true;
                    foreach (var (k, x) in pairs)
                    {
                        if (!first) b.Append(comma);
                        first = false;
                        Quote(b, k, ascii);
                        b.Append(colon);
                        Put(b, x, ascii, sorted, comma, colon, depth + 1);
                    }
                    b.Append('}');
                    break;
                }
            case System.Collections.IEnumerable a:
                {
                    b.Append('[');
                    bool first = true;
                    foreach (var x in a) { if (!first) b.Append(comma); first = false; Put(b, x, ascii, sorted, comma, colon, depth + 1); }
                    b.Append(']');
                    break;
                }
            default: throw new JsonException("not a JSON value: " + v.GetType().Name);
        }
    }

    static void Quote(StringBuilder b, string s, bool ascii)
    {
        b.Append('"');
        foreach (var c in s)
        {
            switch (c)
            {
                case '"': b.Append("\\\""); break;
                case '\\': b.Append("\\\\"); break;
                case '\n': b.Append("\\n"); break;
                case '\r': b.Append("\\r"); break;
                case '\t': b.Append("\\t"); break;
                case '\f': b.Append("\\f"); break;
                case '\b': b.Append("\\b"); break;
                default:
                    if (c < ' ' || (ascii && c > '~')) b.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture)); else b.Append(c);
                    break;
            }
        }
        b.Append('"');
    }

    /// <summary>The shortest text of a decimal number that reads back the same, in Python's form: 1.0, 0.0001, 1e-05, 1e+16.</summary>
    public static string Repr(double d)
    {
        if (double.IsNaN(d)) return "nan";
        if (double.IsInfinity(d)) return d > 0 ? "inf" : "-inf";
        if (d == 0) return double.IsNegative(d) ? "-0.0" : "0.0";
        var r = d.ToString("R", CultureInfo.InvariantCulture);                       // the shortest digits, in .NET's own form
        bool minus = r[0] == '-';
        if (minus) r = r[1..];
        int exp = 0, at = r.IndexOf('E');
        if (at >= 0) { exp = int.Parse(r.AsSpan(at + 1), NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture); r = r[..at]; }
        int dot = r.IndexOf('.');
        var digits = dot < 0 ? r : r.Remove(dot, 1);
        int point = (dot < 0 ? r.Length : dot) + exp;                               // where the decimal point falls in the digits
        int zeros = 0;
        while (zeros < digits.Length - 1 && digits[zeros] == '0') zeros++;
        digits = digits[zeros..].TrimEnd('0');
        point -= zeros;
        if (digits.Length == 0) digits = "0";
        string t;
        int ten = point - 1;
        if (ten is < -4 or >= 16)
            t = digits[..1] + (digits.Length > 1 ? "." + digits[1..] : "") + "e" + (ten < 0 ? "-" : "+") + Math.Abs(ten).ToString("00", CultureInfo.InvariantCulture);
        else if (point <= 0) t = "0." + new string('0', -point) + digits;
        else if (point >= digits.Length) t = digits + new string('0', point - digits.Length) + ".0";
        else t = digits[..point] + "." + digits[point..];
        return minus ? "-" + t : t;
    }

    /// <summary>The order of Python: by code point, not by UTF-16 unit.</summary>
    public static readonly IComparer<string> CodePoints = Comparer<string>.Create((a, b) =>
    {
        int n = Math.Min(a.Length, b.Length);
        for (int i = 0; i < n; i++)
        {
            int x = a[i], y = b[i];
            if (x == y) continue;
            if (x >= 0xD800 && y >= 0xD800) { x = x >= 0xE000 ? x - 0x800 : x + 0x2000; y = y >= 0xE000 ? y - 0x800 : y + 0x2000; }
            return x - y;
        }
        return a.Length - b.Length;
    });

    public static string Sha256(ReadOnlySpan<byte> data) => Convert.ToHexString(SHA256.HashData(data));
}
