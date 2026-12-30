// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;

namespace Vcl.Core;

/// <summary>What VCL needs, whether it is on this computer, and where its makers offer it. Looking changes nothing.</summary>
/// <param name="State">found, choose (it is there, a folder is to be chosen), unsure, old, missing, included, unneeded.</param>
/// <param name="Link">The short name of its page in <see cref="Links"/>, or null.</param>
public sealed record Requirement(string Id, string Name, string What, string State, string Text, string? Link = null, string? LinkText = null)
{
    public static List<Requirement> Look(string? said, string? webView, IEnumerable<string>? search = null, string? runner = null)
    {
        said = string.IsNullOrEmpty(said) ? null : said;
        var game = said is not null && GameFolder.HasVise(said) ? said : null;
        var seen = game ?? (said is null ? GameFolder.Candidates(search).FirstOrDefault() : null);
        // a game folder where VISE is not yet: the program that starts the game is there
        bool bare = said is not null && game is null && runner is { Length: > 0 } && File.Exists(Path.Combine(said, runner));
        var start = said is null && seen is null ? GameFolder.Candidates(search, fits: d => Launchers.Judge(d, false).Fit == LauncherFit.Known).FirstOrDefault() : null;
        const string Game = "The game itself, in story mode. VCL holds no file of it.", Vise = "The free script extender by letilav0 that lets mods run in the game. When you ask, VCL copies the official one into your game.";
        var vise = new Requirement("vise", $"VISE {GameFolder.Oldest} or later", Vise, "missing", "Not found on this computer.", "vise-releases", "Official releases of VISE");
        if (seen is not null)
        {
            var (fit, text) = GameFolder.JudgeVise(seen);
            vise = vise with { Text = text, State = fit switch { GameFolder.ViseFit.Fine => "found", GameFolder.ViseFit.TooOld => "old", GameFolder.ViseFit.Missing => "missing", _ => "unsure" } };
        }
        else if (said is not null) vise = vise with { Text = bare ? "Not in the folder of your game yet." : "Not found in the folder that was chosen." };
        return
        [
            new("game", "Your own copy of the game", Game, game is not null || bare ? "found" : seen is not null || start is not null ? "choose" : "missing",
                game is not null || bare ? "Its folder is chosen." + GameVersion(said!) : seen is not null ? "A folder with VISE was found. Choose it to link the game." + GameVersion(seen)
                    : start is not null ? "A folder with a program that starts the game was found. Choose it."
                    : said is not null ? "The folder that was chosen is no longer right." : "No folder found yet. Choose the one that holds the program you start."),
            vise,
            new("webview", "WebView2 Runtime", "The part of Windows, made by Microsoft, that shows the Studio and these pages.", webView is null ? "missing" : "found", webView is null ? "Not found on this computer." : "Version " + webView, "webview", "Microsoft's page"),
            new("dotnet", ".NET", "What this program is written with.", "included", $"Nothing to install: version {Environment.Version} is inside VCL Desktop."),
            new("python", "Python", "Only the archive (ZIP) of VCL uses it, for its Studio.", "unneeded", "Not needed with VCL Desktop: the program does that work itself."),
        ];
    }

    /// <summary>The version that the program of the game states, when one in its folder says that it is this game. Never guessed.</summary>
    static string GameVersion(string game)
    {
        try
        {
            foreach (var f in Directory.EnumerateFiles(game, "*.exe"))
                if (FileVersionInfo.GetVersionInfo(f) is { FileVersion: { Length: > 0 } v } i && (i.ProductName ?? "").Contains("Grand Theft Auto", StringComparison.OrdinalIgnoreCase)) return $" {Path.GetFileName(f)} says version {v}.";
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        return " Its version could not be read.";
    }
}
