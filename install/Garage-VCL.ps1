# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Copies the looks of the cars kept in the garages of Vice Coast Living, and puts missing ones back.
#
#   Garage-VCL.ps1 -Target "D:\Games\MyGame"                 copies the files of the looks in a new folder, vcl-garage-<date>, of the game folder
#   Garage-VCL.ps1 -Target "D:\Games\MyGame" -Restore        puts back what is missing, from every copy found in the game folder
#       -From "<folder>"      from this folder only
#
# Which cars you own is in your story saves, not here: these files only say what each car looks like (its parts). A look never changes and is
# named after what it is, so putting looks back ONLY ADDS: nothing that is there and good is ever replaced, whatever the age of the copy.
param([string]$Target = '', [switch]$Restore, [string]$From = '')
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath "$PSScriptRoot\VCL-Common.ps1")) { Write-Host 'Some files are missing next to this script. Extract the whole archive, then start again.'; exit 1 }
. "$PSScriptRoot\VCL-Common.ps1"
trap { Write-Surprise $_; exit 1 }
Add-Type -AssemblyName System.Web.Extensions
$Shelves = 6; $Copies = 2; $Most = 65000; $Keys = 250          # as lib\vcl_garage_vault.luau, and what VISE allows for a file
function Stop-Here([string]$why) { Write-Host $why; exit 1 }

if (-not $Target) { $Target = Read-Host 'Folder of the game (the one that holds the "scripts" folder of VISE)' }
$found = Find-Game $Target
if (-not $found.path) { Stop-Here ($found.why + "`nNothing was changed.") }
$game = $found.path; $data = "$game\scripts\.data"

