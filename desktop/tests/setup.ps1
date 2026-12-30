# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# The real VCL-Setup.exe, silent, in a test folder: install, again, repair, update, refusals, removal. A made-up game, made-up data.
# It writes the usual entries of an installed program under HKEY_CURRENT_USER and checks at the end that none is left. No shortcut is made.
# It does not start when VCL Desktop is installed on this computer: the test would replace it.   powershell -File tests\setup.ps1
param([string]$Setup = "$PSScriptRoot\..\dist\VCL-Setup.exe")
$ErrorActionPreference = 'Stop'
$run = Join-Path $PSScriptRoot 'run\setup'; $keys = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{7C1B5E0A-52D3-4E0B-9C1E-3A6E6B0F7D21}_is1', 'HKCU:\Software\Classes\.vcl', 'HKCU:\Software\Classes\VCL.Project'
foreach ($k in $keys) { if (Test-Path -LiteralPath $k) { "VCL Desktop, or something for .vcl files, is already installed here ($k). The test was not started."; exit 2 } }
if (Test-Path -LiteralPath $run) { Remove-Item -LiteralPath $run -Recurse -Force -Confirm:$false }
$app = "$run\Program é folder"; $game = "$run\disk\Vice City é"; $data = "$run\data"
foreach ($d in "$game\scripts\lib", "$game\scripts\.data", $data, "$run\tmp", "$run\no vise\scripts") { [void][IO.Directory]::CreateDirectory($d) }
$utf8 = New-Object Text.UTF8Encoding $false
[IO.File]::WriteAllText("$game\scripts\lib\ui_kit.luau", '-- vise', $utf8); [IO.File]::WriteAllText("$game\scripts\other_mod.luau", 'other', $utf8); [IO.File]::WriteAllText("$game\vise-bundle.json", '{"version":"1.1.0"}', $utf8); [IO.File]::WriteAllText("$data\mine.txt", 'my project', $utf8)
$env:TEMP = $env:TMP = "$run\tmp"; $env:VCL_DESKTOP_TEST = '1'; $env:VCL_DESKTOP_DATA = $data; $env:VCL_DESKTOP_SEARCH = "$run\disk"
$script:bad = 0; $script:n = 0
function Check([string]$what, [bool]$ok, $seen = '') { if ($ok) { "ok    $what" } else { $script:bad++; "FAIL  $what   $seen" } }
function Install([string]$file, [string[]]$more = @()) { $script:n++; $p = Start-Process -FilePath $file -ArgumentList (@('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/DIR=`"$app`"", '/TASKS="files"', "/LOG=`"$run\setup-$script:n.log`"") + $more) -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(150000)) { Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.Id)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -Confirm:$false }; [void]$p.WaitForExit(5000); return "it waited for somebody" }; $p.ExitCode }
function Whole { $w = @(); foreach ($l in [IO.File]::ReadAllLines("$app\files.sha256")) { $f = Join-Path $app $l.Substring(66); if (-not (Test-Path -LiteralPath $f) -or (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $l.Substring(0, 64)) { $w += $l.Substring(66) } }; $w }
$removed = $false
try {
    $c = Install $Setup
    Check 'installs in a folder with a space and an accent' ($c -eq 0) $c
    Check 'every file is there and right' (@(Whole).Count -eq 0) (Whole)
    $e = Get-ItemProperty -LiteralPath $keys[0]
    Check 'Windows knows the program, its version and its publisher' ($e.DisplayName -eq 'Vice Coast Living' -and $e.Publisher -eq 'is2baad' -and $e.DisplayVersion -eq '0.2.0') "$($e.DisplayName) $($e.Publisher) $($e.DisplayVersion)"
    Check '.vcl files open with it' ((Get-Item -LiteralPath 'HKCU:\Software\Classes\VCL.Project\shell\open\command').GetValue('') -eq "`"$app\VCL.exe`" `"%1`"")
    Check 'the game was not touched' (-not (Test-Path -LiteralPath "$game\scripts\vcl.luau"))
    $c = Install $Setup "/game=`"$game`""
    Check 'again, with the game: the mod is installed' ($c -eq 0 -and (Test-Path -LiteralPath "$game\scripts\vcl.luau") -and (Test-Path -LiteralPath "$game\vcl-installed.json")) $c
    Check 'the other mod is as it was' ([IO.File]::ReadAllText("$game\scripts\other_mod.luau") -eq 'other')
    Remove-Item -LiteralPath "$app\VCL.Core.dll" -Force -Confirm:$false; [IO.File]::WriteAllText("$app\payload\studio\index.html", 'spoiled', $utf8)
    $c = Install $Setup
    Check 'installing again repairs missing and spoiled files' ($c -eq 0 -and @(Whole).Count -eq 0) "$c $(Whole)"
    $c = Install $Setup "/game=`"$run\no vise`""
    Check 'a folder without VISE: the program is installed, the exit code says that the mod is not' ($c -eq 10) $c
    $open = New-Object Threading.Mutex $false, 'Local\VCL-Desktop-Open'
    $c = Install $Setup; $open.Dispose()
    Check 'refuses while VCL Desktop is open' ($c -ne 0) $c
    if ($newer = Get-Item -LiteralPath "$PSScriptRoot\run\VCL-Setup-newer.exe" -ErrorAction SilentlyContinue) {
        $c = Install $newer.FullName
        Check 'a newer version takes the place of the old one' ($c -eq 0 -and (Get-ItemProperty -LiteralPath $keys[0]).DisplayVersion -eq '0.2.0' -and @(Whole).Count -eq 0) $c
    } else { 'skip  update: build tests\run\VCL-Setup-newer.exe first (see docs\BUILDING.md)' }
    $a = "$run\answer.txt"
    $p = Start-Process -FilePath "$app\VCL.exe" -ArgumentList '--where', '--answer', "`"$a`"" -PassThru -Wait
    $l = [IO.File]::ReadAllLines($a)
    Check 'the program knows where the mod is' ($p.ExitCode -eq 0 -and $l[1] -eq $game -and $l[2] -eq '0.2.0') ($l -join ' | ')
} finally {
    if (Test-Path -LiteralPath "$app\unins000.exe") {
        [void](Start-Process -FilePath "$app\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$run\uninstall.log`"" -PassThru -Wait)
        for ($i = 0; $i -lt 100 -and ((Test-Path -LiteralPath $keys[0]) -or (Test-Path -LiteralPath $app)); $i++) { Start-Sleep -Milliseconds 100 }
        $removed = $true
    }
}
Check 'the program is gone' ($removed -and -not (Test-Path -LiteralPath $app)) ((Get-ChildItem -LiteralPath $app -Recurse -ErrorAction SilentlyContinue).FullName)
foreach ($k in $keys) { Check "nothing is left in $($k.Substring(0, [Math]::Min(40, $k.Length)))..." (-not (Test-Path -LiteralPath $k)) }
Check 'the data of the player are still there' ((Test-Path -LiteralPath "$data\mine.txt") -and (Test-Path -LiteralPath "$data\settings.json"))
Check 'the mod and the other mod are still in the game' ((Test-Path -LiteralPath "$game\scripts\vcl.luau") -and (Test-Path -LiteralPath "$game\scripts\other_mod.luau"))
"setup: $script:bad failed"
exit [int]($script:bad -gt 0)
