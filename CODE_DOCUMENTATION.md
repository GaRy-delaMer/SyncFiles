# SyncFiles v1.1 — Documentation technique du code (QNX Shell & QML)

## 1. Vue d'ensemble de l'architecture

SyncFiles repose sur une séparation stricte en **deux couches** afin de respecter les règles de sécurité FMods / SyncDB (zéro écriture dans `/fs/rwdata/`, zéro usure flash eMMC au repos, et verrouillage anti-brick côté système) :

1. **Interface QML (Qt 5.6 / ES5 strict)** — exécutée dans le processus HMI Ford via **Custom Apps Loader** (`/fs/mp/fordhmi/qml/hmicustomapps/apps/GaRyDelaMer/SyncFiles/`).
   - Assure la navigation en lecture (`FolderListModel`), la visionneuse d'images et de petits fichiers texte (`XMLHttpRequest GET`), la saisie tactile et les réglages.
   - Ne réalise **aucune** opération système directe ni écriture critique.
2. **Démon QNX (`syncfiles_daemon.sh`)** — lancé au boot via `/fs/mp/scripts/startup_gf.sh`.
   - Seule autorité pour les opérations d'écriture (`MKDIR`, `RENAME`, `DELETE`, `COPY`, `MOVE`), la détection USB (`usb0`–`usb3`), le calcul `df -k` et l'extraction sécurisée des gros logs (`READ_HEAD`, `READ_TAIL`).
   - Applique une **liste blanche stricte** avec résolution canonique des chemins.

### Canal IPC en RAM (`/fs/tmpfs/syncfiles/`)

| Fichier                | Producteur              | Consommateur        | Rôle                                                                    |
| :--------------------- | :---------------------- | :------------------ | :---------------------------------------------------------------------- |
| `cmd.txt` / `cmd.work` | QML (`PUT`)             | Démon (`mv`)        | Requête 5 lignes : `reqId`, `ACTION`, `arg1`, `arg2`, `__END__`         |
| `status.json`          | Démon (`tmp` + `mv -f`) | QML (`GET`)         | État du démon (`pid`, `seq`, `ts`, `reqId`, `state`, `code`, `storage`) |
| `slice.txt`            | Démon (`tmp` + `mv -f`) | QML (`GET`)         | Extrait plafonné (max 300 lignes / 128 Ko) pour gros fichiers texte     |
| `daemon.pid`           | Démon                   | Démon               | Verrou anti-double instance                                             |
| `daemon.log`           | Démon                   | Visionneuse (`TMP`) | Journal RAM rotatif (max 80 lignes, zéro écriture flash)                |

---

## 2. Scripts Shell (`.sh`)

### 2.1 `App/scripts/syncfiles_daemon.sh`

**Emplacement cible sur APIM :** `/fs/mp/scripts/syncfiles_daemon.sh` (`chmod 755`)
**Environnement :** `PATH=/proc/boot:/bin:/usr/bin:/sbin:/usr/sbin:/fs/mp/bin:/fs/mp/usr/bin:/fs/rwdata/dev:$PATH`

#### Initialisation et garde-fous boot

- Vérifie `PID_FILE` via `kill -0` pour empêcher le lancement d'une double instance.
- Attend l'apparition de `/fs/tmpfs` au démarrage (boucle max 30 s).
- Crée `/fs/tmpfs/syncfiles` avec `chmod 777` et écrit les fichiers IPC en `chmod 644` pour garantir l'accès lecture/écriture entre le démon (`root`) et le processus HMI Ford.

#### Fonctions utilitaires et résolution canonique

- `log_ram()` : écrit dans `daemon.log` en RAM et tronque au-delà de 80 lignes (`tail -n 40`).
- `json_escape()` : échappe `\`, `"`, et remplace `\r\n\t` par des espaces pour garantir un JSON valide.
- `has_bad_chars()` : rejette tout caractère de contrôle ASCII (`0x01–0x1F`, `0x7F`) sans dépendre de `[[:print:]]` (non garanti sur QNX `ksh/sh`).
- `strip_trailing_slash()` : supprime les `/` finaux (sauf `/`).
- `resolve_existing_dir()` : résout le chemin physique réel via `cd -P` + `pwd -P` (élimine les `..` et liens symboliques).
- `resolve_existing_item()` : résout le dossier parent canonique d'un fichier ou lien symbolique sans suivre un éventuel symlink final.
- `is_valid_name()` : valide un nom de fichier/dossier simple (non vide, différent de `.` / `..`, sans `/`, sans caractères de contrôle).

