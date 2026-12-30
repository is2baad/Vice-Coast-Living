// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>What VISE lets each script use, in MB. Ours: VCL Desktop wrote it and can take it out again.</summary>
public sealed record MemoryCheck(string File, long Bytes, bool Ours, string? Cannot);

/// <summary>
/// One setting of VISE, on a click: "max_memory_bytes" in vise.ini, how much memory one script may use. It is written at the end of the
/// file, under a line that says who did it, and every other byte stays: taking those lines out gives the former file back exactly.
/// VISE reads the last value it finds, in [vise], in [luau] or before any section, and accepts 8 to 32 MB.
/// </summary>
public sealed partial class ViseMemory(string game, Action<string>? log = null, Func<IReadOnlyList<RunningProgram>>? programs = null)
{
    public const long Usual = 16L << 20, Least = 8L << 20, Most = 32L << 20;
    public const string Key = "max_memory_bytes", Copy = "vise.ini.before-vcl-memory";
    const int Cap = 256 << 10;                    // VISE reads no larger file
    const string Mark = "# Written by VCL Desktop: more memory for each script. Without these three lines, vise.ini is as it was.";

    // One byte, one letter: whatever the file holds comes back as it was.
    static readonly Encoding Bytes = Encoding.Latin1;

    [GeneratedRegex(@"(?:\A|\r?\n)\[vise\]\r?\n# Written by VCL Desktop: more memory for each script\.[^\r\n]*\r?\nmax_memory_bytes = 33554432(?:\r?\n|\z)")] private static partial Regex Block();

    /// <summary>The file VISE reads: the one beside the program, else the one in the folder of the scripts.</summary>
    string Ini
    {
        get
        {
            var beside = Path.Combine(game, "vise.ini"); var inside = Path.Combine(GameFolder.Scripts(game), "vise.ini");
            return File.Exists(beside) || !File.Exists(inside) ? beside : inside;
        }
    }

    /// <summary>The value VISE would use, read the way VISE reads it.</summary>
    internal static long Read(string text)
    {
        if (text.StartsWith("\u00EF\u00BB\u00BF", StringComparison.Ordinal)) text = text[3..];
        char[] blank = [' ', '\t', '\r'];
        long value = Usual;
        bool here = true;
        foreach (var raw in text.Split('\n'))
        {
            int cut = raw.IndexOfAny(['#', ';']);
            var line = (cut < 0 ? raw : raw[..cut]).Trim(blank);
            if (line.Length == 0) continue;
            if (line[0] == '[') { here = line[^1] == ']' && line.Length > 1 && line[1..^1].Trim(blank).ToLowerInvariant() is "vise" or "luau"; continue; }
            int eq = line.IndexOf('=');
            if (!here || eq < 0 || line[..eq].Trim(blank).ToLowerInvariant() != Key) continue;
            var said = line[(eq + 1)..].Trim(blank);
            if (said.Length > 0 && said.All(char.IsAsciiDigit)) value = long.TryParse(said, out var n) ? Math.Clamp(n, Least, Most) : Most;
        }
        return value;
    }

    public MemoryCheck Check()
    {
        var file = Ini;
        try
        {
            if (!File.Exists(file)) return new(file, Usual, false, null);
            if (new FileInfo(file).Length > Cap - 1024) return new(file, Usual, false, "vise.ini is too large to be changed from here. Take out what you do not need in it, then try again.");
            var text = Text(file);
            // Written in two bytes a letter: VISE itself cannot read it.
            if (text.Contains('\0')) return new(file, Usual, false, "vise.ini is not a plain text file, so VISE cannot read it. Save it again as UTF-8.");
            return new(file, Read(text), Block().IsMatch(text), null);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return new(file, Usual, false, "vise.ini could not be read: " + Files.Why(e) + " Close the programs that use it, then try again."); }
    }

    static string Text(string file)
    {
        using var f = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        using var m = new MemoryStream();
        f.CopyTo(m);
        return Bytes.GetString(m.ToArray());
    }

