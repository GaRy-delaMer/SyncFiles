Add-Type -AssemblyName System.Drawing

# ==============================================================================
# SyncFiles - build_screenshots.ps1
# Genere :
#   1. dist\ScreenShots.png (Planche globale composite)
#   2. dist\screenshots\ScreenShots_XX.png (Captures individuelles reduites)
# ==============================================================================

$ErrorActionPreference = "Stop"

$Base           = $PSScriptRoot
$ScreenshotsDir = Join-Path $Base "screenshots"
$DistDir        = Join-Path $Base "dist"
$DistScreensDir = Join-Path $DistDir "screenshots"

if (-not (Test-Path $ScreenshotsDir)) {
    throw "Dossier screenshots introuvable : $ScreenshotsDir"
}
New-Item -ItemType Directory -Path $DistDir, $DistScreensDir -Force | Out-Null

# Recherche des captures (.bmp et .png)
$files = Get-ChildItem -Path $ScreenshotsDir -File | Where-Object {
    $_.Extension -match '^\.(bmp|png)$'
} | Sort-Object Name

if ($files.Count -eq 0) {
    Write-Warning "Aucune capture (.bmp ou .png) dans $ScreenshotsDir"
    return
}

$count = $files.Count
Write-Host "Traitement de $count captures d'ecran..." -ForegroundColor Cyan

# Dimensions reduites de 50 % (800x480 -> 400x240)
$tileW  = 400
$tileH  = 240
$gap    = 10
$margin = 14

# Grille automatique (ex: 5x4 pour 20 images)
$cols = if ($count -gt 15) { 5 } elseif ($count -gt 8) { 4 } elseif ($count -gt 3) { 3 } else { 2 }
$rows = [math]::Ceiling($count / $cols)

$boardW = ($cols * $tileW) + (($cols - 1) * $gap) + (2 * $margin)
$boardH = ($rows * $tileH) + (($rows - 1) * $gap) + (2 * $margin)

$boardBmp = New-Object System.Drawing.Bitmap($boardW, $boardH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$boardG   = [System.Drawing.Graphics]::FromImage($boardBmp)
$boardG.Clear([System.Drawing.Color]::FromArgb(255, 10, 16, 26))
$boardG.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$boardG.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
$boardG.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

$borderPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120, 46, 155, 255), 1.2)

for ($i = 0; $i -lt $count; $i++) {
    $f = $files[$i]
    $src = [System.Drawing.Bitmap]::FromFile($f.FullName)

    # 1. Image individuelle reduite par 2 dans dist\screenshots\
    $indivBmp = New-Object System.Drawing.Bitmap($tileW, $tileH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $indivG   = [System.Drawing.Graphics]::FromImage($indivBmp)
    $indivG.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $indivG.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $indivG.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

    $indivG.DrawImage($src, 0, 0, $tileW, $tileH)

    $outIndivName = ("ScreenShots_{0:D2}.png" -f ($i + 1))
    $outIndivPath = Join-Path $DistScreensDir $outIndivName
    $indivBmp.Save($outIndivPath, [System.Drawing.Imaging.ImageFormat]::Png)

    $indivG.Dispose()
    $indivBmp.Dispose()

    # 2. Positionnement sur la planche composite
    $col = $i % $cols
    $row = [math]::Floor($i / $cols)
    $x = $margin + ($col * ($tileW + $gap))
    $y = $margin + ($row * ($tileH + $gap))

    $boardG.DrawImage($src, $x, $y, $tileW, $tileH)
    $boardG.DrawRectangle($borderPen, $x, $y, $tileW, $tileH)

    $src.Dispose()
    Write-Host "  -> [$($i + 1)/$count] dist\screenshots\$outIndivName" -ForegroundColor Gray
}

# Sauvegarde de la planche globale
$boardPath = Join-Path $DistDir "ScreenShots.png"
$boardBmp.Save($boardPath, [System.Drawing.Imaging.ImageFormat]::Png)

$borderPen.Dispose()
$boardG.Dispose()
$boardBmp.Dispose()

Write-Host "`n[OK] Planche globale : $boardPath ($boardW x $boardH)" -ForegroundColor Green
Write-Host "[OK] Captures FMods  : $DistScreensDir\*.png" -ForegroundColor Green
