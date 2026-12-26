<#
.SYNOPSIS
  QYNVIX OS — Procedural 4K Flagship Wallpaper & Plymouth Boot Logo Generator
.DESCRIPTION
  Generates crisp, deterministic, anti-aliased branding assets locally using .NET System.Drawing:
    1. rootfs/usr/share/backgrounds/qynvix/qynvix-dark.png   (3840x2160 4K Dark)
    2. rootfs/usr/share/backgrounds/qynvix/qynvix-light.png  (3840x2160 4K Light)
    3. rootfs/usr/share/plymouth/themes/qynvix/watermark.png (480x140 RGBA Transparent)
#>
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

function New-RadialGlow {
    param(
        [System.Drawing.Graphics]$g,
        [float]$cx, [float]$cy, [float]$rx, [float]$ry,
        [System.Drawing.Color]$centerColor
    )
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddEllipse([float]($cx - $rx), [float]($cy - $ry), [float]($rx * 2), [float]($ry * 2))
    $brush = [System.Drawing.Drawing2D.PathGradientBrush]::new($path)
    $brush.CenterPoint = [System.Drawing.PointF]::new($cx, $cy)
    $brush.CenterColor = $centerColor
    $brush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $centerColor.R, $centerColor.G, $centerColor.B))
    $g.FillPath($brush, $path)
    $brush.Dispose()
    $path.Dispose()
}

function Draw-GlassRibbon {
    param(
        [System.Drawing.Graphics]$g,
        [int]$w, [int]$h,
        [float]$yLeft, [float]$yCtrl1, [float]$yCtrl2, [float]$yRight,
        [float]$thickness,
        [System.Drawing.Color]$fillStart,
        [System.Drawing.Color]$fillEnd,
        [System.Drawing.Color]$rimColor
    )
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p0 = [System.Drawing.PointF]::new(-40.0, $yLeft)
    $p1 = [System.Drawing.PointF]::new([float]($w * 0.32), $yCtrl1)
    $p2 = [System.Drawing.PointF]::new([float]($w * 0.68), $yCtrl2)
    $p3 = [System.Drawing.PointF]::new([float]($w + 40), $yRight)

    $q3 = [System.Drawing.PointF]::new([float]($w + 40), [float]($yRight + $thickness))
    $q2 = [System.Drawing.PointF]::new([float]($w * 0.66), [float]($yCtrl2 + $thickness * 1.15))
    $q1 = [System.Drawing.PointF]::new([float]($w * 0.34), [float]($yCtrl1 + $thickness * 0.85))
    $q0 = [System.Drawing.PointF]::new(-40.0, [float]($yLeft + $thickness))

    $path.AddBezier($p0, $p1, $p2, $p3)
    $path.AddLine($p3, $q3)
    $path.AddBezier($q3, $q2, $q1, $q0)
    $path.CloseFigure()

    $rect = [System.Drawing.RectangleF]::new(0.0, 0.0, [float]$w, [float]$h)
    $brush = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, $fillStart, $fillEnd, 18.0)
    $g.FillPath($brush, $path)
    $brush.Dispose()

    # Crisp luminous top edge highlight
    $rimPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $rimPath.AddBezier($p0, $p1, $p2, $p3)
    $pen = [System.Drawing.Pen]::new($rimColor, 4.0)
    $g.DrawPath($pen, $rimPath)
    $pen.Dispose()
    $rimPath.Dispose()
    $path.Dispose()
}

