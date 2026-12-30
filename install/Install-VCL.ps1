# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Installs, checks, restores or removes Vice Coast Living in a folder where VISE is already installed.
#
#   Install-VCL.ps1 -Target "D:\Games\MyGame"              install, or bring up to date
#   Install-VCL.ps1 -Target "D:\Games\MyGame" -Check       say what is installed, change nothing
#   Install-VCL.ps1 -Target "D:\Games\MyGame" -Restore     go back to the version that was there before
#   Install-VCL.ps1 -Target "D:\Games\MyGame" -Uninstall   remove the files of VCL, after a question
#       -Saves "<folder of your saves>"   with -Uninstall: the folder of your story saves, copied first      -Yes   ask nothing
#
# It writes VCL's own files only: vcl.luau, vcl_garage_shelf_*.luau, lib\vcl_*.luau and vcl_assets\*. It never changes VISE, the game, your saves, what VCL
# keeps (scripts\.data\vcl.json, vcl_garage_shelf_*.json) or another mod. Before it removes VCL, it copies those files in the game folder, and the folder of story saves you give it. It downloads nothing, asks for no administrator rights, and keeps a copy of
# what it replaces. Stopped half way, it leaves VCL switched off, never half new: run it again.
param([string]$Target = '', [switch]$Uninstall, [switch]$Check, [switch]$Restore, [string]$From = '', [string]$Saves = '', [switch]$Yes)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath "$PSScriptRoot\VCL-Common.ps1")) { Write-Host 'Some files are missing next to this script. Extract the whole archive, then start again.'; exit 1 }
. "$PSScriptRoot\VCL-Common.ps1"
trap { Write-Surprise $_; exit 1 }

function Stop-Here([string]$why) { Write-Host $why; exit 1 }
function Write-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false)) }
function Write-Json([string]$path, $value) { Write-Text "$path.vcl-new" ($value | ConvertTo-Json -Depth 5); Move-Over "$path.vcl-new" $path }

# Puts a finished and checked file in its place. Stopped between the two steps, a file is missing, never cut: the next run brings it back.
function Move-Over([string]$from, [string]$to) {
    if (Test-Path -LiteralPath $to -PathType Leaf) { [IO.File]::SetAttributes($to, 'Normal'); [IO.File]::Delete($to) }
    [IO.File]::Move($from, $to)
}
function Copy-Checked([string]$from, [string]$to, [string]$hash) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $to))
    $new = "$to.vcl-new"
    if (Test-Path -LiteralPath $new) { [IO.File]::SetAttributes($new, 'Normal') }
    [IO.File]::Copy($from, $new, $true)
    [IO.File]::SetAttributes($new, 'Normal')
    if ((Get-Hash $new) -ne $hash) { [IO.File]::Delete($new); throw "the copy of $(Split-Path $to -Leaf) is not the same as the original (is the disk full?)" }
    Move-Over $new $to
}
# Before VCL is removed: a copy of what it keeps, and of the story saves when the player gave their folder ($s, from Read-Saves), in
# a new folder of the game folder. A copy that fails stops here: nothing is removed. { folder ('' = nothing to copy); told = lines }
function Copy-Before($s) {
    $name = 'vcl-removed-' + (Get-Date -Format 'yyyyMMdd-HHmmss'); $i = 1; $to = "$Target\$name"
    while (Test-Path -LiteralPath $to) { $i++; $to = "$Target\$name-$i" }
    $told = @(); $how = @(); $data = "$scripts\.data\vcl.json"
    try {
        if (Test-Path -LiteralPath $data -PathType Leaf) {
            Copy-Checked $data "$to\vcl.json" (Get-Hash $data)
            $told += '  vcl.json: the settings of VCL and the homes made at doors'
            $how += "- vcl.json: the uninstaller left the real one in place. If it is gone or damaged, copy this one to`r`n    $data"
        }
        $looks = @(Find-Kept $Target | Where-Object { $_ -ne $data })
        foreach ($f in $looks) { Copy-Checked $f "$to\$(Split-Path $f -Leaf)" (Get-Hash $f) }
        if ($looks.Count) {
            $told += '  vcl_garage_shelf_*.json: the looks of the cars in your garages'
            $how += "- vcl_garage_shelf_*.json: the same. If one of the real ones is gone or damaged, copy it to`r`n    $scripts\.data"
        }
        if ($s) {
            foreach ($f in $s.files) { Copy-Checked "$($s.path)\$f" "$to\saves\$f" (Get-Hash "$($s.path)\$f") }
            $told += "  your story saves: $($s.files.Count) file(s), from $($s.path)"
            $how += "- Story saves: the folder`r`n    $($s.path)`r`n  Add ""-old"" to its name: what you played since stays in it. Then copy this folder beside it`r`n    $to\saves`r`n  and give the copy the former name: $(Split-Path $s.path -Leaf)"
        }
        if ($told.Count) {
            $text = @("Copies made by the uninstaller of Vice Coast Living, before it removed anything.", '', 'To play again with your homes:', '',
                '- Install VCL again: drop the game folder on install\Install-VCL.cmd.', '- Close the game, and the program that starts it, before you copy anything.') + $how +
                @($(if (-not $s) { '- Your story saves are NOT here: they were not copied.' })) +
                @('- Then load a save made BEFORE VCL was removed. A story loaded and saved without VCL can lose its homes.', '', 'Nothing here is used by the game: delete this folder when you no longer need it.')
            Write-Text "$to\HOW-TO-PUT-BACK.txt" ((@($text | Where-Object { $null -ne $_ }) -join "`r`n") + "`r`n")
        } else { $to = '' }
    } catch {
        $why = Get-Why $_
        if (Test-Path -LiteralPath $to) { try { Remove-Item -LiteralPath $to -Recurse -Force } catch { $why += "`nThe folder $(Split-Path $to -Leaf) is not complete: do not use it." } }
        Stop-Here "The copy could not be made: $why`nPut that right, then run this again. Nothing was removed."
    }
    return @{ folder = $to; told = $told }
}
function Remove-Ours([string]$path) { if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::SetAttributes($path, 'Normal'); [IO.File]::Delete($path) } }

