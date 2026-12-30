// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
namespace Vcl.Core;

/// <summary>
/// Every page of the Internet that the application can open: in the player's own browser, on a click, and nothing else. A page of the
/// application names one by its short name or by its whole address; an address that is not here is refused.
/// Each was read on 28 December 2026.
/// </summary>
public static class Links
{
    public static readonly IReadOnlyDictionary<string, string> All = new Dictionary<string, string>
    {
        ["project"] = Updates.Pages, ["releases"] = Updates.Pages + "releases", ["issues"] = Updates.Pages + "issues", ["community"] = "https://fluxer.gg/AEbmsRSW",
        ["vise"] = "https://github.com/letilav0/VISE", ["vise-releases"] = ViseSource.Pages + "releases", ["vicehook"] = "https://github.com/0x000NULL/vicehook/tree/v0.9.1", ["luau"] = "https://github.com/luau-lang/luau",
        ["vicehook-notes"] = "https://github.com/0x000NULL/vicehook", ["kerosene"] = "https://github.com/ACDevkit/Kerosene",
        ["webview"] = "https://developer.microsoft.com/microsoft-edge/webview2/",
        ["three"] = "https://threejs.org", ["three-source"] = "https://github.com/mrdoob/three.js", ["three-r160"] = "https://github.com/mrdoob/three.js/tree/r160",
        ["openrage"] = "https://github.com/ragetools/openrage", ["ragetools"] = "https://github.com/ragetools", ["rage.tools"] = "https://github.com/ragetools/rage.tools", ["vi-data"] = "https://github.com/ragetools/vi-data",
        ["gtadb"] = "https://gtadb.org", ["gtadb-faq"] = "https://faq.gtadb.org", ["bank-heist"] = "https://github.com/SIEMIPIER/Bank-Heist-Mod",
        ["python"] = "https://www.python.org", ["node"] = "https://nodejs.org", ["lupa"] = "https://github.com/scoder/lupa",
        ["dotnet"] = "https://github.com/dotnet/runtime", ["wpf"] = "https://github.com/dotnet/wpf", ["webview-sdk"] = "https://www.nuget.org/packages/Microsoft.Web.WebView2", ["inno"] = "https://jrsoftware.org/isinfo.php",
    };
    public static string? Find(string said) => All.TryGetValue(said, out var a) ? a : All.Values.FirstOrDefault(v => v.TrimEnd('/') == said.TrimEnd('/'));
}
