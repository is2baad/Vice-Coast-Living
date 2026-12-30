# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# The health check of Vice Coast Living: versions, files, what VCL keeps, the last start in the log. It changes nothing.
#   Check-VCL.ps1 -Target "D:\Games\MyGame"        exit code 0 when all is well, 1 when something needs you
param([string]$Target = '')
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath "$PSScriptRoot\VCL-Common.ps1")) { Write-Host 'Some files are missing next to this script. Extract the whole archive, then start again.'; exit 1 }
. "$PSScriptRoot\VCL-Common.ps1"
trap { Write-Surprise $_; exit 1 }
$script:todo = 0
function Good([string]$s) { Write-Host "  ok      $s" }
function Note([string]$s) { Write-Host "  note    $s" }
function Bad([string]$s) { $script:todo++; Write-Host "  TO DO   $s" }
function Few($names) { $l = @($names | Sort-Object); ($l | Select-Object -First 4) -join ', '; if ($l.Count -gt 4) { "and $($l.Count - 4) more" } }

if (-not $Target) { $Target = Read-Host 'Folder of the game (the one that holds the "scripts" folder of VISE)' }
$found = Find-Game $Target
if (-not $found.path) { Write-Host $found.why; exit 1 }
$game = $found.path; $scripts = "$game\scripts"
Write-Host "Vice Coast Living, health check of $game (nothing is changed)"

Write-Host ''; Write-Host 'VISE'
$v = Test-Vise (Get-Vise $game)
if (-not $v.ok) { Bad ($v.text + ' Update VISE.') } elseif ($v.fine) { Good $v.text } else { Note $v.text }

Write-Host ''; Write-Host 'Files of VCL'
foreach ($f in $Record, $Journal) { if (Test-Path -LiteralPath "$game\$f" -PathType Leaf) { [IO.File]::Open("$game\$f", 'Open', 'Read', 'ReadWrite, Delete').Dispose() } }     # held, it would read as if VCL were not there
$recordPath = "$game\$Record"; $record = Read-Json $recordPath; $files = if ($record) { Read-Files $record.files } else { @{} }
if (Test-Path -LiteralPath "$game\$Journal") { Bad 'An installation was stopped half way: VCL does not start. Do not save the game in that state. Run Install-VCL.cmd again, or Restore-VCL.cmd to go back.' }
if ($files.Count) {
    $missing = @(); $changed = @(); $held = @()
    foreach ($n in $files.Keys) { $p = "$scripts\$n"; if (-not (Test-Path -LiteralPath $p)) { $missing += $n } else { try { if ((Get-Hash $p) -ne $files[$n]) { $changed += $n } } catch { $held += $n } } }
    if ($held.Count) { Bad ("$($held.Count) file(s) could not be read, another program uses them: " + ((Few $held) -join ' ') + '. Close that program, then check again.') }
    if ($missing.Count) { Bad ("$($missing.Count) file(s) missing: " + ((Few $missing) -join ' ') + '. Run Install-VCL.cmd again.') }
    if ($changed.Count) { Bad ("$($changed.Count) file(s) changed since the installation: " + ((Few $changed) -join ' ') + '. If it was not you, run Install-VCL.cmd again.') }
    if (-not $missing.Count -and -not $changed.Count -and -not $held.Count) { Good "VCL $($record.version), $($files.Count) files, all as installed." }
    $extra = @(Get-ChildItem -LiteralPath "$scripts\lib" -File -Filter 'vcl_*.luau' | Where-Object { -not $files.ContainsKey("lib\$($_.Name)") } | ForEach-Object { $_.Name })
    if ($extra.Count) { Note ('Not part of this version, in scripts\lib: ' + ((Few $extra) -join ' ')) }
    $here = Join-Path (Split-Path -Parent $PSScriptRoot) 'VERSION'
    if (Test-Path -LiteralPath $here) { $mine = ([IO.File]::ReadAllText($here)).Trim(); if ($mine -ne [string]$record.version) { Note "This folder holds VCL $mine, the game has $($record.version)." } }
} elseif (Test-Path -LiteralPath "$scripts\vcl.luau") { Note 'VCL is there, but not from the installer: its files cannot be compared.' }
else { Bad 'VCL is not installed here. Run Install-VCL.cmd.' }
$wrong = @(Get-ChildItem -LiteralPath $scripts -File -Filter 'vcl_*.luau' | Where-Object { $_.Name -notmatch '^(vcl|vcl_garage_shelf_[1-9])\.luau$' } | ForEach-Object { $_.Name })
if ($wrong.Count) { Bad ('In the wrong folder: ' + ((Few $wrong) -join ' ') + '. These files belong in scripts\lib, not directly in scripts.') }

