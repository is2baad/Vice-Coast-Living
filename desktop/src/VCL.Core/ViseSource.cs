// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.IO.Compression;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>One official archive of VISE: its name, its size and its SHA-256 as its author published them, and how it was tried with VCL.</summary>
/// <param name="Placed">What its files weigh in the game folder.</param>
public sealed record KnownVise(string Version, string Tag, string File, long Size, string Sha256, long Placed, string Tried)
{
    public string Address => $"{ViseSource.Pages}releases/download/{Tag}/{File}";
    /// <summary>The folder at the top of the archive.</summary>
    public string Top => Path.GetFileNameWithoutExtension(File) + "/";
}

/// <summary>What VISE puts in a game folder: "plugins/vise-luau.asi" -> the checked file on this disk, and its SHA-256.</summary>
public sealed record ViseBundle(string Version, IReadOnlyDictionary<string, (string Path, string Hash)> Files);

/// <summary>
/// The official releases of VISE, by letilav0. VCL holds no file of it: the archive comes from the page of its author, on a click, and
/// is used only when it is one of the versions below, byte for byte. Nothing of it is ever run here: its files are only copied.
/// </summary>
public sealed partial class ViseSource(IReadOnlyList<KnownVise>? known = null, HttpMessageHandler? network = null)
{
    public const string Pages = "https://github.com/letilav0/VISE/", Latest = "https://api.github.com/repos/letilav0/VISE/releases/latest";

    /// <summary>The versions VCL was played with, newest first. Size and SHA-256: read on the release of its author on 29 December 2026.</summary>
    public static readonly IReadOnlyList<KnownVise> Table =
    [
        new("1.2.0", "v1.2.0", "VISE-Runner-Bundle-1.2.0-windows-x64.zip", 19201880, "52838D2A19B1D103F64C2664189B682C08FFA82B38C23D4B4D8AA0F9E6D97EE6", 23925132, "The author of VCL played with it on one computer, over about ten sessions."),
    ];
    readonly IReadOnlyList<KnownVise> table = known ?? Table;
    /// <summary>The version that is offered.</summary>
    public KnownVise Offer => table[0];

    /// <summary>The number of the newest official release. Asked only when the player clicks.</summary>
    public async Task<string> Newest(CancellationToken stop = default)
    {
        try
        {
            using var http = network is null ? new HttpClient() : new HttpClient(network, false);
            http.Timeout = TimeSpan.FromSeconds(15);
            http.MaxResponseContentBufferSize = 4 << 20;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("VCL-Desktop");
            http.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");
            using var r = await http.GetAsync(Latest, stop);
            if (!r.IsSuccessStatusCode) throw new InstallException($"GitHub did not answer as expected ({(int)r.StatusCode}). Try again later.");
            return Json.Parse(await r.Content.ReadAsByteArrayAsync(stop)) is JObj o && o.Get("tag_name") is string tag && Updates.IsVersion(tag) ? tag.TrimStart('v') : throw new InstallException("The answer of GitHub could not be read.");
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { throw new InstallException("GitHub could not be reached. Check your connection."); }
        catch (JsonException) { throw new InstallException("The answer of GitHub could not be read."); }
    }

    /// <summary>The archive, checked against the table above. Any other content is deleted.</summary>
    public Task<string> Download(string folder, IProgress<(long Done, long All)>? progress = null, CancellationToken stop = default) =>
        Updates.Fetch(network, Offer.Address, Offer.File, Offer.Size, Offer.Sha256, folder, "download", "the one VCL was tried with", progress, stop);

    // ---- the archive --------------------------------------------------------------------------------------------------------
    const string Name = @"[A-Za-z0-9_-][A-Za-z0-9_.-]*";
    [GeneratedRegex(@"\A(xinput1_4\.dll|vise_core\.dll|ViceHook\.dll|vise-bundle\.json|vise\.ini|profiles/" + Name + @"\.json|plugins/(\.disabled/)?" + Name + @"\.asi|plugins/locales/(README\.txt|" + Name + @"\.json)|scripts/(lib|examples)/(" + Name + "/)*" + Name + @"\.(luau|png|wav)|tools/" + Name + @"\.(py|ps1|sh|json)|mods/(stream/)?README\.txt)\z")]
    private static partial Regex Part();
    [GeneratedRegex(@"\A(README\.md|Install-VISE\.(cmd|sh)|mods/textures/README\.txt|(docs|licenses|sdk|optional)/(" + Name + "/)*" + Name + @")\z")] private static partial Regex Beside();
    [GeneratedRegex(@"\A([0-9a-fA-F]{64})  (.+)\z")] private static partial Regex SumLine();
    const long MostUnpacked = 200L << 20;
    public const string Sums = "SHA256SUMS.txt";

    /// <summary>Only names of this kind may ever be written or removed in a game folder, whatever an archive or a damaged record says. Never a file of VCL.</summary>
    public static bool IsPart(string name) => Part().IsMatch(name) && !name.Contains("..", StringComparison.Ordinal) && !name.StartsWith("scripts/lib/vcl_", StringComparison.OrdinalIgnoreCase);

    static Dictionary<string, string> ReadSums(string text)
    {
        var list = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var l in text.Split('\n')) if (SumLine().Match(l.TrimEnd('\r')) is { Success: true } m) list[m.Groups[2].Value] = m.Groups[1].Value.ToUpperInvariant();
        return list;
    }

