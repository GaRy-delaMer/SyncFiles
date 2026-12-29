$ErrorActionPreference = "Stop"

# BUILD Mod - SyncFiles (source de verite : project.json)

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

# 1. Regenere images et icones depuis app.jon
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
    '^VERSION="[^"]*"'    = "VERSION=""$ModVersion"""
    '^AUTHOR="[^"]*"'     = "AUTHOR=""$Author"""
    '^APP_ID="[^"]*"'     = "APP_ID=""$AppId"""
    '^APP_AUTHOR="[^"]*"' = "APP_AUTHOR=""$AppAuthor"""
    '^APP_FOLDER="[^"]*"' = "APP_FOLDER=""$AppFolder"""
}

# 3. Fichiers App QML + uninstall.sh + Icones
$AppSrc = "$Base\SyncFiles\files\app"
$AppDst = "$SyncMyMod\files\app"

Copy-AsUnixText "$AppSrc\SyncFiles.qml" "$AppDst\SyncFiles.qml" @{
    'property string modVersion: "[^"]*"' = "property string modVersion: ""$ModVersion"""
}
foreach ($qml in @("SyncFilesI18n.qml", "SyncFilesViewer.qml", "SyncFilesKeyboard.qml", "SyncFilesDialogs.qml")) {
    Copy-AsUnixText "$AppSrc\$qml" "$AppDst\$qml"
}
Copy-AsUnixText "$AppSrc\uninstall.sh" "$AppDst\uninstall.sh" @{
    '^MODNAME="[^"]*"' = "MODNAME=""$ModName"""
}

Copy-Binary "$Base\assets\Icon_active.png"        "$AppDst\Icon_active.png"
Copy-Binary "$Base\assets\Icon_activepressed.png" "$AppDst\Icon_activepressed.png"

Get-ChildItem "$AppSrc\assets\*.png" | ForEach-Object {
    Copy-Binary $_.FullName "$AppDst\assets\$($_.Name)"
}

# 4. Daemon QNX
Copy-AsUnixText "$Base\SyncFiles\files\scripts\syncfiles_daemon.sh" "$SyncMyMod\files\scripts\syncfiles_daemon.sh"

# 5. Langues JSON
Get-ChildItem "$Base\SyncFiles\files\langs\*.json" | ForEach-Object {
    Copy-AsUnixText $_.FullName "$SyncMyMod\files\langs\$($_.Name)"
}

# 6. Images installation 800x480
foreach ($img in @("installation_completed.png", "installation_updated.png", "installation_aborted.png", "installation_uninstalled.png")) {
    Copy-Binary "$Base\assets\$img" "$SyncMyMod\$img"
}
# 7. Docs README (racine ZIP + embarques pour l'onglet A propos)
foreach ($rm in @("README.md", "README_FR.md", "README_DE.md")) {
    $srcDoc = "$Base\docs\$rm"
    if (Test-Path $srcDoc) {
        Copy-AsUnixText $srcDoc "$ModRoot\$rm"
        Copy-AsUnixText $srcDoc "$SyncMyMod\files\docs\$rm"
    }
}

# 8. Archive finale
$ZipDest = Join-Path $OutDir $ZipName
Compress-Archive -Path "$ModRoot\*" -DestinationPath $ZipDest -Force

if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
Write-Host "Archive prete : $ZipDest" -ForegroundColor Green