if (-not $Target) { $Target = Read-Host 'Folder of the game (the one that holds the "scripts" folder of VISE)' }
$found = Find-Game $Target
if (-not $found.path) { Stop-Here ($found.why + "`nNothing was changed.") }
$Target = $found.path
$scripts = "$Target\scripts"
$recordPath = "$Target\$Record"
$journalPath = "$Target\$Journal"

foreach ($f in $recordPath, $journalPath) {                     # held by another program, they would read as if VCL had never been here
    if (Test-Path -LiteralPath $f -PathType Leaf) { [IO.File]::Open($f, 'Open', 'Read', 'ReadWrite, Delete').Dispose() }
}
$old = Read-Json $recordPath
$known = @{}
if ($old) { $known = Read-Files $old.files }
# An installation that was stopped half way: a file may be the one from before or the new one, both are ours.
$half = Read-Json $journalPath
if ($null -eq $half -and (Test-Path -LiteralPath $journalPath -PathType Leaf)) { $half = [pscustomobject]@{ backup = '' } }        # damaged: its presence says enough
$coming = @{}
if ($half) { $coming = Read-Files $half.files }
# A backup is only used under a name the installer gives.
function Test-Backup([string]$name) { $name -match '^vcl-backup-\d{8}-\d{6}(-\d+)?$' -and (Test-Path -LiteralPath "$Target\$name\vcl-backup.json" -PathType Leaf) }
function Test-Known([string]$name, [string]$hash) { ($known.ContainsKey($name) -and $known[$name] -eq $hash) -or ($coming.ContainsKey($name) -and $coming[$name] -eq $hash) }

if ($Check) {
    if ($half) { Write-Host 'An installation was stopped half way. Run the installer again, or -Restore to go back.' }
    if (-not $known.Count) { Write-Host 'VCL is not installed here (no record of an installation).'; exit 0 }
    $missing = 0; $changed = 0
    foreach ($n in $known.Keys | Sort-Object) {
        $p = Join-Path $scripts $n
        if (-not (Test-Path -LiteralPath $p)) { $missing++; Write-Host "missing: $n"; continue }
        $h = try { Get-Hash $p } catch { '' }
        if (-not $h) { Write-Host "not read, another program uses it: $n" } elseif ($h -ne $known[$n]) { $changed++; Write-Host "changed: $n" }
    }
    Write-Host ("VCL {0}: {1} files, {2} missing, {3} changed." -f $old.version, $known.Count, $missing, $changed)
    exit 0
}

# Nothing is written while a program started from this folder is running.
$busy = Find-Running $Target
if ($busy) { Stop-Here "Close the game first ($busy is running). Nothing was changed." }

