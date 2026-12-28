# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds everything in dist\: the program, VCL-Setup.exe, VCL-Desktop-Portable.zip and SHA256SUMS.txt.   See docs\BUILDING.md
#   .\build.ps1                  tests of the logic, program, archive, installer
#   .\build.ps1 -SkipTests       without the tests
#   .\build.ps1 -SkipSetup       without the installer (no Inno Setup needed)
param([switch]$SkipTests, [switch]$SkipSetup)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot; $tools = Join-Path $root '.tools'; $dist = Join-Path $root 'dist'; $app = Join-Path $dist 'VCL'
# The tools of the project when they are there, else those of the computer. Nothing is written outside of this folder.
$dotnet = Join-Path $tools 'dotnet\dotnet.exe'
if (Test-Path -LiteralPath $dotnet) {
    $env:DOTNET_ROOT = "$tools\dotnet"; $env:DOTNET_CLI_HOME = "$tools\cli-home"; $env:NUGET_PACKAGES = "$tools\nuget"; $env:NUGET_HTTP_CACHE_PATH = "$tools\nuget-http"; $env:NUGET_PLUGINS_CACHE_PATH = "$tools\nuget-plugins"; $env:NUGET_SCRATCH = "$tools\nuget-scratch"
    [void][IO.Directory]::CreateDirectory("$tools\tmp"); $env:TEMP = $env:TMP = "$tools\tmp"
} else { $dotnet = 'dotnet' }
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'; $env:DOTNET_NOLOGO = '1'; $env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'; $env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'; $env:MSBUILDDISABLENODEREUSE = '1'; $env:UseSharedCompilation = 'false'
[Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'BelowNormal'
function Run([string]$what, [string]$program, [string[]]$with) { Write-Host "== $what"; & $program @with; if ($LASTEXITCODE) { throw "$what failed ($LASTEXITCODE)" } }
$version = ([xml](Get-Content -LiteralPath "$root\Directory.Build.props" -Raw)).Project.PropertyGroup.Version
$packaged = (Get-Content -LiteralPath "$root\payload\mod\VERSION" -TotalCount 1).Trim()
if ($version -ne $packaged) { throw "VCL Desktop is $version and the mod in payload is ${packaged}: one version number for both" }

if (-not $SkipTests) { Run 'Tests' $dotnet @('run', '--project', "$root\tests\VCL.Tests", '-c', 'Release') }
if (Test-Path -LiteralPath $dist) { Get-ChildItem -LiteralPath $dist | Remove-Item -Recurse -Force -Confirm:$false }
Run 'Program' $dotnet @('publish', "$root\src\VCL.Desktop\VCL.Desktop.csproj", '-c', 'Release', '-o', $app, '-v', 'minimal')

Copy-Item -LiteralPath "$root\payload\licences\LICENSE" -Destination "$app\LICENSE.txt"
Get-ChildItem -LiteralPath $app -Recurse -File | Where-Object { $_.Extension -in '.pdb', '.xml' -or $_.Name -eq 'Microsoft.Web.WebView2.WinForms.dll' } | Remove-Item -Force -Confirm:$false

# what the program compares itself with, in Diagnostics
$files = [string[]](Get-ChildItem -LiteralPath $app -Recurse -File | ForEach-Object { $_.FullName.Substring($app.Length + 1).Replace('\', '/') })
[Array]::Sort($files, [StringComparer]::Ordinal)
$sums = foreach ($f in $files) { (Get-FileHash -LiteralPath (Join-Path $app $f) -Algorithm SHA256).Hash + '  ' + $f }
[IO.File]::WriteAllText("$app\files.sha256", ($sums -join "`n") + "`n")

Write-Host '== Archive'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::Open("$dist\VCL-Desktop-Portable.zip", 'Create')
$time = [DateTimeOffset]::new(2026, 12, 28, 0, 0, 0, [TimeSpan]::Zero)
try {
    foreach ($f in $files + 'files.sha256') { $e = $zip.CreateEntry("VCL/$f", 'Optimal'); $e.LastWriteTime = $time; $out = $e.Open(); $in = [IO.File]::OpenRead((Join-Path $app $f)); try { $in.CopyTo($out) } finally { $in.Dispose(); $out.Dispose() } }
    $e = $zip.CreateEntry('VCL/portable.txt'); $e.LastWriteTime = $time; $w = New-Object IO.StreamWriter $e.Open()
    $w.Write("This file makes this copy of VCL Desktop keep its projects, settings and copies in the folder `"Data`" beside VCL.exe.`r`nDelete it to use the usual folder of Windows instead.`r`n"); $w.Dispose()
} finally { $zip.Dispose() }

if (-not $SkipSetup) {
    $iscc = Join-Path $tools 'inno\ISCC.exe'; if (-not (Test-Path -LiteralPath $iscc)) { $iscc = 'ISCC.exe' }
    Run 'Installer' $iscc @('/Q', "/DVersion=$version", "/DSource=$app", "/DOutput=$dist", "$root\installer\VCL-Setup.iss")
}
$list = foreach ($f in 'VCL-Setup.exe', 'VCL-Desktop-Portable.zip', 'VCL\VCL.exe') { if (Test-Path -LiteralPath "$dist\$f") { (Get-FileHash -LiteralPath "$dist\$f" -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + $f.Replace('\', '/') } }
[IO.File]::WriteAllText("$dist\SHA256SUMS.txt", ($list -join "`n") + "`n")
$list
