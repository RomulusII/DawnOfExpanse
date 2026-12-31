# Dunya gunduz seridini (+-33,75 derece) 21600x10800 NASA kaynagindan 16384x3072 PNG'ye indirir.
# Godot 16384 pikselden genis resmi acamaz; make_space_tex.gd "hd" bu PNG'yi okur
# (docs/uzay-kaynaklari.md). Bu dosya ASCII kalir.
param([Parameter(Mandatory)] [string] $Dir)   # art_src\space
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$img = [System.Drawing.Image]::FromFile((Join-Path $Dir 'world.topo.bathy.200407.3x21600x10800.jpg'))
$band = 33.75
$y0 = [int][math]::Round((90 - $band) / 180 * $img.Height)
$y1 = [int][math]::Round((90 + $band) / 180 * $img.Height)
$bmp = New-Object System.Drawing.Bitmap 16384, 3072, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$ia = New-Object System.Drawing.Imaging.ImageAttributes
$ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
$g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, 16384, 3072), 0, $y0, $img.Width, ($y1 - $y0), [System.Drawing.GraphicsUnit]::Pixel, $ia)
$g.Dispose(); $img.Dispose()
$bmp.Save((Join-Path $Dir 'earth_day_band_16k.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
'earth_day_band_16k.png 16384x3072'
