import QtQuick 2.6
import Qt.labs.folderlistmodel 2.1
import AL2HMIBridge 1.0 as AL2HMIBridge
import "components"
import "views"

Rectangle {
    id: root
    width: 800
    height: 480
    color: colors.bg

    // ---- Config & Chemins ----
    property string modVersion: "1.1"
    property string dataDir: "/fs/images/fmods_mods_data/syncfiles"
    property string configPath: dataDir + "/config.json"
    property string ipcDir: "/fs/tmpfs/syncfiles"
    property string cmdPath: ipcDir + "/cmd.txt"
    property string statusPath: ipcDir + "/status.json"

    // APP_HIDETITLE="false" -> barre SYNC 3 native occupe ~75 px en haut
    property int topTitleBarOffset: 75

    // ---- Etat UI & Preferences ----
    property string themeMode: "auto"     // "auto", "dark", "light"
    property string sortMode: "name"      // "name", "size"
    property string currentPath: "/fs/images/fmods_mods_data"
    property bool currentWritable: false

    // Selection & Presse-papier
    property bool hasSelection: false
    property string selPath: ""
    property string selName: ""
    property bool selIsDir: false
    property var selSize: 0

    property bool hasClipboard: false
    property string clipMode: ""          // "copy" ou "cut"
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
    property int lastPollOkMs: 0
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

    // ---- Helpers Chemins & Securite ----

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

    function isWritableDir(path) {
        var p = cleanPath(path)
        if (p === "/fs/images/fmods_mods_data" || p.indexOf("/fs/images/fmods_mods_data/") === 0) {
            return true
        }
        return isUsbPortRw(p)
    }

    function isProtectedSelf(path) {
        var p = cleanPath(path)
        if (p === "/fs/images/fmods_mods_data/syncfiles") return true
        if (p === "/fs/images/fmods_mods_data/syncfiles/langs" || p.indexOf("/fs/images/fmods_mods_data/syncfiles/langs/") === 0) return true
        if (p === "/fs/images/fmods_mods_data/syncfiles/docs" || p.indexOf("/fs/images/fmods_mods_data/syncfiles/docs/") === 0) return true
        return false
    }

    function isWritableItem(path) {
        var p = cleanPath(path)
        if (isProtectedSelf(p)) return false
        if (p.indexOf("/fs/images/fmods_mods_data/") === 0) return true
        for (var i = 0; i < 4; i++) {
            var up = "/fs/usb" + i
            if (p.indexOf(up + "/") === 0 && isUsbPortRw(p)) return true
        }
        return false
    }

    function isOtherModData(path) {
        var p = cleanPath(path)
        if (p.indexOf("/fs/images/fmods_mods_data/") !== 0) return false
        if (p.indexOf("/fs/images/fmods_mods_data/syncfiles") === 0) return false
        return true
    }

    function canGoUp(path) {
        var p = cleanPath(path)
        if (p === "/fs/usb0" || p === "/fs/usb1" || p === "/fs/usb2" || p === "/fs/usb3") return false
        if (p === "/fs/images" || p === "/fs/mp" || p === "/fs/rwdata" || p === "/fs/tmpfs") return false
        return p.lastIndexOf("/") > 0
    }

    function parentOf(path) {
        var p = cleanPath(path)
        var idx = p.lastIndexOf("/")
        if (idx <= 0) return "/"
        return p.substring(0, idx)
    }

    function navigateTo(path) {
        var p = cleanPath(path)
        if (!p || p.indexOf("/fs/usb8") === 0) return
        clearSelection()
        currentPath = p
        currentWritable = isWritableDir(p)
        folderModel.folder = "file://" + p
    }

    function refreshList() {
        var p = currentPath
        folderModel.folder = ""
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

    function formatSize(bytes) {
        var b = Number(bytes || 0)
        if (isNaN(b) || b < 0) return "0 B"
        if (b < 1024) return b + " B"
        if (b < 1048576) return (b / 1024).toFixed(1) + " KB"
        return (b / 1048576).toFixed(2) + " MB"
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

    function iconForItem(name, isDir) {
        if (isDir) return "assets/folder.png"
        var ext = getExt(name)
        if (isImageExt(ext)) return "assets/file_img.png"
        if (isTextExt(ext)) return "assets/file_txt.png"
        return "assets/file_other.png"
    }

    function showToast(msg, isError) {
        toastText = msg
        toastColor = isError ? colors.danger : colors.rwBorder
        toastVisible = true
        toastTimer.restart()
    }

    function collectImagesInFolder() {
        var list = []
        for (var i = 0; i < folderModel.count; i++) {
            var isD = folderModel.get(i, "fileIsDir")
            if (isD) continue
            var nm = folderModel.get(i, "fileName")
            if (isImageExt(getExt(nm))) {
                list.push({
                    path: currentPath + "/" + nm,
                    name: nm,
                    size: folderModel.get(i, "fileSize")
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
            hasSelection = true
            selPath = fullPath
            selName = name
            selIsDir = false
            selSize = sizeBytes
        }
    }

    // ---- Persistance Config (config.json) ----

    function loadConfig() {
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + configPath, false)
            x.send(null)
            if ((x.status === 0 || x.status === 200) && x.responseText) {
                var c = JSON.parse(x.responseText)
                if (c.langMode) sfI18n.applyMode(c.langMode)
                if (c.themeMode === "auto" || c.themeMode === "dark" || c.themeMode === "light") themeMode = c.themeMode
                if (c.sortMode === "name" || c.sortMode === "size") sortMode = c.sortMode
            }
        } catch (e) {}
    }

    function saveConfig() {
        try {
            var payload = JSON.stringify({
                langMode: sfI18n.langMode,
                themeMode: themeMode,
                sortMode: sortMode
            })
            var x = new XMLHttpRequest()
            x.open("PUT", "file://" + configPath, false)
            x.send(payload)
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
                lastPollOkMs = Date.now()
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

    function openUsbShortcut() {
        var mounted = getMountedUsbs()
        if (mounted.length === 0) {
            showToast(sfI18n.tr("label_no_usb"), true)
            sendCommand("SCAN", "", "", false)
        } else if (mounted.length === 1) {
            navigateTo(mounted[0].path)
        } else {
            dialogs.openUsbPicker(mounted)
        }
    }

    // ---- Composants Internes ----

    SyncFilesI18n {
        id: sfI18n
    }

    FolderListModel {
        id: folderModel
        folder: "file:///fs/images/fmods_mods_data"
        showDirs: true
        showFiles: true
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: true
        sortField: sortMode === "size" ? FolderListModel.Size : FolderListModel.Name
    }

    Timer {
        id: refreshTimer
        property string targetPath: ""
        interval: 60
        repeat: false
        onTriggered: {
            folderModel.folder = "file://" + targetPath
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

    // ---- Zone Utile (sous la barre SYNC 3 de 75 px) ----
    Item {
        id: workspace
        anchors.top: parent.top
        anchors.topMargin: root.topTitleBarOffset
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // --- Ligne 1 : Raccourcis + Badge RO/RW + A propos (46 px) ---
        Rectangle {
            id: shortcutBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 46
            color: colors.panel

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: colors.border
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // USB
                Rectangle {
                    id: usbShortcutBtn
                    width: 84
                    height: 36
                    radius: 8
                    property bool usbReady: root.getMountedUsbs().length > 0
                    color: (root.currentPath.indexOf("/fs/usb") === 0) ? colors.accent : colors.panelAlt
                    border.width: 1
                    border.color: (root.currentPath.indexOf("/fs/usb") === 0) ? colors.accent : (usbReady ? colors.rwBorder : colors.border)

                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Image {
                            width: 18
                            height: 18
                            source: "assets/usb.png"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: sfI18n.tr("shortcut_usb") + (root.getMountedUsbs().length > 1 ? " (" + root.getMountedUsbs().length + ")" : "")
                            color: (root.currentPath.indexOf("/fs/usb") === 0) ? colors.accentText : colors.text
                            font.pixelSize: 14
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: "#2ecc71"
                            visible: usbShortcutBtn.usbReady
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.openUsbShortcut() }
                }

                // Mods Data
                Rectangle {
                    width: 72
                    height: 36
                    radius: 8
                    color: (root.currentPath.indexOf("/fs/images/fmods_mods_data") === 0) ? colors.accent : colors.panelAlt
                    border.width: 1
                    border.color: (root.currentPath.indexOf("/fs/images/fmods_mods_data") === 0) ? colors.accent : colors.border
                    Text {
                        anchors.centerIn: parent
                        text: sfI18n.tr("shortcut_mods")
                        color: (root.currentPath.indexOf("/fs/images/fmods_mods_data") === 0) ? colors.accentText : colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.navigateTo("/fs/images/fmods_mods_data") }
                }

                // /fs/mp (RO)
                Rectangle {
                    width: 58
                    height: 36
                    radius: 8
                    color: (root.currentPath.indexOf("/fs/mp") === 0) ? colors.roBg : colors.panelAlt
                    border.width: 1
                    border.color: (root.currentPath.indexOf("/fs/mp") === 0) ? colors.roBorder : colors.border
                    Text {
                        anchors.centerIn: parent
                        text: sfI18n.tr("shortcut_mp")
                        color: (root.currentPath.indexOf("/fs/mp") === 0) ? colors.roText : colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.navigateTo("/fs/mp") }
                }

                // /fs/rwdata (RO)
                Rectangle {
                    width: 82
                    height: 36
                    radius: 8
                    color: (root.currentPath.indexOf("/fs/rwdata") === 0) ? colors.roBg : colors.panelAlt
                    border.width: 1
                    border.color: (root.currentPath.indexOf("/fs/rwdata") === 0) ? colors.roBorder : colors.border
                    Text {
                        anchors.centerIn: parent
                        text: sfI18n.tr("shortcut_rwdata")
                        color: (root.currentPath.indexOf("/fs/rwdata") === 0) ? colors.roText : colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.navigateTo("/fs/rwdata") }
                }

                // /fs/tmpfs (RO)
                Rectangle {
                    width: 60
                    height: 36
                    radius: 8
                    color: (root.currentPath.indexOf("/fs/tmpfs") === 0) ? colors.roBg : colors.panelAlt
                    border.width: 1
                    border.color: (root.currentPath.indexOf("/fs/tmpfs") === 0) ? colors.roBorder : colors.border
                    Text {
                        anchors.centerIn: parent
                        text: "TMP"
                        color: (root.currentPath.indexOf("/fs/tmpfs") === 0) ? colors.roText : colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.navigateTo("/fs/tmpfs") }
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // Badge RO / RW
                Rectangle {
                    width: badgeRow.implicitWidth + 18
                    height: 32
                    radius: 16
                    color: root.currentWritable ? colors.rwBg : colors.roBg
                    border.width: 1
                    border.color: root.currentWritable ? colors.rwBorder : colors.roBorder

                    Row {
                        id: badgeRow
                        anchors.centerIn: parent
                        spacing: 5
                        Image {
                            width: 16
                            height: 16
                            source: "assets/lock_ro.png"
                            visible: !root.currentWritable
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.currentWritable ? sfI18n.tr("badge_rw") : sfI18n.tr("badge_ro")
                            color: root.currentWritable ? colors.rwText : colors.roText
                            font.pixelSize: 12
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // Bouton A propos / Reglages
                Rectangle {
                    width: 76
                    height: 36
                    radius: 8
                    color: colors.panelAlt
                    border.width: 1
                    border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: sfI18n.tr("shortcut_about")
                        color: colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: dialogs.openAbout()
                    }
                }
            }
        }

        // --- Ligne 2 : Navigation & Outils (42 px) ---
        Rectangle {
            id: navBar
            anchors.top: shortcutBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 42
            color: colors.bg

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: colors.border
            }

            Rectangle {
                id: upBtn
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 72
                height: 32
                radius: 7
                color: root.canGoUp(root.currentPath) ? colors.panelAlt : "transparent"
                border.width: 1
                border.color: colors.border
                opacity: root.canGoUp(root.currentPath) ? 1.0 : 0.4

                Text {
                    anchors.centerIn: parent
                    text: "< " + sfI18n.tr("btn_up")
                    color: colors.text
                    font.pixelSize: 13
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.canGoUp(root.currentPath)
                    onClicked: root.navigateTo(root.parentOf(root.currentPath))
                }
            }

            Text {
                id: pathLabel
                anchors.left: upBtn.right
                anchors.leftMargin: 10
                anchors.right: toolRow.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: root.currentPath
                color: colors.textMuted
                font.pixelSize: 13
                elide: Text.ElideLeft
            }

            Row {
                id: toolRow
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    width: 68
                    height: 32
                    radius: 7
                    color: colors.panelAlt
                    border.width: 1
                    border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: root.sortMode === "name" ? sfI18n.tr("btn_sort_name") : sfI18n.tr("btn_sort_size")
                        color: colors.text
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.sortMode = (root.sortMode === "name") ? "size" : "name"
                            root.saveConfig()
                        }
                    }
                }

                Rectangle {
                    width: 62
                    height: 32
                    radius: 7
                    color: colors.panelAlt
                    border.width: 1
                    border.color: colors.border
                    Text {
                        anchors.centerIn: parent
                        text: sfI18n.tr("btn_refresh")
                        color: colors.text
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.refreshList()
                            root.sendCommand("SCAN", "", "", false)
                        }
                    }
                }

                Rectangle {
                    width: 96
                    height: 32
                    radius: 7
                    color: root.currentWritable ? colors.accent : colors.panelAlt
                    border.width: 1
                    border.color: root.currentWritable ? colors.accent : colors.border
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

        // --- Liste principale des fichiers/dossiers ---
        ListView {
            id: fileList
            anchors.top: navBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: bottomActionBar.visible ? bottomActionBar.top : parent.bottom
            clip: true
            model: folderModel
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: rowItem
                width: fileList.width
                height: 52
                property bool isSelectedRow: root.hasSelection && root.selPath === (root.currentPath + "/" + model.fileName)
                color: isSelectedRow ? colors.rowSel : (index % 2 === 0 ? colors.rowA : colors.rowB)

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: colors.border
                    opacity: 0.45
                }

                Image {
                    id: rowIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    source: root.iconForItem(model.fileName, model.fileIsDir)
                }

                Column {
                    anchors.left: rowIcon.right
                    anchors.leftMargin: 12
                    anchors.right: rowMenuBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: model.fileName
                        color: colors.text
                        font.pixelSize: 16
                        font.bold: model.fileIsDir
                        elide: Text.ElideMiddle
                    }

                    Text {
                        width: parent.width
                        text: model.fileIsDir ? sfI18n.tr("label_folder") : root.formatSize(model.fileSize)
                        color: colors.textMuted
                        font.pixelSize: 12
                    }
                }

                MouseArea {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: rowMenuBtn.left
                    onClicked: {
                        if (model.fileIsDir) {
                            root.navigateTo(root.currentPath + "/" + model.fileName)
                        } else {
                            root.openFile(model.fileName, model.fileSize)
                        }
                    }
                }

                Rectangle {
                    id: rowMenuBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 56
                    height: 40
                    radius: 8
                    color: rowItem.isSelectedRow ? colors.accent : colors.panelAlt
                    border.width: 1
                    border.color: rowItem.isSelectedRow ? colors.accent : colors.border

                    Text {
                        anchors.centerIn: parent
                        text: rowItem.isSelectedRow ? "OK" : "•••"
                        color: rowItem.isSelectedRow ? colors.accentText : colors.text
                        font.pixelSize: 14
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            var fullP = root.currentPath + "/" + model.fileName
                            if (rowItem.isSelectedRow) {
                                root.clearSelection()
                            } else {
                                root.hasSelection = true
                                root.selPath = fullP
                                root.selName = model.fileName
                                root.selIsDir = model.fileIsDir
                                root.selSize = model.fileSize
                            }
                        }
                    }
                }
            }
        }

        // Etat vide
        Text {
            anchors.centerIn: fileList
            text: sfI18n.tr("label_empty")
            color: colors.textMuted
            font.pixelSize: 16
            visible: folderModel.count === 0
        }

        // --- Barre d'actions basse contextuelle (52 px) ---
        Rectangle {
            id: bottomActionBar
            anchors.left: parent.left
            anchors.right: parent.right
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
                spacing: 8
                visible: root.hasSelection

                property bool canModifySel: root.isWritableItem(root.selPath)

                Rectangle {
                    width: 112; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_copy"); color: colors.text; font.pixelSize: 14; font.bold: true }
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
                    width: 112; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_cut"); color: colors.text; font.pixelSize: 14; font.bold: true }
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
                    width: 120; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_rename"); color: colors.text; font.pixelSize: 14; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: selActionRow.canModifySel
                        onClicked: keyboard.open(sfI18n.tr("dlg_rename_title"), root.selName, "rename", root.selPath)
                    }
                }

                Rectangle {
                    width: 124; height: 38; radius: 8
                    color: selActionRow.canModifySel ? colors.danger : colors.panelAlt
                    border.width: 1; border.color: selActionRow.canModifySel ? colors.danger : colors.border
                    opacity: selActionRow.canModifySel ? 1.0 : 0.35
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_delete"); color: selActionRow.canModifySel ? "#ffffff" : colors.textMuted; font.pixelSize: 14; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: selActionRow.canModifySel
                        onClicked: dialogs.openDelete(root.selPath, root.selName, root.selIsDir, root.isOtherModData(root.selPath))
                    }
                }

                Rectangle {
                    width: 96; height: 38; radius: 8
                    color: colors.panelAlt; border.width: 1; border.color: colors.border
                    Text { anchors.centerIn: parent; text: sfI18n.tr("btn_cancel"); color: colors.text; font.pixelSize: 14 }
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
                    font.pixelSize: 14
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
                        width: 136; height: 38; radius: 8
                        color: root.currentWritable ? colors.rwBorder : colors.panelAlt
                        opacity: root.currentWritable ? 1.0 : 0.4
                        Text {
                            anchors.centerIn: parent
                            text: sfI18n.tr("btn_paste")
                            color: root.currentWritable ? "#0a1912" : colors.textMuted
                            font.pixelSize: 14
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
                        width: 88; height: 38; radius: 8
                        color: colors.panelAlt; border.width: 1; border.color: colors.border
                        Text { anchors.centerIn: parent; text: sfI18n.tr("btn_clear"); color: colors.text; font.pixelSize: 14 }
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

        // --- Overlays : Visionneuse, Clavier, Modales ---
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
            modVersion: root.modVersion
            onConfirmDelete: root.sendCommand("DELETE", path, "", false)
            onSelectUsb: root.navigateTo(path)
            onChangeLang: {
                sfI18n.applyMode(mode)
                root.saveConfig()
            }
            onChangeTheme: {
                root.themeMode = mode
                root.saveConfig()
            }
            onRequestScan: root.sendCommand("SCAN", "", "", false)
        }

        // --- Overlay Busy ---
        Rectangle {
            anchors.fill: parent
            color: colors.overlay
            visible: root.busy
            MouseArea { anchors.fill: parent }
            Rectangle {
                anchors.centerIn: parent
                width: 440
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

        // --- Toast notification ---
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: bottomActionBar.visible ? 60 : 12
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
                width: Math.min(720, implicitWidth)
            }
        }
    }

    Component.onCompleted: {
        loadConfig()
        pollStatus()
        currentWritable = isWritableDir(currentPath)
        if (daemonAlive) sendCommand("SCAN", "", "", true)
    }
}
