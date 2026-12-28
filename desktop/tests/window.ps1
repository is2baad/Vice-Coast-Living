# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# The frame of the window: its parts, what Windows is told about them (Snap, moving, borders), its sizes, and its place the next time.
# The window is cloaked: never shown, never activated.   powershell -File tests\window.ps1 [-Exe path]
param([string]$Exe = "$PSScriptRoot\..\dist\VCL\VCL.exe")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @'
using System; using System.Runtime.InteropServices; using System.Text; using System.Drawing;
public static class W {
  public struct R { public int L, T, Rt, B; }
  delegate bool E(IntPtr h, IntPtr l);
  [DllImport("user32")] static extern bool EnumWindows(E e, IntPtr l);
  [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32")] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
  [DllImport("user32")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int t, uint f);
  [DllImport("user32")] public static extern int GetDpiForWindow(IntPtr h);
  [DllImport("user32")] public static extern IntPtr SetProcessDpiAwarenessContext(IntPtr c);
  [DllImport("user32")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  public static IntPtr Find(int pid) { IntPtr found = IntPtr.Zero; EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); var s = new StringBuilder(200); GetWindowText(h, s, 200); if (p == pid && IsWindowVisible(h) && s.Length > 0) { found = h; return false; } return true; }, IntPtr.Zero); return found; }
  public static string Title(IntPtr h) { var s = new StringBuilder(200); GetWindowText(h, s, 200); return s.ToString(); }
  public static int Hit(IntPtr h, int x, int y) { R r; GetWindowRect(h, out r); return (int)SendMessage(h, 0x84, IntPtr.Zero, (IntPtr)(((r.T + y) << 16) | ((r.L + x) & 0xFFFF))); }
  public static void Shot(IntPtr h, string file) { R r; GetWindowRect(h, out r); using (var b = new Bitmap(r.Rt - r.L, r.B - r.T)) { using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); } b.Save(file); } }
}
'@
[void][W]::SetProcessDpiAwarenessContext([IntPtr]-4)
$run = Join-Path $PSScriptRoot 'run\window'; if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force -Confirm:$false }; [void][IO.Directory]::CreateDirectory("$run\empty")
$env:VCL_DESKTOP_DATA = "$run\data"; $env:VCL_DESKTOP_SEARCH = "$run\empty"; $env:VCL_DESKTOP_TEST = '1'
$script:bad = 0
function Check([string]$what, [bool]$ok, $seen = '') { if ($ok) { "ok    $what" } else { $script:bad++; "FAIL  $what   $seen" } }
$p = $null
try {
    $p = Start-Process -FilePath $Exe -PassThru; $h = [IntPtr]::Zero
    for ($i = 0; $i -lt 100 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100; $h = [W]::Find($p.Id) }
    Check 'the window has the name of the product' ([W]::Title($h) -match 'Vice Coast Living|VCL') ([W]::Title($h))
    Start-Sleep -Seconds 3
    $r = New-Object W+R; $s = [W]::GetDpiForWindow($h) / 96.0
    function At([int]$w, [int]$t) { [void][W]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, [int]($w * $s), [int]($t * $s), 0x16); Start-Sleep -Milliseconds 700; [void][W]::GetWindowRect($h, [ref]$r) }
    At 1280 820
    $width = $r.Rt - $r.L; $edge = [int](8 * $s); $mid = [int](20 * $s)
    $row = foreach ($x in 0..($width - 1)) { [W]::Hit($h, $x, $mid) }
    Check 'the bar moves the window (HTCAPTION)' ($row -contains 2) (($row | Sort-Object -Unique) -join ',')
    Check 'the button for Snap is known to Windows (HTMAXBUTTON)' ($row -contains 9) (($row | Sort-Object -Unique) -join ',')
    Check 'close and minimise are known too' (($row -contains 20) -and ($row -contains 8)) (($row | Sort-Object -Unique) -join ',')
    Check 'the top edge changes the height (HTTOP)' ([W]::Hit($h, [int]($width / 2), 2) -eq 12) ([W]::Hit($h, [int]($width / 2), 2))
    Check 'the bottom right corner changes the size' ([W]::Hit($h, $width - 3, $r.B - $r.T - 3) -eq 17) ([W]::Hit($h, $width - 3, $r.B - $r.T - 3))
    Check 'the middle is the page (HTCLIENT)' ([W]::Hit($h, [int]($width / 2), 300) -eq 1)
    At 1000 700
    At 300 200; Check 'the window keeps a size that can be used' ((($r.Rt - $r.L) / $s -ge 800) -and (($r.B - $r.T) / $s -ge 500)) "$(($r.Rt - $r.L) / $s) x $(($r.B - $r.T) / $s)"
    At 1100 760; $w1 = $r.Rt - $r.L; $h1 = $r.B - $r.T
    [void][W]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero)
    Check 'WM_CLOSE closes it' ($p.WaitForExit(8000)); $p.Refresh()
    $p = Start-Process -FilePath $Exe -PassThru; $h = [IntPtr]::Zero
    for ($i = 0; $i -lt 100 -and $h -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 100; $h = [W]::Find($p.Id) }
    Start-Sleep -Milliseconds 800; [void][W]::GetWindowRect($h, [ref]$r)
    Check 'the size is the same the next time' (([Math]::Abs($r.Rt - $r.L - $w1) -le 2) -and ([Math]::Abs($r.B - $r.T - $h1) -le 2)) "$($r.Rt - $r.L) x $($r.B - $r.T), was $w1 x $h1"
    "      kept: $([IO.File]::ReadAllText("$run\data\settings.json") -replace '\s+', ' ')"
    [void][W]::PostMessage($h, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); [void]$p.WaitForExit(8000)
} finally { if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -Confirm:$false } }
"window: $script:bad failed"
exit [int]($script:bad -gt 0)
