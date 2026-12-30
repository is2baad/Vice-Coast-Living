// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Net;
using System.Text.RegularExpressions;

namespace Vcl.Core;

public sealed record ReleaseFile(string Name, long Size, string? Sha256);
public sealed record Release(string Version, string Title, string Notes, bool Preview, string Date, string Page, IReadOnlyList<ReleaseFile> Files, string Tag = "");

/// <summary>
/// Looks at the public releases of VCL, when the player asks, and fetches one file of a release when the player presses "Update". The
/// file is kept only when its size and its SHA-256 are the ones GitHub published. Nothing is started here.
/// </summary>
public sealed partial class Updates(string? testFile = null, HttpMessageHandler? network = null, string? testFiles = null)
{
    public const string Address = "https://api.github.com/repos/is2baad/Vice-Coast-Living/releases?per_page=30", Pages = "https://github.com/is2baad/Vice-Coast-Living/";
    [GeneratedRegex(@"\Av?([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})(?:-([0-9A-Za-z.-]{1,40}))?(?:\+[0-9A-Za-z.-]*)?\z")] private static partial Regex VersionText();
    [GeneratedRegex(@"\Asha256:([0-9a-fA-F]{64})\z")] private static partial Regex Digest();

    /// <summary>The list comes from a file of this computer, for tests: the page says so in large letters.</summary>
    public bool Test => testFile is not null;

    public static bool IsVersion(string? text) => text is not null && VersionText().IsMatch(text);
    /// <summary>The order of semantic versions: 0.2.0-rc1 comes before 0.2.0.</summary>
    public static int Compare(string a, string b)
    {
        var (x, y) = (VersionText().Match(a), VersionText().Match(b));
        if (!x.Success || !y.Success) return x.Success.CompareTo(y.Success);
        for (int i = 1; i <= 3; i++) if (int.Parse(x.Groups[i].ValueSpan).CompareTo(int.Parse(y.Groups[i].ValueSpan)) is not 0 and var c) return c;
        string p = x.Groups[4].Value, q = y.Groups[4].Value;
        if (p.Length == 0 || q.Length == 0) return (p.Length == 0).CompareTo(q.Length == 0);
        string[] ps = p.Split('.'), qs = q.Split('.');
        for (int i = 0; i < Math.Min(ps.Length, qs.Length); i++)
        {
            bool n = long.TryParse(ps[i], out var u), m = long.TryParse(qs[i], out var v);
            int c = n && m ? u.CompareTo(v) : n != m ? (n ? -1 : 1) : string.CompareOrdinal(ps[i], qs[i]);
            if (c != 0) return Math.Sign(c);
        }
        return ps.Length.CompareTo(qs.Length);
    }

    public static List<Release> Read(ReadOnlySpan<byte> json)
    {
        if (Json.Parse(json.ToArray()) is not JArr all) throw new JsonException("not a list");
        var found = new List<Release>();
        foreach (var row in all)
        {
            if (row is not JObj r || r.Get("draft") is true || r.Get("tag_name") is not string tag || !IsVersion(tag)) continue;
            var files = new List<ReleaseFile>();
            foreach (var a in r.Get("assets") as JArr ?? [])
                if (a is JObj f && f.Get("name") is string name && f.Get("size") is long size)
                    files.Add(new(name, size, f.Get("digest") is string d && Digest().Match(d) is { Success: true } m ? m.Groups[1].Value.ToUpperInvariant() : null));
            var page = r.Get("html_url") as string ?? "";
            found.Add(new(tag.TrimStart('v'), r.Get("name") as string is { Length: > 0 } t ? t : tag, r.Get("body") as string ?? "", r.Get("prerelease") is true, (r.Get("published_at") as string ?? "").Split('T')[0],
                page.StartsWith(Pages, StringComparison.Ordinal) ? page : Pages + "releases", files, tag));
        }
        found.Sort((a, b) => Compare(b.Version, a.Version));
        return found;
    }

    /// <param name="keep">Gets the answer as it came, once it was read without fault. Never test data.</param>
    public async Task<List<Release>> Check(CancellationToken stop = default, Action<byte[]>? keep = null)
    {
        try
        {
            if (testFile is not null) return Read(await File.ReadAllBytesAsync(testFile, stop));
            using var http = network is null ? new HttpClient() : new HttpClient(network, false);
            http.Timeout = TimeSpan.FromSeconds(15);
            http.MaxResponseContentBufferSize = 4 << 20;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("VCL-Desktop");
            http.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");
            using var r = await http.GetAsync(Address, stop);
            if (r.StatusCode == HttpStatusCode.NotFound) return [];                                  // the project is not public yet
            if (r.StatusCode is HttpStatusCode.Forbidden or HttpStatusCode.TooManyRequests) throw new InstallException("GitHub asks to wait a little before the next check. Try again in an hour.");
            if (!r.IsSuccessStatusCode) throw new InstallException($"GitHub did not answer as expected ({(int)r.StatusCode}). Try again later.");
            var came = await r.Content.ReadAsByteArrayAsync(stop);
            var all = Read(came);
            keep?.Invoke(came);
            return all;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException) { throw new InstallException("GitHub could not be reached. Check your connection: VCL itself works without it."); }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { throw new InstallException("The list of the releases could not be read."); }
    }