    /// <summary>
    /// Opens the archive in a folder of VCL Desktop. Every entry must be one that a release of VISE has, at its place, and must be the
    /// one its own list of SHA-256 describes. One surprise, and nothing is kept.
    /// </summary>
    public ViseBundle Unpack(string archive, string folder)
    {
        static InstallException Odd(string why) => new($"The archive of VISE is not as it should be ({why}). It is not used, and nothing was changed.");
        if (new FileInfo(archive) is not { Exists: true } a || a.Length != Offer.Size || Files.Hash(archive) != Offer.Sha256) throw Odd("it is not the file that was published");
        var root = Path.Combine(folder, "VISE-" + Offer.Version);
        try
        {
            if (Directory.Exists(root)) Directory.Delete(root, true);
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var parts = new Dictionary<string, (string, string)>(StringComparer.OrdinalIgnoreCase);
            using (var zip = ZipFile.OpenRead(archive))
            {
                if (zip.Entries.Count > 2000 || zip.Entries.Sum(e => e.Length) > MostUnpacked) throw Odd("it is too big");
                var sums = zip.GetEntry(Offer.Top + Sums) is { Length: < 1 << 20 } s ? ReadSums(new StreamReader(s.Open(), Encoding.UTF8).ReadToEnd()) : throw Odd("its list of files is missing");
                foreach (var e in zip.Entries)
                {
                    if (!e.FullName.StartsWith(Offer.Top, StringComparison.Ordinal)) throw Odd("unexpected name: " + e.FullName);
                    var name = e.FullName[Offer.Top.Length..];
                    if (name == Sums) continue;
                    if (e.FullName.EndsWith('/') && e.Length == 0 && !name.Contains("..", StringComparison.Ordinal)) continue;                  // a folder: made when a file needs it
                    bool part = IsPart(name);
                    if (!part && (!Beside().IsMatch(name) || name.Contains("..", StringComparison.Ordinal))) throw Odd("unexpected file: " + name);
                    if (!seen.Add(name)) throw Odd("twice the same file: " + name);
                    if (!sums.TryGetValue(name, out var want)) throw Odd("not in its list: " + name);
                    using var bytes = new MemoryStream();
                    using (var from = e.Open()) from.CopyTo(bytes);
                    if (Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(bytes.GetBuffer().AsSpan(0, (int)bytes.Length))) != want) throw Odd("damaged: " + name);
                    if (!part) continue;
                    var to = Path.Combine(root, name.Replace('/', '\\'));
                    Directory.CreateDirectory(Path.GetDirectoryName(to)!);
                    using (var f = new FileStream(to, FileMode.CreateNew)) { bytes.Position = 0; bytes.CopyTo(f); }
                    parts[name] = (to, want);
                }
                if (sums.Keys.FirstOrDefault(n => n != Sums && !seen.Contains(n)) is { } lost) throw Odd("missing: " + lost);
            }
            foreach (var must in new[] { Launchers.Door, "vise_core.dll", "vise-bundle.json", "vise.ini", "plugins/vise-luau.asi", "scripts/lib/ui_kit.luau" }) if (!parts.ContainsKey(must)) throw Odd("missing: " + must);
            if (GameFolder.ReadObject(parts["vise-bundle.json"].Item1)?.Get("version") as string != Offer.Version) throw Odd("it holds another version");
            return new ViseBundle(Offer.Version, parts);
        }
        catch (Exception e) when (e is InvalidDataException or IOException or UnauthorizedAccessException or NotSupportedException) { throw new InstallException("The archive of VISE could not be opened: " + Files.Why(e) + " Nothing was changed."); }
    }

    /// <summary>The list of SHA-256 that a VISE copied by hand leaves in the game folder. It counts only when it speaks of the VISE that is there.</summary>
    public static Dictionary<string, string> SumsOf(string game)
    {
        try
        {
            var list = Path.Combine(game, Sums);
            if (File.Exists(list) && new FileInfo(list).Length < 1 << 20 && ReadSums(File.ReadAllText(list)) is var sums && sums.TryGetValue("vise_core.dll", out var core)
                && File.Exists(Path.Combine(game, "vise_core.dll")) && Files.Hash(Path.Combine(game, "vise_core.dll")) == core) return sums;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return new(StringComparer.OrdinalIgnoreCase);
    }
}
