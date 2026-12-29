import QtQuick 2.6
import Qt.labs.folderlistmodel 2.1
import AL2HMIBridge 1.0 as AL2HMIBridge
import "components"
import "views"

Rectangle {
    id: root
    width: parent && parent.width > 0 ? parent.width : 800
    height: parent && parent.height > 0 ? parent.height : 480
    color: colors.bg

    // ---- Config & Chemins (convention Au{R}oN / fmods_apps_data) ----
    property string modVersion: "2.0"
    property string dataDir: "/fs/images/fmods_apps_data/SyncFiles"
    property string configPath: dataDir + "/config.json"
    property string shortcutsPath: dataDir + "/shortcuts.json"
    property string ipcDir: "/fs/tmpfs/syncfiles"
    property string cmdPath: ipcDir + "/cmd.txt"
    property string statusPath: ipcDir + "/status.json"

    // ---- Preferences & Etat UI ----
    property string themeMode: "auto"      // "auto", "dark", "light"
    property string sortMode: "date"       // "name", "size", "date"
    property string sidebarPos: "left"     // "left", "right"
    property bool sidebarOpen: true
    property string viewFocus: "split"     // "split", "folders", "files"

    property string currentPath: "/fs/images/fmods_apps_data"
    property bool forcedRoShortcut: false
    property bool currentWritable: false

    // Raccourcis charges depuis shortcuts.json (+ repli integre)
    property var shortcutsList: [
        { id: "usb",    nom: "USB",    labelKey: "shortcut_usb",    path: "/fs/usb",                   mode: "USB" },
        { id: "apps",   nom: "Apps",   labelKey: "shortcut_apps",   path: "/fs/images/fmods_apps_data", mode: "RW" },
        { id: "mods",   nom: "Mods",   labelKey: "shortcut_mods",   path: "/fs/images/fmods_mods_data", mode: "RW" },
        { id: "mp",     nom: "MP",     labelKey: "shortcut_mp",     path: "/fs/mp",                    mode: "RO" },
        { id: "rwdata", nom: "RWData", labelKey: "shortcut_rwdata", path: "/fs/rwdata",                mode: "RO" },
        { id: "tmpfs",  nom: "TMP",    labelKey: "shortcut_tmp",    path: "/fs/tmpfs",                 mode: "RO" }
    ]

    // Selection & Presse-papier
    property bool hasSelection: false
    property string selPath: ""
    property string selName: ""
    property bool selIsDir: false
    property var selSize: 0

    property bool hasClipboard: false
    property string clipMode: ""           // "copy" ou "cut"
    property string clipPath: ""
    property string clipName: ""

    // Etat Demon
    property var daemonStatus: null
    property bool daemonAlive: false
    property string daemonErr: ""
    property bool busy: false
    property string busyText: ""
    property string pendingReqId: ""
    property string pendingAction: ""
    property string pendingSlicePath: ""
    property string pendingSliceMode: ""
    property int reqCounter: 1
    property int waitTicks: 0

    // Toast feedback
    property string toastText: ""
    property color toastColor: "#2ecc71"
    property bool toastVisible: false

    // Theme dynamique (Auto -> AL2HMIBridge.globalSource.dayMode)
    property bool isDayMode: {
        if (themeMode === "light") return true
        if (themeMode === "dark") return false
        try {
            if (AL2HMIBridge.globalSource && AL2HMIBridge.globalSource.dayMode !== undefined) {
                return Boolean(AL2HMIBridge.globalSource.dayMode)
            }
        } catch (e) {}
        return false
    }

    property var colors: isDayMode ? ({
        bg: "#eef2f6",
        panel: "#ffffff",
        panelAlt: "#e2e8f0",
        rowA: "#ffffff",
        rowB: "#f4f7fa",
        rowSel: "#d6ebff",
        border: "#c4d0de",
        text: "#152230",
        textMuted: "#51657a",
        accent: "#1976d2",
        accentText: "#ffffff",
        rwBg: "#dcf5e7",
        rwBorder: "#27ae60",
        rwText: "#166534",
        roBg: "#fef0d2",
        roBorder: "#d98a12",
        roText: "#8a5300",
        danger: "#c0392b",
        dangerBg: "#fde4e1",
        overlay: "#cc0f1b28"
    }) : ({
        bg: "#0a1320",
        panel: "#111e30",
        panelAlt: "#172840",
        rowA: "#0e1a2a",
        rowB: "#132236",
        rowSel: "#1c436b",
        border: "#284463",
        text: "#eef4fb",
        textMuted: "#8ea6c2",
        accent: "#2e9bff",
        accentText: "#ffffff",
        rwBg: "#133524",
        rwBorder: "#2ecc71",
        rwText: "#86efac",
        roBg: "#3b2a10",
        roBorder: "#f39c12",
        roText: "#fbd38d",
        danger: "#e74c3c",
        dangerBg: "#4a1b1b",
        overlay: "#dc060c14"
    })

    // ---- Helpers Chemins & Securite (miroir de syncfiles_daemon.sh) ----

    function cleanPath(p) {
        var s = String(p || "")
        while (s.length > 1 && s.charAt(s.length - 1) === "/") {
            s = s.substring(0, s.length - 1)
        }
        return s
    }

    function getUsbList() {
        if (daemonStatus && daemonStatus.storage && daemonStatus.storage.usbs) {
            return daemonStatus.storage.usbs
        }
        return []
    }

    function getMountedUsbs() {
        var all = getUsbList()
        var out = []
        for (var i = 0; i < all.length; i++) {
            if (all[i] && all[i].mounted) out.push(all[i])
        }
        return out
    }

    function isUsbPortRw(path) {
        var all = getUsbList()
        for (var i = 0; i < all.length; i++) {
            var u = all[i]
            if (!u) continue
            if (path === u.path || path.indexOf(u.path + "/") === 0) {
                return Boolean(u.mounted && u.rw)
            }
        }
        return false
    }

    function isSystemWritableDir(path) {
        var p = cleanPath(path)
        if (p === "/fs/images/fmods_mods_data" || p.indexOf("/fs/images/fmods_mods_data/") === 0) return true
        if (p === "/fs/images/fmods_apps_data" || p.indexOf("/fs/images/fmods_apps_data/") === 0) return true
        return isUsbPortRw(p)
    }

    function isWritableDir(path) {
        if (forcedRoShortcut) return false
        return isSystemWritableDir(path)
    }

    function isProtectedSelf(path) {
        var p = cleanPath(path)
        if (p === "/fs/images/fmods_apps_data/SyncFiles") return true
        if (p === "/fs/images/fmods_apps_data/SyncFiles/langs" || p.indexOf("/fs/images/fmods_apps_data/SyncFiles/langs/") === 0) return true
        if (p === "/fs/images/fmods_apps_data/SyncFiles/docs" || p.indexOf("/fs/images/fmods_apps_data/SyncFiles/docs/") === 0) return true
        if (p === "/fs/images/fmods_apps_data/SyncFiles/shortcuts.json") return true
        if (p === "/fs/images/fmods_apps_data/SyncFiles/config.json") return true
        return false
    }

    function isWritableItem(path) {
        if (forcedRoShortcut) return false
        var p = cleanPath(path)
        if (isProtectedSelf(p)) return false
        if (p.indexOf("/fs/images/fmods_mods_data/") === 0) return true
        if (p.indexOf("/fs/images/fmods_apps_data/") === 0) return true
        for (var i = 0; i < 8; i++) {
            var up = "/fs/usb" + i
            if (p.indexOf(up + "/") === 0 && isUsbPortRw(p)) return true
        }
        return false
    }

    function isOtherModOrApp(path) {
        var p = cleanPath(path)
        if (p.indexOf("/fs/images/fmods_mods_data/") === 0) return true
        if (p.indexOf("/fs/images/fmods_apps_data/") === 0 && p.indexOf("/fs/images/fmods_apps_data/SyncFiles") !== 0) return true
        return false
    }

    function isShortcutReadOnly(item) {
        if (!item) return true
        if (String(item.mode || "").toUpperCase() === "RO") return true
        return !isSystemWritableDir(String(item.path || ""))
    }

    function shortcutLabel(item) {
        if (!item) return ""
        if (item.labelKey) return sfI18n.tr(item.labelKey, item.nom || item.labelKey)
        return String(item.nom || item.label || item.path || "")
    }

    function canGoUp(path) {
        var p = cleanPath(path)
        if (/^\/fs\/usb[0-7]$/.test(p)) return false
        if (p === "/fs/images" || p === "/fs/mp" || p === "/fs/rwdata" || p === "/fs/tmpfs") return false
        return p.lastIndexOf("/") > 0
    }

    function parentOf(path) {
        var p = cleanPath(path)
        var idx = p.lastIndexOf("/")
        if (idx <= 0) return "/"
        return p.substring(0, idx)
    }

    function navigateTo(path, forceRo) {
        var p = cleanPath(path)
        if (!p || p.indexOf("/fs/usb8") === 0) return
        clearSelection()
        if (forceRo !== undefined) {
            forcedRoShortcut = Boolean(forceRo)
        }
        currentPath = p
        currentWritable = isWritableDir(p)
        viewFocus = "split"
        dirsModel.folder = "file://" + p
        filesModel.folder = "file://" + p
    }

    function refreshList() {
        var p = currentPath
        dirsModel.folder = ""
        filesModel.folder = ""
        refreshTimer.targetPath = p
        refreshTimer.restart()
    }

    function clearSelection() {
        hasSelection = false
        selPath = ""
        selName = ""
        selIsDir = false
        selSize = 0
    }

    function selectItem(name, isDir, sizeBytes) {
        var fullP = currentPath + "/" + name
        if (hasSelection && selPath === fullP) {
            clearSelection()
        } else {
            hasSelection = true
            selPath = fullP
            selName = name
            selIsDir = Boolean(isDir)
            selSize = sizeBytes || 0
        }
    }

    function formatSize(bytes) {
        var b = Number(bytes || 0)
        if (isNaN(b) || b < 0) return "0 B"
        if (b < 1024) return b + " B"
        if (b < 1048576) return (b / 1024).toFixed(1) + " KB"
        return (b / 1048576).toFixed(2) + " MB"
    }

    function formatKbShort(kb) {
        var k = Number(kb || 0)
        if (k <= 0) return "0 MB"
        if (k >= 1048576) return (k / 1048576).toFixed(1) + " GB"
        return Math.round(k / 1024) + " MB"
    }

    function formatDate(dt) {
        try {
            if (dt && typeof dt.getTime === "function" && !isNaN(dt.getTime()) && dt.getFullYear() >= 2000) {
                return Qt.formatDateTime(dt, "dd/MM/yyyy hh:mm")
            }
        } catch (e) {}
        return ""
    }

    function getExt(name) {
        var s = String(name || "").toLowerCase()
        var dot = s.lastIndexOf(".")
        return (dot >= 0 && dot < s.length - 1) ? s.substring(dot + 1) : ""
    }

    function isImageExt(ext) {
        return ext === "png" || ext === "bmp" || ext === "jpg" || ext === "jpeg"
    }

    function isTextExt(ext) {
        return ext === "txt" || ext === "log" || ext === "json" || ext === "qml" ||
               ext === "sh" || ext === "md" || ext === "cfg" || ext === "ini" ||
               ext === "csv" || ext === "xml" || ext === "conf" || ext === "diag"
    }

    function iconForFile(name) {
        var ext = getExt(name)
        if (isImageExt(ext)) return "assets/file_img.png"
        if (isTextExt(ext)) return "assets/file_txt.png"
        return "assets/file_other.png"
    }

    function cycleSortMode() {
        if (sortMode === "name") sortMode = "size"
        else if (sortMode === "size") sortMode = "date"
        else sortMode = "name"
        saveConfig()
    }

    function sortLabel() {
        if (sortMode === "size") return sfI18n.tr("btn_sort_size")
        if (sortMode === "date") return sfI18n.tr("btn_sort_date")
        return sfI18n.tr("btn_sort_name")
    }

    function showToast(msg, isError) {
        toastText = msg
        toastColor = isError ? colors.danger : colors.rwBorder
        toastVisible = true
        toastTimer.restart()
    }

    function collectImagesInFolder() {
        var list = []
        for (var i = 0; i < filesModel.count; i++) {
            var nm = filesModel.get(i, "fileName")
            if (isImageExt(getExt(nm))) {
                list.push({
                    path: currentPath + "/" + nm,
                    name: nm,
                    size: filesModel.get(i, "fileSize")
                })
            }
        }
        return list
    }

    function openFile(name, sizeBytes) {
        var fullPath = currentPath + "/" + name
        var ext = getExt(name)
        if (isImageExt(ext)) {
            var imgs = collectImagesInFolder()
            var idx = 0
            for (var i = 0; i < imgs.length; i++) {
                if (imgs[i].path === fullPath) { idx = i; break }
            }
            viewer.openImage(fullPath, name, sizeBytes, imgs, idx)
        } else if (isTextExt(ext)) {
            viewer.openText(fullPath, name, sizeBytes)
        } else {
            selectItem(name, false, sizeBytes)
        }
    }

    function exitApp() {
        try { back() } catch (e) {}
    }

    // ---- Persistance Config & Shortcuts JSON ----

    function loadConfig() {
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + configPath, false)
            x.send(null)
            if ((x.status === 0 || x.status === 200) && x.responseText) {
                var c = JSON.parse(x.responseText)
                if (c.langMode) sfI18n.applyMode(c.langMode)
                if (c.themeMode === "auto" || c.themeMode === "dark" || c.themeMode === "light") themeMode = c.themeMode
                if (c.sortMode === "name" || c.sortMode === "size" || c.sortMode === "date") sortMode = c.sortMode
                if (c.sidebarPos === "left" || c.sidebarPos === "right") sidebarPos = c.sidebarPos
                if (c.sidebarOpen !== undefined) sidebarOpen = Boolean(c.sidebarOpen)
            }
        } catch (e) {}
    }

    function saveConfig() {
        try {
            var payload = JSON.stringify({
                langMode: sfI18n.langMode,
                themeMode: themeMode,
                sortMode: sortMode,
                sidebarPos: sidebarPos,
                sidebarOpen: sidebarOpen
            })
            var x = new XMLHttpRequest()
            x.open("PUT", "file://" + configPath, false)
            x.send(payload)
        } catch (e) {}
    }

    function loadShortcuts() {
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + shortcutsPath, false)
            x.send(null)
            if ((x.status === 0 || x.status === 200) && x.responseText) {
                var parsed = JSON.parse(x.responseText)
                if (parsed && parsed.shortcuts && parsed.shortcuts.length > 0) {
                    var clean = []
                    for (var i = 0; i < parsed.shortcuts.length; i++) {
                        var it = parsed.shortcuts[i]
                        if (it && it.path && String(it.path).indexOf("/fs/usb8") !== 0) {
                            clean.push(it)
                        }
                    }
                    if (clean.length > 0) shortcutsList = clean
                }
            }
        } catch (e) {}
    }

    // ---- Client IPC Demon ----

    function busyLabelFor(action, arg1, arg2) {
        if (action === "COPY")   return sfI18n.trf("busy_COPY",   String(arg1).split("/").pop())
        if (action === "MOVE")   return sfI18n.trf("busy_MOVE",   String(arg1).split("/").pop())
        if (action === "DELETE") return sfI18n.trf("busy_DELETE", String(arg1).split("/").pop())
        if (action === "RENAME") return sfI18n.trf("busy_RENAME", String(arg2))
        if (action === "MKDIR")  return sfI18n.trf("busy_MKDIR",  String(arg2))
        if (action === "SCAN")   return sfI18n.tr("busy_SCAN", "Scanning USB ports...")
        return sfI18n.tr("label_busy")
    }

    function sendCommand(action, arg1, arg2, silent) {
        if (busy && !silent) return
        reqCounter += 1
        var rid = String(Date.now()) + "_" + String(reqCounter)
        var payload = rid + "\n" + action + "\n" + String(arg1 || "") + "\n" + String(arg2 || "") + "\n__END__\n"
        try {
            var x = new XMLHttpRequest()
            x.open("PUT", "file://" + cmdPath, false)
            x.send(payload)
            if (!silent) {
                pendingReqId = rid
                pendingAction = action
                busyText = busyLabelFor(action, arg1, arg2)
                busy = true
                waitTicks = 0
                pollTimer.interval = 350
            }
        } catch (e) {
            if (!silent) {
                busy = false
                busyText = ""
                showToast(sfI18n.tr("daemon_offline"), true)
            }
        }
    }

    function pollStatus() {
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + statusPath, false)
            x.send(null)
            if ((x.status === 0 || x.status === 200) && x.responseText) {
                var st = JSON.parse(x.responseText)
                daemonStatus = st
                daemonAlive = true
                daemonErr = ""
                currentWritable = isWritableDir(currentPath)

                if (busy && st.reqId === pendingReqId) {
                    if (st.state === "done" || st.state === "error") {
                        var doneAction = pendingAction
                        busy = false
                        busyText = ""
                        pendingReqId = ""
                        pendingAction = ""
                        pollTimer.interval = 2500

                        if (st.state === "done") {
                            if (doneAction === "READ_HEAD" || doneAction === "READ_TAIL") {
                                viewer.loadSlice(pendingSlicePath, pendingSliceMode)
                            } else {
                                showToast(sfI18n.tr("ok_" + doneAction, st.message), false)
                                if (doneAction === "MKDIR" || doneAction === "RENAME" || doneAction === "DELETE" || doneAction === "COPY" || doneAction === "MOVE") {
                                    if (doneAction === "MOVE" && hasClipboard) hasClipboard = false
                                    clearSelection()
                                    refreshList()
                                }
                            }
                        } else {
                            var errMsg = sfI18n.tr("err_" + st.code, st.message)
                            showToast(errMsg, true)
                            if (doneAction === "READ_HEAD" || doneAction === "READ_TAIL") {
                                viewer.showLoadError(errMsg)
                            }
                        }
                    }
                }
            } else {
                daemonAlive = false
                daemonErr = "status=" + x.status + " len=" + (x.responseText ? x.responseText.length : 0)
            }
        } catch (e) {
            daemonAlive = false
            daemonErr = String(e)
        }

        if (busy) {
            waitTicks += 1
            if (waitTicks > 40 && pendingAction !== "COPY" && pendingAction !== "MOVE") {
                busy = false
                busyText = ""
                pendingReqId = ""
                pendingAction = ""
                pollTimer.interval = 2500
                showToast(sfI18n.tr("daemon_offline") + (daemonErr ? " (" + daemonErr + ")" : ""), true)
            }
        }
    }

    // ---- Composants & Modeles ----

    SyncFilesI18n { id: sfI18n }

    FolderListModel {
        id: dirsModel
        folder: "file:///fs/images/fmods_apps_data"
        showDirs: true
        showFiles: false
        showDotAndDotDot: false
        showHidden: true
        sortField: FolderListModel.Name
    }

    FolderListModel {
        id: filesModel
        folder: "file:///fs/images/fmods_apps_data"
        showDirs: false
        showFiles: true
        showDotAndDotDot: false
        showHidden: true
        sortField: root.sortMode === "size" ? FolderListModel.Size : (root.sortMode === "date" ? FolderListModel.Time : FolderListModel.Name)
        sortReversed: root.sortMode === "date"
    }

    Timer {
        id: refreshTimer
        property string targetPath: ""
        interval: 60
        repeat: false
        onTriggered: {
            dirsModel.folder = "file://" + targetPath
            filesModel.folder = "file://" + targetPath
        }
    }

    Timer {
        id: pollTimer
        interval: 2500
        repeat: true
        running: true
        onTriggered: root.pollStatus()
    }

    Timer {
        id: toastTimer
        interval: 3000
        repeat: false
        onTriggered: root.toastVisible = false
    }

    // ---- Barre Haute Plein Ecran (48 px) ----
    Rectangle {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 48
        color: colors.panel

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: colors.border
        }

        Row {
            id: topLeftRow
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: 44; height: 34; radius: 7
                color: colors.panelAlt
                border.width: 1; border.color: colors.border
                Text { anchors.centerIn: parent; text: "←"; color: colors.text; font.pixelSize: 18; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.exitApp() }
            }

            Rectangle {
                width: 44; height: 34; radius: 7
                visible: !root.sidebarOpen
                color: colors.panelAlt
                border.width: 1; border.color: colors.accent
                Text { anchors.centerIn: parent; text: "☰"; color: colors.accent; font.pixelSize: 16; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.sidebarOpen = true
                        root.saveConfig()
                    }
                }
            }

            Rectangle {
                width: 76; height: 34; radius: 7
                color: root.canGoUp(root.currentPath) ? colors.panelAlt : "transparent"
                border.width: 1; border.color: colors.border
                opacity: root.canGoUp(root.currentPath) ? 1.0 : 0.4
                Text { anchors.centerIn: parent; text: "< " + sfI18n.tr("btn_up"); color: colors.text; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.canGoUp(root.currentPath)
                    onClicked: root.navigateTo(root.parentOf(root.currentPath))
                }
            }
        }

        Text {
            id: pathLabel
            anchors.left: topLeftRow.right
            anchors.leftMargin: 10
            anchors.right: topRightRow.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentPath
            color: colors.textMuted
            font.pixelSize: 13
            elide: Text.ElideLeft
        }

        Row {
            id: topRightRow
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                width: badgeRow.implicitWidth + 16
                height: 30
                radius: 15
                anchors.verticalCenter: parent.verticalCenter
                color: root.currentWritable ? colors.rwBg : colors.roBg
                border.width: 1
                border.color: root.currentWritable ? colors.rwBorder : colors.roBorder

                Row {
                    id: badgeRow
                    anchors.centerIn: parent
                    spacing: 4
                    Image {
                        width: 14; height: 14
                        source: "assets/lock_ro.png"
                        visible: !root.currentWritable
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.currentWritable ? sfI18n.tr("badge_rw") : sfI18n.tr("badge_ro")
                        color: root.currentWritable ? colors.rwText : colors.roText
                        font.pixelSize: 11
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Rectangle {
                width: 64; height: 34; radius: 7
                color: colors.panelAlt
                border.width: 1; border.color: colors.border
                Text { anchors.centerIn: parent; text: root.sortLabel(); color: colors.text; font.pixelSize: 13; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.cycleSortMode() }
            }

            Rectangle {
                width: 58; height: 34; radius: 7
                color: colors.panelAlt
                border.width: 1; border.color: colors.border
                Text { anchors.centerIn: parent; text: sfI18n.tr("btn_refresh"); color: colors.text; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.refreshList()
                        root.sendCommand("SCAN", "", "", false)
                    }
                }
            }

            Rectangle {
                width: 90; height: 34; radius: 7
                color: root.currentWritable ? colors.accent : colors.panelAlt
                border.width: 1; border.color: root.currentWritable ? colors.accent : colors.border
                opacity: root.currentWritable ? 1.0 : 0.38
                Text {
                    anchors.centerIn: parent
                    text: sfI18n.tr("btn_new_folder")
                    color: root.currentWritable ? colors.accentText : colors.textMuted
                    font.pixelSize: 13
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.currentWritable
                    onClicked: keyboard.open(sfI18n.tr("dlg_mkdir_title"), "", "mkdir", root.currentPath)
                }
            }
        }
    }

    // ---- Corps principal (Panneau lateral + Zone fichiers/dossiers) ----
    Item {
        id: bodyArea
        anchors.top: topBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // --- Panneau lateral (Gauche ou Droite, repliable) ---
        Rectangle {
            id: sidebar
            visible: root.sidebarOpen
            width: root.sidebarOpen ? 204 : 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            x: root.sidebarPos === "right" ? (parent.width - width) : 0
            color: colors.panel

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                x: root.sidebarPos === "right" ? 0 : (parent.width - 1)
                color: colors.border
            }

            // Header panneau (36 px -> raccourcis commencent sous y=84, accessibles meme durant les 5s initiales)
            Item {
                id: sideHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 36

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: sfI18n.tr("sidebar_title")
                    color: colors.textMuted
                    font.pixelSize: 12
                    font.bold: true
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 24; radius: 6
                    color: colors.panelAlt
                    border.width: 1; border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: root.sidebarPos === "right" ? ">>" : "<<"
                        color: colors.text
                        font.pixelSize: 11
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.sidebarOpen = false
                            root.saveConfig()
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.border
                }
            }

            // Liste scrollable des raccourcis + arbre USB dynamique
            Flickable {
                id: sideFlick
                anchors.top: sideHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: sideFooterBtn.top
                anchors.bottomMargin: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: sideCol.implicitHeight + 16

                Column {
                    id: sideCol
                    width: sideFlick.width - 10
                    x: 4
                    y: 6
                    spacing: 5

                    Repeater {
                        model: root.shortcutsList

                        Column {
                            width: sideCol.width
                            spacing: 4
                            property var sc: modelData
                            property bool isUsbSection: String(sc.mode || "").toUpperCase() === "USB"
                            property bool isRo: root.isShortcutReadOnly(sc)
                            property bool isActive: !isUsbSection && root.cleanPath(root.currentPath) === root.cleanPath(sc.path)
                            property var mountedUsbs: isUsbSection ? root.getMountedUsbs() : []

                            Rectangle {
                                width: parent.width - 6
                                x: 3
                                height: 38
                                radius: 7
                                color: isActive ? colors.accent : (isUsbSection && mountedUsbs.length === 0 ? colors.bg : colors.panelAlt)
                                border.width: 1
                                border.color: isActive ? colors.accent : (isUsbSection && mountedUsbs.length > 0 ? colors.rwBorder : colors.border)
                                opacity: (isUsbSection && mountedUsbs.length === 0) ? 0.65 : 1.0

                                Image {
                                    id: scIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18; height: 18
                                    source: isUsbSection ? "assets/usb.png" : "assets/folder.png"
                                }

                                Text {
                                    anchors.left: scIcon.right
                                    anchors.leftMargin: 8
                                    anchors.right: scRightMark.left
                                    anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.shortcutLabel(sc)
                                    color: isActive ? colors.accentText : colors.text
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Item {
                                    id: scRightMark
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 9; height: 9; radius: 5
                                        visible: isUsbSection
                                        color: mountedUsbs.length > 0 ? "#2ecc71" : "#e74c3c"
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        width: 15; height: 15
                                        source: "assets/lock_ro.png"
                                        visible: !isUsbSection && isRo
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (isUsbSection) {
                                            if (mountedUsbs.length === 0) {
                                                root.showToast(sfI18n.tr("label_no_usb"), true)
                                                root.sendCommand("SCAN", "", "", false)
                                            } else {
                                                root.navigateTo(mountedUsbs[0].path, false)
                                            }
                                        } else {
                                            root.navigateTo(sc.path, String(sc.mode || "").toUpperCase() === "RO")
                                        }
                                    }
                                }
                            }

                            // Sous-entrees USB branchees uniquement
                            Repeater {
                                model: isUsbSection ? mountedUsbs : []

                                Rectangle {
                                    width: sideCol.width - 20
                                    x: 17
                                    height: 32
                                    radius: 6
                                    property bool portActive: root.currentPath === modelData.path || root.currentPath.indexOf(modelData.path + "/") === 0
                                    color: portActive ? colors.rwBg : colors.rowA
                                    border.width: 1
                                    border.color: portActive ? colors.rwBorder : (modelData.rw ? colors.border : colors.roBorder)

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.right: parent.right
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "USB " + modelData.port.replace("usb", "") + " · " + root.formatKbShort(modelData.availKb)
                                        color: modelData.rw ? colors.rwText : colors.roText
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: root.navigateTo(modelData.path, !modelData.rw)
                                    }
                                }
                            }

                            // Label discret quand 0 cle USB
                            Text {
                                visible: isUsbSection && mountedUsbs.length === 0
                                x: 20
                                text: sfI18n.tr("label_usb_none")
                                color: colors.textMuted
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }

            SyncFilesScrollBar {
                target: sideFlick
                barColor: colors.accent
            }

            Rectangle {
                id: sideFooterBtn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                height: 38
                radius: 8
                color: colors.panelAlt
                border.width: 1
                border.color: colors.border

                Text {
                    anchors.centerIn: parent
                    text: sfI18n.tr("sidebar_settings")
                    color: colors.text
                    font.pixelSize: 13
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: dialogs.openAbout()
                }
            }
        }

        // --- Zone Principale (Grille Dossiers compacte + Liste Fichiers Taille/Date) ---
        Item {
            id: mainPane
            anchors.top: parent.top
            anchors.bottom: bottomActionBar.visible ? bottomActionBar.top : parent.bottom
            x: (root.sidebarOpen && root.sidebarPos === "left") ? sidebar.width : 0
            width: parent.width - (root.sidebarOpen ? sidebar.width : 0)

            property bool hasDirs: dirsModel.count > 0
            property bool hasFiles: filesModel.count > 0
            property bool showDirsSection: hasDirs && !(hasFiles && root.viewFocus === "files")
            property bool showFilesSection: hasFiles && !(hasDirs && root.viewFocus === "folders")

            // En-tete Dossiers
            Rectangle {
                id: dirsHeader
                visible: mainPane.showDirsSection
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: visible ? 28 : 0
                color: colors.panelAlt

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: sfI18n.trf("section_folders", dirsModel.count)
                    color: colors.textMuted
                    font.pixelSize: 12
                    font.bold: true
                }

                Rectangle {
                    visible: mainPane.hasFiles
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 82; height: 22; radius: 5
                    color: colors.panel
                    border.width: 1; border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: root.viewFocus === "folders" ? sfI18n.tr("btn_restore") : sfI18n.tr("btn_expand")
                        color: colors.accent
                        font.pixelSize: 11
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.viewFocus = (root.viewFocus === "folders") ? "split" : "folders"
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.border
                }
            }

            // Grille Dossiers compacte (2 rangees max en split, 100 % si expand ou 0 fichier)
            Item {
                id: dirsArea
                visible: mainPane.showDirsSection
                anchors.top: dirsHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: {
                    if (!mainPane.showDirsSection) return 0
                    if (!mainPane.showFilesSection || root.viewFocus === "folders") {
                        return mainPane.height - dirsHeader.height
                    }
                    return dirsModel.count <= dirsGrid.cols ? 62 : 118
                }

                GridView {
                    id: dirsGrid
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 10
                    anchors.topMargin: 5
                    anchors.bottomMargin: 5
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: dirsModel

                    property int cols: Math.max(2, Math.floor(width / 188))
                    cellWidth: Math.floor(width / cols)
                    cellHeight: 54

                    delegate: Item {
                        width: dirsGrid.cellWidth
                        height: dirsGrid.cellHeight

                        Rectangle {
                            id: dirTile
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: 8
                            property bool isSel: root.hasSelection && root.selPath === (root.currentPath + "/" + model.fileName)
                            color: isSel ? colors.rowSel : colors.panel
                            border.width: 1
                            border.color: isSel ? colors.accent : colors.border

                            Image {
                                id: dirIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22; height: 22
                                source: "assets/folder.png"
                            }

                            Text {
                                anchors.left: dirIcon.right
                                anchors.leftMargin: 6
                                anchors.right: dirMenuBtn.left
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: model.fileName
                                color: colors.text
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideMiddle
                            }

                            MouseArea {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: dirMenuBtn.left
                                onClicked: root.navigateTo(root.currentPath + "/" + model.fileName)
                                onPressAndHold: root.selectItem(model.fileName, true, 0)
                            }

                            Rectangle {
                                id: dirMenuBtn
                                anchors.right: parent.right
                                anchors.rightMargin: 5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32; height: 32; radius: 6
                                color: dirTile.isSel ? colors.accent : colors.panelAlt
                                border.width: 1; border.color: dirTile.isSel ? colors.accent : colors.border
                                Text {
                                    anchors.centerIn: parent
                                    text: dirTile.isSel ? "OK" : "•••"
                                    color: dirTile.isSel ? colors.accentText : colors.text
                                    font.pixelSize: dirTile.isSel ? 10 : 12
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: root.selectItem(model.fileName, true, 0)
                                }
                            }
                        }
                    }
                }

                SyncFilesScrollBar {
                    target: dirsGrid
                    barColor: colors.accent
                }

                Rectangle {
                    visible: mainPane.showFilesSection
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.border
                }
            }

            // En-tete Fichiers
            Rectangle {
                id: filesHeader
                visible: mainPane.showFilesSection
                anchors.top: mainPane.showDirsSection ? dirsArea.bottom : parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: visible ? 28 : 0
                color: colors.panelAlt

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: sfI18n.trf("section_files", filesModel.count)
                    color: colors.textMuted
                    font.pixelSize: 12
                    font.bold: true
                }

                Rectangle {
                    visible: mainPane.hasDirs
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 82; height: 22; radius: 5
                    color: colors.panel
                    border.width: 1; border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: root.viewFocus === "files" ? sfI18n.tr("btn_restore") : sfI18n.tr("btn_expand")
                        color: colors.accent
                        font.pixelSize: 11
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.viewFocus = (root.viewFocus === "files") ? "split" : "files"
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.border
                }
            }

            // Liste detaillee des Fichiers (Taille + Date + [•••])
            Item {
                visible: mainPane.showFilesSection
                anchors.top: filesHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                ListView {
                    id: filesList
                    anchors.fill: parent
                    anchors.rightMargin: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: filesModel

                    delegate: Rectangle {
                        id: fileRow
                        width: filesList.width
                        height: 54
                        property bool isSel: root.hasSelection && root.selPath === (root.currentPath + "/" + model.fileName)
                        color: isSel ? colors.rowSel : (index % 2 === 0 ? colors.rowA : colors.rowB)

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: colors.border
                            opacity: 0.45
                        }

                        Image {
                            id: fIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28; height: 28
                            source: root.iconForFile(model.fileName)
                        }

                        Column {
                            anchors.left: fIcon.right
                            anchors.leftMargin: 10
                            anchors.right: fMenuBtn.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: model.fileName
                                color: colors.text
                                font.pixelSize: 15
                                elide: Text.ElideMiddle
                            }

                            Text {
                                width: parent.width
                                property string dStr: root.formatDate(model.fileModified)
                                text: root.formatSize(model.fileSize) + (dStr !== "" ? "  •  " + dStr : "")
                                color: colors.textMuted
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: fMenuBtn.left
                            onClicked: root.openFile(model.fileName, model.fileSize)
                            onPressAndHold: root.selectItem(model.fileName, false, model.fileSize)
                        }

                        Rectangle {
                            id: fMenuBtn
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52; height: 38; radius: 8
                            color: fileRow.isSel ? colors.accent : colors.panelAlt
                            border.width: 1; border.color: fileRow.isSel ? colors.accent : colors.border
                            Text {
                                anchors.centerIn: parent
                                text: fileRow.isSel ? "OK" : "•••"
                                color: fileRow.isSel ? colors.accentText : colors.text
                                font.pixelSize: 14
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.selectItem(model.fileName, false, model.fileSize)
                            }
                        }
                    }
                }

                SyncFilesScrollBar {
                    target: filesList
                    barColor: colors.accent
                }
            }

            // Etat vide
            Text {
                anchors.centerIn: parent
                text: sfI18n.tr("label_empty")
                color: colors.textMuted
                font.pixelSize: 16
                visible: !mainPane.hasDirs && !mainPane.hasFiles
            }
        }

        // --- Barre d'actions basse contextuelle (52 px) ---
        Rectangle {
            id: bottomActionBar
            anchors.left: (root.sidebarOpen && root.sidebarPos === "left") ? sidebar.right : parent.left
            anchors.right: (root.sidebarOpen && root.sidebarPos === "right") ? sidebar.left : parent.right
            anchors.bottom: parent.bottom
            height: 52
            color: colors.panel
            visible: root.hasSelection || root.hasClipboard

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: colors.accent
            }

            Row {
                id: selActionRow
                anchors.centerIn: parent
                spacing: 6
                visible: root.hasSelection
                property bool canModifySel: root.isWritableItem(root.selPath)

                Rectangle {
                    width: 96; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_copy"); color: colors.text; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.hasClipboard = true
                            root.clipMode = "copy"
                            root.clipPath = root.selPath
                            root.clipName = root.selName
                            root.clearSelection()
                        }
                    }
                }

                Rectangle {
                    width: 102; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_cut"); color: colors.text; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: selActionRow.canModifySel
                        onClicked: {
                            root.hasClipboard = true
                            root.clipMode = "cut"
                            root.clipPath = root.selPath
                            root.clipName = root.selName
                            root.clearSelection()
                        }
                    }
                }

                Rectangle {
                    width: 108; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_rename"); color: colors.text; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: selActionRow.canModifySel
                        onClicked: keyboard.open(sfI18n.tr("dlg_rename_title"), root.selName, "rename", root.selPath)
                    }
                }

                Rectangle {
                    width: 112; height: 38; radius: 8
                    color: selActionRow.canModifySel ? colors.danger : colors.panelAlt
                    border.width: 1; border.color: selActionRow.canModifySel ? colors.danger : colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_delete"); color: selActionRow.canModifySel ? "#ffffff" : colors.textMuted; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: selActionRow.canModifySel
                        onClicked: dialogs.openDelete(root.selPath, root.selName, root.selIsDir, root.isOtherModOrApp(root.selPath))
                    }
                }

                Rectangle {
                    width: 84; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_cancel"); color: colors.text; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: root.clearSelection() }
                }
            }

            Item {
                anchors.fill: parent
                visible: !root.hasSelection && root.hasClipboard

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: clipBtns.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.clipMode === "cut" ? sfI18n.trf("label_clipboard_cut", root.clipName) : sfI18n.trf("label_clipboard_copy", root.clipName)
                    color: colors.text
                    font.pixelSize: 13
                    font.bold: true
                    elide: Text.ElideMiddle
                }

                Row {
                    id: clipBtns
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 126; height: 38; radius: 8
                        color: root.currentWritable ? colors.rwBorder : colors.panelAlt
                        opacity: root.currentWritable ? 1.0 : 0.4
                        Text {
                            anchors.centerIn: parent
                            text: sfI18n.tr("btn_paste")
                            color: root.currentWritable ? "#0a1912" : colors.textMuted
                            font.pixelSize: 13
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.currentWritable
                            onClicked: {
                                var act = (root.clipMode === "cut") ? "MOVE" : "COPY"
                                root.sendCommand(act, root.clipPath, root.currentPath, false)
                            }
                        }
                    }

                    Rectangle {
                        width: 80; height: 38; radius: 8
                        color: colors.panelAlt; border.width: 1; border.color: colors.border
                        Text { anchors.centerIn: parent; text: sfI18n.tr("btn_clear"); color: colors.text; font.pixelSize: 13 }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.hasClipboard = false
                                root.clipPath = ""
                                root.clipName = ""
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Overlays plein ecran (800x480 / 1280x800 / 800x1280) ----
    SyncFilesViewer {
        id: viewer
        anchors.fill: parent
        visible: false
        colors: root.colors
        i18n: sfI18n
        onRequestSlice: {
            root.pendingSlicePath = path
            root.pendingSliceMode = mode
            root.sendCommand(mode === "head" ? "READ_HEAD" : "READ_TAIL", path, "", false)
        }
    }

    SyncFilesKeyboard {
        id: keyboard
        anchors.fill: parent
        visible: false
        colors: root.colors
        i18n: sfI18n
        onAccepted: {
            if (mode === "mkdir") {
                root.sendCommand("MKDIR", targetPath, text, false)
            } else if (mode === "rename") {
                root.sendCommand("RENAME", targetPath, text, false)
            }
        }
    }

    SyncFilesDialogs {
        id: dialogs
        anchors.fill: parent
        visible: false
        colors: root.colors
        i18n: sfI18n
        daemonStatus: root.daemonStatus
        daemonAlive: root.daemonAlive
        daemonErr: root.daemonErr
        themeMode: root.themeMode
        sidebarPos: root.sidebarPos
        modVersion: root.modVersion
        onConfirmDelete: root.sendCommand("DELETE", path, "", false)
        onSelectUsb: root.navigateTo(path, false)
        onChangeLang: {
            sfI18n.applyMode(mode)
            root.saveConfig()
        }
        onChangeTheme: {
            root.themeMode = mode
            root.saveConfig()
        }
        onChangeSidebarPos: {
            root.sidebarPos = pos
            root.saveConfig()
        }
        onRequestScan: root.sendCommand("SCAN", "", "", false)
    }

    // ---- Overlay Busy ----
    Rectangle {
        anchors.fill: parent
        color: colors.overlay
        visible: root.busy
        MouseArea { anchors.fill: parent }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 40, 440)
            height: 100
            radius: 14
            color: colors.panel
            border.width: 2
            border.color: colors.accent
            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                text: root.busyText !== "" ? root.busyText : sfI18n.tr("label_busy")
                color: colors.text
                font.pixelSize: 16
                font.bold: true
            }
        }
    }

    // ---- Toast notification ----
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: bottomActionBar.visible ? 62 : 14
        width: Math.min(parent.width - 40, toastLabel.implicitWidth + 32)
        height: 40
        radius: 20
        color: colors.panel
        border.width: 2
        border.color: root.toastColor
        visible: root.toastVisible

        Text {
            id: toastLabel
            anchors.centerIn: parent
            text: root.toastText
            color: colors.text
            font.pixelSize: 14
            font.bold: true
            elide: Text.ElideRight
            width: Math.min(root.width - 80, implicitWidth)
        }
    }

    Component.onCompleted: {
        loadConfig()
        loadShortcuts()
        pollStatus()
        currentWritable = isWritableDir(currentPath)
        if (daemonAlive) sendCommand("SCAN", "", "", true)
    }
}