#### Whitelist de sécurité Anti-Brick

- `is_readable_path()` : autorise en lecture seule `/fs/usb0`–`/fs/usb3`, `/fs/images`, `/fs/mp`, `/fs/rwdata`, `/fs/tmpfs`. Exclut explicitement `/fs/usb8` (montage loopback `virtual_usb.img` de _Custom Apps Loader_).
- `is_writable_parent()` : autorise la création/coller uniquement sous `/fs/usb0`–`/fs/usb3` et `/fs/images/fmods_mods_data`.
- `is_writable_item()` : autorise suppression/renommage/déplacement uniquement sur les éléments _à l'intérieur_ de `/fs/usb0..3/*` ou `/fs/images/fmods_mods_data/*`, tout en bloquant `/fs/images/fmods_mods_data/syncfiles` et les racines.
- `is_protected_self()` : protège le dossier `/fs/images/fmods_mods_data/syncfiles`, `langs/` et `docs/` contre toute modification/écrasement.

#### Détection stockage USB & espace libre QNX

- `get_avail_kb()` : analyse la sortie de `df -k` (avec repli sur `df` et conversion `512-blocks / 2` si nécessaire) en pur `sh` en récupérant le jeton précédant `%`.
- `get_usb_signature()` : construit une signature légère basée sur `[ -d /fs/usb0..3 ]` (aucun accès disque au repos).
- `probe_usb_port()` : vérifie le montage via `get_avail_kb` puis teste l'écriture réelle via `touch` d'un fichier probe temporaire immédiatement supprimé.
- `scan_storage_json()` : agrège l'état des 4 ports USB et l'espace libre de `/fs/images`.
- `check_dest_space()` : compare `du -sk` de la source à `availKb` de la cible, avec une réserve obligatoire de **20 Mo** (`IMAGES_MIN_FREE_KB=20480`) pour toute écriture sur `/fs/images`.

#### Écriture atomique & traitement des commandes

- `write_status()` : incrémente `ST_SEQ`, formate `ts` entre guillemets (`"ts":"%s"` pour éviter les erreurs JSON sur les zéros initiaux type `013910`), écrit dans `status.json.tmp`, applique `chmod 644` puis `mv -f` vers `status.json`.
- `process_command()` : exécute `SCAN`, `MKDIR`, `RENAME`, `DELETE`, `COPY` (`cp -RP` pour ne pas suivre les symlinks, avec garde anti-copie récursive `ERR_SELF_COPY`), `MOVE`, `READ_HEAD` / `READ_TAIL` (`head`/`tail` plafonnés à 300 lignes et 128 Ko via `dd bs=1024`).
- **Boucle principale (`sleep 1`) :** traite `cmd.txt` uniquement si la ligne sentinelle `__END__` est présente ; détecte automatiquement les branchements/retraits USB (avec délai de stabilisation `sleep 1` et réessai si le montage FAT32/exFAT finit après la création de `/fs/usbX`).

---

### 2.2 `installeurs/autoinstall.sh`

**Emplacement dans le ZIP :** `SyncMyMod/autoinstall.sh`

#### Variables principales (injectées depuis `project.json` par `build_zip.ps1`)

- `MODNAME="SYNCFILES"`, `FANCYNAME="SyncFiles"`, `APP_VERSION`, `AUTHOR`, `APP_ID="com.garydelamer.syncfiles"`, `APP_AUTHOR="GaRyDelaMer"`, `APP_FOLDER="SyncFiles"`, `APP_FILE="SyncFiles.qml"`, `APP_HIDETITLE="false"`, `DAEMON_SCRIPT="syncfiles_daemon.sh"`, `LEGACY_DAEMON="syncfilesd.sh"`.
- Lit également `${LOCAL_APP_DIR}/version.txt` si présent (`VERSION`), tout en conservant `APP_VERSION` pour compatibilité SyncDB.

#### Prérequis & Fonctions utilitaires