    /// <summary>The largest file that is accepted: about five times what VCL weighs.</summary>
    public const long Most = 300L << 20;
    static readonly TimeSpan Silence = TimeSpan.FromSeconds(30);

    /// <summary>
    /// One file of a release, from the page of the project, into a folder of this program. The name on the disk is the final one only
    /// once the whole file was compared with the size and the SHA-256 of the list; anything else is deleted.
    /// </summary>
    public async Task<string> Download(Release release, string name, string folder, IProgress<(long Done, long All)>? progress = null, CancellationToken stop = default)
    {
        if (Test && testFiles is null) throw new InstallException("This list is test data: nothing can be downloaded from it.");
        var file = release.Files.FirstOrDefault(f => f.Name == name) ?? throw new InstallException($"VCL {release.Version} has no file {name}. Look at its page.");
        if (file.Sha256 is null || file.Size is <= 0 or > Most) throw new InstallException($"GitHub gives no fingerprint for {name}, so it cannot be checked. Download it from its page.");
        return await Fetch(network, $"{Pages}releases/download/{Uri.EscapeDataString(release.Tag)}/{Uri.EscapeDataString(name)}", name, file.Size, file.Sha256, folder, "update", "the one GitHub published", progress, stop, Test ? Path.Combine(testFiles!, name) : null);
    }

    /// <summary>One file from an address of GitHub, of which the size and the SHA-256 are known. Anything else than that file is deleted.</summary>
    /// <param name="local">For tests: a file of this computer, instead of the network.</param>
    internal static async Task<string> Fetch(HttpMessageHandler? network, string address, string name, long size, string sha256, string folder, string what, string expected, IProgress<(long Done, long All)>? progress, CancellationToken stop, string? local = null)
    {
        Directory.CreateDirectory(folder);
        string part = Path.Combine(folder, name + ".part"), done = Path.Combine(folder, name);
        Files.Remove(part); Files.Remove(done);
        try
        {
            using var http = network is null ? new HttpClient() : new HttpClient(network, false);
            http.Timeout = Silence;                                                                  // until the answer begins; then for each piece, below
            http.DefaultRequestHeaders.UserAgent.ParseAdd("VCL-Desktop");
            using var answer = local is not null ? null : await http.GetAsync(address, HttpCompletionOption.ResponseHeadersRead, stop);
            if (answer is { IsSuccessStatusCode: false }) throw new InstallException($"GitHub did not give the file ({(int)answer.StatusCode}). Try again later. Nothing was changed.");
            await using var from = answer is null ? File.OpenRead(local!) : await answer.Content.ReadAsStreamAsync(stop);
            long got = 0;
            await using (var to = new FileStream(part, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1 << 16, true))
            {
                var piece = new byte[1 << 16];
                using var quiet = CancellationTokenSource.CreateLinkedTokenSource(stop);
                while (true)
                {
                    quiet.CancelAfter(Silence);
                    int n = await from.ReadAsync(piece, quiet.Token);
                    if (n == 0) break;
                    if ((got += n) > size) break;                                               // never more than what was announced
                    await to.WriteAsync(piece.AsMemory(0, n), stop);
                    progress?.Report((got, size));
                }
                to.Flush(true);
            }
            if (got != size) throw new InstallException("The download is not complete. Check your connection and try again. Nothing was changed.");
            if (Files.Hash(part) != sha256) throw new InstallException($"The file that arrived is not {expected}. It was deleted, and nothing was changed.");
            File.Move(part, done);
            return done;
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested) { throw new InstallException($"The {what} was cancelled. Nothing was changed."); }
        catch (Exception e) when (e is HttpRequestException or OperationCanceledException) { throw new InstallException("The download stopped: GitHub could not be reached. Nothing was changed."); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { throw new InstallException("The download could not be written: " + Files.Why(e) + " Nothing was changed."); }
        finally { try { Files.Remove(part); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } }
    }

    /// <summary>A downloaded file against the list: the release it belongs to when it is exactly what was published.</summary>
    public static (Release? From, string Hash, bool Named) Verify(string file, IEnumerable<Release> releases)
    {
        var hash = Files.Hash(file);
        var all = releases.ToList();
        return (all.FirstOrDefault(r => r.Files.Any(f => f.Sha256 == hash)), hash, all.Any(r => r.Files.Any(f => f.Sha256 is not null && f.Name.Equals(Path.GetFileName(file), StringComparison.OrdinalIgnoreCase))));
    }
}
