# SyncFiles v2.0

Community touch file explorer & built-in viewer for Ford SYNC 3.4, launched via **Custom Apps Loader**.

## Features

- **Touch Explorer (800x405)**: Quick shortcuts to USB (`usb0`-`usb3`), `/fs/images/fmods_mods_data/`, `/fs/mp/` (RO), `/fs/rwdata/` (RO).
- **Built-in Viewer**: Images (`.png`, `.bmp`, `.jpg`, `.jpeg` with 1x/2x zoom and prev/next) and text/logs (`.txt`, `.log`, `.json`, `.qml`, `.sh`, `.md`, etc., safe head/tail slicing for large logs > 128 KB).
- **Safe File Operations**: Copy, Move, Rename, New Folder, Delete (mandatory confirmation).
- **Anti-Brick Guard**: Strict daemon-side whitelist. `/fs/mp/`, `/fs/rwdata/`, `/fs/usb8` and core `syncfiles` files are strictly read-only/protected.
- **Multilingual & Theme**: Auto / EN / FR / DE, Auto / Day / Night.

## Requirements

- Jailbroken SYNC 3.4
- FMods Tools v3.3+
- Custom Apps Loader

## Author

GaRy delaMer | FMods Community
