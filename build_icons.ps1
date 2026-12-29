Add-Type -AssemblyName System.Drawing

# BUILD Icones - SyncFiles (Custom Apps Loader + UI interne via project.json)

$Base       = $PSScriptRoot
$ConfigPath = Join-Path $Base "project.json"
$AssetsDir  = Join-Path $Base "assets"
$UiDir      = Join-Path $Base "SyncFiles\files\app\assets"

if (-not (Test-Path $ConfigPath)) { throw "Fichier project.json introuvable : $ConfigPath" }
New-Item -ItemType Directory -Path $AssetsDir, $UiDir -Force | Out-Null

$null = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json

function New-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function New-RgbaCanvas([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    return @{ Bmp = $bmp; G = $g }
}

function Save-RgbaCanvas($c, [string]$OutPath) {
    $c.Bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $c.G.Dispose()
    $c.Bmp.Dispose()
}

function Draw-SyncFilesAppIcon([string]$OutPath, [bool]$Pressed) {
    $c = New-RgbaCanvas 128 128
    $g = $c.G

    $bgTop     = if ($Pressed) { [System.Drawing.Color]::FromArgb(255, 16, 46, 78) }   else { [System.Drawing.Color]::FromArgb(255, 22, 60, 102) }
    $bgBot     = if ($Pressed) { [System.Drawing.Color]::FromArgb(255, 8, 22, 38) }    else { [System.Drawing.Color]::FromArgb(255, 10, 26, 46) }
    $borderCol = if ($Pressed) { [System.Drawing.Color]::FromArgb(255, 115, 205, 255) } else { [System.Drawing.Color]::FromArgb(255, 46, 155, 255) }
    $strokeCol = if ($Pressed) { [System.Drawing.Color]::FromArgb(255, 210, 232, 250) } else { [System.Drawing.Color]::White }
    $accCol    = if ($Pressed) { [System.Drawing.Color]::FromArgb(255, 235, 160, 32) }  else { [System.Drawing.Color]::FromArgb(255, 243, 176, 44) }

    # Badge MY20 sombre bleu Ford
    $bgRect  = [System.Drawing.RectangleF]::new(6, 6, 116, 116)
    $bgPath  = New-RoundedRectPath 6 6 116 116 24
    $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($bgRect, $bgTop, $bgBot, [float]90)
    $g.FillPath($bgBrush, $bgPath)
    $pBorder = New-Object System.Drawing.Pen($borderCol, 3.0)
    $g.DrawPath($pBorder, $bgPath)
    $bgBrush.Dispose(); $pBorder.Dispose(); $bgPath.Dispose()

    $pMain = New-Object System.Drawing.Pen($strokeCol, 4.2)
    $pMain.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pMain.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $pMain.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    $pBlue = New-Object System.Drawing.Pen($borderCol, 3.6)
    $pBlue.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pBlue.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round

    # Dossier minimaliste trait fin (coherent avec SyncShot MY20)
    $folderPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $folderPath.AddLine(24, 34, 48, 34)
    $folderPath.AddLine(48, 34, 56, 43)
    $folderPath.AddLine(56, 43, 98, 43)
    $folderPath.AddLine(98, 43, 98, 90)
    $folderPath.AddLine(98, 90, 24, 90)
    $folderPath.CloseFigure()
    $g.DrawPath($pMain, $folderPath)
    $folderPath.Dispose()

    # Ligne interne de dossier + traits fichier
    $g.DrawLine($pBlue, 25, 53, 97, 53)
    $g.DrawLine($pBlue, 36, 65, 62, 65)
    $g.DrawLine($pBlue, 36, 76, 54, 76)

    # Loupe visionneuse (badge bas droite)
    $bMask = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 13, 33, 56))
    $g.FillEllipse($bMask, 66, 62, 34, 34)
    $bMask.Dispose()

    $pLens = New-Object System.Drawing.Pen($accCol, 4.6)
    $pLens.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pLens.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawEllipse($pLens, 68, 64, 28, 28)
    $g.DrawLine($pLens, 92, 88, 104, 100)

    $pLens.Dispose(); $pBlue.Dispose(); $pMain.Dispose()
    Save-RgbaCanvas $c $OutPath
}

$ActivePath  = Join-Path $AssetsDir "Icon_active.png"
$PressedPath = Join-Path $AssetsDir "Icon_activepressed.png"

Draw-SyncFilesAppIcon $ActivePath  $false
Draw-SyncFilesAppIcon $PressedPath $true

# --- Icones UI internes 36x36 ---

# folder.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$b1 = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 224, 162, 42))
$b2 = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 250, 198, 78))
$p1 = New-RoundedRectPath 3 6 14 8 2
$p2 = New-RoundedRectPath 3 10 30 20 4
$g.FillPath($b1, $p1); $g.FillPath($b2, $p2)
$b1.Dispose(); $b2.Dispose(); $p1.Dispose(); $p2.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "folder.png")

# file_img.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$bF = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 46, 155, 255))
$pF = New-RoundedRectPath 4 5 28 26 4
$g.FillPath($bF, $pF)
$bS = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 215, 90))
$g.FillEllipse($bS, 9, 9, 6, 6)
$bM = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 238, 247, 255))
$pts = [System.Drawing.Point[]]@(
    [System.Drawing.Point]::new(7, 27),
    [System.Drawing.Point]::new(15, 17),
    [System.Drawing.Point]::new(21, 23),
    [System.Drawing.Point]::new(25, 18),
    [System.Drawing.Point]::new(29, 27)
)
$g.FillPolygon($bM, $pts)
$bF.Dispose(); $pF.Dispose(); $bS.Dispose(); $bM.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "file_img.png")

# file_txt.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$bD = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 226, 236, 246))
$pD = New-RoundedRectPath 6 4 24 28 3
$g.FillPath($bD, $pD)
$bL = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 46, 130, 200))
$g.FillRectangle($bL, 10, 10, 16, 3)
$g.FillRectangle($bL, 10, 16, 16, 3)
$g.FillRectangle($bL, 10, 22, 11, 3)
$bD.Dispose(); $pD.Dispose(); $bL.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "file_txt.png")

# file_other.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$bO = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 140, 160, 182))
$pO = New-RoundedRectPath 6 4 24 28 3
$g.FillPath($bO, $pO)
$bO.Dispose(); $pO.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "file_other.png")

# lock_ro.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$pSh = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 243, 176, 44), 3.2)
$g.DrawArc($pSh, 11, 5, 14, 14, 180, 180)
$g.DrawLine($pSh, 11, 12, 11, 16)
$g.DrawLine($pSh, 25, 12, 25, 16)
$bLk = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 243, 176, 44))
$pLk = New-RoundedRectPath 8 15 20 15 3
$g.FillPath($bLk, $pLk)
$pSh.Dispose(); $bLk.Dispose(); $pLk.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "lock_ro.png")

# usb.png
$c = New-RgbaCanvas 36 36; $g = $c.G
$bCap = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 210, 224, 238))
$bUsb = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 46, 155, 255))
$g.FillRectangle($bCap, 12, 4, 12, 8)
$pUsb = New-RoundedRectPath 9 11 18 20 4
$g.FillPath($bUsb, $pUsb)
$bCap.Dispose(); $bUsb.Dispose(); $pUsb.Dispose()
Save-RgbaCanvas $c (Join-Path $UiDir "usb.png")

Write-Host "Icones Custom Apps Loader & UI creees :" -ForegroundColor Green
Write-Host " - $ActivePath" -ForegroundColor Gray
Write-Host " - $PressedPath" -ForegroundColor Gray
Write-Host " - $UiDir\*.png" -ForegroundColor Gray
