// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Runtime.InteropServices;
using System.Text;

namespace Vcl.Core;

/// <summary>A program that runs: its name ("game.exe"), and its full path, empty when Windows does not tell it.</summary>
public readonly record struct RunningProgram(string Name, string Path);

/// <summary>What is known of the game: a write is only made when it is known to be closed, never on a guess.</summary>
public enum GameRun { Closed, Running, Unknown }

/// <summary>What Windows says about programs and paths. Nothing here changes anything, and no program is ever stopped.</summary>
public static class Programs
{
    /// <summary>Every running program. Throws when the list cannot be read.</summary>
    public static IReadOnlyList<RunningProgram> List()
    {
        var snapshot = CreateToolhelp32Snapshot(2, 0);
        if (snapshot == IntPtr.Zero || snapshot == new IntPtr(-1)) throw new IOException("no list of programs");
        var found = new List<RunningProgram>();
        try
        {
            var e = new ProcessEntry { Size = (uint)Marshal.SizeOf<ProcessEntry>() };
            var text = new StringBuilder(32768);
            for (bool more = Process32FirstW(snapshot, ref e); more; more = Process32NextW(snapshot, ref e))
            {
                var path = "";
                var h = OpenProcess(0x1000, false, e.Id);                       // limited information only
                if (h != IntPtr.Zero)
                {
                    uint n = (uint)text.Capacity;
                    text.Clear();
                    if (QueryFullProcessImageNameW(h, 0, text, ref n)) path = text.ToString();
                    CloseHandle(h);
                }
                found.Add(new RunningProgram(e.Name, path));
            }
        }
        finally { CloseHandle(snapshot); }
        if (found.Count == 0) throw new IOException("an empty list of programs");
        return found;
    }

    /// <summary>
    /// Whether the game that reads this exchange file (game\scripts\.data\vcl.json) runs. The game is any program started from
    /// that folder: no program name is assumed. A program Windows says nothing about counts when the folder has one of its name.
    /// A file that is not in such a place is a copy: no game reads it.
    /// </summary>
    public static GameRun OfStorage(string? storage, Func<IReadOnlyList<RunningProgram>>? listing = null)
    {
        if (string.IsNullOrEmpty(storage)) return GameRun.Closed;
        var data = Path.GetDirectoryName(Path.GetFullPath(storage)) ?? "";
        var scripts = Path.GetDirectoryName(data) ?? "";
        if (!Path.GetFileName(data).Equals(".data", StringComparison.OrdinalIgnoreCase)
            || !Path.GetFileName(scripts).Equals("scripts", StringComparison.OrdinalIgnoreCase)) return GameRun.Closed;
        return OfFolder(Path.GetDirectoryName(scripts) ?? "", listing);
    }

    public static GameRun OfFolder(string game, Func<IReadOnlyList<RunningProgram>>? listing = null)
    {
        try
        {
            var own = Directory.EnumerateFiles(game).Select(f => Path.GetFileName(f).ToLowerInvariant())
                .Where(f => f.EndsWith(".exe", StringComparison.Ordinal)).ToHashSet(StringComparer.Ordinal);
            if (own.Count == 0) return GameRun.Unknown;                         // VISE lives beside the program that starts the game
            var roots = new[] { Folder(game), Folder(RealPath(game)) };
            foreach (var p in (listing ?? List)())
            {
                if (p.Path.Length > 0)
                {
                    if (roots.Any(r => p.Path.StartsWith(r, StringComparison.OrdinalIgnoreCase) || RealPath(p.Path).StartsWith(r, StringComparison.OrdinalIgnoreCase)))
                        return GameRun.Running;
                }
                else if (own.Contains(p.Name.ToLowerInvariant())) return GameRun.Running;
            }
            return GameRun.Closed;
        }
        catch (Exception) { return GameRun.Unknown; }
    }

    static string Folder(string path) => path.TrimEnd('\\', '/') + "\\";

    /// <summary>The path Windows really uses: links and other drive letters followed, for the part that exists.</summary>
    public static string RealPath(string path)
    {
        path = Path.GetFullPath(path);
        var rest = "";
        for (var now = path; ;)
        {
            var h = CreateFileW(now, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero);
            if (h != new IntPtr(-1))
            {
                try
                {
                    var b = new StringBuilder(32768);
                    uint n = GetFinalPathNameByHandleW(h, b, (uint)b.Capacity, 0);
                    if (n == 0 || n >= b.Capacity) return path;
                    var real = b.ToString();
                    if (real.StartsWith(@"\\?\UNC\", StringComparison.Ordinal)) real = @"\\" + real[8..];
                    else if (real.StartsWith(@"\\?\", StringComparison.Ordinal)) real = real[4..];
                    return rest.Length == 0 ? real : Path.Combine(real, rest);
                }
                finally { CloseHandle(h); }
            }
            var up = Path.GetDirectoryName(now);
            if (string.IsNullOrEmpty(up)) return path;
            rest = Path.Combine(Path.GetFileName(now), rest);
            now = up;
        }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct ProcessEntry
    {
        public uint Size, Usage, Id;
        public UIntPtr Heap;
        public uint Module, Threads, Parent;
        public int Priority;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
    }
    [DllImport("kernel32", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint id);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] [return: MarshalAs(UnmanagedType.Bool)] static extern bool Process32FirstW(IntPtr snapshot, ref ProcessEntry e);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] [return: MarshalAs(UnmanagedType.Bool)] static extern bool Process32NextW(IntPtr snapshot, ref ProcessEntry e);
    [DllImport("kernel32", SetLastError = true)] static extern IntPtr OpenProcess(uint access, [MarshalAs(UnmanagedType.Bool)] bool inherit, uint id);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] [return: MarshalAs(UnmanagedType.Bool)] static extern bool QueryFullProcessImageNameW(IntPtr process, uint flags, StringBuilder text, ref uint size);
    [DllImport("kernel32", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr security, uint mode, uint flags, IntPtr template);
    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] static extern uint GetFinalPathNameByHandleW(IntPtr file, StringBuilder path, uint size, uint flags);
}
