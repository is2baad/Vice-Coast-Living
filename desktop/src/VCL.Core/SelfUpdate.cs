// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO.Compression;

namespace Vcl.Core;

/// <summary>What is started once the window is closed: the setup of the new version, or the new VCL.exe unpacked beside the data.</summary>
/// <param name="Game">The folder of the game when the mod there is brought to the new version too.</param>
public sealed record UpdatePlan(string Version, bool Setup, string File, string? Game);

/// <summary>
/// Puts a new version of this program in the place of the old one. An installed copy is replaced by VCL-Setup.exe. A copy from the
/// archive is replaced by the new VCL.exe, which runs from the folder of the data while the files change places: what was there is put
/// aside first, and comes back if anything fails.
/// </summary>
public static class SelfUpdate
{
    public const string SetupName = "VCL-Setup.exe", ArchiveName = "VCL-Desktop-Portable.zip", ListName = "files.sha256", Exe = "VCL.exe";
    const long MostUnpacked = 1L << 30;

    public static bool Installed(string program) => File.Exists(Path.Combine(program, "unins000.exe")) && !File.Exists(Path.Combine(program, "portable.txt"));

    /// <summary>Said before anything is downloaded.</summary>
    public static void NeedsToWrite(string program)
    {
        var probe = Path.Combine(program, ".vcl-write-" + Guid.NewGuid().ToString("N")[..8]);
        try { File.WriteAllBytes(probe, []); File.Delete(probe); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("VCL cannot write in its own folder, so it cannot be replaced there. Move the folder of VCL to a place of yours, such as Documents, and try again."); }
    }