# { name -> text or number } of a file, or $null: it cannot be read.
function Read-Shelf([string]$path) {
    $r = New-Object Web.Script.Serialization.JavaScriptSerializer; $r.MaxJsonLength = [int]::MaxValue
    try { $o = $r.DeserializeObject([IO.File]::ReadAllText($path)) } catch { return $null }
    if ($o -isnot [Collections.IDictionary]) { return $null }
    $out = New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
    foreach ($k in $o.Keys) { $out[$k] = $o[$k] }
    return ,$out
}
# Is this text the look of that name? The same sum as V.ref in lib\vcl_garage_vault.luau.
function Test-Look([string]$key, $text) {
    if ($text -isnot [string] -or $key -cnotmatch '^[ct]1\.(.{10})$') { return $false }
    $ref = $Matches[1]
    if ($text -cnotmatch '^1\|([0-9A-Fa-f]{16})\|[^|]*\|[^|]*\|(.+)$') { return $false }
    $items = $Matches[2]; $model = $Matches[1]
    if ($items.Length % 5) { return $false }
    [long]$a = 7; [long]$b = 11
    $all = New-Object Collections.Generic.List[long]
    $all.Add([Convert]::ToInt64($model.Substring(0, 8), 16)); $all.Add([Convert]::ToInt64($model.Substring(8, 8), 16))
    for ($i = 0; $i -lt $items.Length; $i += 5) { [long]$v = 0; for ($j = 0; $j -lt 5; $j++) { $v = $v * 85 + [int]$items[$i + $j] }; $all.Add($v) }
    $all.Add($items.Length)
    foreach ($v in $all) { $a = ($a * 1000003 + $v) % 2147483647; $b = ($b * 2097143 + $v) % 2147483629 }
    $said = ''
    foreach ($n in $a, $b) { $five = ''; for ($j = 0; $j -lt 5; $j++) { $five = [string][char](35 + $n % 85) + $five; $n = [long][Math]::Floor($n / 85) }; $said += $five }
    return $said -ceq $ref
}
function Quote([string]$s) { '"' + $s.Replace('\', '\\').Replace('"', '\"') + '"' }
function Size($shelf) { $n = 2; foreach ($k in $shelf.Keys) { $n += (Quote $k).Length + (Quote ([string]$shelf[$k])).Length + 2 }; $n }
function Copy-Now {
    $files = @(Find-Kept $game | Where-Object { $_ -match 'vcl_garage_shelf_' })
    if (-not $files.Count) { return '' }
    $name = 'vcl-garage-' + (Get-Date -Format 'yyyyMMdd-HHmmss'); $i = 1; $to = "$game\$name"
    while (Test-Path -LiteralPath $to) { $i++; $to = "$game\$name-$i" }
    [void][IO.Directory]::CreateDirectory($to)
    foreach ($f in $files) {
        $c = "$to\$(Split-Path $f -Leaf)"
        [IO.File]::Copy($f, $c, $false)
        if (-not $Restore) { continue }
        if ((Get-Hash $c) -ne (Get-Hash $f)) { throw "the copy of $(Split-Path $f -Leaf) is not the same (is the disk full?)" }
    }
    return $to
}

if (-not $Restore) {
    try { $to = Copy-Now } catch { Stop-Here ('The copy could not be made: ' + (Get-Why $_) + "`nPut that right, then run this again.") }
    if (-not $to) { Stop-Here 'There is nothing to copy yet: no car was kept with this version of VCL.' }
    Write-Host "Copied to $to"
    Write-Host 'Which cars you own is in your story saves: keep a copy of their folder too.'
    exit 0
}

$busy = Find-Running $game
if ($busy) { Stop-Here "Close the game first ($busy is running). Nothing was changed." }
if (-not (Test-Path -LiteralPath $data -PathType Container)) { Stop-Here 'VCL has not run in this game yet: start it once, close it, then try again. Nothing was changed.' }
if ($From) {
    if (-not (Test-Path -LiteralPath $From -PathType Container)) { Stop-Here "This folder does not exist: $From`nNothing was changed." }
    $where = @((Get-Item -LiteralPath $From -Force).FullName)
} else { $where = @(Get-ChildItem -LiteralPath $game -Directory | Where-Object { $_.Name -match '^vcl-(garage|backup|removed)-\d{8}-\d{6}(-\d+)?$' } | ForEach-Object { $_.FullName }) }

# What is there, then what the copies have.
$now = @{}; $broken = @(); $good = New-Object 'Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal); $seen = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
function Add-Looks($shelf) { foreach ($k in $shelf.Keys) { if (-not $good.ContainsKey($k) -and $seen.Add("$k $($shelf[$k])") -and (Test-Look $k $shelf[$k])) { $good[$k] = $shelf[$k] } } }
foreach ($i in 1..$Shelves) {
    $p = "$data\vcl_garage_shelf_$i.json"
    if (Test-Path -LiteralPath $p -PathType Leaf) { $now[$i] = Read-Shelf $p; if ($null -eq $now[$i]) { $broken += $i } else { Add-Looks $now[$i] } }
    if ($null -eq $now[$i]) { $now[$i] = New-Object 'Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal); $now[$i]['shelf'] = 1 }
}
$had = $good.Count; $read = 0
foreach ($d in $where) {
    foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Filter 'vcl_garage_shelf_*.json')) { $s = Read-Shelf $f.FullName; if ($null -ne $s) { $read++; Add-Looks $s } }
}
if (-not $read) { Write-Host 'No copy of these files was found.' }

$size = @{}; $touched = @{}; $added = 0; $full = 0
foreach ($i in 1..$Shelves) { $size[$i] = Size $now[$i] }
foreach ($i in $broken) { $touched[$i] = $true }
foreach ($k in $good.Keys) {
    $n = @(1..$Shelves | Where-Object { $now[$_].ContainsKey($k) -and ([string]$now[$_][$k] -ceq $good[$k] -or (Test-Look $k $now[$_][$k])) }).Count
    $new = $n -eq 0
    # (a copy with another owner mark is as good: V.put)
    $cost = (Quote $k).Length + (Quote $good[$k]).Length + 2
    while ($n -lt $Copies) {
        $at = @(1..$Shelves | Where-Object { -not ($now[$_].ContainsKey($k) -and (Test-Look $k $now[$_][$k])) -and $size[$_] + $cost -le $Most -and $now[$_].Count -lt $Keys } | Sort-Object { $size[$_] })
        if (-not $at.Count) { break }
        $now[$at[0]][$k] = $good[$k]; $size[$at[0]] += $cost; $touched[$at[0]] = $true; $n++
    }
    if ($n -eq 0) { $full++ } elseif ($new) { $added++ }
}
if (-not $touched.Count) { Write-Host "Nothing is missing: $had looks, all there. Nothing was changed."; exit 0 }

try {
    $kept = Copy-Now                                            # what is there now, before anything is written
    foreach ($i in $touched.Keys | Sort-Object) {
        $p = "$data\vcl_garage_shelf_$i.json"
        $text = '{' + ((@($now[$i].Keys) | ForEach-Object { $v = $now[$i][$_]; (Quote $_) + ':' + $(if ($v -is [string]) { Quote $v } else { ([string]$v).ToLowerInvariant() }) }) -join ',') + '}'
        [IO.File]::WriteAllText("$p.vcl-new", $text, (New-Object Text.UTF8Encoding $false))
        if ([IO.File]::ReadAllText("$p.vcl-new") -cne $text) { throw 'what was written does not read back (is the disk full?)' }
        if (Test-Path -LiteralPath $p) { [IO.File]::Replace("$p.vcl-new", $p, [NullString]::Value) } else { [IO.File]::Move("$p.vcl-new", $p) }
    }
} catch { Stop-Here ('Stopped: ' + (Get-Why $_) + $(if ($kept) { "`nWhat was there before is in $(Split-Path $kept -Leaf), in the folder of the game." }) + "`nRun this again once the reason is gone.") }
Write-Host "$added looks are back, $had were there. Files written: $($touched.Count)."
if ($broken.Count) { Write-Host "Damaged files made again: $($broken.Count)." }
if ($full) { Write-Host "$full looks did not find room." }
if ($kept) { Write-Host "What was there before is in $kept" }
Write-Host 'Your cars find their looks when the game loads your save.'
exit 0
