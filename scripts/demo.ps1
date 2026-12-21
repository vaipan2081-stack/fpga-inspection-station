<#
demo.ps1 - one-step demo: pick an image from images\, put it on the ZedBoard.

    Double-click demo.bat in the project folder, or run:
        powershell -ExecutionPolicy Bypass -File scripts\demo.ps1
        powershell -ExecutionPolicy Bypass -File scripts\demo.ps1 -Image shapes.png
        powershell -ExecutionPolicy Bypass -File scripts\demo.ps1 -Prebuild

How it works (no USB-serial adapter needed):
  1. The image is resized to 320x240 and converted to gray with the SAME
     formula as rtl/rgb2gray.v: (77 R + 150 G + 29 B) >> 8.
  2. It is built into a bitstream as the power-up picture.  Each image gets
     its own bitstream in build\img\<name>\top.bit.  The first build of an
     image takes ~10 minutes; after that it is reused (instant).
     -Prebuild builds every image in images\ ahead of the demo.
  3. The board is programmed over JTAG (PROG micro-USB port).
  The picture appears, the FPGA processes it once with the current
  switches, and BTNC / the switches work as usual.

Optional, if a 3.3 V USB-serial adapter is wired to JA1:
    -Port COM5   programs the standard build\top.bit, then sends the image
                 over UART (~20 s) instead of building a new bitstream.
#>
param(
    [string]$Image,
    [string]$Port,
    [switch]$Prebuild,
    [switch]$Rebuild
)
$ErrorActionPreference = 'Stop'
$W = 320; $H = 240
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

# ---------------- find Vivado ----------------
$vivado = Get-ChildItem 'C:\Xilinx\Vivado\*\bin\vivado.bat', 'C:\AMD\Vivado\*\bin\vivado.bat' -ErrorAction SilentlyContinue |
          Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $vivado) { throw 'Vivado not found under C:\Xilinx or C:\AMD.' }

Add-Type -AssemblyName System.Drawing

function Get-Rgb320([string]$path) {
    # returns a 320x240 System.Drawing.Bitmap (stretched, like send_image.py)
    $src = [System.Drawing.Image]::FromFile($path)
    try {
        $bmp = New-Object System.Drawing.Bitmap $W, $H, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.DrawImage($src, 0, 0, $W, $H)
        $g.Dispose()
        return $bmp
    } finally { $src.Dispose() }
}

function Get-RgbBytes($bmp) {
    # R,G,B bytes for every pixel, row by row (top-left first)
    $rect = New-Object System.Drawing.Rectangle 0, 0, $W, $H
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, $bmp.PixelFormat)
    $raw = New-Object byte[] ($data.Stride * $H)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $raw, 0, $raw.Length)
    $bmp.UnlockBits($data)
    $out = New-Object byte[] ($W * $H * 3)
    $k = 0
    for ($y = 0; $y -lt $H; $y++) {
        $i = $y * $data.Stride
        for ($x = 0; $x -lt $W; $x++) {
            $out[$k] = $raw[$i + 2]; $out[$k + 1] = $raw[$i + 1]; $out[$k + 2] = $raw[$i]   # BGR -> RGB
            $k += 3; $i += 3
        }
    }
    return ,$out
}

function Write-GrayMem([byte[]]$rgb, [string]$memPath) {
    $sb = New-Object System.Text.StringBuilder ($W * $H * 3)
    for ($k = 0; $k -lt $rgb.Length; $k += 3) {
        $gray = (77 * $rgb[$k] + 150 * $rgb[$k + 1] + 29 * $rgb[$k + 2]) -shr 8
        [void]$sb.Append($gray.ToString('x2')).Append("`n")
    }
    [System.IO.File]::WriteAllText($memPath, $sb.ToString())
}

