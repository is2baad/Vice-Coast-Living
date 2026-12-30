// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
using System.Diagnostics;
using System.Reflection;

namespace Vcl.Tests;

[AttributeUsage(AttributeTargets.Method)] sealed class TestAttribute : Attribute;

static class Program
{
    /// <summary>The folder "tests" of the project.</summary>
    public static string Here { get; } = Find();
    static string Find()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d is not null; d = d.Parent)
            if (File.Exists(Path.Combine(d.FullName, "make_vectors.py"))) return d.FullName;
        throw new InvalidOperationException("the folder of the tests was not found");
    }

    static int Main(string[] args)
    {
        if (args is ["--desk", var folder]) return DeskLine.Run(folder);                       // for tests/vise.mjs
        int ok = 0, no = 0;
        foreach (var m in Assembly.GetExecutingAssembly().GetTypes().SelectMany(t => t.GetMethods(BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic))
                     .Where(m => m.GetCustomAttribute<TestAttribute>() is not null).OrderBy(m => m.DeclaringType!.Name).ThenBy(m => m.MetadataToken))
        {
            var name = m.DeclaringType!.Name + "." + m.Name;
            if (args.Length > 0 && !args.Any(a => name.Contains(a, StringComparison.OrdinalIgnoreCase))) continue;
            var t = Stopwatch.StartNew();
            Check.Count = 0;
            try { m.Invoke(null, null); ok++; Console.WriteLine($"ok    {name}  ({Check.Count} checks, {t.ElapsedMilliseconds} ms)"); }
            catch (TargetInvocationException e) { no++; Console.WriteLine($"FAIL  {name}\n      {(e.InnerException is CheckException c ? c.Message : e.InnerException?.ToString())?.Replace("\n", "\n      ")}"); }
        }
        Console.WriteLine($"tests: {ok} passed, {no} failed");
        return no == 0 && ok > 0 ? 0 : 1;
    }
}

sealed class CheckException(string message) : Exception(message);

static class Check
{
    public static int Count;
    public static void That(bool ok, string what) { Count++; if (!ok) throw new CheckException(what); }
    public static void Same(string? want, string? got, string what)
    {
        Count++;
        if (want == got) return;
        int i = 0;
        while (want is not null && got is not null && i < want.Length && i < got.Length && want[i] == got[i]) i++;
        string Around(string? s) => s is null ? "(null)" : s[Math.Max(0, Math.Min(s.Length, i) - 40)..Math.Min(s.Length, i + 120)];
        throw new CheckException($"{what}\nwanted: {Around(want)}\ngot:    {Around(got)}");
    }
    public static T Throws<T>(Action run, string what) where T : Exception
    {
        Count++;
        try { run(); } catch (T e) { return e; }
        throw new CheckException(what + ": nothing was refused");
    }
}

/// <summary>A folder of its own for one test, under tests\run, with a space and an accent in its name.</summary>
sealed class Scratch : IDisposable
{
    public string Path { get; } = System.IO.Path.Combine(Program.Here, "run", "essai é " + Guid.NewGuid().ToString("N")[..8]);
    public Scratch() => Directory.CreateDirectory(Path);
    public string At(params string[] parts) => System.IO.Path.Combine([Path, .. parts]);
    public string Write(string name, string text)
    {
        var f = At(name);
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(f)!);
        File.WriteAllText(f, text);
        return f;
    }
    public void Dispose()
    {
        foreach (var f in Directory.EnumerateFiles(Path, "*", SearchOption.AllDirectories)) File.SetAttributes(f, FileAttributes.Normal);
        Directory.Delete(Path, true);
    }
}