function Generate-Wallpaper {
    param([string]$OutPath, [bool]$IsDark)

    $dir = Split-Path -Parent $OutPath
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $w = 3840
    $h = 2160
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    if ($IsDark) {
        $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            $rect,
            [System.Drawing.Color]::FromArgb(255, 6, 10, 20),
            [System.Drawing.Color]::FromArgb(255, 14, 24, 46),
            35.0
        )
        $g.FillRectangle($bgBrush, $rect)
        $bgBrush.Dispose()

        # Ambient aurora radial glows
        New-RadialGlow $g ($w * 0.24) ($h * 0.30) 1450 980 ([System.Drawing.Color]::FromArgb(115, 37, 99, 235))
        New-RadialGlow $g ($w * 0.76) ($h * 0.62) 1500 1050 ([System.Drawing.Color]::FromArgb(105, 0, 229, 255))
        New-RadialGlow $g ($w * 0.52) ($h * 0.48) 1250 850 ([System.Drawing.Color]::FromArgb(95, 99, 102, 241))

        # Sweeping smoked-glass flagship ribbons
        Draw-GlassRibbon $g $w $h 1260 640 1620 820 520 `
            ([System.Drawing.Color]::FromArgb(110, 15, 23, 42)) `
            ([System.Drawing.Color]::FromArgb(135, 37, 99, 235)) `
            ([System.Drawing.Color]::FromArgb(170, 56, 189, 248))

        Draw-GlassRibbon $g $w $h 1480 920 1320 540 460 `
            ([System.Drawing.Color]::FromArgb(95, 30, 27, 75)) `
            ([System.Drawing.Color]::FromArgb(125, 0, 229, 255)) `
            ([System.Drawing.Color]::FromArgb(215, 0, 229, 255))

        Draw-GlassRibbon $g $w $h 1760 1240 1040 1260 620 `
            ([System.Drawing.Color]::FromArgb(145, 7, 11, 20)) `
            ([System.Drawing.Color]::FromArgb(110, 79, 70, 229)) `
            ([System.Drawing.Color]::FromArgb(155, 129, 140, 248))

        Draw-GlassRibbon $g $w $h 520 960 220 680 340 `
            ([System.Drawing.Color]::FromArgb(70, 14, 165, 233)) `
            ([System.Drawing.Color]::FromArgb(55, 99, 102, 241)) `
            ([System.Drawing.Color]::FromArgb(110, 186, 230, 253))
    }
    else {
        $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
            $rect,
            [System.Drawing.Color]::FromArgb(255, 244, 248, 252),
            [System.Drawing.Color]::FromArgb(255, 224, 234, 248),
            35.0
        )
        $g.FillRectangle($bgBrush, $rect)
        $bgBrush.Dispose()

        # Soft daylight refractions
        New-RadialGlow $g ($w * 0.25) ($h * 0.28) 1500 1000 ([System.Drawing.Color]::FromArgb(95, 59, 130, 246))
        New-RadialGlow $g ($w * 0.76) ($h * 0.60) 1550 1050 ([System.Drawing.Color]::FromArgb(90, 6, 182, 212))
        New-RadialGlow $g ($w * 0.52) ($h * 0.46) 1300 880 ([System.Drawing.Color]::FromArgb(75, 129, 140, 248))

        # Matching frosted-glass ribbons
        Draw-GlassRibbon $g $w $h 1260 640 1620 820 520 `
            ([System.Drawing.Color]::FromArgb(115, 255, 255, 255)) `
            ([System.Drawing.Color]::FromArgb(110, 147, 197, 253)) `
            ([System.Drawing.Color]::FromArgb(220, 255, 255, 255))

        Draw-GlassRibbon $g $w $h 1480 920 1320 540 460 `
            ([System.Drawing.Color]::FromArgb(95, 165, 243, 252)) `
            ([System.Drawing.Color]::FromArgb(115, 59, 130, 246)) `
            ([System.Drawing.Color]::FromArgb(200, 240, 249, 255))

        Draw-GlassRibbon $g $w $h 1760 1240 1040 1260 620 `
            ([System.Drawing.Color]::FromArgb(120, 226, 232, 240)) `
            ([System.Drawing.Color]::FromArgb(95, 129, 140, 248)) `
            ([System.Drawing.Color]::FromArgb(190, 255, 255, 255))

        Draw-GlassRibbon $g $w $h 520 960 220 680 340 `
            ([System.Drawing.Color]::FromArgb(80, 186, 230, 253)) `
            ([System.Drawing.Color]::FromArgb(75, 199, 210, 254)) `
            ([System.Drawing.Color]::FromArgb(180, 255, 255, 255))
    }

    $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $bmp.Dispose()
    Write-Host "Generated wallpaper: $OutPath"
}

function Generate-PlymouthWatermark {
    param([string]$OutPath)

    $dir = Split-Path -Parent $OutPath
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $w = 520
    $h = 128
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    # Geometric Q emblem (left)
    $ringRect = New-Object System.Drawing.RectangleF(24, 24, 72, 72)
    $ringBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $ringRect,
        [System.Drawing.Color]::FromArgb(255, 0, 229, 255),
        [System.Drawing.Color]::FromArgb(255, 99, 102, 241),
        45.0
    )
    $ringPen = New-Object System.Drawing.Pen($ringBrush, 11.0)
    $ringPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $ringPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawEllipse($ringPen, $ringRect)

    $slashPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0, 229, 255), 11.0)
    $slashPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $slashPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine($slashPen, 72.0, 72.0, 102.0, 102.0)

    $coreBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 224, 242, 254))
    $g.FillEllipse($coreBrush, 54.0, 54.0, 12.0, 12.0)

    # Crisp optically tracked QYNVIX wordmark (right)
    $font = New-Object System.Drawing.Font("Segoe UI", 42, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $textBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(250, 248, 250, 252))
    $fmt = [System.Drawing.StringFormat]::GenericTypographic
    $letters = @("Q", "Y", "N", "V", "I", "X")
    $x = 138.0
    foreach ($ch in $letters) {
        $g.DrawString($ch, $font, $textBrush, $x, 34.0, $fmt)
        $sz = $g.MeasureString($ch, $font, 1000, $fmt)
        $x += $sz.Width + 18.0
    }

    $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)

    $font.Dispose()
    $textBrush.Dispose()
    $coreBrush.Dispose()
    $slashPen.Dispose()
    $ringPen.Dispose()
    $ringBrush.Dispose()
    $g.Dispose()
    $bmp.Dispose()
    Write-Host "Generated Plymouth watermark: $OutPath"
}

$root = Split-Path -Parent $PSScriptRoot
Generate-Wallpaper -OutPath (Join-Path $root "rootfs\usr\share\backgrounds\qynvix\qynvix-dark.png") -IsDark $true
Generate-Wallpaper -OutPath (Join-Path $root "rootfs\usr\share\backgrounds\qynvix\qynvix-light.png") -IsDark $false
Generate-PlymouthWatermark -OutPath (Join-Path $root "rootfs\usr\share\plymouth\themes\qynvix\watermark.png")
