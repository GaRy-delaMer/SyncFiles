# SyncFiles v2.0

Explorateur de fichiers tactile avec visionneuse intégrée pour Ford SYNC 3.4, lancé via **Custom Apps Loader**.

## Fonctionnalités

- **Explorateur tactile (800x405)** : Raccourcis rapides vers USB (`usb0`-`usb3`), `/fs/images/fmods_mods_data/`, `/fs/mp/` (RO), `/fs/rwdata/` (RO).
- **Visionneuse intégrée** : Images (`.png`, `.bmp`, `.jpg`, `.jpeg` avec zoom 1x/2x et précédent/suivant) et fichiers texte/logs (`.txt`, `.log`, `.json`, `.qml`, `.sh`, `.md`, etc., extrait début/fin sécurisé au-delà de 128 Ko).
- **Opérations sécurisées** : Copier, Déplacer, Renommer, Nouveau dossier, Supprimer (confirmation obligatoire).
- **Protection anti-brick** : Liste blanche stricte côté démon. `/fs/mp/`, `/fs/rwdata/`, `/fs/usb8` et les fichiers système de `syncfiles` sont strictement protégés.
- **Langues & Thème** : Auto / FR / EN / DE, Auto / Jour / Nuit.

## Prérequis

- SYNC 3.4 jailbreaké
- FMods Tools v3.3+
- Custom Apps Loader

## Auteur

GaRy delaMer | Communauté FMods
