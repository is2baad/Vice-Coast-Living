// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Reflection.PortableExecutable;
using System.Text;
using System.Text.RegularExpressions;

namespace Vcl.Core;

/// <summary>Known: VISE's own installer lists this program, and it loads the file that starts VISE. Unsure: one of the two is missing. Refused: another way is needed. Nothing: no such program.</summary>
public enum LauncherFit { Known, Unsure, Refused, Nothing }
public sealed record Launcher(LauncherFit Fit, string? Program, string Text);

/// <summary>
/// Whether VISE can be put in a folder where it is not yet: beside the program that runs the game. VISE starts because that program
/// loads xinput1_4.dll from its own folder, so both the name and what the program really loads are looked at. It only reads.
/// The names are those that the installer of VISE 1.2.0 knows. A layout that it treats in a special way is left to it.
/// </summary>
public static partial class Launchers
{
    public const string Door = "xinput1_4.dll";                                    // the file by which VISE enters
    const string Official = " Use the installer of VISE itself: the button below opens its page. Then come back and choose the folder again.";

    static readonly Regex Runner = Names("larp*|cointosser*|lmb*|cnf*|inevitable*|fidelity-hustler*|aura*|scarlett*|thanos*|kittygasm*|dilih*|jaxe*|sousa*|vodka*|tequila*|gimzzy*|gimmzy*|minixs*|minivi*|darner*|victory*|oceandrive*|revictory*|nvictory*"
        + "|bandaid|clancy|ctavi|darlinglucia|fatality|flint-vi*|justcity|kestrel-next|kovak|leila|leonida|palmline|pengvin*|port|ravana|revive-runtime|sixmoon|vivid|xcl|whiskey|vice-tay|vesper*|foxhound|ditto|xmem|xmem-win|hustler*|vice|vibox|vibox-*"
        + "|yotikz|yotikz-*|dagorhir*|off-record|ghostx-engine|shadder-v10-engine|vcrr*|jhx|legend*|viking-engine|sludgemu|jbox|leonida larp city");
    static readonly Regex Other = Names("*-test|*_test|*-debug|*_debug|*-bench|*_bench|*setup*|*install*|unins*|*crash*|*updat*|*launcher*|*helper*|vc_redist*|build-script-*|game_*|gta6|gtavi|ignition|xsemu|revive|larpgpufixer|shadermaker*|packtool*|dxc|cargo|rustc"
        + "|*trainer*|probe|larp-pack|sixm-server*|buildengine*|play-series-*|play-ps5-*|quicksilver*|tequila-native*|larp-convert|larp-baker|larp-shader-baker|darner-native|make-pack|kelvaroq*|coroq*");
    static readonly Regex Wrapper = Names("bandaid|ryuki|dilih-stable|gimzzylarp|gimmzylarp|goldenhour|darp|delusion|classy|kxr|nerr|unvitect|yotikz|cnf - inevitable build|larpsandwich|anachronic");
    static readonly Regex Several = Names("americaslauncher|ignition|xsemu|vilauncher|vicelauncher|larplauncher|larp-launcher|victorybogdy|minixs launcher|minixs-launcher|minixslauncher|minivi launcher|minivi-launcher|minivilauncher");
    static readonly string[] Special = ["darner.exe", "darner_native.dll", "hustler_game.dll", "lmb_native.dll", "larp_native.dll", "larpmorebetter_native.dll", "lmb_game.dll", "larp_game.dll", "larp_runtime.dll", "render.pack", @"native\darner-native.exe", @"bin\larp.exe", @"amd\hustler.exe", @"amd\hustler_game.dll"];

