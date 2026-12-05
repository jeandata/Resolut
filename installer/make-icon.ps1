# Gera installer\StretchToggle.ico (ícone do instalador e de "Aplicativos instalados"):
# monitor em linhas brancas com setas vermelhas, sobre um quadrado escuro arredondado.
param([string]$Out = (Join-Path $PSScriptRoot 'StretchToggle.ico'))
Add-Type -AssemblyName System.Drawing

function New-IconPng([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.PixelOffsetMode = 'Half'
    $k = $size / 32.0
    $g.ScaleTransform($k, $k)

    $bg = New-Object System.Drawing.Drawing2D.GraphicsPath
    $r = 7
    $bg.AddArc(0, 0, $r, $r, 180, 90); $bg.AddArc(32 - $r, 0, $r, $r, 270, 90)
    $bg.AddArc(32 - $r, 32 - $r, $r, $r, 0, 90); $bg.AddArc(0, 32 - $r, $r, $r, 90, 90); $bg.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(32, 32, 36))), $bg)

    $white = [System.Drawing.Color]::White
    $pen = New-Object System.Drawing.Pen $white, 2
    $g.DrawRectangle($pen, 5, 7, 22, 14)
    $g.FillRectangle((New-Object System.Drawing.SolidBrush $white), 14.5, 22, 3, 2.5)
    $g.DrawLine($pen, 10, 25, 22, 25)

    $acc = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 70, 85)), 2
    $acc.StartCap = 'Round'; $acc.EndCap = 'Round'
    $g.DrawLine($acc, 9.5, 14, 22.5, 14)
    $g.DrawLine($acc, 9.5, 14, 12.5, 11); $g.DrawLine($acc, 9.5, 14, 12.5, 17)
    $g.DrawLine($acc, 22.5, 14, 19.5, 11); $g.DrawLine($acc, 22.5, 14, 19.5, 17)
    $g.Dispose()

    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return ,$ms.ToArray()
}

# Monta o .ico com imagens PNG (formato aceito desde o Windows Vista).
$sizes = 16, 20, 24, 32, 40, 48, 64, 256
$pngs = foreach ($s in $sizes) { ,(New-IconPng $s) }
$fs = [System.IO.File]::Create($Out)
$w = New-Object System.IO.BinaryWriter $fs
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $dim = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
    $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$pngs[$i].Length); $w.Write([uint32]$offset)
    $offset += $pngs[$i].Length
}
foreach ($p in $pngs) { $w.Write($p) }
$w.Close()
Write-Host "Icone gerado: $Out"
