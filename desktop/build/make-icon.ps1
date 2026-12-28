# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
# Draws src\VCL.Desktop\VCL.ico from the geometry of the logo (payload\studio\icon.svg), one picture for each size. Needs Windows only.
param([string]$To = (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\VCL.Desktop\VCL.ico'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationCore, WindowsBase
function Color([string]$c) { [Windows.Media.ColorConverter]::ConvertFromString($c) }
function Picture([int]$size) {
    $v = New-Object Windows.Media.DrawingVisual
    $d = $v.RenderOpen()
    $d.PushTransform((New-Object Windows.Media.ScaleTransform ($size / 200.0), ($size / 200.0)))
    $tile = New-Object Windows.Media.LinearGradientBrush (Color '#33194f'), (Color '#1b0f2e'), 45.0
    $d.DrawRoundedRectangle($tile, $null, (New-Object Windows.Rect 0, 0, 200, 200), 44, 44)
    $small = $size -le 24                                        # at these sizes thicker lines and one window read better
    $w = if ($small) { 26.0 } else { 20.0 }
    $roof = New-Object Windows.Media.LinearGradientBrush (Color '#ff3d8b'), (Color '#ff9a4d'), 0.0
    $d.DrawGeometry($null, (New-Object Windows.Media.Pen $roof, $w), [Windows.Media.Geometry]::Parse('M34,96 L100,38 L166,96'))
    $d.DrawGeometry($null, (New-Object Windows.Media.Pen (New-Object Windows.Media.SolidColorBrush (Color '#3fe0cf')), $w), [Windows.Media.Geometry]::Parse('M48,112 L100,164 L152,112'))
    $light = New-Object Windows.Media.SolidColorBrush (Color '#ffd9a0')
    if ($small) { $d.DrawRectangle($light, $null, (New-Object Windows.Rect 84, 82, 32, 32)) }
    else { foreach ($x in 83.0, 102.5) { foreach ($y in 80.0, 99.5) { $d.DrawRectangle($light, $null, (New-Object Windows.Rect $x, $y, 14.5, 14.5)) } } }
    $d.Close()
    $b = New-Object Windows.Media.Imaging.RenderTargetBitmap $size, $size, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
    $b.Render($v)
    $e = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
    $m = New-Object IO.MemoryStream
    $e.Save($m)
    , $m.ToArray()
}
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$all = foreach ($s in $sizes) { , (Picture $s) }
$o = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $o
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$at = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $n = [byte]($sizes[$i] % 256)
    $w.Write($n); $w.Write($n); $w.Write([byte]0); $w.Write([byte]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$all[$i].Length); $w.Write([uint32]$at)
    $at += $all[$i].Length
}
foreach ($p in $all) { $w.Write([byte[]]$p) }
[IO.File]::WriteAllBytes($To, $o.ToArray())
"$To  $($o.Length) bytes"