- Vérifie la présence de `FMODS_TOOLS >= 3.3` dans `/fs/rwdata/dev/mods_tools.txt` (sinon `utserviceutility popup` et sortie).
- Lance `instutility &` (`sleep 2`) et vérifie `CUSTOM_APPS_LOADER` dans `/fs/mp/etc/installed_mods.txt`.
- `installationTerminated()` : tue les processus HMI (`APP_SUM`, `NAV_Manager`, `fordhmi`, `HMI_AL`, `instutility`) et affiche l'image `800×480` correspondante (`completed`, `updated`, `uninstalled`, `aborted`) via `display_image -file=... -display=2 &` jusqu'au retrait de la clé USB, puis exécute `shutdown`.
- `stopDaemons()` / `cleanStartupHooks()` : arrête proprement par `slay -f` et nettoie `/fs/mp/scripts/startup_gf.sh` via `grep -vE` + vérification `[ -s /tmp/startup_gf.tmp ]` avant remplacement.

#### Logique à 3 modes (`install` / `update` / `uninstall`)

1. Détecte l'installation existante via `installed_mods.txt` ou `apps.json` (`jq` sur `appId`).
2. **`uninstall`** (même version sans `FORCE_UPDATE`) : compte à rebours de 6 s annulable par retrait USB, `remount_rw.sh`, arrêt démon, suppression des fichiers app/démon/langues/docs (conserve `config.json`), nettoyage `apps.json` (`jq`) et `installed_mods.txt`, `remount_ro.sh`, écran `installation_uninstalled.png`.
3. **`update`** (version différente ou présence de `FORCE_UPDATE` à la racine USB, dans `dev/` ou `SyncMyMod/`) : met à jour tous les fichiers et `apps.json` en **1 seul reboot**, écran `installation_updated.png`.
4. **`install`** (nouvelle installation) : valide les fichiers requis sur USB, copie les QML dans `/fs/mp/fordhmi/qml/hmicustomapps/apps/GaRyDelaMer/SyncFiles/` (`chmod -R 755` + `a+r`), le démon dans `/fs/mp/scripts/`, les langues/docs dans `/fs/images/fmods_mods_data/syncfiles/`, enregistre dans `apps.json`, ajoute la ligne au `startup_gf.sh` et `installed_mods.txt`, `remount_ro.sh`, écran `installation_completed.png`.

---

### 2.3 `App/scripts/uninstall.sh`

**Emplacement cible sur APIM :** `/fs/mp/fordhmi/qml/hmicustomapps/apps/GaRyDelaMer/SyncFiles/uninstall.sh`
**Rôle :** hook exécuté automatiquement par `app_delete.sh` de _Custom Apps Loader_ lors d'un appui long **Delete** sur l'icône SyncFiles.

- Arrête le démon (`slay -f syncfiles_daemon.sh` et `syncfilesd.sh`).
- Supprime `/fs/tmpfs/syncfiles`, la ligne dans `startup_gf.sh`, l'entrée `SYNCFILES` dans `installed_mods.txt`, `/fs/mp/scripts/syncfiles_daemon.sh`, ainsi que `langs/` et `docs/` sous `/fs/images/fmods_mods_data/syncfiles/`.
- Le nettoyage d'`apps.json`, la suppression du dossier QML et `remount_ro.sh` sont ensuite finalisés par `app_delete.sh`.

---

## 3. Fichiers QML (Qt 5.6 / JS ES5 strict)

### 3.1 `App/qml/SyncFiles.qml`

**Imports :** `QtQuick 2.6`, `Qt.labs.folderlistmodel 2.1`, `AL2HMIBridge 1.0`, `"components"`, `"views"`.
**Dimensions :** `800×480` avec `workspace` décalé de `topTitleBarOffset: 75` px sous la barre titre native Ford (`APP_HIDETITLE="false"`), soit `800×405` utiles.

#### Gestion d'état, thème et configuration

- `isDayMode` / `colors` : bascule dynamique entre palette claire (`Day`) et sombre (`Night`) selon `themeMode` (`auto`/`light`/`dark`) et `AL2HMIBridge.globalSource.dayMode`.
- `loadConfig()` / `saveConfig()` : persiste `langMode`, `themeMode` et `sortMode` dans `/fs/images/fmods_mods_data/syncfiles/config.json` via `XMLHttpRequest`.

#### Navigation et garde-fous côté UI