if ($Uninstall) {
    $package = Get-Package
    if ($package -and ($known.Count -or $coming.Count -or ((Test-Path -LiteralPath "$scripts\vcl.luau" -PathType Leaf) -and (Get-Hash "$scripts\vcl.luau") -eq (Get-Hash $package['vcl.luau'])))) {
        # Copied by hand, or the record is gone or damaged, and it is this version: what is the same as in this package is ours.
        foreach ($n in $package.Keys) { if (Test-Path -LiteralPath "$scripts\$n" -PathType Leaf) { $h = Get-Hash $package[$n]; if ($(try { Get-Hash "$scripts\$n" } catch { '' }) -eq $h) { $coming[$n] = $h } } }
    }
    if (-not $known.Count -and -not $coming.Count) { Stop-Here 'VCL is not installed here (no record of an installation). Nothing was changed.' }
    # Said, copied and asked before anything is removed.
    Write-Host "This removes Vice Coast Living from $Target"
    Write-Host ''
    Write-Host 'READ THIS FIRST. Your homes are kept inside your story saves.'
    Write-Host 'If you load a story and save it while VCL is not installed, that save can lose your homes for good, even if you install VCL again.'
    Write-Host 'So keep a copy of the folder of your story saves as it is now, and use that copy once VCL is back.'
    Write-Host 'Removing VCL gives no money back: to be paid, sell your homes in the game first.'
    Write-Host ''
    $s = $null
    if ($Saves) {
        $s = Read-Saves $Saves $Target
        if ($s.why) { Stop-Here "Your story saves could not be copied: $($s.why)`nNothing was removed." }
    } elseif (-not $Yes) {
        while ($true) {
            $said = try { Read-Host 'Folder of your story saves, to copy it first (Enter to skip)' } catch { '' }
            if (-not "$said".Trim()) { break }
            $s = Read-Saves $said $Target
            if (-not $s.why) { break }
            Write-Host "Not copied: $($s.why)"; $s = $null
        }
    }
    $safe = Copy-Before $s
    if ($safe.folder) { Write-Host "Copied to $($safe.folder)"; $safe.told | ForEach-Object { Write-Host $_ } }
    if (-not $s) { Write-Host 'Your story saves were NOT copied. Copy their folder yourself before you load and save a story without VCL: it can lose your homes.' }
    if (-not $Yes) {
        Write-Host ''
        $said = try { Read-Host 'Type YES to remove VCL. Anything else stops here' } catch { '' }
        if ("$said".Trim() -ne 'yes') {
            if ($safe.folder) { Write-Host "The copies stay in $($safe.folder)" }
            Stop-Here 'Stopped. VCL is still installed: nothing was removed.'
        }
    }
    $left = @(); $stuck = @(); $script:begun = $true
    # The script VISE starts goes first: whatever happens next, VCL no longer starts.
    foreach ($n in @('vcl.luau') + @(@($known.Keys) + @($coming.Keys) | Where-Object { $_ -ne 'vcl.luau' } | Sort-Object -Unique)) {
        $p = Join-Path $scripts $n
        try {
            Remove-Ours "$p.vcl-new"
            if (-not (Test-Path -LiteralPath $p)) { continue }
            if (-not (Test-Known $n (Get-Hash $p))) { $left += $n; continue }          # changed since: yours, not removed
            Remove-Ours $p
        } catch {
            # VISE would still start it, without the files it needs: then the others stay too
            if ($n -eq 'vcl.luau') { Stop-Here ('VCL could not be removed: ' + (Get-Why $_) + "`nClose the programs that use the folder of the game, then run this again. Nothing was removed.") }
            $stuck += $n
        }
    }
    $assets = Join-Path $scripts 'vcl_assets'
    if ((Test-Path -LiteralPath $assets) -and -not @(Get-ChildItem -LiteralPath $assets -Force).Count) { try { [IO.Directory]::Delete($assets) } catch { } }        # an empty folder harms nothing
    if ($stuck.Count) {
        Write-Host 'Not removed, because another program uses them or Windows refuses:'; $stuck | ForEach-Object { Write-Host "  scripts\$_" }
        Stop-Here 'Close that program, then run this again.'
    }
    Remove-Ours $journalPath
    if ($left.Count) {
        Write-Host 'Kept, because they were changed after the installation:'; $left | ForEach-Object { Write-Host "  scripts\$_" }
        if ($left -contains 'vcl.luau') { Write-Host 'VISE will still start scripts\vcl.luau, and it cannot work alone: move it elsewhere if you want to keep it.' }
    } else { Remove-Ours $recordPath }
    Write-Host ''
    Write-Host 'VCL is removed. Your saves and what VCL keeps in scripts\.data were not changed.'
    if ($safe.folder) {
        Write-Host 'To put everything back later: install VCL again, close the game and its launcher, then follow'
        Write-Host "  $($safe.folder)\HOW-TO-PUT-BACK.txt"
    }
    exit 0
}

