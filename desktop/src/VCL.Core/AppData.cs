// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Globalization;
using System.Text;

namespace Vcl.Core;

/// <summary>Where VCL Desktop keeps its own things, on this computer only: %LOCALAPPDATA%\VCL Desktop.</summary>
public sealed class AppData
{
    /// <summary>For the tests, and for a portable copy: another folder than the usual one.</summary>
    public const string Variable = "VCL_DESKTOP_DATA";
    public string Root { get; }
    public string Backups => Path.Combine(Root, "Backups");
    public string Sent => Path.Combine(Backups, "Sent");
    public string Library => Path.Combine(Backups, "Library");
    /// <summary>A new version while it is prepared. Emptied at each start.</summary>
    public string Updates => Path.Combine(Root, "Updates");
    /// <summary>The official archive of VISE while it is checked and copied to the game. Deleted after.</summary>
    public string Vise => Path.Combine(Root, "Vise");
    /// <summary>The last list of releases that GitHub gave, as it came.</summary>
    public string Releases => Path.Combine(Root, "releases.json");
    public string Logs => Path.Combine(Root, "Logs");
    public string Browser => Path.Combine(Root, "WebView2");
    string SettingsFile => Path.Combine(Root, "settings.json");
    readonly Lock gate = new();
    readonly JObj settings;

    public AppData(string root)
    {
        Root = Path.GetFullPath(root);
        Directory.CreateDirectory(Root);
        settings = GameFolder.ReadObject(SettingsFile) ?? [];
    }
    /// <param name="program">The folder of VCL.exe: with a file "portable.txt" in it, everything is kept beside the program.</param>
    public static AppData Usual(string program) => new(Environment.GetEnvironmentVariable(Variable) is { Length: > 0 } v ? v
        : File.Exists(Path.Combine(program, "portable.txt")) ? Path.Combine(program, "Data")
        : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "VCL Desktop"));

    // ---- settings ----------------------------------------------------------------------------------------------------
    public object? Get(string key) { lock (gate) return settings.Get(key); }
    public string Text(string key, string usual = "") => Get(key) as string ?? usual;
    public bool Flag(string key) => Get(key) is true;
    public int Number(string key, int usual, int least, int most) => Get(key) is long n && n >= least && n <= most ? (int)n : usual;
    public void Set(string key, object? value)
    {
        lock (gate)
        {
            if (value is null) settings.Remove(key); else settings[key] = value;
            Files.WriteWhole(SettingsFile, settings);
        }
    }

    // ---- the log -------------------------------------------------------------------------------------------------------
    public string LogFile => Path.Combine(Logs, "vcl-desktop.log");
    public void Log(string text)
    {
        lock (gate)
            try
            {
                Directory.CreateDirectory(Logs);
                if (File.Exists(LogFile) && new FileInfo(LogFile).Length > 512 * 1024) File.Move(LogFile, LogFile + ".1", true);
                File.AppendAllText(LogFile, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ", CultureInfo.InvariantCulture) + text.ReplaceLineEndings(" | ") + "\r\n", Encoding.UTF8);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