    /// <summary>The names and the hashes of files.sha256. A name that leaves the folder is refused.</summary>
    public static Dictionary<string, string> ReadList(string folder)
    {
        var all = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var l in File.ReadLines(Path.Combine(folder, ListName)))
        {
            if (l.Length == 0) continue;
            if (l.Length < 67 || l[64] != ' ' || l[65] != ' ' || !l.AsSpan(0, 64).ToString().All(char.IsAsciiHexDigit) || !Inside(l[66..])) throw new InstallException("The list of the files of VCL is damaged.");
            all[l[66..]] = l[..64].ToUpperInvariant();
        }
        return all.ContainsKey(Exe) ? all : throw new InstallException("The list of the files of VCL is damaged.");
    }
    static bool Inside(string name) => name.Length > 0 && !name.Contains('\\') && !name.Contains(':') && !name.StartsWith('/') && name.Split('/').All(p => p.Length > 0 && p.Trim(' ', '.').Length > 0 && !p.EndsWith('.') && !p.EndsWith(' '));

    /// <summary>Unpacks the archive in a new folder, and compares every file with its own list. Returns the folder of the new VCL.exe.</summary>
    public static string Unpack(string archive, string to, string version)
    {
        const string top = "VCL/";
        var root = Path.Combine(to, "VCL");
        if (Directory.Exists(root)) Directory.Delete(root, true);
        try
        {
            using (var zip = ZipFile.OpenRead(archive))
            {
                if (zip.Entries.Sum(e => e.Length) > MostUnpacked) throw new InstallException("The archive of the new version is not as expected. Nothing was changed.");
                foreach (var e in zip.Entries)
                {
                    if (!e.FullName.StartsWith(top, StringComparison.Ordinal) || !Inside(e.FullName[top.Length..])) throw new InstallException("The archive of the new version is not as expected. Nothing was changed.");
                    var file = Path.Combine(root, e.FullName[top.Length..].Replace('/', '\\'));
                    Directory.CreateDirectory(Path.GetDirectoryName(file)!);
                    e.ExtractToFile(file, false);
                }
            }
            var list = ReadList(root);
            if (Wrong(root, list).Count > 0 || Directory.EnumerateFiles(root, "*", SearchOption.AllDirectories).Count() != list.Count + 1 + (File.Exists(Path.Combine(root, "portable.txt")) ? 1 : 0)) throw new InstallException("The new version is not complete. Nothing was changed.");
            if (File.ReadLines(Path.Combine(root, "payload", "mod", "VERSION")).First().Trim() != version) throw new InstallException("The archive holds another version than the one announced. Nothing was changed.");
            return root;
        }
        catch (Exception e) when (e is InvalidDataException or IOException or UnauthorizedAccessException or InvalidOperationException) { throw new InstallException("The new version could not be unpacked: " + Files.Why(e) + " Nothing was changed."); }
    }

    static List<string> Wrong(string folder, Dictionary<string, string> list) => [.. list.Where(x => Path.Combine(folder, x.Key) is var f && (!File.Exists(f) || Files.Hash(f) != x.Value)).Select(x => x.Key)];

    /// <summary>
    /// The files of "from" take the place of those of the version in "to". Only files that one of the two lists names are touched: what
    /// the player keeps in that folder, "Data" and "portable.txt" stay. VCL.exe leaves first and comes last.
    /// </summary>
    public static void Swap(string from, string to, string aside)
    {
        var fresh = ReadList(from);
        fresh[ListName] = Files.Hash(Path.Combine(from, ListName));
        if (Wrong(from, fresh).Count > 0) throw new InstallException("The new version is not complete. Nothing was changed.");
        Dictionary<string, string> old;
        try { old = ReadList(to); } catch (Exception e) when (e is IOException or InstallException) { old = []; }        // damaged: the names of the new version are enough
        if (Directory.Exists(aside)) Directory.Delete(aside, true);
        List<string> gone = [], came = [];
        string At(string root, string name) => Path.Combine(root, name.Replace('/', '\\'));
        try
        {
            foreach (var n in old.Keys.Concat(fresh.Keys).Append(ListName).Distinct(StringComparer.OrdinalIgnoreCase).OrderByDescending(n => n.Equals(Exe, StringComparison.OrdinalIgnoreCase)))
            {
                if (!File.Exists(At(to, n))) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(At(aside, n))!);
                File.Move(At(to, n), At(aside, n));
                gone.Add(n);
            }
            foreach (var (n, hash) in fresh.OrderBy(x => x.Key.Equals(Exe, StringComparison.OrdinalIgnoreCase)))
            {
                came.Add(n);
                Files.CopyChecked(At(from, n), At(to, n), hash);
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            var lost = 0;
            foreach (var n in came) try { Files.Remove(At(to, n)); Files.Remove(At(to, n) + ".vcl-new"); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { }
            foreach (var n in gone.OrderBy(n => n.Equals(Exe, StringComparison.OrdinalIgnoreCase))) try { Directory.CreateDirectory(Path.GetDirectoryName(At(to, n))!); File.Move(At(aside, n), At(to, n), true); } catch (Exception x) when (x is IOException or UnauthorizedAccessException) { lost++; }
            throw new InstallException(lost == 0 ? "The new version could not take its place: " + Files.Why(e) + " Your version was put back." : $"The new version could not take its place: {Files.Why(e)} {lost} files of your version are still in the folder \"Updates\\{Path.GetFileName(aside)}\" of the data of VCL Desktop. Unpack VCL-Desktop-Portable.zip again over the folder of VCL.", lost > 0);
        }
        // folders that only the old version had
        foreach (var d in old.Keys.Select(n => Path.GetDirectoryName(At(to, n))!).Distinct(StringComparer.OrdinalIgnoreCase).OrderByDescending(d => d.Length))
            for (var x = d; x.Length > to.Length && Directory.Exists(x) && !Directory.EnumerateFileSystemEntries(x).Any(); x = Path.GetDirectoryName(x)!) Directory.Delete(x);
    }

    /// <summary>Waits until nothing holds the program: its window has just closed.</summary>
    public static bool WaitFree(string program, TimeSpan patience)
    {
        var until = DateTime.UtcNow + patience;
        while (true)
        {
            try { using var f = new FileStream(Path.Combine(program, Exe), FileMode.Open, FileAccess.ReadWrite, FileShare.None); return true; }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { if (DateTime.UtcNow > until) return false; Thread.Sleep(150); }
        }
    }

    /// <summary>The mark Windows gives to what a browser downloads: SmartScreen and the antivirus look at this file as at any other download.</summary>
    public static void MarkAsDownloaded(string file)
    {
        try { File.WriteAllText(file + ":Zone.Identifier", "[ZoneTransfer]\r\nZoneId=3\r\nHostUrl=" + Updates.Pages + "releases\r\n"); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or NotSupportedException or ArgumentException) { }          // a disk that keeps no such mark
    }
}
