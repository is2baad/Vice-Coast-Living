# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# What the installer and the health check of Vice Coast Living both use. It does nothing by itself.

$Record = 'vcl-installed.json'            # what is installed: version, files and their SHA-256
$Journal = 'vcl-installing.json'          # there only while files are being replaced: an installation was stopped half way
$Oldest = [version]'0.9.7'                # the oldest VISE that has what VCL needs
$Tried = '0.9.7', '1.1.0', '1.2.0'          # the versions of VISE that VCL was tried with in the game

# Why something was refused, in one plain sentence. The text of Windows itself is never shown: it is in the language of the computer, and
# it holds whole paths, often with the name of the player. Only the name of a file that VCL knows is kept.
function Get-Why($err) {
    $e = $err.Exception.GetBaseException(); $name = ''
    if ($e.Message -match "(?s)'(.+)'") { $name = ($Matches[1] -split '[\\/]')[-1] -replace '\.vcl-new$', '' }
    if ($name -notmatch '^[^:]+\.(luau|json|ini|dll|asi|exe|wav|txt|tmp|log|cmd|ps1)$') { $name = '' }
    $code = if (($e.HResult -shr 16) -eq -32761) { $e.HResult -band 0xFFFF } else { 0 }      # 0x8007....: a refusal of Windows
    if ($e -is [UnauthorizedAccessException] -or $code -eq 5) { return "Windows refuses access to $(if ($name) { $name } else { 'a file or a folder' }): another program may be using it, or it is protected." }
    if ($code -eq 32 -or $code -eq 33) { return "Another program is using $(if ($name) { $name } else { 'a file that VCL needs' })." }
    if ($code -eq 39 -or $code -eq 112) { return 'The disk is full: free some space first.' }
    if ($code -eq 19) { return 'The disk is protected against writing.' }
    if ($code -eq 2 -or $code -eq 3) { return "$(if ($name) { $name } else { 'A file or a folder' }) is not there any more." }
    if ($code -eq 206 -or $e -is [IO.PathTooLongException]) { return 'The name of a folder or of a file is too long for Windows.' }
    if (15, 21, 53, 55, 59, 64, 67, 1006, 1167 -contains $code) { return 'The disk does not answer. Is it still connected?' }
    if (23, 1117, 1392 -contains $code) { return 'Windows could not read or write on the disk: it may be damaged.' }
    if ($e -is [Management.Automation.RuntimeException] -and $e.Message -notmatch ':\\|\\\\') { return $e.Message.TrimEnd('.') + '.' }     # our own words
    return "Windows refused$(if ($code) { " (error $code)" })."
}
# What the scripts say of an error that nobody foresaw. $script:begun: something was already written.
function Write-Surprise($err) {
    Write-Host ('Stopped: ' + (Get-Why $err))
    Write-Host ('Close the game and the programs that use its folder, then run this again.' + $(if (-not $script:begun) { ' Nothing was changed.' }))
}
$script:begun = $false

