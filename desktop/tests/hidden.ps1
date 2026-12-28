# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Starts a program on a desktop of Windows of its own, which nobody sees and which goes away with the last program on it. The screen,
# the mouse, the keyboard and the focus of the person at the computer are left alone. Used by wizard.ps1 and by desktop.ps1.
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Collections.Generic; using System.Drawing; using System.Runtime.InteropServices; using System.Text; using System.Threading;
public class Hidden : IDisposable {
  public struct R { public int L, T, Rt, B; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string r, desktop, title; public int x, y, w, h, cx, cy, fill, flags; public short show, n; public IntPtr r2, i, o, e; }
  struct PI { public IntPtr p, t; public int pid, tid; }
  delegate bool E(IntPtr h, IntPtr l);
  [DllImport("user32", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr d, IntPtr m, int f, uint a, IntPtr s);
  [DllImport("user32")] static extern bool CloseDesktop(IntPtr d);
  [DllImport("user32", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr d);
  [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcess(string a, StringBuilder c, IntPtr p, IntPtr t, bool i, int f, IntPtr e, string d, ref SI s, out PI o);
  [DllImport("user32")] static extern bool EnumDesktopWindows(IntPtr d, E e, IntPtr l);
  [DllImport("user32")] static extern bool EnumChildWindows(IntPtr h, E e, IntPtr l);
  [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32")] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32")] static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32")] static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out int p);
  [DllImport("user32")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
  readonly string name; readonly IntPtr desk; readonly Thread worker; readonly object gate = new object(); Action todo; Exception bad; readonly AutoResetEvent go = new AutoResetEvent(false), done = new AutoResetEvent(false); bool end;
  public Hidden(string n) {
    name = n; desk = CreateDesktop(n, IntPtr.Zero, IntPtr.Zero, 0, 0x01FF, IntPtr.Zero); if (desk == IntPtr.Zero) throw new Exception("no desktop: " + Marshal.GetLastWin32Error());
    worker = new Thread(() => { if (!SetThreadDesktop(desk)) bad = new Exception("not on the desktop: " + Marshal.GetLastWin32Error()); SetThreadDpiAwarenessContext((IntPtr)(-4)); done.Set(); while (true) { go.WaitOne(); if (end) return; try { todo(); } catch (Exception e) { bad = e; } done.Set(); } });
    worker.IsBackground = true; worker.Start(); done.WaitOne(); if (bad != null) throw bad;
  }
  T Do<T>(Func<T> f) { lock (gate) { T r = default(T); bad = null; todo = () => r = f(); go.Set(); done.WaitOne(); if (bad != null) throw bad; return r; } }
  public int Start(string exe, string args) { return Do(() => { var s = new SI(); s.cb = Marshal.SizeOf(typeof(SI)); s.desktop = "WinSta0\\" + name; PI o; if (!CreateProcess(null, new StringBuilder("\"" + exe + "\" " + args), IntPtr.Zero, IntPtr.Zero, false, 0, IntPtr.Zero, null, ref s, out o)) throw new Exception("not started: " + Marshal.GetLastWin32Error()); return o.pid; }); }
  static string Text(IntPtr h) { var s = new StringBuilder(2000); GetWindowText(h, s, 2000); return s.ToString(); }
  static string Class(IntPtr h) { var s = new StringBuilder(200); GetClassName(h, s, 200); return s.ToString(); }
  public string[] Windows() { return Do(() => { var l = new List<string>(); EnumDesktopWindows(desk, (h, x) => { if (IsWindowVisible(h) && Text(h) != "") { R r; GetWindowRect(h, out r); int p; GetWindowThreadProcessId(h, out p); l.Add(h.ToInt64() + "|" + p + "|" + Class(h) + "|" + (r.Rt - r.L) + "x" + (r.B - r.T) + "|" + Text(h)); } return true; }, IntPtr.Zero); return l.ToArray(); }); }
  public string[] Inside(long w) { return Do(() => { var l = new List<string>(); EnumChildWindows((IntPtr)w, (h, x) => { if (IsWindowVisible(h) && Text(h) != "") l.Add(h.ToInt64() + "|" + Class(h) + "|" + Text(h).Replace("\r\n", " / ")); return true; }, IntPtr.Zero); return l.ToArray(); }); }
  public bool Click(long w, string text) { foreach (var c in Inside(w)) { var p = c.Split(new[] { '|' }, 3); if (p[2].Replace("&", "") == text) return Do(() => PostMessage((IntPtr)long.Parse(p[0]), 0xF5, IntPtr.Zero, IntPtr.Zero)); } return false; }
  public void Post(long w, int m) { Do(() => PostMessage((IntPtr)w, m, IntPtr.Zero, IntPtr.Zero)); }
  public void Show(long w, int n) { Do(() => ShowWindow((IntPtr)w, n)); }
  public int Hit(long w, int x, int y) { return Do(() => { R r; GetWindowRect((IntPtr)w, out r); return (int)SendMessage((IntPtr)w, 0x84, IntPtr.Zero, (IntPtr)(((r.T + y) << 16) | ((r.L + x) & 0xFFFF))); }); }
  public void Shot(long w, string file) { Do(() => { R r; GetWindowRect((IntPtr)w, out r); using (var b = new Bitmap(r.Rt - r.L, r.B - r.T)) { using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); PrintWindow((IntPtr)w, dc, 2); g.ReleaseHdc(dc); } b.Save(file); } return 0; }); }
  public void Dispose() { end = true; go.Set(); worker.Join(2000); CloseDesktop(desk); }
}
'@
