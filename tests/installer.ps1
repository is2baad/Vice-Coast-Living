# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests install\Install-VCL.ps1 and install\Check-VCL.ps1 on made-up game folders in the temporary folder. Exit code 1 when one check fails.
param([string]$Root = (Split-Path -Parent $PSScriptRoot), [int]$Part = 0)
$ErrorActionPreference = 'Stop'
if (-not $Part) {                                        # every part at the same time, each with its own folders
    $jobs = 1..10 | ForEach-Object {
        $i = New-Object Diagnostics.ProcessStartInfo 'powershell', "-NoProfile -ExecutionPolicy Bypass -File ""$PSCommandPath"" -Root ""$($Root.TrimEnd('\'))"" -Part $_"
        $i.UseShellExecute = $false; $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true; $i.CreateNoWindow = $true
        $p = [Diagnostics.Process]::Start($i); @{ p = $p; out = $p.StandardOutput.ReadToEndAsync(); err = $p.StandardError.ReadToEndAsync() }
    }
    $ok = 0; $no = 0
    foreach ($j in $jobs) {
        $j.p.WaitForExit(); $text = $j.out.Result + $j.err.Result
        if ($text -match 'installer: (\d+) passed, (\d+) failed') { $ok += [int]$Matches[1]; $no += [int]$Matches[2] } else { $no++ }
        $text -split "`r?`n" | Where-Object { $_ -and $_ -notmatch '^installer: ' } | ForEach-Object { Write-Host $_ }
    }
    Write-Host ("installer: {0} passed, {1} failed" -f $ok, $no)
    if ($no) { exit 1 }
    exit 0
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('vcl test ' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$game = Join-Path $work ('My game ' + [char]0xE9)
$pack = $newPack = Join-Path $work 'the package'                    # a copy: the installer writes one line in its own studio folder
$script = Join-Path $pack 'install\Install-VCL.ps1'
$bad = 0; $n = 0
function Check([string]$what, [bool]$ok) { $script:n++; if (-not $ok) { $script:bad++; Write-Host "FAIL $what"; if ($script:out) { Write-Host "     $($script:out)" } } }
function Run { $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script @args; $script:code = $LASTEXITCODE; return ($out -join "`n") }
function Health { $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $pack 'install\Check-VCL.ps1') @args; $script:code = $LASTEXITCODE; return ($out -join "`n") }
function Tree([string]$of = $game, [string]$but = '^$') { @(Get-ChildItem -LiteralPath $of -Recurse -File -Force | Where-Object { $_.FullName.Substring($of.Length + 1) -notmatch $but } | ForEach-Object { $_.FullName.Substring($of.Length + 1) + ':' + (Get-FileHash -LiteralPath $_.FullName).Hash } | Sort-Object) -join "`n" }
$others = '^(vcl-|scripts\\vcl(_garage_shelf_\d)?\.luau|scripts\\lib\\vcl_|scripts\\vcl_assets\\)'        # everything that is not the installer's business
function New-Game([string]$name, [string]$vise = '0.9.7') {
    $g = Join-Path $work $name
    [void][IO.Directory]::CreateDirectory("$g\scripts\lib"); [void][IO.Directory]::CreateDirectory("$g\scripts\.data")
    [IO.File]::WriteAllText("$g\scripts\lib\ui_kit.luau", '-- vise'); [IO.File]::WriteAllText("$g\scripts\other_mod.luau", 'other')
    [IO.File]::WriteAllText("$g\scripts\.data\vcl.json", '{"vcl_remote":{"format":1,"next":2,"homes":[]},"player":"mine"}'); [IO.File]::WriteAllText("$g\scripts\.data\other_mod.json", '{}')
    if ($vise) { [IO.File]::WriteAllText("$g\vise-bundle.json", "{ ""version"": ""$vise"" }") }
    return $g
}
function Sum-Package([string]$p) {
    if (-not (Test-Path -LiteralPath "$p\SHA256SUMS.txt")) { return }
    $l = @(Get-ChildItem -LiteralPath $p -Recurse -File | Where-Object { $_.Name -notin 'SHA256SUMS.txt', 'storage-path.txt' } | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant() + '  ' + $_.FullName.Substring($p.Length + 1).Replace('\', '/') })
    [IO.File]::WriteAllText("$p\SHA256SUMS.txt", ($l -join "`n") + "`n")
}
$mods = { param($g) @(Get-ChildItem -LiteralPath "$g\scripts\lib" -Filter 'vcl_*.luau' -File).Count }
try {
    New-Item -ItemType Directory -Path "$pack\studio" -Force | Out-Null
    foreach ($piece in 'install', 'core', 'scripts', 'VERSION', 'SHA256SUMS.txt') { if (Test-Path -LiteralPath (Join-Path $Root $piece)) { Copy-Item -LiteralPath (Join-Path $Root $piece) -Destination $pack -Recurse } }
    if (Test-Path -LiteralPath "$pack\SHA256SUMS.txt") { Sum-Package $pack }          # of what was copied here
    $packLib = if (Test-Path -LiteralPath "$pack\scripts\lib") { "$pack\scripts\lib" } else { "$pack\core" }
    $packTop = Split-Path -Parent $packLib; if ($packLib -like '*\core') { $packTop = $packLib }
    if ($Part -eq 1) {
    New-Item -ItemType Directory -Path "$game\scripts\lib" -Force | Out-Null
    'other' | Set-Content -LiteralPath "$game\scripts\other_mod.luau"
    $empty = Tree
    $out = Run -Target $game
    Check 'without VISE: refused, nothing changed' ($code -eq 1 -and $out -match 'VISE was not found' -and (Tree) -eq $empty)
    '-- vise' | Set-Content -LiteralPath "$game\scripts\lib\ui_kit.luau"
    $before = Tree
    $out = Run -Target $game -Uninstall
    Check 'uninstall before any installation: refused, nothing changed' ($code -eq 1 -and (Tree) -eq $before)
    '{ "version": "0.9.5" }' | Set-Content -LiteralPath "$game\vise-bundle.json"
    $before = Tree
    $out = Run -Target $game
    Check 'VISE too old: refused, nothing changed' ($code -eq 1 -and $out -match 'too old' -and (Tree) -eq $before)
    '{ "version": "0.9.7" }' | Set-Content -LiteralPath "$game\vise-bundle.json"
    'an old one' | Set-Content -LiteralPath "$game\scripts\vcl.luau"
    $out = Run -Target $game
    Check 'installed' ($code -eq 0 -and $out -match 'is installed')
    $src = @(Get-ChildItem -LiteralPath (Join-Path $Root 'core') -Filter 'vcl*.luau' -File -ErrorAction SilentlyContinue)
    if ($src.Count) { Check 'every module is there' (@(Get-ChildItem -LiteralPath "$game\scripts\lib" -Filter 'vcl_*.luau').Count -eq $src.Count - 1) }
    Check 'the Studio knows where the exchange file is' ((Get-Content -LiteralPath "$pack\studio\storage-path.txt" -Encoding UTF8) -eq "$game\scripts\.data\vcl.json")
    Check 'the shelves of the garages are beside vcl.luau' (@(Get-ChildItem -LiteralPath "$game\scripts" -Filter 'vcl_garage_shelf_*.luau' -File).Count -eq 6)
    Check 'the sounds are there' (Test-Path -LiteralPath "$game\scripts\vcl_assets\door-close.wav")
    $copies = @(Get-ChildItem -LiteralPath $game -Directory -Filter 'vcl-backup-*')
    Check 'the file it replaced is kept' ($copies.Count -eq 1 -and (Get-Content -LiteralPath (Join-Path $copies[0].FullName 'vcl.luau')) -eq 'an old one')
    $first = Tree
    $out = Run -Target "$game\scripts"
    Check 'again, given the scripts folder: nothing to do' ($code -eq 0 -and $out -match ' 0 written' -and (Tree) -eq $first)
    Check 'check says complete' ((Run -Target $game -Check) -match '0 missing, 0 changed')
    'mine' | Add-Content -LiteralPath "$game\scripts\lib\vcl_hud.luau"
    Check 'check sees a changed file' ((Run -Target $game -Check) -match '1 changed')
    # a damaged record must never lead outside our own files
    $rec = Get-Content -LiteralPath "$game\vcl-installed.json" -Raw | ConvertFrom-Json
    $rec.files | Add-Member -NotePropertyName 'other_mod.luau' -NotePropertyValue (Get-FileHash -LiteralPath "$game\scripts\other_mod.luau").Hash
    $rec.files | Add-Member -NotePropertyName 'lib\ui_kit.luau' -NotePropertyValue (Get-FileHash -LiteralPath "$game\scripts\lib\ui_kit.luau").Hash
    $rec | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$game\vcl-installed.json" -Encoding UTF8
    $out = Run -Target $game -Uninstall -Yes
    Check 'uninstalled' ($code -eq 0 -and -not (Test-Path -LiteralPath "$game\scripts\vcl.luau") -and -not (Test-Path -LiteralPath "$game\scripts\vcl_assets"))
    Check 'a file changed by the player is kept and named' ((Test-Path -LiteralPath "$game\scripts\lib\vcl_hud.luau") -and $out -match 'vcl_hud')
    Check 'another mod and VISE are untouched' ((Test-Path -LiteralPath "$game\scripts\other_mod.luau") -and (Test-Path -LiteralPath "$game\scripts\lib\ui_kit.luau"))

    }
    if ($Part -eq 2) {
    # ---- the folder that is given ----
    $g = New-Game ("L'appli [test] & " + [char]0xE9 + [char]0xE8 + ' 100% #1')
    $start = Tree $g
    foreach ($wrong in @((Join-Path $work 'nowhere'), 'is not there|does not exist'), @($pack, 'folder of VCL itself|not found'), @($work, 'give that folder')) {
        $out = Run -Target $wrong[0]
        Check "wrong folder, refused: $($wrong[1])" ($code -eq 1 -and $out -match $wrong[1] -and $out -match 'Nothing was changed')
    }
    [IO.File]::WriteAllText("$g\game.exe", 'x'); $start = Tree $g
    $out = Run -Target "$g\game.exe"
    Check 'a file of the game given, and a name with brackets, &, % and accents: installed' ($code -eq 0 -and $out -match 'is installed' -and (Test-Path -LiteralPath "$g\scripts\vcl.luau"))
    Check 'a first installation leaves no copy of an earlier version' (-not @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-backup-*').Count)
    Check 'what VCL keeps, the other mods and VISE: the same' ((Tree $g $others) -eq $start)
    $out = Run -Target $g -Restore
    Check 'nothing to go back to: said, nothing changed' ($code -eq 1 -and $out -match 'no copy of an earlier version')
    $out = Run -Target $g -Uninstall -Yes
    Check 'removed: the folder is as before, and vcl.json has a copy' ($code -eq 0 -and (Tree $g '^vcl-removed-') -eq $start -and @(Get-ChildItem -LiteralPath $g -Recurse -Filter 'vcl.json' -File).Count -eq 2)

    # ---- the launcher ----
    $cmd = & cmd /c "echo.| ""$pack\install\Install-VCL.cmd"" ""$g\""" 2>&1 | Out-String
    Check 'dropped on Install-VCL.cmd, with a last \' ($cmd -match 'is installed' -and (Test-Path -LiteralPath "$g\scripts\vcl.luau"))
    $cmd = & cmd /c "(echo.&echo YES)| ""$pack\install\Uninstall-VCL.cmd"" ""$g""" 2>&1 | Out-String
    Check 'dropped on Uninstall-VCL.cmd' ($cmd -match 'VCL is removed' -and (Tree $g '^vcl-removed-') -eq $start)
    [void][IO.Directory]::CreateDirectory("$work\alone"); Copy-Item -LiteralPath "$pack\install\Install-VCL.cmd" -Destination "$work\alone"
    $cmd = & cmd /c "echo.| ""$work\alone\Install-VCL.cmd"" ""$g""" 2>&1 | Out-String
    Check 'started from inside the archive: said' ($cmd -match 'Extract the whole archive' -and (Tree $g '^vcl-removed-') -eq $start)

    }
    if ($Part -eq 3) {
    # ---- the version of VISE ----
    $now = [regex]::Escape(([IO.File]::ReadAllText((Join-Path $Root 'VERSION'))).Trim())
    foreach ($case in @('', 'could not be read', 0), @('1.0.0', 'was not tried in the game with VISE 1.0.0', 0), @('1.3', 'was not tried in the game', 0), @('1.2', "VCL $now is installed", 0), @('1.2.0', "VCL $now is installed", 0), @('1.1.0', "VCL $now is installed", 0), @('0.10.0-beta.2', 'was not tried in the game', 0), @('0.9.6', 'too old', 1), @('soon', 'could not be read', 0)) {
        $v = New-Game ("vise [$($case[0])]") $case[0]
        $out = Run -Target $v
        Check "VISE '$($case[0])': $($case[1])" ($code -eq $case[2] -and $out -match $case[1] -and (Test-Path -LiteralPath "$v\scripts\vcl.luau") -eq ($case[2] -eq 0))
    }
    $v = New-Game 'vise log' ''; [IO.File]::WriteAllText("$v\vise.log", "[INFO] vise_core bootstrap started; version=0.9.4; root=x`n")
    $out = Run -Target $v
    Check 'an old VISE that only its log tells: refused' ($code -eq 1 -and $out -match '0\.9\.4 is too old')

    # ---- a package that is not whole ----
    if (Test-Path -LiteralPath "$pack\SHA256SUMS.txt") {
        $g2 = New-Game 'not whole'; $start = Tree $g2
        $one = "$packLib\vcl_hud.luau"; $keep = [IO.File]::ReadAllBytes($one)
        [IO.File]::WriteAllText($one, '-- cut'); $out = Run -Target $g2
        Check 'a damaged file in the package: refused, nothing changed' ($code -eq 1 -and $out -match 'damaged: lib\\vcl_hud' -and (Tree $g2) -eq $start)
        [IO.File]::Delete($one); $out = Run -Target $g2
        Check 'a file missing in the package: refused, nothing changed' ($code -eq 1 -and $out -match 'missing: lib\\vcl_hud' -and (Tree $g2) -eq $start)
        [IO.File]::WriteAllBytes($one, $keep)
    }

    }
    # ---- an older version, for the parts below ----
    if ($Part -ge 4) {
    $oldPack = Join-Path $work 'the older package'
    Copy-Item -LiteralPath $newPack -Destination $oldPack -Recurse
    $oldLib = $packLib.Replace($newPack, $oldPack)
    [IO.File]::WriteAllText("$oldPack\VERSION", "0.0.9`n"); [IO.File]::AppendAllText("$oldLib\vcl_hud.luau", "`n-- as it was"); [IO.File]::WriteAllText("$oldLib\vcl_gone.luau", '-- only in the older one')
    [IO.File]::AppendAllText(($(if ($oldLib -like '*\core') { $oldLib } else { Split-Path -Parent $oldLib })) + '\vcl.luau', "`n-- as it was")
    [IO.File]::Delete("$oldLib\vcl_plot.luau"); Sum-Package $oldPack
    }
    # ---- the older version, then this one, then back ----
    if ($Part -eq 4) {
    $g = New-Game 'up and back'; $start = Tree $g
    $script = "$oldPack\install\Install-VCL.ps1"; $out = Run -Target $g
    $asOld = Tree $g '^vcl-backup'
    Check 'the older version is in' ($code -eq 0 -and $out -match '0\.0\.9 is installed')
    [IO.File]::SetAttributes("$g\scripts\lib\vcl_hud.luau", 'ReadOnly'); [IO.File]::SetAttributes("$g\scripts\vcl.luau", 'ReadOnly, Hidden')
    [IO.File]::WriteAllText("$g\scripts\lib\vcl_mine.luau", '-- of the player')
    $script = "$newPack\install\Install-VCL.ps1"; $out = Run -Target $g
    $asNew = Tree $g '^vcl-backup'
    Check 'over it, with files that are read-only: installed' ($code -eq 0 -and $out -match 'it replaces 0\.0\.9' -and (Run -Target $g -Check) -match '0 missing, 0 changed')
    Check 'the module this version no longer has is gone, the new one is there' (-not (Test-Path -LiteralPath "$g\scripts\lib\vcl_gone.luau") -and (Test-Path -LiteralPath "$g\scripts\lib\vcl_plot.luau"))
    Check 'a file of the player is left and named' ($out -match 'vcl_mine\.luau' -and (Test-Path -LiteralPath "$g\scripts\lib\vcl_mine.luau"))
    [IO.File]::Delete("$g\scripts\lib\vcl_mine.luau"); $asNew = Tree $g '^vcl-backup'
    [IO.File]::WriteAllText("$g\scripts\.data\vcl.json", '{"changed":"since"}')
    $kept = Tree $g $others
    $out = Run -Target $g -Restore
    $same = { param($a) (($a -split "`n") -notmatch '\.data\\vcl\.json') -join "`n" }
    Check 'back to the older version, file for file' ($code -eq 0 -and $out -match '0\.0\.9 is back' -and (& $same (Tree $g '^vcl-backup')) -eq (& $same $asOld))
    Check 'and what VCL keeps stayed as it is now' ((Tree $g $others) -eq $kept)
    $out = Run -Target $g -Restore
    Check 'once more: the newer one again' ($code -eq 0 -and (& $same (Tree $g '^vcl-backup')) -eq (& $same $asNew))
    $copies = @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-backup-*' | Sort-Object Name)
    $out = Run -Target $g -Restore -From $copies[0].Name
    Check 'a copy chosen by its name' ($code -eq 0 -and $out -match '0\.0\.9 is back')
    foreach ($evil in '..', '..\vcl-backup-20260101-000000', 'scripts', 'vcl-backup-20260101-000000') { $now = Tree $g; $out = Run -Target $g -Restore -From $evil; Check "a copy that is not one ($evil): refused" ($code -eq 1 -and (Tree $g) -eq $now) }
    [IO.File]::WriteAllText("$($copies[0].FullName)\lib\vcl_hud.luau", 'x'); $now = Tree $g; $out = Run -Target $g -Restore -From $copies[0].Name
    Check 'a damaged copy: refused, nothing changed' ($code -eq 1 -and $out -match 'damaged' -and (Tree $g) -eq $now)

    # ---- over the layout of a computer where the mod is written ----
    $g = New-Game 'development'
    [void][IO.Directory]::CreateDirectory("$g\scripts\vcl_assets")
    foreach ($f in Get-ChildItem -LiteralPath $oldLib -Filter 'vcl_*.luau' -File) { [IO.File]::Copy($f.FullName, "$g\scripts\lib\$($f.Name)", $true) }
    [IO.File]::WriteAllText("$g\scripts\vcl.luau", '-- in the making'); [IO.File]::WriteAllText("$g\scripts\lib\vcl_builder.luau", 'return true'); [IO.File]::WriteAllText("$g\scripts\room.luau", '-- another script of the author')
    [IO.File]::WriteAllText("$g\scripts\vcl_assets\own.png", 'x'); $kept = Tree $g '^(vcl-|scripts\\vcl(_garage_shelf_\d)?\.luau|scripts\\lib\\vcl_(?!builder|gone)|scripts\\vcl_assets\\(?!own))'
    $out = Run -Target $g
    Check 'over files that no installer noted: installed, the others named' ($code -eq 0 -and $out -match 'vcl_builder\.luau' -and (Tree $g '^(vcl-|scripts\\vcl(_garage_shelf_\d)?\.luau|scripts\\lib\\vcl_(?!builder|gone)|scripts\\vcl_assets\\(?!own))') -eq $kept)
    $out = Run -Target $g -Restore
    Check 'and back' ($code -eq 0 -and [IO.File]::ReadAllText("$g\scripts\vcl.luau") -eq '-- in the making')

    }
    if ($Part -eq 5) {
    # ---- something in the way ----
    $script = "$oldPack\install\Install-VCL.ps1"; $g = New-Game 'in the way'; $null = Run -Target $g; $now = Tree $g; $script = "$newPack\install\Install-VCL.ps1"
    $lock = [IO.File]::Open("$g\scripts\lib\vcl_hud.luau", 'Open', 'Read', 'Read')
    try { $out = Run -Target $g } finally { $lock.Dispose() }
    Check 'a file held by another program: refused, nothing changed' ($code -eq 1 -and $out -match 'Nothing was changed' -and (Tree $g) -eq $now)
    [IO.File]::Delete("$g\scripts\lib\vcl_plot.luau"); [void][IO.Directory]::CreateDirectory("$g\scripts\lib\vcl_plot.luau"); $now = Tree $g
    $out = Run -Target $g
    Check 'a folder where a file must go: refused, nothing changed' ($code -eq 1 -and (Tree $g) -eq $now)
    [IO.Directory]::Delete("$g\scripts\lib\vcl_plot.luau")
    # a refusal in the middle: a folder under the name of a file being written
    $late = "$g\scripts\lib\vcl_windows.luau"; $sources = "$g\scripts\lib\vcl_windows.luau.vcl-new"
    if (Test-Path -LiteralPath $late) { [IO.File]::Delete($late) }; $now = Tree $g; [void][IO.Directory]::CreateDirectory($sources)
    $out = Run -Target $g
    Check 'a refusal in the middle: what was there is back' ($code -eq 1 -and $out -match 'back as it was' -and (Tree $g '^vcl-backup') -eq (($now -split "`n") -notmatch '^vcl-backup' -join "`n"))
    [IO.Directory]::Delete($sources)
    # another program ends while the list is read: its path is there, then gone
    $said = & {
        . "$pack\install\VCL-Common.ps1"
        function Get-Process { $o = New-Object PSObject -Property @{ ProcessName = 'another'; looked = 0 }
            Add-Member -InputObject $o -MemberType ScriptProperty -Name Path -Value { $this.looked++; if ($this.looked -eq 1) { 'D:\My Game\another.exe' } } -PassThru }
        try { "none:$(Find-Running $g)" } catch { "stopped: $_" }
    }
    Check 'a program that ends while it is looked at stops nothing' ($said -eq 'none:')
    # the game is running
    $exe = "$g\game.exe"; Copy-Item -LiteralPath "$env:SystemRoot\System32\PING.EXE" -Destination $exe
    $p = Start-Process -FilePath $exe -ArgumentList '-n 60 127.0.0.1' -PassThru -WindowStyle Hidden; $now = Tree $g
    try { foreach ($how in @(), @('-Uninstall'), @('-Restore')) { $out = Run -Target $g @how; Check "the game is running, refused: install $how" ($code -eq 1 -and $out -match 'Close the game first \(game is running\)' -and (Tree $g) -eq $now) } }
    finally { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
    # the same, started under another name of the same folder
    $null = & cmd /c "mklink /J ""$work\another name"" ""$g"""; $p = Start-Process -FilePath "$work\another name\game.exe" -ArgumentList '-n 60 127.0.0.1' -PassThru -WindowStyle Hidden; $now = Tree $g
    try { $out = Run -Target $g; Check 'the game is running under another path of the same folder: refused' ($code -eq 1 -and $out -match 'Close the game first' -and (Tree $g) -eq $now) }
    finally { Stop-Process -Id $p.Id -Force; $p.WaitForExit(); [IO.Directory]::Delete("$work\another name") }

    }
    if ($Part -eq 8) {
    # ---- before VCL is removed: what is said, what is copied, and the questions ----
    function New-Save([string]$top, [string]$name) { [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$top\$name")); [IO.File]::WriteAllText("$top\$name", "of $name") }
    function By-Hand([string]$g, [string[]]$say) { return (& cmd /c "($(($say | ForEach-Object { "echo.$_" }) -join '&'))| ""$pack\install\Uninstall-VCL.cmd"" ""$g""" 2>&1 | Out-String) }
    $mine = "$work\My saves " + [char]0xE9; foreach ($f in 'slot 1\v3\0', 'slot 1\v3\manifest', 'slot 15\v1897\0', 'profile.dat', '.hidden\x') { New-Save $mine $f }
    [IO.File]::SetAttributes("$mine\slot 1\v3\0", 'ReadOnly'); [IO.File]::SetAttributes("$mine\profile.dat", 'Hidden'); $theirs = Tree $mine
    $g = New-Game 'asks first'; $start = Tree $g; $null = Run -Target $g; $asIs = Tree $g
    foreach ($word in 'no', '', 'y') {
        $out = By-Hand $g '', $word
        Check "answered '$word': nothing is removed" ($out -match 'nothing was removed' -and $out -notmatch 'VCL is removed' -and (Tree $g '^vcl-removed-') -eq $asIs)
    }
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script -Target $g -Uninstall 2>&1 | Out-String
    Check 'nobody to answer: nothing is removed' ($out -match 'nothing was removed' -and (Tree $g '^vcl-removed-') -eq $asIs)
    $out = Run -Target $g -Uninstall -Yes
    Check 'the risk for the homes is said first' ($code -eq 0 -and $out.IndexOf('can lose your homes for good') -ge 0 -and $out.IndexOf('can lose your homes for good') -lt $out.IndexOf('VCL is removed'))
    Check 'no folder given: said, and VCL can still be removed' ($out -match 'story saves were NOT copied' -and (Tree $g '^vcl-removed-') -eq $start)
    $made = @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-removed-*' | Sort-Object Name)
    Check 'and the note beside vcl.json says it too' ([IO.File]::ReadAllText("$($made[-1].FullName)\HOW-TO-PUT-BACK.txt") -match 'story saves are NOT here' -and (Test-Path -LiteralPath "$($made[-1].FullName)\vcl.json"))

    $g = New-Game ('with [saves] & ' + [char]0xE8); $start = Tree $g; $null = Run -Target $g; $out = Run -Target $g -Uninstall -Yes -Saves "$mine\"
    $made = @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-removed-*'); $to = $made[0].FullName
    Check 'the folder given is copied, file for file' ($code -eq 0 -and $made.Count -eq 1 -and (Tree "$to\saves") -eq $theirs -and $out -match '5 file\(s\)' -and $out -notmatch 'NOT copied')
    Check 'vcl.json is copied' ([IO.File]::ReadAllText("$to\vcl.json") -eq [IO.File]::ReadAllText("$g\scripts\.data\vcl.json"))
    Check 'the saves themselves are the same, and still read-only or hidden' ((Tree $mine) -eq $theirs -and ([IO.File]::GetAttributes("$mine\slot 1\v3\0") -band [IO.FileAttributes]::ReadOnly) -and ([IO.File]::GetAttributes("$mine\profile.dat") -band [IO.FileAttributes]::Hidden))
    $how = [IO.File]::ReadAllText("$to\HOW-TO-PUT-BACK.txt")
    Check 'how to put them back is said, and written with the real folders' ($out.Contains("$to\HOW-TO-PUT-BACK.txt") -and $how.Contains($mine) -and $how.Contains("$to\saves") -and $how.Contains("$g\scripts\.data\vcl.json"))
    Check 'and the rest is as before' ((Tree $g '^vcl-removed-') -eq $start)
    $out = Run -Target $g
    Check 'installed again: the saves made in between are mentioned' ($code -eq 0 -and $out -match 'saved in between may no longer hold your homes' -and $out.Contains($to))
    $out = Run -Target $g
    Check 'and only that time' ($out -notmatch 'in between')

    $g = New-Game 'by hand'; $start = Tree $g; $null = Run -Target $g; $plainSaves = "$work\plain saves"; New-Save $plainSaves 'a\b'
    $out = By-Hand $g "$work\nowhere", $plainSaves, 'YES'
    Check 'by hand: a wrong folder is said, and asked again' ($out -match 'Not copied: there is no such folder' -and $out -match 'VCL is removed' -and (Tree $g '^vcl-removed-') -eq $start)
    Check 'by hand: the folder is copied' ((Tree "$(@(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-removed-*')[0].FullName)\saves") -eq (Tree $plainSaves))

    }
    if ($Part -eq 9) {
    # ---- a folder that is not one of saves, or that cannot be copied: nothing is removed ----
    $g = New-Game 'wrong saves'; $null = Run -Target $g; $asIs = Tree $g
    [void][IO.Directory]::CreateDirectory("$work\empty"); [void][IO.Directory]::CreateDirectory("$work\holds a link"); [void][IO.Directory]::CreateDirectory("$work\far"); [IO.File]::WriteAllText("$work\far\x", 'x')
    $null = & cmd /c "mklink /J ""$work\holds a link\in"" ""$work\far"""; $null = & cmd /c "mklink /J ""$work\a link"" ""$work\far"""
    [void][IO.Directory]::CreateDirectory("$work\big"); $f = [IO.File]::Open("$work\big\0", 'Create'); $f.SetLength(301MB); $f.Dispose()
    [void][IO.Directory]::CreateDirectory("$work\many"); foreach ($i in 0..5000) { [IO.File]::Create("$work\many\$i").Dispose() }
    foreach ($wrong in @("$work\nowhere", 'no such folder'), @($env:SystemDrive, 'a whole drive'), @("$env:SystemDrive\", 'a whole drive'), @($g, 'the folder of the game'), @("$g\", 'the folder of the game'), @($work, 'the folder of the game, or one that holds it'), @("$work\empty", 'is empty'),
        @("$work\holds a link", 'a link to another'), @("$work\a link", 'a link to another'), @("$work\big", 'too big'), @("$work\many", 'too big'), @("$g\vise-bundle.json", 'no such folder'), @('HKCU:\Software', 'not a folder of a disk|no such folder')) {
        $out = Run -Target $g -Uninstall -Yes -Saves $wrong[0]
        Check "saves in '$($wrong[0].Replace($work, ''))': refused, nothing removed" ($code -eq 1 -and $out -match $wrong[1] -and $out -match 'Nothing was removed' -and (Tree $g) -eq $asIs)
    }
    [IO.Directory]::Delete("$work\holds a link\in"); [IO.Directory]::Delete("$work\a link")
    $lock = [IO.File]::Open("$work\far\x", 'Open', 'ReadWrite', 'None')
    try { $out = Run -Target $g -Uninstall -Yes -Saves "$work\far"; $c = $code } finally { $lock.Dispose() }
    Check 'a save held by another program: nothing is removed, no half copy is left' ($c -eq 1 -and $out -match 'Nothing was removed' -and (Tree $g) -eq $asIs -and -not @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-removed-*').Count)
    $asIs = Tree $g '\.data\\vcl\.json'; $lock = [IO.File]::Open("$g\scripts\.data\vcl.json", 'Open', 'ReadWrite', 'None')
    try { $out = Run -Target $g -Uninstall -Yes; $c = $code } finally { $lock.Dispose() }
    Check 'vcl.json cannot be copied: nothing is removed' ($c -eq 1 -and $out -match 'Nothing was removed' -and (Tree $g '\.data\\vcl\.json') -eq $asIs)

    # a record that can be read, with wrong lines in it
    $g = New-Game 'wrong record'; $start = Tree $g; $null = Run -Target $g
    [IO.File]::WriteAllText("$g\vcl-installed.json", '{"version":"0.1.0","files":{"..\\..\\evil":"x","vcl.luau":null}}'); $out = Run -Target $g -Uninstall -Yes
    Check 'a record with wrong lines: what is the same as in the package is still removed' ($code -eq 0 -and $out -match 'VCL is removed' -and (Tree $g '^vcl-removed-') -eq $start)

    # go back: the same warning
    $script = "$oldPack\install\Install-VCL.ps1"; $g = New-Game 'go back'; $null = Run -Target $g; $script = "$newPack\install\Install-VCL.ps1"; $null = Run -Target $g; $out = Run -Target $g -Restore
    Check 'go back: what an older version may lose is said' ($code -eq 0 -and $out -match 'BEFORE YOU SAVE THE GAME')

    }
    # ---- stopped half way, for real: the installer is killed after some files ----
    foreach ($case in $(if ($Part -eq 5) { @('fresh', 5), @('fresh', 25) } elseif ($Part -eq 6) { @('fresh', 60), @('update', 1) } elseif ($Part -eq 7) { @('update', 40), @('update', 80) } else { @() })) {
        $g = New-Game "killed $($case -join ' ')"; $kept = Tree $g $others; $asOld = ''
        if ($case[0] -eq 'update') {
            $script = "$oldPack\install\Install-VCL.ps1"; $null = Run -Target $g
            foreach ($f in Get-ChildItem -LiteralPath "$g\scripts\lib" -Filter 'vcl_*.luau') { [IO.File]::AppendAllText($f.FullName, "`n-- older") }          # so that every module has to be replaced
            $asOld = Tree $g '^vcl-(backup|inst)'
        }
        $script = "$newPack\install\Install-VCL.ps1"
        $p = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File ""$script"" -Target ""$g""" -PassThru -WindowStyle Hidden
        $since = [DateTime]::Now
        while (-not $p.HasExited) {
            if (Test-Path -LiteralPath "$g\vcl-installing.json") { if (@(Get-ChildItem -LiteralPath "$g\scripts\lib" -Filter 'vcl_*.luau' | Where-Object { $_.LastWriteTime -lt $since -or $true } | Where-Object { $_.CreationTime -gt $since -or $_.LastAccessTime -gt $since }).Count -ge $case[1]) { break } }
        }
        $died = -not $p.HasExited; if ($died) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
        $half = Test-Path -LiteralPath "$g\vcl-installing.json"
        if ($half) { Check "killed ($($case -join ' ')): VCL does not start half new" (-not (Test-Path -LiteralPath "$g\scripts\vcl.luau")); Check 'and check says so' ((Run -Target $g -Check) -match 'half way') }
        else { Write-Host "     killed ($($case -join ' ')): it was already finished, not tried" }
        if ($half -and $case[0] -eq 'update' -and $case[1] -eq 40) {
            $out = Run -Target $g -Restore
            $is = Tree $g '^vcl-(backup|inst)'; $script:out = (Compare-Object ($asOld -split "`n") ($is -split "`n") | Out-String)
            Check 'killed, then Restore: the version from before, file for file' ($code -eq 0 -and $is -eq $asOld)
        } elseif ($half -and $case[1] -eq 60) {
            $out = Run -Target $g -Uninstall -Yes
            Check 'killed, then Uninstall: nothing of ours is left' ($code -eq 0 -and (Tree $g '^vcl-removed-') -eq $kept)
        } else {
            $out = Run -Target $g
            Check "killed ($($case -join ' ')), then run again: complete" ($code -eq 0 -and (Run -Target $g -Check) -match '0 missing, 0 changed' -and -not (Test-Path -LiteralPath "$g\vcl-installing.json") -and -not @(Get-ChildItem -LiteralPath $g -Recurse -Filter '*.vcl-new').Count)
            if ($case[0] -eq 'update') { $out = Run -Target $g -Restore; $is = Tree $g '^vcl-(backup|inst)'; $script:out = (Compare-Object ($asOld -split "`n") ($is -split "`n") | Out-String); Check 'and Restore still gives the version from before' ($is -eq $asOld) }
        }
        Check 'what VCL keeps, the other mods and VISE: the same' ((Tree $g $others) -eq $kept)
    }

    # ---- the looks of the cars (scripts\.data\vcl_garage_shelf_N.json) ----
    if ($Part -eq 10) {
    $script = "$newPack\install\Install-VCL.ps1"; $g = New-Game 'garage'; $d = "$g\scripts\.data"
    function Garage { $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $pack 'install\Garage-VCL.ps1') @args; $script:code = $LASTEXITCODE; return ($out -join "`n") }
    # Real names, as lib\vcl_garage_vault.luau makes them (vcl_garage_vault.test.luau has the same three).
    $a = @('c1.<\Mn11Hp+A', '1|BF0A70C52349C98F||AAAA|####$####%####&'); $b = @('c1.?)Ff`,8TR4', '1|BF0A70C52349C98F||AAAA|u:Y/#tPwrUL.hSN'); $c = @('t1..jiwa5gI4G', '1|BF0A70C52349C98F||AAAA|####*')
    function Say($looks) { '{"shelf":1' + (($looks | ForEach-Object { ',"' + $_[0].Replace('\', '\\') + '":"' + $_[1].Replace('\', '\\') + '"' }) -join '') + '}' }
    function Put([int]$i, $looks) { [IO.File]::WriteAllText("$d\vcl_garage_shelf_$i.json", (Say $looks)) }
    function Has($look) { @(1..6 | Where-Object { $p = "$d\vcl_garage_shelf_$_.json"; (Test-Path -LiteralPath $p) -and [IO.File]::ReadAllText($p).Contains((Say (,$look)).Substring(11).TrimEnd('}')) }).Count }
    $null = Run -Target $g
    $out = Garage -Target $g; Check 'garage: nothing to copy yet' ($code -eq 1 -and $out -match 'nothing to copy yet')
    Put 1 @($a, $b); Put 2 @($a, $c); Put 3 @($b, $c)
    $out = Health -Target $g; Check 'health: the looks are counted' ($out -match 'The looks of the cars in your garages: 4 copies' -and $out -notmatch 'wrong folder')
    $now = Tree $g; $out = Garage -Target $g -Restore; Check 'garage: nothing is missing, nothing changed' ($code -eq 0 -and $out -match 'Nothing is missing: 3 looks' -and (Tree $g) -eq $now)
    $out = Garage -Target $g; Check 'garage: copied' ($code -eq 0 -and @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-garage-*').Count -eq 1 -and @(Get-ChildItem -LiteralPath $g -Recurse -Filter 'vcl_garage_shelf_*.json').Count -eq 6)
    [IO.File]::Delete("$d\vcl_garage_shelf_1.json"); [IO.File]::WriteAllText("$d\vcl_garage_shelf_2.json", '{"shelf":1,"c1.<'); $mine = @('c1.<\Mn11Hp+A', '1|BF0A70C52349C98F||AAAA|####$####%####A'); Put 3 @(,$mine)
    $out = Health -Target $g; Check 'health: a damaged one is said' ($code -eq 1 -and $out -match 'vcl_garage_shelf_2\.json .*is damaged')
    [IO.File]::WriteAllText("$g\garage game.exe", 'x')
    $out = Garage -Target $g -Restore
    Check 'garage: lost, cut and damaged ones are back, twice each' ($code -eq 0 -and $out -match '3 looks are back' -and (Has $a) -eq 2 -and (Has $b) -eq 2 -and (Has $c) -eq 2)
    Check 'garage: what was there before is kept' (@(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-garage-*').Count -eq 2 -and -not @(Get-ChildItem -LiteralPath $d -Filter '*.vcl-new').Count)
    Check 'garage: and the settings of VCL and the other mods are the same' ([IO.File]::ReadAllText("$d\vcl.json") -match 'mine' -and [IO.File]::ReadAllText("$d\other_mod.json") -eq '{}')
    $now = Tree $g; $out = Garage -Target $g -Restore; Check 'garage: again, nothing to do' ($code -eq 0 -and $out -match 'Nothing is missing' -and (Tree $g) -eq $now)
    # The installer copies them, before an update and before it removes VCL, and never touches the real ones.
    $was = Tree $d; [IO.File]::AppendAllText("$g\scripts\vcl.luau", '-- x'); $out = Run -Target $g
    $kept = @(Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-backup-*')
    Check 'an update copies the looks beside the version it replaces' ($code -eq 0 -and $kept.Count -eq 1 -and @(Get-ChildItem -LiteralPath $kept[0].FullName -Filter 'vcl_garage_shelf_*.json').Count -ge 3 -and (Tree $d) -eq $was)
    $out = Run -Target $g -Uninstall -Yes
    Check 'removed: the scripts of the shelves go, their files stay and are copied' ($code -eq 0 -and -not @(Get-ChildItem -LiteralPath "$g\scripts" -Filter 'vcl_garage_shelf_*.luau').Count -and (Tree $d) -eq $was -and @(Get-ChildItem -LiteralPath (Get-ChildItem -LiteralPath $g -Directory -Filter 'vcl-removed-*').FullName -Filter 'vcl_garage_shelf_*.json').Count -ge 3)
    }
    # ---- the health check ----
    if ($Part -eq 3) {
    $g = New-Game 'health'; $script = "$newPack\install\Install-VCL.ps1"
    $now = Tree $g; $out = Health -Target $g
    Check 'health: not installed' ($code -eq 1 -and $out -match 'VCL is not installed here' -and (Tree $g) -eq $now)
    $null = Run -Target $g
    [IO.File]::WriteAllText("$g\vise.log", "[INFO] vise_core bootstrap started; version=0.9.7`n[INFO] matched target image: build='x'`n[INFO] VCL|CORE|READY|schema=1`n")
    $now = Tree $g; $out = Health -Target $g
    Check 'health: all is well, nothing changed' ($code -eq 0 -and $out -match 'All is well' -and (Tree $g) -eq $now)
    foreach ($case in @('{"a":', 'This file is damaged'), @('', 'This file is damaged'), @('[1]', 'This file is damaged'), @(('{"a":"' + ('x' * 60000) + '"}'), 'almost full')) {
        [IO.File]::WriteAllText("$g\scripts\.data\vcl.json", $case[0]); $now = Tree $g; $out = Health -Target $g
        Check "health: vcl.json, $($case[1])" ($code -eq 1 -and $out -match $case[1] -and (Tree $g) -eq $now)
    }
    [IO.File]::WriteAllText("$g\scripts\.data\vcl.json", '{"vcl_trial":{"on":true},"vcl_studio_trial":{"inbox":{"a":{}},"outbox":{}},"A":1,"a":2}'); $out = Health -Target $g
    Check 'health: trial mode and a waiting plan are said' ($code -eq 0 -and $out -match 'Trial mode is ON' -and $out -match '1 plan\(s\)')
    [IO.File]::Delete("$g\scripts\lib\vcl_hud.luau"); [IO.File]::AppendAllText("$g\scripts\lib\vcl_plot.luau", 'x'); [IO.File]::WriteAllText("$g\scripts\vcl_core.luau", 'x')
    [IO.File]::WriteAllText("$g\vise.log", "[INFO] vise_core bootstrap started; version=0.9.7`n[INFO] VCL|CORE|READY`n[INFO] vise_core bootstrap started; version=0.9.7`n[INFO] VCL|KEPT|UNREADABLE|the bank`n[INFO] VCL|MAP|ERROR|no map`n")
    $out = Health -Target $g
    foreach ($say in 'missing: lib\\vcl_hud', 'changed since the installation: lib\\vcl_plot', 'wrong folder: vcl_core', 'did not recognise this version', 'could not write what it keeps', 'VCL\|MAP\|ERROR\|no map') { Check "health says: $say" ($code -eq 1 -and $out -match $say) }
    }
} finally { if (Test-Path -LiteralPath $work) { Get-ChildItem -LiteralPath $work -Recurse -File -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReadOnly } | ForEach-Object { $_.Attributes = 'Normal' }; Remove-Item -LiteralPath $work -Recurse -Force } }
Write-Host ("installer: {0} passed, {1} failed" -f ($n - $bad), $bad)
if ($bad) { exit 1 }
