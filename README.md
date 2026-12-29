# [MOD / APP] SyncFiles v2.0 - Touch File Explorer & Built-in Viewer (Custom Apps Loader)

**Author:** GaRy delaMer
**Target:** Ford SYNC 3.4 (8" 800x480)

## Description

**SyncFiles** is a standalone touch file explorer with an integrated image & text/log viewer for Ford SYNC 3.4, launched directly from **Custom Apps Loader**.
Designed with an automotive-grade touch UI and strict anti-brick protections, it allows you to browse partitions, inspect logs, review screenshots (such as SyncShot captures), and manage files between USB drives and `/fs/images/fmods_mods_data/` without needing a PC.

## Main Features

- **Touch File Explorer (800x405):** Quick shortcuts for USB (`usb0`-`usb3`, auto-detection & multi-USB picker), `Mods` (`/fs/images/fmods_mods_data/`), `MP` (`/fs/mp/`, Read-Only), `RWData` (`/fs/rwdata/`, Read-Only), and `TMP` (`/fs/tmpfs/`, Read-Only).
- **Built-in Viewer:**
  - **Images** (`.bmp`, `.png`, `.jpg`, `.jpeg`): prev/next navigation, `1x`/`2x` zoom with pan, pinned metadata overlay, RAM-safe scaling.
  - **Text & Logs** (`.txt`, `.log`, `.json`, `.qml`, `.sh`, `.md`, `.cfg`, etc.): monospace viewer, word wrap, font size controls, safe `Start` / `End` (head/tail) slicing for large logs (> 128 KB).
- **Safe File Management:** Copy, Move, Rename, New Folder (built-in AZERTY/QWERTY touch keyboard), and Delete (with mandatory confirmation & extra warning for other mods' folders).
- **Anti-Brick Guard:** Strict daemon-side whitelist. `/fs/mp/`, `/fs/rwdata/`, `/fs/tmpfs/`, `/fs/usb8` (`virtual_usb.img`), and core system paths are strictly read-only. Zero writes to `/fs/rwdata/` and zero idle flash wear (RAM IPC via `/fs/tmpfs/syncfiles/`).
- **Multilingual & Themes:** Auto / EN / FR / DE, Auto / Day / Night themes, plus built-in README viewer.
- **Smart Installer:** Single-reboot Update when a different version is detected, 6s countdown Auto-Uninstall when the same version is detected, plus native `uninstall.sh` hook for Custom Apps Loader long-press delete.

## Requirements

- Jailbroken SYNC 3.4
- **FMods Tools v3.3+**
- **Custom Apps Loader**

## Installation / Update / Uninstall

1. Extract the ZIP contents to the root of a FAT32/exFAT USB drive (`DONTINDX.MSA` + `SyncMyMod/`).
2. Plug into your car and wait for the completion screen, then remove the USB stick to reboot.
3. Launch from **Apps -> Custom Apps -> SyncFiles**.
4. To update to a newer version: plug in the new version (single reboot). To uninstall: plug in the same version again (6s countdown) or long-press the SyncFiles icon in Custom Apps.

## Credits

- **Au{R}oN (FMods Team)** for FMods Tools & Custom Apps Loader.

![Aperçu de SyncMood](dist/ScreenShots.png)
