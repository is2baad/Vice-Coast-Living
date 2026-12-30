// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>Copies that are checked, and files that are never left half written.</summary>
public static partial class Files
{
    public static string Hash(string path)
    {
        using var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 16, FileOptions.SequentialScan);
        return Convert.ToHexString(SHA256.HashData(f));
    }

    /// <summary>For the tests: called with the name of each file that is about to take its place.</summary>
    internal static Action<string>? BeforeMove { get; set; }

    /// <summary>Copies beside, compares with the hash that is expected, then puts the copy in its place.</summary>
    public static void CopyChecked(string from, string to, string hash)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(to)!);
        var part = to + ".vcl-new";
        if (File.Exists(part)) File.SetAttributes(part, FileAttributes.Normal);
        try
        {
            File.Copy(from, part, true);
            File.SetAttributes(part, FileAttributes.Normal);
            using (var f = new FileStream(part, FileMode.Open, FileAccess.ReadWrite, FileShare.Read)) f.Flush(true);
            if (Hash(part) != hash) throw new IOException($"the copy of {Path.GetFileName(to)} is not the same as the original (is the disk full?)");
            BeforeMove?.Invoke(to);
            MoveOver(part, to);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Forget(part); throw; }
    }

    static void Forget(string part) { try { File.Delete(part); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } }

    public static void MoveOver(string from, string to)
    {
        FileAttributes? was = File.Exists(to) ? File.GetAttributes(to) : null;
        if (was is not null) File.SetAttributes(to, FileAttributes.Normal);
        try { File.Move(from, to, true); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            if (was is { } a) try { File.SetAttributes(to, a); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
            throw;
        }
    }

    /// <summary>Writes a whole file: the old one stays until the new one is complete on the disk.</summary>
    public static void WriteWhole(string path, ReadOnlySpan<byte> bytes)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var part = path + ".vcl-new";
        if (File.Exists(part)) File.SetAttributes(part, FileAttributes.Normal);
        try
        {
            using (var f = new FileStream(part, FileMode.Create, FileAccess.Write, FileShare.None)) { f.Write(bytes); f.Flush(true); }
            MoveOver(part, path);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { Forget(part); throw; }
    }
    public static void WriteWhole(string path, JObj value) => WriteWhole(path, Json.Bytes(Json.Write(value)));

    /// <summary>Deletes a file, read-only or not. Nothing when it is not there.</summary>
    public static void Remove(string path)
    {
        if (!File.Exists(path)) return;
        File.SetAttributes(path, FileAttributes.Normal);
        File.Delete(path);
    }

    /// <summary>A name that nothing has yet: "name", "name-2"...</summary>
    public static string FreeName(string folder, string name)
    {
        var free = name;
        for (int i = 2; Path.Exists(Path.Combine(folder, free)) || Path.Exists(Path.Combine(folder, free + ".part")); i++) free = $"{name}-{i}";
        return free;
    }

    // ---- what a player reads when Windows refuses -------------------------------------------------------------------------
    [GeneratedRegex(@"'(.+)'", RegexOptions.Singleline)] private static partial Regex Quoted();
    [GeneratedRegex(@"\A[^\\/:]+\.(luau|json|ini|dll|asi|exe|wav|png|txt|zip|tmp|log|html|js|css|sha256)\z", RegexOptions.IgnoreCase)] private static partial Regex Named();

    /// <summary>
    /// Why something was refused, in one plain sentence. The text of Windows itself is never shown: it is in the language of the
    /// computer, and it holds whole paths, often with the name of the player. Only the name of a file that VCL knows is kept.
    /// </summary>
    public static string Why(Exception e)
    {
        var said = e is FileNotFoundException { FileName: { Length: > 0 } f } ? f : Quoted().Match(e.Message) is { Success: true } m ? m.Groups[1].Value : "";
        var name = Path.GetFileName(said.EndsWith(".vcl-new", StringComparison.OrdinalIgnoreCase) ? said[..^8] : said);
        if (!Named().IsMatch(name)) name = "";
        string It(string usual) => name.Length > 0 ? name : usual;
        int code = (e.HResult & 0xFFFF0000) == 0x80070000 ? e.HResult & 0xFFFF : 0;
        return e switch
        {
            InstallException => e.Message,
            PathTooLongException => "The name of a folder or of a file is too long for Windows.",
            UnauthorizedAccessException => $"Windows refuses access to {It("a file or a folder")}: another program may be using it, or it is protected.",
            FileNotFoundException or DirectoryNotFoundException => $"{(name.Length > 0 ? name : "A file or a folder")} is not there any more.",
            InvalidDataException or NotSupportedException => "The file is damaged, or is not of the right kind.",
            ArgumentException => "This is not a name that Windows accepts.",
            IOException when code == 0 => Sentence(e.Message),                                                  // our own words
            _ => code switch
            {
                5 => $"Windows refuses access to {It("a file or a folder")}: another program may be using it, or it is protected.",
                32 or 33 => $"Another program is using {It("a file that VCL needs")}.",
                39 or 112 => "The disk is full: free some space first.",
                19 => "The disk is protected against writing.",
                206 => "The name of a folder or of a file is too long for Windows.",
                15 or 21 or 53 or 55 or 59 or 64 or 67 or 1006 or 1167 => "The disk does not answer. Is it still connected?",
                23 or 1117 or 1392 => "Windows could not read or write on the disk: it may be damaged.",
                > 0 => $"Windows refused (error {code}).",
                _ => "Windows refused.",
            },
        };
    }
    static string Sentence(string s)
    {
        if (s.Length == 0 || s.Contains(":\\") || s.Contains(@"\\")) return "Windows refused.";
        var first = s.Split(' ')[0];
        return (first.IndexOfAny(['.', '\\', '/']) < 0 ? char.ToUpperInvariant(s[0]) : s[0]) + s[1..] + (s[^1] is '.' or '!' or '?' ? "" : ".");
    }

    public static string Size(long bytes) => bytes < 1024 ? $"{bytes} bytes" : bytes < 1 << 20 ? FormattableString.Invariant($"{bytes / 1024.0:0.#} KB") : FormattableString.Invariant($"{bytes / 1048576.0:0.#} MB");
}
