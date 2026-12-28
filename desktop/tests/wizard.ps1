# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# The pages of VCL-Setup.exe and of its removal, clicked one by one on a hidden desktop, with a picture of each.   powershell -File tests\wizard.ps1
param([string]$Setup = "$PSScriptRoot\..\dist\VCL-Setup.exe", [string]$Pictures = "$PSScriptRoot\..\reports\screenshots")
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory($Pictures)
. "$PSScriptRoot\hidden.ps1"
$run = Join-Path $PSScriptRoot 'run\wizard'; $keys = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{7C1B5E0A-52D3-4E0B-9C1E-3A6E6B0F7D21}_is1', 'HKCU:\Software\Classes\.vcl', 'HKCU:\Software\Classes\VCL.Project'
foreach ($k in $keys) { if (Test-Path -LiteralPath $k) { "VCL Desktop is already installed here. The test was not started."; exit 2 } }
if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force -Confirm:$false }
$app = "$run\VCL"; $game = "$run\disk\Vice City"
foreach ($d in "$game\scripts\lib", "$game\scripts\.data", "$run\data", "$run\tmp") { [void][IO.Directory]::CreateDirectory($d) }
[IO.File]::WriteAllText("$game\scripts\lib\ui_kit.luau", '-- vise'); [IO.File]::WriteAllText("$game\scripts\other_mod.luau", 'other'); [IO.File]::WriteAllText("$game\vise-bundle.json", '{"version":"1.1.0"}')
$env:TEMP = $env:TMP = "$run\tmp"; $env:VCL_DESKTOP_TEST = '1'; $env:VCL_DESKTOP_DATA = "$run\data"; $env:VCL_DESKTOP_SEARCH = "$run\disk"
$script:bad = 0
function Check([string]$what, [bool]$ok, $seen = '') { if ($ok) { "ok    $what" } else { $script:bad++; "FAIL  $what   $seen" } }
function Window([scriptblock]$fits, [int]$seconds = 30) { for ($i = 0; $i -lt $seconds * 5; $i++) { foreach ($w in $h.Windows()) { $p = $w.Split('|', 5); if (& $fits $p) { return [long]$p[0] } }; Start-Sleep -Milliseconds 200 }; throw "no window: $($h.Windows() -join '; ')" }
function Page([long]$w, [string]$has, [int]$seconds = 20) { for ($i = 0; $i -lt $seconds * 5; $i++) { $t = $h.Inside($w) -join "`n"; if ($t.Contains($has)) { return $true }; Start-Sleep -Milliseconds 200 }; Write-Host "      seen: $t"; return $false }
$h = New-Object Hidden 'VCL-Desktop-Test'
$started = @()
try {
    $started += $h.Start((Resolve-Path $Setup).Path, "/DIR=`"$app`" /TASKS=`"files`" /LOG=`"$run\setup.log`"")
    $w = Window { param($p) $p[2] -eq 'TWizardForm' }; Start-Sleep -Milliseconds 700
    foreach ($page in @('30-setup-welcome', 'Welcome to Vice Coast Living'), @('31-setup-check', 'To play with VCL in the game'), @('32-setup-choice', 'What do you want to install?'), @('33-setup-game', 'Where is your game?'), @('34-setup-location', 'VCL Desktop will be installed in this folder'), @('35-setup-tasks', 'Select Additional Tasks'), @('36-setup-ready', 'Ready to Install')) {
        Check "page: $($page[1])" (Page $w $page[1]); Start-Sleep -Milliseconds 300; $h.Shot($w, "$Pictures\$($page[0]).png")
        $next = if ($page[0] -like '36*') { 'Install' } else { 'Next' }
        if (-not $h.Click($w, $next)) { throw "no button $next : $($h.Inside($w) -join '; ')" }
    }
    Start-Sleep -Milliseconds 1200; $h.Shot($w, "$Pictures\37-setup-progress.png")
    Check 'page: Your keys are ready' (Page $w 'Your keys are ready' 120); $h.Shot($w, "$Pictures\38-setup-finished.png")
    Check 'the mod is in the game' (Test-Path -LiteralPath "$game\scripts\vcl.luau")
    [void]$h.Click($w, 'Finish')
    $v = Window { param($p) $p[4] -eq 'Vice Coast Living' -and $p[2] -like 'HwndWrapper*' }
    Check 'VCL Desktop opens at the end' ($v -ne 0); Start-Sleep -Seconds 4
    $h.Post($v, 0x10); Start-Sleep -Seconds 4
    # ---- removal, answering "No" twice ----
    $started += $h.Start("$app\unins000.exe", "/LOG=`"$run\uninstall.log`"")
    $n = 40
    foreach ($q in @('completely remove', 'Yes'), @('Remove it from the game too', 'No'), @('Delete your projects', 'No'), @('successfully removed', 'OK')) {
        $m = $null; for ($i = 0; $i -lt 150 -and -not $m; $i++) { Start-Sleep -Milliseconds 200; foreach ($x in $h.Windows()) { $p = $x.Split('|', 5); if (($h.Inside([long]$p[0]) -join "`n").Contains($q[0])) { $m = [long]$p[0] } } }
        Check "question: $($q[0])" ($null -ne $m) ($h.Windows() -join '; '); if (-not $m) { break }
        $h.Shot($m, "$Pictures\$n-uninstall.png"); $n++; if (-not $h.Click($m, $q[1])) { throw "no button $($q[1]): $($h.Inside($m) -join '; ')" }
    }
    for ($i = 0; $i -lt 50 -and (Test-Path -LiteralPath $app); $i++) { Start-Sleep -Milliseconds 200 }
    Check 'the program is gone' (-not (Test-Path -LiteralPath $app))
    foreach ($k in $keys) { Check 'nothing is left in the registry' (-not (Test-Path -LiteralPath $k)) $k }
    Check 'the mod and the data are still there' ((Test-Path -LiteralPath "$game\scripts\vcl.luau") -and (Test-Path -LiteralPath "$run\data\settings.json"))
} catch { $script:bad++; "STOPPED  $_" } finally {
    foreach ($x in $h.Windows()) { $id = [int]$x.Split('|')[1]; $q = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($q -and $q.Path -and ($q.Path -like "$run\*" -or $started -contains $id)) { "      still open, stopped: $x"; Stop-Process -Id $id -Force -Confirm:$false } }
    if (Test-Path -LiteralPath "$app\unins000.exe") { $p = Start-Process -FilePath "$app\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -PassThru; [void]$p.WaitForExit(60000) }
    $h.Dispose()
}
"wizard: $script:bad failed"
exit [int]($script:bad -gt 0)