function Get-Hash([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $f = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite'); try { ([BitConverter]::ToString($sha.ComputeHash($f))).Replace('-', '') } finally { $f.Dispose() } }
    finally { $sha.Dispose() }
}

# Only names of ours may ever be written or removed, whatever a damaged record says.
function Test-Ours([string]$name) { $name -match '^(vcl\.luau|vcl_garage_shelf_[1-9]\.luau|lib\\vcl_[A-Za-z0-9_]+\.luau|vcl_assets\\[A-Za-z0-9_-][A-Za-z0-9_.-]*)$' -and $name -notmatch '\.\.' }

# What VCL keeps, in scripts\.data: its settings, and the looks of the cars (one file for each vcl_garage_shelf_N.luau). Full names of those that are there.
function Find-Kept([string]$game) {
    $d = "$game\scripts\.data"
    if (Test-Path -LiteralPath "$d\vcl.json" -PathType Leaf) { "$d\vcl.json" }
    foreach ($i in 1..9) { if (Test-Path -LiteralPath "$d\vcl_garage_shelf_$i.json" -PathType Leaf) { "$d\vcl_garage_shelf_$i.json" } }
}

function Read-Json([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    try { return ([IO.File]::ReadAllText($path) | ConvertFrom-Json) } catch { return $null }
}
# { name -> hash } of a record, our names only.
function Read-Files($from) {
    $out = @{}
    if ($from) { foreach ($p in $from.PSObject.Properties) { if (Test-Ours $p.Name) { $out[$p.Name] = ([string]$p.Value).ToUpperInvariant() } } }
    return $out
}

# The folder that holds the "scripts" folder of VISE, from what the player dropped or typed.
function Find-Game([string]$said) {
    $t = "$said".Trim().Trim('"').Trim()
    if ($t -match '^[A-Za-z]:$') { $t += '\' }
    if (-not $t) { return @{ why = 'No folder was given.' } }
    if (Test-Path -LiteralPath $t -PathType Leaf) { $t = Split-Path -Parent (Get-Item -LiteralPath $t -Force).FullName }     # a file of the game was dropped: its folder
    if (-not (Test-Path -LiteralPath $t -PathType Container)) { return @{ why = "This folder does not exist: $t" } }
    $t = (Get-Item -LiteralPath $t -Force).FullName.TrimEnd('\')
    foreach ($up in 1..2) {
        if (-not (Test-Path -LiteralPath "$t\scripts") -and @('scripts', 'lib') -contains (Split-Path $t -Leaf)) { $t = (Split-Path -Parent $t).TrimEnd('\') }
    }
    if (Test-Path -LiteralPath "$t\scripts\lib\ui_kit.luau" -PathType Leaf) { return @{ path = $t } }
    if ((Test-Path -LiteralPath "$t\scripts\vcl.luau") -and (Test-Path -LiteralPath "$t\install\Install-VCL.ps1")) {
        return @{ why = "This is the folder of VCL itself: $t`nGive the folder of the game, the one that holds the ""scripts"" folder of VISE." }
    }
    $why = "VISE was not found in $t (no scripts\lib\ui_kit.luau)."
    $in = @(Get-ChildItem -LiteralPath $t -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'scripts\lib\ui_kit.luau') })
    if ($in.Count) { $why += "`nIt is in $($in[0].FullName): give that folder." } else { $why += "`nGive the folder that holds the ""scripts"" folder of VISE. If VISE is not installed yet, install it first: see INSTALLATION.md." }
    return @{ why = $why }
}

# What is running from the folder of the game, or $null. Windows says no path for a program started as administrator: such a one
# counts when the folder has a program of its name. The same folder can have two names (another drive letter, a link): a program
# with another path counts when it is, by name, size and date, the one of this folder.
function Find-Running([string]$game) {
    $own = @{}
    Get-ChildItem -LiteralPath $game -File -Filter '*.exe' | ForEach-Object { $own[$_.BaseName] = "$($_.Length) $($_.LastWriteTimeUtc.Ticks)" }
    foreach ($p in Get-Process) {
        $path = $p.Path                       # read once: a program can end between two looks, and its path with it
        if ($path -and $path.StartsWith("$game\", [StringComparison]::OrdinalIgnoreCase)) { return $p.ProcessName }
        if (-not $own.ContainsKey($p.ProcessName)) { continue }
        if (-not $path) { return $p.ProcessName }
        $f = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if (-not $f -or "$($f.Length) $($f.LastWriteTimeUtc.Ticks)" -eq $own[$p.ProcessName]) { return $p.ProcessName }
    }
    return $null
}

# The folder of the story saves, as the player gives it: where they are is never guessed, and nothing in it is changed.
# { path; files = names inside it; bytes }, or { why = one plain reason }. $game: the folder of the game.
$MostBytes = 300MB; $MostFiles = 5000
function Read-Saves([string]$said, [string]$game) {
    $t = "$said".Trim().Trim('"').Trim()
    if ($t -match '^[A-Za-z]:$') { $t += '\' }
    try {
        if (-not (Test-Path -LiteralPath $t -PathType Container)) { return @{ why = "there is no such folder: $t" } }
        $top = Get-Item -LiteralPath $t -Force
        if ($top -isnot [IO.DirectoryInfo]) { return @{ why = "this is not a folder of a disk: $t" } }
        $path = $top.FullName.TrimEnd('\')
        if (-not $top.Parent) { return @{ why = "this is a whole drive, not the folder of your saves: $t" } }
        if ($path -eq $game -or (Test-Path -LiteralPath "$path\scripts\lib\ui_kit.luau") -or "$game\".StartsWith("$path\", [StringComparison]::OrdinalIgnoreCase)) { return @{ why = "this is the folder of the game, or one that holds it, not the folder of your saves: $t" } }
        # Read by hand, to stop at the limit in a very large folder, and to never leave it through a link.
        $files = @(); $bytes = 0; $todo = New-Object Collections.Queue; $todo.Enqueue($top)
        while ($todo.Count) {
            $d = $todo.Dequeue()
            if ($d.LinkType) { return @{ why = "this folder is a link to another one, or holds one: $($d.FullName)" } }
            foreach ($x in Get-ChildItem -LiteralPath $d.FullName -Force) {
                if ($x.PSIsContainer) { $todo.Enqueue($x) } else { $files += $x.FullName.Substring($path.Length + 1); $bytes += $x.Length }
                if ($bytes -gt $MostBytes -or $files.Count + $todo.Count -gt $MostFiles) { return @{ why = "this folder is too big to be copied here (more than $($MostBytes / 1MB) MB or $MostFiles files): $t" } }
            }
        }
    } catch { return @{ why = "this folder could not be read: " + (Get-Why $_) } }
    if (-not $files.Count) { return @{ why = "this folder is empty: $t" } }
    return @{ path = $path; files = $files; bytes = $bytes }
}

function Read-Version([string]$text) {
    if ($text -match '^\s*v?(\d+\.\d+(?:\.\d+){0,2})') { return [version]$Matches[1] }
    return $null
}
# The version of VISE: from the file it is delivered with, else from the first lines of its log. $null when neither says it.
function Get-Vise([string]$game) {
    $b = Read-Json "$game\vise-bundle.json"
    if ($b) { $v = Read-Version ([string]$b.version); if ($v) { return $v } }
    $log = "$game\vise.log"
    if (Test-Path -LiteralPath $log -PathType Leaf) {
        try {
            $r = New-Object IO.StreamReader ([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite'))
            try { for ($i = 0; $i -lt 40 -and $null -ne ($l = $r.ReadLine()); $i++) { if ($l -match 'vise_core .*version=(\S+)') { return Read-Version ($Matches[1] -replace ';$', '') } } } finally { $r.Dispose() }
        } catch { }
    }
    return $null
}
# One plain line about that version, and whether VCL can go in.
function Test-Vise($v) {
    if (-not $v) { return @{ ok = $true; text = "The version of VISE could not be read. VCL needs $Oldest or later." } }
    $w = [version]('{0}.{1}.{2}' -f $v.Major, $v.Minor, [Math]::Max(0, $v.Build))
    if ($w -lt $Oldest) { return @{ ok = $false; text = "VISE $v is too old: VCL needs $Oldest or later." } }
    if ($Tried -notcontains "$w") { return @{ ok = $true; newer = $true; text = "VCL was not tried in the game with VISE $v, only with $($Tried -join ' and '). It may work: see docs\VISE-COMPATIBILITY.md." } }
    if ($w.Major -lt 1) { return @{ ok = $true; fine = $true; less = $true; text = "VISE ${v}: fine, but the garages of VCL need VISE 1.0 or newer. The rest works." } }
    return @{ ok = $true; fine = $true; text = "VISE ${v}: fine." }
}

# The files of this package: name inside the "scripts" folder of VISE -> file here. $null when they are not there.
function Get-Package {
    $root = Split-Path -Parent $PSScriptRoot
    $files = @{}
    foreach ($way in @(@{ top = "$root\scripts"; lib = "$root\scripts\lib"; shelves = "$root\scripts" }, @{ top = "$root\core"; lib = "$root\core"; shelves = "$root\core\shelves" })) {        # the package, else the source
        if (-not (Test-Path -LiteralPath "$($way.top)\vcl.luau")) { continue }
        $files['vcl.luau'] = "$($way.top)\vcl.luau"
        foreach ($f in @(Get-ChildItem -LiteralPath $way.shelves -File -Filter 'vcl_garage_shelf_*.luau' -ErrorAction SilentlyContinue)) { $files[$f.Name] = $f.FullName }
        foreach ($f in @(Get-ChildItem -LiteralPath $way.lib -File -Filter 'vcl_*.luau' -ErrorAction SilentlyContinue)) { $files["lib\$($f.Name)"] = $f.FullName }
        foreach ($f in @(Get-ChildItem -LiteralPath "$($way.top)\vcl_assets" -File -ErrorAction SilentlyContinue)) { $files["vcl_assets\$($f.Name)"] = $f.FullName }
        break
    }
    if (-not $files.Count) { return $null }
    return $files
}
# What is missing or damaged in the package, against its own list (SHA256SUMS.txt). The source has no list: nothing to say.
function Test-Package($files) {
    $list = Join-Path (Split-Path -Parent $PSScriptRoot) 'SHA256SUMS.txt'
    $wrong = @(); $said = @{}
    if (-not (Test-Path -LiteralPath $list)) { return ,$wrong }
    foreach ($l in [IO.File]::ReadAllLines($list)) { if ($l -match '^([0-9a-f]{64})  scripts/(.+)$') { $said[$Matches[2].Replace('/', '\')] = $Matches[1].ToUpperInvariant() } }
    foreach ($n in $said.Keys) { if (-not $files.ContainsKey($n)) { $wrong += "missing: $n" } elseif ((Get-Hash $files[$n]) -ne $said[$n]) { $wrong += "damaged: $n" } }
    foreach ($n in $files.Keys) { if (-not $said.ContainsKey($n)) { $wrong += "not part of this version: $n" } }
    return ,$wrong
}
