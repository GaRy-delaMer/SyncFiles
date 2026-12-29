$ErrorActionPreference = "Stop"

# BUILD Mod - SyncFiles (modele _SAMPLES via project.json)

$Base       = $PSScriptRoot
$ConfigPath = Join-Path $Base "project.json"
$Stage      = Join-Path $Base "staging"
$OutDir     = Join-Path $Base "dist"
$Utf8NoBom  = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path $ConfigPath)) { throw "Fichier project.json introuvable : $ConfigPath" }
$Cfg = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json

$ModVersion = $Cfg.version
$ModName    = $Cfg.modName
$FancyName  = $Cfg.fancyName
$AppId      = $Cfg.appId
$AppAuthor  = $Cfg.appAuthor
$AppFolder  = $Cfg.appFolder
$Author     = $Cfg.author
$ZipName    = $Cfg.zipName.Replace("{version}", $ModVersion).Replace("{fancyName}", $FancyName)

function Copy-AsUnixText($Source, $Dest, [hashtable]$Replacements = $null) {
    if (-not (Test-Path $Source)) { throw "Fichier manquant : $Source" }
    $dir = Split-Path $Dest -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $content = [System.IO.File]::ReadAllText($Source, [System.Text.Encoding]::UTF8)
    $content = $content -replace "`r`n", "`n" -replace "`r", "`n"
    if ($Replacements) {
        foreach ($pattern in $Replacements.Keys) {
            $content = [regex]::Replace($content, $pattern, $Replacements[$pattern], [System.Text.RegularExpressions.RegexOptions]::Multiline)
        }
    }
    [System.IO.File]::WriteAllText($Dest, $content, $Utf8NoBom)
}

function Copy-Binary($Source, $Dest) {
    if (-not (Test-Path $Source)) { throw "Fichier binaire manquant : $Source" }
    $dir = Split-Path $Dest -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Copy-Item $Source $Dest -Force
}

# 1. Regenerer images et icones
if (Test-Path (Join-Path $Base "build_images.ps1")) { & (Join-Path $Base "build_images.ps1") }
if (Test-Path (Join-Path $Base "build_icons.ps1"))  { & (Join-Path $Base "build_icons.ps1") }

if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

$ModRoot   = Join-Path $Stage "SyncFiles"
$SyncMyMod = Join-Path $ModRoot "SyncMyMod"
New-Item -ItemType Directory -Path $SyncMyMod -Force | Out-Null
New-Item -ItemType File -Path "$ModRoot\DONTINDX.MSA" -Force | Out-Null

# 2. autoinstall.sh
Copy-AsUnixText "$Base\installeurs\autoinstall.sh" "$SyncMyMod\autoinstall.sh" @{
    '^MODNAME="[^"]*"'    = "MODNAME=""$ModName"""
    '^FANCYNAME="[^"]*"'  = "FANCYNAME=""$FancyName"""
    '^APP_VERSION="[^"]*"' = "APP_VERSION=""$ModVersion"""
    '^AUTHOR="[^"]*"'     = "AUTHOR=""$Author"""
    '^APP_ID="[^"]*"'     = "APP_ID=""$AppId"""
    '^APP_AUTHOR="[^"]*"' = "APP_AUTHOR=""$AppAuthor"""
    '^APP_FOLDER="[^"]*"' = "APP_FOLDER=""$AppFolder"""
}

# 3. Application QML (arborescence complete avec components, views et assets)
$AppDst = "$SyncMyMod\files\app"

Copy-AsUnixText "$Base\App\qml\SyncFiles.qml" "$AppDst\SyncFiles.qml" @{
    'property string modVersion: "[^"]*"' = "property string modVersion: ""$ModVersion"""
}
[System.IO.File]::WriteAllText("$AppDst\version.txt", "$ModVersion", $Utf8NoBom)

Get-ChildItem "$Base\App\qml\components\*.qml" | ForEach-Object {
    Copy-AsUnixText $_.FullName "$AppDst\components\$($_.Name)"
}
Get-ChildItem "$Base\App\qml\views\*.qml" | ForEach-Object {
    Copy-AsUnixText $_.FullName "$AppDst\views\$($_.Name)"
}
Get-ChildItem "$Base\App\qml\assets\*.png" | ForEach-Object {
    Copy-Binary $_.FullName "$AppDst\assets\$($_.Name)"
}

# uninstall.sh dans files\app\ (emplacement attendu par app_delete.sh sur la voiture)
Copy-AsUnixText "$Base\App\scripts\uninstall.sh" "$AppDst\uninstall.sh" @{
    '^MODNAME="[^"]*"' = "MODNAME=""$ModName"""
}

# Icones de l'application
Copy-Binary "$Base\installeurs\assets\Icon_active.png"        "$AppDst\Icon_active.png"
Copy-Binary "$Base\installeurs\assets\Icon_activepressed.png" "$AppDst\Icon_activepressed.png"

# 4. Daemon QNX
Copy-AsUnixText "$Base\App\scripts\syncfiles_daemon.sh" "$SyncMyMod\files\scripts\syncfiles_daemon.sh"

# 5. Langues JSON
Get-ChildItem "$Base\App\langs\*.json" | ForEach-Object {
    Copy-AsUnixText $_.FullName "$SyncMyMod\files\langs\$($_.Name)"
}

# 6. Images d'installation 800x480
foreach ($img in @("installation_completed.png", "installation_updated.png", "installation_aborted.png", "installation_uninstalled.png")) {
    Copy-Binary "$Base\installeurs\assets\$img" "$SyncMyMod\$img"
}

# 7. Documentation Markdown (racine de la cle + docs de l'app)
Get-ChildItem "$Base\App\docs\*.md" | ForEach-Object {
    Copy-AsUnixText $_.FullName "$ModRoot\$($_.Name)"
    Copy-AsUnixText $_.FullName "$SyncMyMod\files\docs\$($_.Name)"
}

# 8. Archive ZIP finale
$ZipDest = Join-Path $OutDir $ZipName
Compress-Archive -Path "$ModRoot\*" -DestinationPath $ZipDest -Force

if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
Write-Host "Archive prete : $ZipDest" -ForegroundColor Green