    static Regex Names(string all) => new($@"\A(?:{string.Join('|', all.Split('|').Select(n => Regex.Escape(n).Replace(@"\*", ".*")))})\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    public static Launcher Judge(string folder, bool inside = true)
    {
        folder = Path.TrimEndingDirectorySeparator(folder);
        var leaf = Path.GetFileName(folder);
        bool Has(string name) => File.Exists(Path.Combine(folder, name));
        Launcher No(string why) => new(LauncherFit.Refused, null, why + Official);
        try
        {
            if (leaf.Length == 0 || (folder + "\\").StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows) + "\\", StringComparison.OrdinalIgnoreCase)) return new(LauncherFit.Nothing, null, "This is not the folder of a game.");
            var programs = Directory.EnumerateFiles(folder, "*.exe").Select(f => Path.GetFileName(f)!).Order(StringComparer.OrdinalIgnoreCase).ToList();
            string Bare(string n) => Path.GetFileNameWithoutExtension(n);
            if (programs.Concat(Directory.Exists(Path.Combine(folder, "bin")) ? Directory.EnumerateFiles(Path.Combine(folder, "bin"), "*.exe").Select(f => Path.GetFileName(f)!) : []).Any(n => Hooked().IsMatch(n)))
                return No("This launcher needs another edition of VISE, made for it.");
            if (Several.IsMatch(leaf) || Has("Ignition.exe") || Has("LarpLauncher.exe") || programs.Any(n => n.StartsWith("victory-bogdy-launcher", StringComparison.OrdinalIgnoreCase)))
                return No("This launcher keeps several programs in folders of its own, and VISE must go beside the right one.");
            if (Special.Any(Has) || leaf.ToLowerInvariant() is "bin" or "native" or "amd") return No("The files of this launcher are arranged in a way that VCL does not know well enough.");

            var able = programs.Where(n => !Other.IsMatch(Bare(n))).ToList();
            var known = able.Where(n => Runner.IsMatch(Bare(n))).ToList();
            if (known.Count > 0 && known.All(n => Wrapper.IsMatch(Bare(n)))) return No($"{known[0]} only opens the real program of the game, which is elsewhere.");
            var loads = able.ToDictionary(n => n, n => LoadsDoor(Path.Combine(folder, n)));
            if (known.FirstOrDefault(n => loads[n] is true) is { } good) return new(LauncherFit.Known, good, $"{good} is a program that the installer of VISE knows, and it can start VISE.");
            if (known.Count == 0 && (Has("game_scarlett_master.exe") || Directory.EnumerateFiles(folder, "*.rpf").Any()))
                return new(LauncherFit.Nothing, null, "This folder holds the data of the game, not the program that starts it. VISE goes beside the program you start. Choose that folder.");
            if (known.FirstOrDefault(n => loads[n] is false) is { } mute) return new(LauncherFit.Unsure, mute, $"The installer of VISE knows {mute}, but this one does not seem to load the file that starts VISE. VISE may never start with it.");
            if (able.FirstOrDefault(n => loads[n] is true) is { } maybe) return new(LauncherFit.Unsure, maybe, $"VCL does not know {maybe}. It loads the file that starts VISE, but it may be something other than your game.");
            if (inside && Directory.EnumerateDirectories(folder).FirstOrDefault(d => Judge(d, false).Fit == LauncherFit.Known) is { } deeper)
                return new(LauncherFit.Nothing, null, $"The program that starts the game is not here, but in the folder \"{Path.GetFileName(deeper)}\" inside it: choose that one.");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return new(LauncherFit.Nothing, null, "This folder could not be read: " + Files.Why(e)); }
        return new(LauncherFit.Nothing, null, "VISE was not found here, and no program that VCL knows how to add it to.");
    }

    [GeneratedRegex(@"\A(kelvaroq|coroq)(-launcher)?\.exe\z", RegexOptions.IgnoreCase)] private static partial Regex Hooked();

    /// <summary>Whether a program loads xinput1_4.dll when it starts. Null: not a 64-bit program, the only kind VISE is made for.</summary>
    public static bool? LoadsDoor(string program)
    {
        try
        {
            using var f = new FileStream(program, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            var h = new PEHeaders(f);
            if (h.CoffHeader.Machine != Machine.Amd64 || h.PEHeader is not { } pe) return null;
            using var r = new BinaryReader(f, Encoding.Latin1);
            long At(int address) => h.SectionHeaders.FirstOrDefault(s => address >= s.VirtualAddress && address < s.VirtualAddress + Math.Max(s.VirtualSize, s.SizeOfRawData)) is { SizeOfRawData: > 0 } s ? address - s.VirtualAddress + s.PointerToRawData : throw new BadImageFormatException();
            bool Look(int table, int size, int name)
            {
                if (table == 0) return false;
                for (int i = 0; i < 4096; i++)
                {
                    f.Position = At(table) + i * size + name;
                    int where = r.ReadInt32();
                    if (where == 0) return false;
                    f.Position = At(where);
                    var text = new StringBuilder();
                    for (byte b; text.Length < 64 && (b = r.ReadByte()) != 0;) text.Append((char)b);
                    if (text.ToString().Equals(Door, StringComparison.OrdinalIgnoreCase)) return true;
                }
                return false;
            }
            return Look(pe.ImportTableDirectory.RelativeVirtualAddress, 20, 12) || Look(pe.DelayImportTableDirectory.RelativeVirtualAddress, 32, 4);
        }
        catch (Exception e) when (e is BadImageFormatException or EndOfStreamException or ArgumentException or OverflowException) { return null; }
    }
}