function Invoke-Vivado([string]$tcl, [string]$log, [string[]]$tclargs) {
    $a = @('-mode', 'batch', '-nojournal', '-log', $log, '-source', $tcl)
    if ($tclargs) { $a += '-tclargs'; $a += $tclargs }
    $script:lastOut = @()
    & $vivado @a | ForEach-Object {
        $script:lastOut += $_
        if ($_ -match '^(ERROR|CRITICAL WARNING)|Starting (synth|opt|place|route)_design|write_bitstream completed|Worst negative slack|Programmed|Bitstream:') {
            Write-Host "    $_"
        }
    }
    if ($LASTEXITCODE -ne 0) { throw "Vivado failed (exit $LASTEXITCODE). See $log" }
}

function Build-ImageBit([System.IO.FileInfo]$img) {
    $name = ($img.BaseName -replace '[^A-Za-z0-9_-]', '_')
    $dir  = "build/img/$name"
    $bit  = "$dir/top.bit"
    if ((Test-Path $bit) -and -not $Rebuild -and (Get-Item $bit).LastWriteTime -gt $img.LastWriteTime) {
        Write-Host "  [$($img.Name)] bitstream already built: $bit"
        return $bit
    }
    New-Item -ItemType Directory -Force $dir | Out-Null
    Write-Host "  [$($img.Name)] converting to 320x240 gray..."
    $bmp = Get-Rgb320 $img.FullName
    try { Write-GrayMem (Get-RgbBytes $bmp) "$dir/scene_gray.mem" } finally { $bmp.Dispose() }
    Write-Host "  [$($img.Name)] building bitstream (about 4 minutes, one time only)..."
    $t0 = Get-Date
    Invoke-Vivado 'scripts/build.tcl' "$dir/vivado_build.log" @('1', "$dir/scene_gray.mem", $dir)
    Write-Host ("  [$($img.Name)] built in {0:N1} min -> $bit" -f ((Get-Date) - $t0).TotalMinutes)
    return $bit
}

function Program-Board([string]$bit) {
    Write-Host "  Programming the ZedBoard with $bit ..."
    Invoke-Vivado 'scripts/program.tcl' 'build/vivado_program.log' @($bit)
    if (-not ($script:lastOut -match 'DONE=1')) {
        throw 'Programming did not finish (DONE pin not high). Check: board power ON, PROG micro-USB cable, JP7-JP11 jumpers to GND (JTAG mode).'
    }
    Write-Host '  Board programmed (blue DONE LED should be on).' -ForegroundColor Green
}

function Send-Uart([System.IO.FileInfo]$img, [string]$portName) {
    $bmp = Get-Rgb320 $img.FullName
    try { $rgb = Get-RgbBytes $bmp } finally { $bmp.Dispose() }
    $sp = New-Object System.IO.Ports.SerialPort $portName, 115200, ([System.IO.Ports.Parity]::None), 8, ([System.IO.Ports.StopBits]::One)
    $sp.WriteBufferSize = 262144
    $sp.Open()
    try {
        Write-Host "  Sending $($img.Name) over $portName (about 20 s, LED 0 on while receiving)..."
        $sp.Write([byte[]](0xA5, 0x5A), 0, 2)          # header
        for ($i = 0; $i -lt $rgb.Length; $i += 4096) {
            $n = [Math]::Min(4096, $rgb.Length - $i)
            $sp.Write($rgb, $i, $n)
            Write-Progress -Activity 'UART' -Status "$($i + $n) / $($rgb.Length) bytes" -PercentComplete (100 * ($i + $n) / $rgb.Length)
        }
        while ($sp.BytesToWrite -gt 0) { Start-Sleep -Milliseconds 100 }
        Write-Progress -Activity 'UART' -Completed
    } finally { $sp.Close() }
    Write-Host '  Image sent.' -ForegroundColor Green
}

# ---------------- main ----------------
$images = @(Get-ChildItem images -File | Where-Object { $_.Extension -match '^\.(png|jpe?g|bmp|gif)$' } | Sort-Object Name)
if ($images.Count -eq 0) { throw 'No images found in the images folder.' }

Write-Host ''
Write-Host '=== FPGA image pipeline demo ===' -ForegroundColor Cyan

