# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# The window as a player has it (without the test mode), on a hidden desktop: its place, maximised, whole screen, and without WebView2.
# (Windows lets nobody paint WPF on a desktop that is not shown: in its pictures the frame is white. tests\VCL.Look live has the real look.)
param([string]$Exe = "$PSScriptRoot\..\dist\VCL\VCL.exe", [string]$Pictures = "$PSScriptRoot\run")
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\hidden.ps1"
$run = Join-Path $PSScriptRoot 'run\desktop'; if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force -Confirm:$false }
[void][IO.Directory]::CreateDirectory("$run\empty")
Remove-Item Env:VCL_DESKTOP_TEST -ErrorAction SilentlyContinue
$env:VCL_DESKTOP_DATA = "$run\data"; $env:VCL_DESKTOP_SEARCH = "$run\empty"; $port = 40000 + (Get-Random -Maximum 9000); $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--remote-debugging-port=$port"
$script:bad = 0; $exeFull = (Resolve-Path $Exe).Path; $ids = @()
function Check([string]$what, [bool]$ok, $seen = '') { if ($ok) { "ok    $what" } else { $script:bad++; "FAIL  $what   $seen" } }
function Open { $id = $h.Start($exeFull, ''); $script:ids += $id; for ($i = 0; $i -lt 100; $i++) { Start-Sleep -Milliseconds 100; foreach ($x in $h.Windows()) { $p = $x.Split('|', 5); if ($p[1] -eq "$id" -and $p[4] -eq 'Vice Coast Living') { return [long]$p[0] } } }; throw 'no window' }
function Size([long]$w) { foreach ($x in $h.Windows()) { $p = $x.Split('|', 5); if ($p[0] -eq "$w") { return $p[3] } } }
function Say([string]$where, [string]$line) { & node "$PSScriptRoot\say.mjs" $port $where $line }
function Gone([int]$id) { for ($i = 0; $i -lt 100; $i++) { if (-not (Get-Process -Id $id -ErrorAction SilentlyContinue)) { return $true }; Start-Sleep -Milliseconds 100 }; $false }
$h = New-Object Hidden 'VCL-Desktop-Test'
try {
    $w = Open; Start-Sleep -Milliseconds 200; $h.Shot($w, "$Pictures\20-window-opening.png")
    [void](Say pages "document.querySelector('#layer').hidden || App.close && App.close()"); Start-Sleep -Seconds 2
    $usual = Size $w; $h.Shot($w, "$Pictures\21-window.png")
    $h.Show($w, 3); Start-Sleep -Seconds 2; $big = Size $w; $h.Shot($w, "$Pictures\22-window-maximised.png"); Check 'it can be maximised' ($big -ne $usual) "$usual $big"
    Check 'maximised, the corner at the top right closes the window' ($h.Hit($w, ([int]$big.Split('x')[0]) - 10, 10) -eq 20) ($h.Hit($w, ([int]$big.Split('x')[0]) - 10, 10))
    $h.Show($w, 9); Start-Sleep -Seconds 1; Check 'and comes back to its size' ((Size $w) -eq $usual) (Size $w)
    [void](Say pages 'App.studio()'); [void](Say studio '1'); Start-Sleep -Seconds 3; $h.Shot($w, "$Pictures\23-window-studio.png")
    [void](Say studio "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'F11', bubbles: true })) && document.dispatchEvent(new KeyboardEvent('keydown', { key: 'F11', bubbles: true }))"); Start-Sleep -Seconds 1
    $s = Size $w; if ($s -eq $usual) { [void](Say studio "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'F11', bubbles: true }))"); Start-Sleep -Seconds 1; $s = Size $w }
    Check 'F11: the Studio takes the whole screen' ($s -ne $usual) "$usual $s"; $h.Shot($w, "$Pictures\24-studio-whole-screen.png")
    [void](Say studio "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'F11', bubbles: true }))"); Start-Sleep -Seconds 1; Check 'F11 again: the window is back' ((Size $w) -eq $usual) (Size $w)
    $h.Show($w, 3); Start-Sleep -Milliseconds 800; $h.Post($w, 0x10); Check 'it closes' (Gone $ids[-1])
    $w = Open; Start-Sleep -Seconds 2; Check 'it opens maximised when it was closed so' ((Size $w) -eq $big) (Size $w)
    $h.Show($w, 9); Start-Sleep -Milliseconds 500; $h.Post($w, 0x10); Check 'it closes again' (Gone $ids[-1])
    $w = Open; Start-Sleep -Seconds 2; Check 'it opens at its size when it was closed so' ((Size $w) -eq $usual) "$(Size $w), was $usual"; $h.Post($w, 0x10); [void](Gone $ids[-1])
    $env:WEBVIEW2_BROWSER_EXECUTABLE_FOLDER = "$run\empty"; $w = Open; Start-Sleep -Seconds 2; $h.Shot($w, "$Pictures\25-without-webview2.png")
    Check 'without WebView2 the window stays and says it' ($null -ne (Get-Process -Id $ids[-1] -ErrorAction SilentlyContinue)); $h.Post($w, 0x10); Check 'and closes' (Gone $ids[-1])
} catch { $script:bad++; "STOPPED  $_" } finally {
    foreach ($id in $ids) { $q = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($q -and $q.Path -eq $exeFull) { "      still open, stopped: $id"; Stop-Process -Id $id -Force -Confirm:$false } }
    $h.Dispose()
}
Get-Content -LiteralPath "$run\data\Logs\vcl-desktop.log" -ErrorAction SilentlyContinue | Select-String 'error' | Select-Object -First 5
"desktop: $script:bad failed"
exit [int]($script:bad -gt 0)