Write-Host ''; Write-Host 'What VCL keeps (scripts\.data\vcl.json: settings, homes made at doors, exchange with the Studio)'
$data = "$scripts\.data\vcl.json"
$copies = @(Get-ChildItem -LiteralPath "$scripts\.data" -File -Filter 'vcl.json.before-*' -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
if (-not (Test-Path -LiteralPath $data -PathType Leaf)) { Note 'Not there yet: it appears once VCL has run in the game.' }
else {
    $text = [IO.File]::ReadAllText($data); $size = (Get-Item -LiteralPath $data -Force).Length; $value = $null
    Add-Type -AssemblyName System.Web.Extensions
    $reader = New-Object Web.Script.Serialization.JavaScriptSerializer; $reader.MaxJsonLength = [int]::MaxValue; $reader.RecursionLimit = 200
    if ($text.TrimStart([char]0xFEFF, ' ', "`t", "`r", "`n").StartsWith('{')) { try { $value = $reader.DeserializeObject($text) } catch { $value = $null } }
    if ($value -isnot [Collections.IDictionary]) {
        Bad 'This file is damaged. VCL then leaves your bank alone and cannot keep anything. Do not start the game: see TROUBLESHOOTING.md, "vcl.json is damaged".'
        if ($copies.Count) { Note "The latest copy next to it: $($copies[0].Name)" } else { Note 'There is no copy next to it. A copy may be in a vcl-backup folder of the game.' }
    } else {
        Good ('Readable, {0} KB of the 64 KB VISE allows.' -f [Math]::Ceiling($size / 1024))
        if ($size -gt 58000) { Bad 'It is almost full: VISE would refuse to write more. In the Studio, plans that wait for the game take most of the room: import them in the game.' }
        $trial = $value['vcl_trial']
        if ($trial -is [Collections.IDictionary] -and $trial['on'] -eq $true) { Note 'Trial mode is ON: a pretend balance, and your real homes are not shown. To leave it: python tools\vcl_trial.py off' }
        $box = $value[$(if ($trial -is [Collections.IDictionary] -and $trial['on'] -eq $true) { 'vcl_studio_trial' } else { 'vcl_studio' })]
        if ($box -is [Collections.IDictionary] -and $box['inbox'] -is [Collections.IDictionary] -and $box['inbox'].Count) { Note "$($box['inbox'].Count) plan(s) of the Studio wait to be imported in the game." }
    }
}

$looks = 0; $size = 0
foreach ($f in @(Find-Kept $game | Where-Object { $_ -ne $data })) {
    $name = Split-Path $f -Leaf; $of = Read-Json $f
    if ($null -eq $of) { Bad "$name (looks of the cars in your garages) is damaged. Its other copy is used. Close the game, then run Restore-Garage.cmd." }
    else { $size += (Get-Item -LiteralPath $f -Force).Length; $looks += @($of.PSObject.Properties | Where-Object { $_.Name -cmatch '^c1\.' }).Count }
}
if ($size) { Good ('The looks of the cars in your garages: {0} copies, {1} KB of {2}.' -f $looks, [Math]::Ceiling($size / 1024), (64 * @($files.Keys | Where-Object { $_ -like 'vcl_garage_shelf_*' }).Count)) }

Write-Host ''; Write-Host 'The last start of the game (vise.log)'
$log = "$game\vise.log"
if (-not (Test-Path -LiteralPath $log -PathType Leaf)) { Note 'There is no log: the game was not started with VISE yet, or VISE writes it elsewhere.' }
else {
    $r = New-Object IO.StreamReader ([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'))
    $ready = $false; $bad = @{}; $heap = 0; $image = $false; $unread = $false
    try {
        while ($null -ne ($l = $r.ReadLine())) {
            if ($l.Contains('vise_core bootstrap started')) { $ready = $false; $bad = @{}; $heap = 0; $image = $false; $unread = $false }
            elseif ($l.Contains('matched target image')) { $image = $true }
            elseif ($l.Contains('VCL|CORE|READY')) { $ready = $true; $bad = @{}; $unread = $false }
            elseif ($l.Contains('VCL|KEPT|UNREADABLE')) { $unread = $true }
            elseif ($l -match '(VCL\|[A-Z]+(?:\|[A-Z]+)*\|ERROR\|?.{0,110})' -or $l -match '((?:\[ERROR\]|error).{0,40}vcl.{0,110})') { $bad[$Matches[1]] = 1 }
            elseif ($l.Contains('Luau heap near its')) { $heap++ }
        }
    } finally { $r.Dispose() }
    Good ('Written on {0:yyyy-MM-dd HH:mm}.' -f (Get-Item -LiteralPath $log).LastWriteTime)
    if (-not $image) { Bad 'VISE did not recognise this version of the game ("matched target image" is not in its log). See the instructions of VISE.' }
    $since = (Test-Path -LiteralPath $recordPath) -and (Get-Item -LiteralPath $log).LastWriteTimeUtc -lt (Get-Item -LiteralPath $recordPath).LastWriteTimeUtc
    if ($since) { Note 'The game was not started since VCL was installed: these lines are about the time before. Start it, load a save, then check again.' }
    if ($ready) { Good 'VCL started.' } elseif ($image -and -not $since) { Bad 'VCL did not start (no line VCL|CORE|READY). Run Install-VCL.cmd again, then start the game and load a save.' }
    if ($unread) { Bad 'VCL could not write what it keeps (VCL|KEPT|UNREADABLE). See TROUBLESHOOTING.md, "vcl.json is damaged".' }
    if ($bad.Count) { Note "$($bad.Count) different error line(s). Please add them to a report:"; $bad.Keys | Sort-Object | Select-Object -First 5 | ForEach-Object { Write-Host "            $_" } }
    if ($heap) { Note "The memory VISE gives to a script was almost full $heap time(s) (the log does not say which script)." }
}

Write-Host ''; Write-Host 'VCL Studio (this folder)'
$note = Join-Path (Split-Path -Parent $PSScriptRoot) 'studio\storage-path.txt'
if (Test-Path -LiteralPath $note -PathType Leaf) {
    $place = ([IO.File]::ReadAllLines($note) | Select-Object -First 1)
    if ("$place".Trim() -eq $data) { Good 'It knows where this game is.' } else { Note "It is linked to another place: $place" }
} else { Note 'It is not linked to a game. The installer does it, or drop scripts\.data\vcl.json on studio\Start-VCL-Studio.cmd.' }
$python = $false
foreach ($c in @('python'), @('py', '-3')) {
    try { $null = & cmd /c "$($c -join ' ') -c ""import sys; sys.exit(sys.version_info < (3, 8))"" 2>nul"; if ($LASTEXITCODE -eq 0) { $python = $true; break } } catch { }
}
if ($python) { Good 'Python was found: the link with the game works.' } else { Note 'Python 3.8 or later was not found: the Studio works, without its link with the game.' }

Write-Host ''
if ($script:todo) { Write-Host "$($script:todo) thing(s) TO DO, see above. Nothing was changed."; exit 1 }
Write-Host 'All is well. Nothing was changed.'
exit 0
