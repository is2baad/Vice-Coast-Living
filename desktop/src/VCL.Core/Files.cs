// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Security.Cryptography;

namespace Vcl.Core;

/// <summary>Copies that are checked, and files that are never left half written.</summary>
public static class Files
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
        File.Copy(from, part, true);
        File.SetAttributes(part, FileAttributes.Normal);
        using (var f = new FileStream(part, FileMode.Open, FileAccess.ReadWrite, FileShare.Read)) f.Flush(true);
        if (Hash(part) != hash) { File.Delete(part); throw new IOException($"the copy of {Path.GetFileName(to)} is not the same as the original (is the disk full?)"); }
        BeforeMove?.Invoke(to);
        MoveOver(part, to);
    }

    public static void MoveOver(string from, string to)
    {
        if (File.Exists(to)) File.SetAttributes(to, FileAttributes.Normal);
        File.Move(from, to, true);
    }

    /// <summary>Writes a whole file: the old one stays until the new one is complete on the disk.</summary>
    public static void WriteWhole(string path, ReadOnlySpan<byte> bytes)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        var part = path + ".vcl-new";
        using (var f = new FileStream(part, FileMode.Create, FileAccess.Write, FileShare.None)) { f.Write(bytes); f.Flush(true); }
        MoveOver(part, path);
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

    public static string Size(long bytes) => bytes < 1024 ? $"{bytes} bytes" : bytes < 1 << 20 ? FormattableString.Invariant($"{bytes / 1024.0:0.#} KB") : FormattableString.Invariant($"{bytes / 1048576.0:0.#} MB");
}