if ($Prebuild) {
    foreach ($img in $images) { [void](Build-ImageBit $img) }
    Write-Host 'All images built. Run demo.bat to pick one and program the board.' -ForegroundColor Green
    return
}

function Import-OwnImage([string]$path) {
    # copies a picture from anywhere into images\ so it is remembered next time
    $path = $path.Trim('"', ' ')
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "File not found: $path" }
    $f = Get-Item -LiteralPath $path
    if ($f.Extension -notmatch '^\.(png|jpe?g|bmp|gif)$') { throw "Not a supported picture (png, jpg, bmp, gif): $($f.Name)" }
    $dest = Join-Path $root "images\$($f.Name)"
    if ($f.FullName -ne $dest) { Copy-Item -LiteralPath $f.FullName $dest -Force; Write-Host "  Copied $($f.Name) into the images folder." }
    $d = Get-Item -LiteralPath $dest
    $d.LastWriteTime = Get-Date            # a replaced picture with the same name gets rebuilt
    return $d
}

function Select-FileDialog {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title  = 'Choose a picture for the ZedBoard'
    $dlg.Filter = 'Pictures (*.png;*.jpg;*.jpeg;*.bmp;*.gif)|*.png;*.jpg;*.jpeg;*.bmp;*.gif'
    $dlg.InitialDirectory = [Environment]::GetFolderPath('MyPictures')
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $ok = $dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK
    $owner.Dispose()
    if ($ok) { return $dlg.FileName } else { return $null }
}

if ($Image) {
    $sel = $images | Where-Object { $_.Name -ieq $Image -or $_.BaseName -ieq $Image } | Select-Object -First 1
    if (-not $sel) {
        if (Test-Path -LiteralPath $Image -PathType Leaf) { $sel = Import-OwnImage $Image }
        else { throw "Image '$Image' not found (neither a file path nor in images\). Available: $($images.Name -join ', ')" }
    }
} else {
    Write-Host 'Images in the images folder:'
    for ($i = 0; $i -lt $images.Count; $i++) {
        $name = ($images[$i].BaseName -replace '[^A-Za-z0-9_-]', '_')
        $ready = if (Test-Path "build/img/$name/top.bit") { '(ready, instant)' } else { '(first use: ~4 min build)' }
        Write-Host ("  {0}. {1}  {2}" -f ($i + 1), $images[$i].Name, $ready)
    }
    Write-Host '  B. Browse for your own picture...'
    Write-Host '  Or paste / drag-and-drop a picture file path here.'
    $sel = $null
    while (-not $sel) {
        $ans = (Read-Host "Pick 1-$($images.Count), B, or a file path").Trim().Trim('"')
        $n = 0
        try {
            if ([int]::TryParse($ans, [ref]$n) -and $n -ge 1 -and $n -le $images.Count) { $sel = $images[$n - 1] }
            elseif ($ans -ieq 'b') { $p = Select-FileDialog; if ($p) { $sel = Import-OwnImage $p } }
            elseif ($ans -and (Test-Path -LiteralPath $ans -PathType Leaf)) { $sel = Import-OwnImage $ans }
            else { Write-Host '  Not a valid choice, try again.' -ForegroundColor Yellow }
        } catch { Write-Host "  $($_.Exception.Message)" -ForegroundColor Yellow }
    }
}
Write-Host "Selected: $($sel.Name)"

if ($Port) {
    Program-Board 'build/top.bit'
    Start-Sleep -Seconds 1
    Send-Uart $sel $Port
} else {
    $bit = Build-ImageBit $sel
    Program-Board $bit
}

Write-Host ''
Write-Host 'Done. The image is on the monitor (processed with the current switches).' -ForegroundColor Green
Write-Host '  SW1-0 filter, SW3-2 operation -> press BTNC to apply.  SW5-4 palette, SW6 original/processed: instant.'
Write-Host '  BTND = reset (re-runs on the same image).  If the board is power-cycled, run the demo again.'