# ---- where the files come from: this package, or the copy of an earlier version ----
$package = @{}; $version = 'unknown'; $hashes = @{}
if ($Restore) {
    $all = @(Get-ChildItem -LiteralPath $Target -Directory -Filter 'vcl-backup-*' | Where-Object { Test-Backup $_.Name } | Sort-Object Name -Descending | ForEach-Object { $_.Name })
    $pick = if ($From) { Split-Path $From.TrimEnd('\') -Leaf } elseif ($half -and (Test-Backup ([string]$half.backup))) { [string]$half.backup } elseif ($all.Count) { $all[0] } else { '' }
    if (-not $pick -or $all -notcontains $pick) {
        Write-Host $(if ($From) { "There is no copy of an earlier version called $From." } else { "There is no copy of an earlier version in $Target." })
        if ($all.Count) { Write-Host 'The copies that are there:'; $all | ForEach-Object { Write-Host "  $_" } }
        Stop-Here 'Nothing was changed.'
    }
    $kept = Read-Json "$Target\$pick\vcl-backup.json"
    $hashes = if ($kept) { Read-Files $kept.files } else { @{} }
    foreach ($n in $hashes.Keys) {
        $package[$n] = "$Target\$pick\$n"
        if (-not (Test-Path -LiteralPath $package[$n]) -or (Get-Hash $package[$n]) -ne $hashes[$n]) { Stop-Here "The copy $pick is damaged ($n). Nothing was changed. Another copy: add -From and its name." }
    }
    if (-not $package.ContainsKey('vcl.luau')) { Stop-Here "The copy $pick is not complete. Nothing was changed." }
    $version = [string]$kept.version
} else {
    $vise = Test-Vise (Get-Vise $Target)
    if (-not $vise.ok) { Stop-Here ($vise.text + ' Nothing was changed.') }
    if (-not $vise.fine -or $vise.less) { Write-Host $vise.text }
    $package = Get-Package
    if (-not $package) { Stop-Here 'The files of VCL are not next to this script. Extract the whole archive, then start again.' }
    $wrong = Test-Package $package
    if ($wrong.Count) { $wrong | Select-Object -First 5 | ForEach-Object { Write-Host "  $_" }; Stop-Here 'This copy of VCL is not complete. Extract the whole archive again in a new folder, then start again. Nothing was changed.' }
    $versionFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'VERSION'
    if (Test-Path -LiteralPath $versionFile) { $version = (Get-Content -LiteralPath $versionFile -TotalCount 1).Trim() }
    foreach ($n in $package.Keys) { if (-not (Test-Ours $n)) { Stop-Here "Unexpected file in the package: $n. Nothing was changed." }; $hashes[$n] = Get-Hash $package[$n] }
}

# ---- what has to change ----
$now = @{}                                                     # what is on the disk under the names of this version or of the one before
foreach ($n in @($package.Keys) + @($known.Keys) + @($coming.Keys) | Sort-Object -Unique) { if (Test-Path -LiteralPath "$scripts\$n" -PathType Leaf) { $now[$n] = Get-Hash "$scripts\$n" } }
$write = @($package.Keys | Where-Object { $now[$_] -ne $hashes[$_] } | Sort-Object)
$drop = @($now.Keys | Where-Object { -not $package.ContainsKey($_) -and (Test-Known $_ $now[$_]) } | Sort-Object)
$backup = ''; $kept = 0

if ($write.Count -or $drop.Count -or $half) {
    # Everything that could refuse is asked before anything is changed.
    try {
        $probe = "$scripts\vcl-write-test.tmp"
        [IO.File]::WriteAllText($probe, 'x'); [IO.File]::Delete($probe)
        foreach ($f in $recordPath, $journalPath) {
            if (Test-Path -LiteralPath $f -PathType Container) { throw "$(Split-Path $f -Leaf) is a folder" }
            if ((Test-Path -LiteralPath $f) -and -not ([IO.File]::GetAttributes($f) -band [IO.FileAttributes]::ReadOnly)) { [IO.File]::Open($f, 'Open', 'ReadWrite', 'None').Dispose() }
        }
        foreach ($n in $write + $drop) {
            $p = "$scripts\$n"
            if (Test-Path -LiteralPath $p -PathType Container) { throw "scripts\$n is a folder" }
            if (-not $now.ContainsKey($n)) { continue }
            $was = [IO.File]::GetAttributes($p)
            if ($was -band [IO.FileAttributes]::ReadOnly) { [IO.File]::SetAttributes($p, 'Normal') }
            try { [IO.File]::Open($p, 'Open', 'ReadWrite', 'None').Dispose() } finally { [IO.File]::SetAttributes($p, $was) }
        }
    } catch { Stop-Here ("Windows does not let the installer write in the ""scripts"" folder of the game.`n  " + (Get-Why $_) + "`nClose the programs that use this folder, or choose a folder you may write in. Nothing was changed.") }

    if ($half) {                                                # what was there before is already in its copy, and half new files are not worth one
        if (Test-Backup ([string]$half.backup)) { $backup = [string]$half.backup }
        if (-not $Restore) { Write-Host 'The last installation was stopped half way. This one finishes the work.' }
    } elseif ($now.Count) {
        # The whole version that was there, so that -Restore can put it back. Under another name until it is complete.
        foreach ($d in @(Get-ChildItem -LiteralPath $Target -Directory -Filter 'vcl-backup-*.part' | Where-Object { $_.Name -match '^vcl-backup-\d{8}-\d{6}(-\d+)?\.part$' })) { Remove-Item -LiteralPath $d.FullName -Recurse -Force }
        $stamp = 'vcl-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss'); $backup = $stamp; $i = 1
        while (Test-Path -LiteralPath "$Target\$backup") { $i++; $backup = "$stamp-$i" }
        try {
            foreach ($n in $now.Keys) { Copy-Checked "$scripts\$n" "$Target\$backup.part\$n" $now[$n] }
            $list = [ordered]@{}; foreach ($n in $now.Keys | Sort-Object) { $list[$n] = $now[$n] }
            foreach ($data in Find-Kept $Target) { [IO.File]::Copy($data, "$Target\$backup.part\$(Split-Path $data -Leaf)", $true) }        # copies to be safe; the installer never puts them back
            Write-Json "$Target\$backup.part\vcl-backup.json" ([ordered]@{ name = 'Vice Coast Living'; version = $(if ($old) { [string]$old.version } else { 'unknown' }); files = $list })
            [IO.Directory]::Move("$Target\$backup.part", "$Target\$backup")
        } catch { Stop-Here ("The copy of the version that is there could not be made: " + (Get-Why $_) + "`nPut that right, then run this again. Nothing was changed.") }
    }
    if ($backup) { $kept = @($write + $drop | Where-Object { $now.ContainsKey($_) }).Count }

    # From here to the end, the journal says that the work is not finished. The script VISE starts leaves first and comes back last:
    # stopped half way, VCL does not start at all, rather than start with files of two versions.
    $list = [ordered]@{}; foreach ($n in $hashes.Keys | Sort-Object) { $list[$n] = $hashes[$n] }
    foreach ($n in $coming.Keys | Sort-Object) { if (-not $list.Contains($n)) { $list[$n] = $coming[$n] } }
    $script:begun = $true
    try {
        Write-Json $journalPath ([ordered]@{ version = $version; backup = $backup; files = $list })
        if (@($write + $drop | Where-Object { $_ -ne 'vcl.luau' }).Count) { Remove-Ours "$scripts\vcl.luau"; if ($write -notcontains 'vcl.luau') { $write += 'vcl.luau' } }
        foreach ($n in $write) { if ($n -ne 'vcl.luau') { Copy-Checked $package[$n] "$scripts\$n" $hashes[$n] } }
        foreach ($n in $drop) { Remove-Ours "$scripts\$n" }
        foreach ($n in $list.Keys) { Remove-Ours "$scripts\$n.vcl-new" }
        if ($write -contains 'vcl.luau') { Copy-Checked $package['vcl.luau'] "$scripts\vcl.luau" $hashes['vcl.luau'] }
    } catch {
        $why = Get-Why $_
        if ($half) { Stop-Here "The installation stopped again: $why`nVCL does not start for now: do not save the game until it is installed again. Close the programs that use this folder, then run the installer again." }
        # Back to what was there.
        try {
            foreach ($n in @($write + $drop | Where-Object { $_ -ne 'vcl.luau' }) + 'vcl.luau') {
                Remove-Ours "$scripts\$n.vcl-new"
                if ($now.ContainsKey($n)) { if (-not (Test-Path -LiteralPath "$scripts\$n") -or (Get-Hash "$scripts\$n") -ne $now[$n]) { Copy-Checked "$Target\$backup\$n" "$scripts\$n" $now[$n] } }
                else { Remove-Ours "$scripts\$n" }
            }
            Remove-Ours $journalPath
        } catch { Stop-Here ("The installation stopped: $why`nWhat was there could not be put back: " + (Get-Why $_) + "`nVCL will not start: do not save the game until it is installed again. Restart Windows, then run the installer again.") }
        Stop-Here "The installation stopped: $why`nWhat was there is back as it was. Put that right, then run the installer again."
    }
}
$list = [ordered]@{}; foreach ($n in $hashes.Keys | Sort-Object) { $list[$n] = $hashes[$n] }
$same = $old -and [string]$old.version -eq $version -and $known.Count -eq $hashes.Count -and -not @($hashes.Keys | Where-Object { $known[$_] -ne $hashes[$_] }).Count
try {
    if (-not $same) { Write-Json $recordPath ([ordered]@{ name = 'Vice Coast Living'; version = $version; files = $list }) }
    Remove-Ours $journalPath
} catch { Stop-Here ('The files of VCL are in place, but the note that says so could not be written: ' + (Get-Why $_) + "`nClose the programs that use the folder of the game, then run the installer again to finish.") }

if ($Restore) {
    Write-Host ("VCL {0} is back: {1} files, {2} written." -f $version, $package.Count, $write.Count)
    if ($backup -and $backup -ne $pick) { Write-Host "The version it replaced is in $backup, in the folder of the game." }
    Write-Host 'Your homes, your saves and the settings of VCL were not touched.'
    Write-Host 'BEFORE YOU SAVE THE GAME: keep a copy of the story saves you have now. An older version may not know everything a newer one kept,'
    Write-Host 'and a game saved with it may lose that for good, even if you install the newer version again. If a home is missing, load a save made before.'
    exit 0
}
$was = if ($old -and [string]$old.version -ne $version) { " (it replaces $($old.version))" } else { '' }
Write-Host ("VCL {0} is installed{1}: {2} files, {3} written." -f $version, $was, $package.Count, $write.Count)
if ($kept) { Write-Host "The version that was there is in $backup, in the folder of the game." }
# The Studio of this package learns where the game keeps what it shares with it. One line, in this folder, nowhere else.
$studio = Join-Path (Split-Path -Parent $PSScriptRoot) 'studio'
if (Test-Path -LiteralPath $studio -PathType Container) {
    try { Write-Text (Join-Path $studio 'storage-path.txt') ("$scripts\.data\vcl.json`r`n") }
    catch { Write-Host 'The Studio could not be told where the game is. Drop scripts\.data\vcl.json on studio\Start-VCL-Studio.cmd once.' }
}
$extra = @(Get-ChildItem -LiteralPath "$scripts\lib" -File -Filter 'vcl_*.luau' | Where-Object { -not $package.ContainsKey("lib\$($_.Name)") } | ForEach-Object { $_.Name })
if ($extra.Count) { Write-Host 'These files are not part of this version and were left where they are (scripts\lib):'; $extra | ForEach-Object { Write-Host "  $_" } }
if (-not $old) {
    $gone = @(Get-ChildItem -LiteralPath $Target -Directory -Filter 'vcl-removed-*' | Where-Object { Test-Path -LiteralPath "$($_.FullName)\HOW-TO-PUT-BACK.txt" } | Sort-Object Name)
    if ($gone.Count) {
        Write-Host 'VCL was removed from here before. A game saved in between may no longer hold your homes: load a save made before that.'
        Write-Host "What was copied then: $($gone[-1].FullName) (see HOW-TO-PUT-BACK.txt)"
    }
}
Write-Host 'Keep the extracted folder: the Studio and the uninstaller are in it.'
Write-Host 'Keep a copy of your story saves. Then start the game in story mode, load a save and press M.'
exit 0
