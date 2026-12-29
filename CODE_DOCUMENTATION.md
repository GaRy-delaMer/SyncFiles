SyncFiles v2.0 — Documentation technique du code

1. Architecture

SyncFiles repose sur deux couches :

Interface QML (Qt 5.6, JavaScript ES5), lancée par Custom Apps Loader depuis /fs/mp/fordhmi/qml/hmicustomapps/apps/GaRyDelaMer/SyncFiles/. Elle affiche et lit les fichiers. Elle n'écrit que sa configuration (config.json) et les requêtes au démon.
Démon shell QNX /fs/mp/scripts/fmods/syncfiles_daemon.sh, lancé au démarrage par fmodslauncher.sh (FMods Tools). Il effectue toutes les opérations sur les fichiers de l'utilisateur, après contrôle des chemins.

startup_gf.sh n'est pas utilisé. L'installeur et le désinstalleur ne le modifient que pour retirer les lignes laissées par les versions 1.x.

Emplacements sur le véhicule
Élément Chemin
Application /fs/mp/fordhmi/qml/hmicustomapps/apps/GaRyDelaMer/SyncFiles/
Entrée Custom Apps /fs/mp/fordhmi/qml/hmicustomapps/apps.json
Démon /fs/mp/scripts/fmods/syncfiles_daemon.sh
Données /fs/images/fmods_apps_data/SyncFiles/ (config.json, shortcuts.json, langs/, docs/)
Échanges en RAM /fs/tmpfs/syncfiles/ 2. Échanges entre l'interface et le démon
Fichier Écrit par Lu par Rôle
cmd.txt (renommé cmd.work) QML Démon Requête : reqId, action, argument 1, argument 2, **END**
status.json Démon QML pid, seq, ts, reqId, state, action, code, message, storage
slice.txt Démon QML Extrait d'un gros fichier texte
daemon.pid Démon Démon Empêche une double instance
daemon.log Démon Visionneuse Journal en RAM, ramené à 40 lignes au-delà de 80

status.json et slice.txt sont écrits dans un fichier temporaire puis renommés.

3. Démon (App/scripts/syncfiles_daemon.sh)
   Boucle principale

Toutes les secondes, le démon traite cmd.txt s'il se termine par **END**, puis surveille les ports USB 0 à 7. Après un branchement ou un retrait, il attend 1 s avant de relire l'état. Il relit aussi le stockage si une clé est présente mais pas encore montée.

Actions
Action Arguments Contrôles principaux
SCAN — —
MKDIR dossier parent, nom parent inscriptible, nom valide, absent
RENAME chemin, nouveau nom source modifiable et non protégée, cible absente
DELETE chemin cible modifiable et non protégée
COPY source, dossier cible source lisible, cible inscriptible, espace libre, pas de copie dans soi-même
MOVE source, dossier cible comme COPY, avec source modifiable
READ_HEAD / READ_TAIL chemin fichier lisible ; 300 lignes et 128 Ko au maximum

Codes d'erreur : ERR_INVALID_CHARS, ERR_INVALID_NAME, ERR_READ_ONLY, ERR_EXISTS, ERR_NOT_FOUND, ERR_SELF_COPY, ERR_NO_SPACE, ERR_IO, ERR_UNKNOWN_CMD.

Droits d'accès
Zone Lecture Écriture
/fs/usb0 à /fs/usb7 oui oui
/fs/images/fmods_mods_data, /fs/images/fmods_apps_data oui oui
Reste de /fs/images, /fs/mp, /fs/rwdata, /fs/tmpfs oui non
/fs/usb8 (image virtuelle de Custom Apps Loader) et tout autre chemin non non

Protégés dans SyncFiles/ : le dossier lui-même, langs/, docs/, shortcuts.json, config.json.

Les chemins sont résolus (cd -P, pwd -P) avant contrôle. Les caractères de contrôle sont refusés. Sur /fs/images, une copie ou un déplacement doit laisser 150 Mo libres.

4. Interface QML
   App/qml/SyncFiles.qml
   Présentation : barre du haut, panneau latéral des raccourcis (à gauche ou à droite, masquable), grille de dossiers, liste de fichiers, barre d'actions.
   Raccourcis : lus dans shortcuts.json, avec une liste intégrée en repli. Les chemins sous /fs/usb8 sont ignorés.
   Réglages : loadConfig() et saveConfig() gèrent langMode, themeMode, sortMode (name, size, date), sidebarPos et sidebarOpen.
   Navigation : deux FolderListModel (dossiers et fichiers). canGoUp() empêche de remonter au-dessus d'une racine.
   Ouverture : openFile() envoie les images et les fichiers texte à la visionneuse ; les autres fichiers sont seulement sélectionnés.
   Démon : sendCommand() écrit la requête ; pollStatus() lit la réponse (350 ms pendant une opération, 2,5 s sinon). Sans réponse après 40 cycles, l'attente est abandonnée, sauf pour COPY et MOVE.

Les fonctions isWritableDir(), isWritableItem() et isProtectedSelf() reprennent les règles du démon pour l'affichage. Le démon reste seul juge : toute modification des règles doit être faite des deux côtés.

views/SyncFilesViewer.qml
Images : précédent et suivant, zoom 1x ou 2x, informations ; images de plus de 10 Mo refusées.
Textes : lecture directe jusqu'à 128 Ko ; au-delà, extrait du début ou de la fin demandé au démon. Retour à la ligne et taille de police de 10 à 22. Lecture seule.
components/
SyncFilesKeyboard.qml : clavier AZERTY ou QWERTY pour les noms de fichiers (/ \ : \* ? " < > | interdits, 120 caractères au maximum).
SyncFilesDialogs.qml : suppression, choix de la clé USB, à propos et réglages, documentation.
SyncFilesI18n.qml : langue auto, en, fr ou de ; fichiers JSON de langs/, avec un dictionnaire anglais intégré en repli.
SyncFilesScrollBar.qml : barre de défilement verticale ou horizontale. 5. Installation et désinstallation
installeurs/autoinstall.sh
Vérifie FMods Tools 3.3 minimum et Custom Apps Loader.
Ajoute ou met à jour l'entrée dans apps.json (jq).
Arrête l'ancien démon et retire les traces des versions 1.x (ligne de startup_gf.sh, ancienne entrée SYNCFILES de installed_mods.txt, anciens scripts).
Copie l'application et le démon ; reprend l'ancien config.json s'il n'y en a pas de nouveau.
Copie langues et documentation ; shortcuts.json n'est copié que s'il est absent.
Attend le retrait de la clé, puis redémarre.

L'installeur n'a pas de mode désinstallation : rebrancher la même version la réinstalle. Il affiche installation_completed.png, y compris lors d'une mise à jour.

App/scripts/uninstall.sh

Appelé par app_delete.sh lors de la suppression par appui long dans Custom Apps Loader. Il arrête le démon, supprime les fichiers d'échange, le démon, langs/ et docs/, et nettoie les traces des versions 1.x. config.json et shortcuts.json sont conservés.

6. Outils de construction (Windows, PowerShell)
   Script Rôle
   project.json Nom, version, identifiants et textes des écrans d'installation
   build_icons.ps1 Icônes Custom Apps et icônes de l'interface
   build_images.ps1 Quatre écrans 800x480 ; laisse libres les zones écrites par instutility
   build_zip.ps1 Régénère images et icônes, injecte la version, convertit en fins de ligne Unix (UTF-8 sans BOM), produit dist/SyncFiles_v<version>.zip
   build_screenshots.ps1 Réduit les captures de screenshots/ et assemble dist/ScreenShots.png