    void Refuse(MemoryCheck c)
    {
        string? busy;
        try { busy = GameFolder.FindRunning(game, programs); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("VCL could not check whether the game is running. Nothing was changed: try again."); }
        if (busy is not null) throw new InstallException($"Close the game and its launcher first ({Path.GetFileNameWithoutExtension(busy)} is running). Nothing was changed.");
        if (File.Exists(Path.Combine(game, ViseInstaller.Journal))) throw new InstallException("A change of VISE was stopped half way. Finish it first. Nothing was changed.");
        if (c.Cannot is not null) throw new InstallException(c.Cannot + " Nothing was changed.");
    }

    static void Write(string file, string text)
    {
        try
        {
            // read-only or hidden: the player's choice, and VISE reads it all the same
            var was = File.Exists(file) ? File.GetAttributes(file) & (FileAttributes.ReadOnly | FileAttributes.Hidden) : 0;
            Files.WriteWhole(file, Bytes.GetBytes(text));
            if (was != 0) File.SetAttributes(file, File.GetAttributes(file) | was);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException($"vise.ini could not be written: {Files.Why(e)}\nPut that right, then try again. Nothing was changed."); }
    }

    /// <summary>What Give makes of a file.</summary>
    static string With(string text)
    {
        var end = text.Contains("\r\n") ? "\r\n" : "\n";
        return text + (text.Length > 0 ? end : "") + "[vise]" + end + Mark + end + Key + " = " + Most + end;
    }

    /// <summary>32 MB for each script. Nothing is written when it is so already.</summary>
    public MemoryCheck Give()
    {
        var c = Check();
        Refuse(c);
        if (!GameFolder.HasVise(game)) throw new InstallException("VISE is not in this folder. Install it first. Nothing was changed.");
        if (c.Bytes >= Most) return c;
        bool there = File.Exists(c.File);
        var text = there ? Text(c.File) : "";
        var copy = Path.Combine(game, Copy);
        bool former = File.Exists(copy);
        if (there)
            try { Files.CopyChecked(c.File, copy, Files.Hash(c.File)); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException($"vise.ini could not be copied first: {Files.Why(e)}\nPut that right, then try again. Nothing was changed."); }
        else if (former && new FileInfo(copy).Length == 0) Files.Remove(copy);              // of an empty file that is gone since: none has to come back
        try { Write(c.File, With(text)); }
        catch (InstallException) when (there && !former)
        {
            try { Files.Remove(copy); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
            throw;
        }
        log?.Invoke("VISE: each script may use 32 MB");
        return Check();
    }

    /// <summary>Takes out what Give wrote, and nothing else: what the player changed since stays.</summary>
    public MemoryCheck TakeBack()
    {
        var c = Check();
        Refuse(c);
        if (!c.Ours) throw new InstallException("VCL Desktop did not write this setting, or somebody changed it since. It stays as it is.");
        var was = Text(c.File);
        // What somebody wrote below it stays on its own line, and in the section it was written in.
        var text = Block().Replace(was, m => was[(m.Index + m.Length)..] is { Length: > 0 } rest
            ? (m.Index > 0 && was[m.Index - 1] != '\n' ? "\n" : "") + (rest.TrimStart() is { Length: > 0 } next && next[0] != '[' ? "[vise]\n" : "") : "");
        try
        {
            // nobody wrote in it since: the copy made before says what it was to the last byte, even when that is an empty file
            var copy = Path.Combine(game, Copy);
            bool exact = File.Exists(copy) && With(Text(copy)) == was;
            if (exact) text = Text(copy);
            if (text.Length == 0 && !exact) Files.Remove(c.File); else Write(c.File, text);
            if (File.Exists(copy) && (File.Exists(c.File) ? Files.Hash(copy) == Files.Hash(c.File) : new FileInfo(copy).Length == 0)) Files.Remove(copy);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("vise.ini could not be written: " + Files.Why(e) + " Close the programs that use it, then try again."); }
        log?.Invoke("VISE: the memory of each script is as it was");
        return Check();
    }

    /// <summary>Did VISE stop a script for want of memory the last time the game ran?</summary>
    public static bool RanOut(string game)
    {
        try { return GameFolder.Lines(Path.Combine(game, "vise.log")).Any(l => l.Contains("Luau VM memory budget exceeded", StringComparison.OrdinalIgnoreCase)); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }
}