- `FolderListModel` (`folderModel`) : liste dossiers d'abord, fichiers cachés inclus, tri dynamique par `Name` ou `Size`.
- `navigateTo()`, `canGoUp()`, `parentOf()`, `refreshList()` : navigation sécurisée (bloque `/fs/usb8`, empêche de remonter au-dessus des points de montage racines `usb0..3`, `images`, `mp`, `rwdata`, `tmpfs`).
- Helpers miroirs du démon : `isUsbPortRw()`, `isWritableDir()`, `isProtectedSelf()`, `isWritableItem()`, `isOtherModData()` (sert à afficher un avertissement ambre lors de la suppression d'un autre mod).
- `openFile()` : détecte l'extension pour ouvrir `SyncFilesViewer` (image ou texte), ou sélectionne le fichier si le format est inconnu.

#### Client IPC démon

- `sendCommand(action, arg1, arg2, silent)` : écrit `cmd.txt`, calcule un libellé explicite via `busyLabelFor()` (affiché dans l'overlay `busy`) et passe `pollTimer` à 350 ms.
- `pollStatus()` : lit et parse `status.json`, capture toute erreur dans `daemonErr`, met à jour `daemonAlive` et `daemonStatus`, déclenche l'affichage de `slice.txt` ou le rafraîchissement de la liste en fin d'opération, avec garde anti-blocage après 40 ticks.
- `openUsbShortcut()` : toast si 0 clé, ouverture directe si 1 clé, ouverture du sélecteur `SyncFilesDialogs` si ≥ 2 clés.

#### Interface graphique

- `shortcutBar` (46 px) : boutons `USB` (avec compteur si >1 clé et pastille verte `usbReady`), `Mods`, `MP`, `RWData`, `TMP`, badge `RW OK` / `🔒 LECTURE SEULE`, bouton `Infos`.
- `navBar` (42 px) : `< Parent`, chemin tronqué à gauche (`ElideLeft`), `Nom/Taille`, `Scan`, `+ Dossier`.
- `fileList` : lignes de 52 px (icône PNG, nom, dossier/taille) + bouton tactile `•••` (`OK` quand sélectionné).
- `bottomActionBar` (52 px, contextuelle) : mode sélection (`Copier`, `Déplacer`, `Renommer`, `Supprimer`, `Annuler`) et mode presse-papier (`Copier/Déplacer : <nom>`, `Coller ici`, `Vider`).
- Instanciation des overlays `SyncFilesViewer` (`id: viewer`), `SyncFilesKeyboard` (`id: keyboard`), `SyncFilesDialogs` (`id: dialogs`), overlay `busy` et bandeau `toast`.

---

### 3.2 `App/qml/components/SyncFilesI18n.qml`

**Instancié sous :** `id: sfI18n` dans `SyncFiles.qml`.

- Gère `langMode` (`"auto"`, `"en"`, `"fr"`, `"de"`) et `effectiveLang`.
- `detectSystemLang()` : détecte la langue via `Qt.locale().name` (`fr`/`de`, repli sur `en`).
- `loadExternal()` : charge `/fs/images/fmods_mods_data/syncfiles/langs/<code>.json` via `XMLHttpRequest`.
- `fallbackDict` : dictionnaire anglais complet intégré en dur pour garantir qu'aucune clé brute n'apparaisse même sans fichier JSON.
- `tr(key, fallback)` et `trf(key, arg0, arg1)` : résolution des libellés et substitution `{0}` / `{1}`.

---

### 3.3 `App/qml/components/SyncFilesKeyboard.qml`

**Instancié sous :** `id: keyboard` (`800×405`, modale avec carte `780×392`).

- Clavier tactile autonome indépendant du clavier HMI Ford.
- Disposition basculable **AZERTY / QWERTY**, chiffres + `- _ . ( )`, touches `SHIFT`, `SPACE`, `DEL`, `CLR`.
- `validate()` & `appendChar()` : bloque en temps réel les caractères interdits (`/ \ : * ? " < > |`) ainsi que les noms vides, `.` et `..`.
- Émet `accepted(text, mode, targetPath)` (`"mkdir"` ou `"rename"`) ou `cancelled()`.

---

### 3.4 `App/qml/components/SyncFilesDialogs.qml`

**Instancié sous :** `id: dialogs`. Regroupe 4 modales mutuellement exclusives (`activeDialog`) :

1. **`delete` :** affiche le chemin complet, un bandeau d'alerte ambre si `delIsOtherMod` est vrai, et les boutons `Annuler` / `Supprimer` → émet `confirmDelete(path)`.
2. **`usb` :** liste les clés montées sous la forme `USB 1 (/fs/usb0) · RW` avec espace libre formaté (`fmtKb`) → émet `selectUsb(path)`.
3. **`about` :** sélecteurs `Langue` (`Auto/EN/FR/DE`) et `Thème` (`Auto/Nuit/Jour`), état du démon (`Actif (PID)` ou `Hors ligne [daemonErr]`), espace libre `/fs/images`, bouton `Scan` et bouton `Documentation`.
4. **`readme` :** lecteur `Flickable` qui charge `README_FR.md` / `README_DE.md` / `README.md` depuis `/fs/images/fmods_mods_data/syncfiles/docs/`.

---

### 3.5 `App/qml/views/SyncFilesViewer.qml`

**Instancié sous :** `id: viewer`. Visionneuse plein écran à deux modes (`"image"` et `"text"`):

- **Mode Image (`.png`, `.bmp`, `.jpg`, `.jpeg`) :**
  - `Image` asynchrone sans cache (`asynchronous: true`, `cache: false`) avec `sourceSize` plafonné à `800×480` (ou `1600×960` en zoom `2x`) pour éviter tout OOM sur l'APIM, et garde au-delà de `10 Mo`.
  - Navigation `< / >` dans la liste des images du dossier courant (`stepImage()`).
  - Zoom `1x / 2x` dans un `Flickable` (`imgFlick`) pour déplacer l'image au doigt.
  - Pavé `Info` (chemin, poids, index `X/Y`) placé **hors de `imgFlick`** (frère ancré sur `parent.bottom`) afin de rester toujours visible en zoom `2x` sans boucle d'ancrage.
- **Mode Texte / Logs (`.txt`, `.log`, `.json`, `.qml`, `.sh`, `.md`, `.cfg`, `.ini`, `.csv`, `.xml`, `.conf`, `.diag`) :**
  - Lecture directe via `XMLHttpRequest GET` jusqu'à `128 Ko`.
  - Au-delà de `128 Ko`, demande `READ_TAIL` (par défaut) ou `READ_HEAD` au démon via le signal `requestSlice(path, mode)` et charge `/fs/tmpfs/syncfiles/slice.txt` avec bandeau d'avertissement ambre.
  - Barre d'outils : `Début`/`Fin` (gros fichiers), `Wrap` ON/OFF, `A-`/`A+` (taille `10–22 px`), `Fermer`.

  ***

## 4. Chaîne de build PC (`project.json` & scripts PowerShell `.ps1`)

### 4.1 `project.json`

**Rôle :** source de vérité unique du projet. Une modification du champ `"version"` (ou des métadonnées) se répercute automatiquement dans les scripts `.sh`, le QML principal, les 4 écrans `800×480` et le nom de l'archive finale.

- **Identité & packaging :** `id`, `appId` (`com.garydelamer.syncfiles`), `appAuthor` (`GaRyDelaMer`), `appFolder` (`SyncFiles`), `modName` (`SYNCFILES`), `displayName`, `fancyName`, `version`, `author`, `zipName` (`SyncFiles_v{version}.zip`).
- **Visuels (`images`) :**
  - `footer` : texte affiché en bas des 4 écrans d'installation.
  - `cards` : 3 cartes descriptives (`folder`, `viewer`, `shield`) dessinées sur chaque écran.
  - `completed`, `updated`, `uninstalled`, `aborted` : `badge`, `title` et `body` propres à chaque issue d'installation (avec tokens `{version}`, `{fancyName}`, `{displayName}`).

---

### 4.2 `build_icons.ps1`

**Dépendance :** `.NET System.Drawing` (natif sous Windows 11, aucun outil externe).
**Entrée :** `project.json` (vérification de présence).
**Sorties :**

1. **Icônes Custom Apps Loader (`installeurs/assets/`, `128×128` PNG 32-bit RGBA) :**
   - `Icon_active.png` : badge dégradé bleu Ford, dossier filaire blanc/bleu et loupe ambre.
   - `Icon_activepressed.png` : variante assombrie/éclaircie pour le retour tactile à l'appui dans `AppsMenu`.
2. **Icônes UI internes (`App/qml/assets/`, `36×36` PNG 32-bit RGBA) :**
   - `folder.png`, `file_img.png`, `file_txt.png`, `file_other.png`, `lock_ro.png`, `usb.png`.
   - Évite tout recours aux émojis Unicode (non supportés par les polices QNX du SYNC 3).

---

### 4.3 `build_images.ps1`

**Dépendance :** `.NET System.Drawing` + `project.json`.
**Sorties (`installeurs/assets/`, `800×480` PNG) :**

- `installation_completed.png` (accent vert `#2ECC71`)
- `installation_updated.png` (accent bleu Ford `#2E9BFF`)
- `installation_uninstalled.png` (accent ambre `#F39C12`)
- `installation_aborted.png` (accent rouge `#E74C3C`)

**Fonctions clés :**

- `Resolve-Tokens()` : remplace `{version}`, `{fancyName}` et `{displayName}` depuis `project.json`.
- `Draw-CardIcon()` : dessine les pictogrammes vectoriels GDI+ (`folder`, `viewer`, `shield`) dans les 3 cartes centrales.
- `Draw-InstallImage()` : compose le dégradé de fond, le bandeau supérieur coloré, la pastille de statut, les 3 cartes, l'encadré résumé et le pied de page.

---

### 4.4 `build_zip.ps1`

**Rôle :** orchestrateur complet du packaging prêt à extraire sur clé USB (`dist/SyncFiles_v<version>.zip`).

**Fonctions utilitaires :**

- `Copy-AsUnixText()` : lit les fichiers texte en UTF-8, normalise les fins de ligne Windows `CRLF` en **Unix `LF`**, applique d'éventuels remplacements regex (injection des variables `project.json`), puis écrit en **UTF-8 sans BOM** (`UTF8Encoding($false)`) pour compatibilité stricte QNX/Qt 5.6.
- `Copy-Binary()` : copie directe des fichiers binaires (`.png`) avec création automatique des dossiers parents.

**Étapes exécutées :**

1. Régénère systématiquement les 4 écrans (`build_images.ps1`) et les icônes (`build_icons.ps1`).
2. Nettoie et prépare `staging/SyncFiles/SyncMyMod/` + crée `DONTINDX.MSA` à la racine du package.
3. Injecte `MODNAME`, `FANCYNAME`, `APP_VERSION` (et/ou `VERSION`), `AUTHOR`, `APP_ID`, `APP_AUTHOR`, `APP_FOLDER` dans `installeurs/autoinstall.sh`.
4. Copie l'application QML (`App/qml/SyncFiles.qml` avec `modVersion` injecté, `components/*.qml`, `views/*.qml`, `assets/*.png`), génère `version.txt`, place `App/scripts/uninstall.sh` à la racine de `files/app/` (contrat `app_delete.sh`), et copie `Icon_active*.png`.
5. Copie `App/scripts/syncfiles_daemon.sh` dans `files/scripts/`, `App/langs/*.json` dans `files/langs/`, et les 4 écrans `800×480` dans `SyncMyMod/`.
6. Copie la documentation (`App/docs/*.md`) à la racine du package USB et dans `SyncMyMod/files/docs/` (pour le lecteur intégré).
7. Compresse `staging/SyncFiles/*` vers `dist/<zipName>` via `Compress-Archive`, puis supprime `staging/`.

---

### 4.5 `build_screenshots.ps1`

**Dépendance :** `.NET System.Drawing`.
**Rôle :** génère les visuels légers de présentation pour GitHub et FMods à partir des captures brutes `SyncShot` déposées dans `screenshots/`.

**Fonctionnement :**

- Récupère les fichiers `.bmp` et `.png` de `screenshots/` triés par nom.
- Redimensionne chaque image à **50 %** (`800×480` → `400×240`) en interpolation `HighQualityBicubic` et l'enregistre en PNG léger dans `dist/screenshots/ScreenShots_01.png`, `ScreenShots_02.png`, etc.
- Calcule automatiquement une grille (ex. `5×4` pour 20 images) et assemble la planche récapitulative `dist/ScreenShots.png` sur fond sombre avec bordures fines bleues Ford.
- S'appuie sur `.gitignore` (`dist/*` avec exceptions `!dist/ScreenShots.png`, `!dist/screenshots/`, `!dist/screenshots/*.png`) pour suivre uniquement les PNG légers sur Git et ignorer les `.bmp` bruts.
