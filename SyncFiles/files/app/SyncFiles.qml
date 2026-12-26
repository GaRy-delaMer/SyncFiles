import QtQuick 2.6
import Qt.labs.folderlistmodel 2.1
import AL2HMIBridge 1.0 as AL2HMIBridge

Rectangle {
    id: root
    width: 800
    height: 480

    // --------------------------------------------------------------------------
    // Configuration & Chemins
    // --------------------------------------------------------------------------
    property string modVersion: "1.0"
    property string dataDir: "/fs/images/fmods_mods_data/syncfiles"
    property string ipcDir: "/fs/tmpfs/syncfiles"
    property string cmdPath: ipcDir + "/cmd.txt"
    property string statusPath: ipcDir + "/status.json"
    property string slicePath: ipcDir + "/slice.txt"

    property string currentPath: "/fs/images/fmods_mods_data"
    property int sortMode: 0          // 0=Nom, 1=Taille, 2=Type
    property bool sortReversed: false

    // Selection & Presse-papier
    property string selectedPath: ""
    property string selectedName: ""
    property bool selectedIsDir: false
    property string clipboardPath: ""
    property string clipboardName: ""
    property string clipboardOp: ""     // "" | "COPY" | "MOVE"

    // Etat Demon & Stockage
    property bool daemonBusy: false
    property bool daemonOnline: false
    property int daemonPid: 0
    property int imagesAvailKb: 0
    property var usbList: []
    property string pendingReqId: ""
    property string pendingAction: ""
    property string toastText: ""
    property bool toastIsError: false

    // Etat Modales / Visionneuse / Clavier
    property bool usbPopupOpen: false
    property bool aboutOpen: false
    property bool deleteConfirmOpen: false
    property string kbMode: ""        // "" | "MKDIR" | "RENAME"
    property string kbInitialText: ""

    // Theme Jour / Nuit
    property bool sysDayMode: (AL2HMIBridge.globalSource && AL2HMIBridge.globalSource.dayMode) ? true : false
    property bool isDay: i18n.themeMode === "day" ? true : (i18n.themeMode === "night" ? false : sysDayMode)

    property color cBg:         isDay ? "#E9EEF5" : "#08111E"
    property color cBar:        isDay ? "#FFFFFF" : "#101E30"
    property color cRowA:       isDay ? "#FFFFFF" : "#0E1A2B"
    property color cRowB:       isDay ? "#F4F7FB" : "#132238"
    property color cSelected:   isDay ? "#D4E8FF" : "#1B4472"
    property color cBorder:     isDay ? "#C5D2E0" : "#1E3A5A"
    property color cText:       isDay ? "#132235" : "#F0F6FC"
    property color cMuted:      isDay ? "#55687E" : "#8CA6C4"
    property color cAccent:     isDay ? "#0F69D6" : "#2E9BFF"
    property color cAccentText: "#FFFFFF"
    property color cRoBg:       isDay ? "#FFF3CD" : "#3A280A"
    property color cRoText:     isDay ? "#9C6500" : "#FFB838"
    property color cRwBg:       isDay ? "#D1F2DF" : "#0D3822"
    property color cRwText:     isDay ? "#157347" : "#2ECC71"
    property color cDanger:     "#D9383A"

    color: cBg

    SyncFilesI18n {
        id: i18n
    }

    // --------------------------------------------------------------------------
    // Helpers Chemins, Securite UI & Formatage (ES5 strict)
    // --------------------------------------------------------------------------
    function normalizePath(p) {
        if (!p || p.length === 0) return "/"
        var s = String(p)
        while (s.length > 1 && s.charAt(s.length - 1) === "/") {
            s = s.substring(0, s.length - 1)
        }
        return s
    }

    function isUsbPortWritable(path) {
        var norm = normalizePath(path)
        for (var i = 0; i < usbList.length; i++) {
            var u = usbList[i]
            if (norm === u.path || norm.indexOf(u.path + "/") === 0) {
                return u.mounted && u.rw
            }
        }
        return false
    }

    function isDirWritable(dirPath) {
        var p = normalizePath(dirPath)
        if (p === "/fs/images/fmods_mods_data" || p.indexOf("/fs/images/fmods_mods_data/") === 0) {
            return true
        }
        if (p.indexOf("/fs/usb0") === 0 || p.indexOf("/fs/usb1") === 0 ||
            p.indexOf("/fs/usb2") === 0 || p.indexOf("/fs/usb3") === 0) {
            return isUsbPortWritable(p)
        }
        return false
    }

    function isItemProtectedSelf(itemPath) {
        var p = normalizePath(itemPath)
        if (p === dataDir ||
            p === dataDir + "/syncfilesd.sh" ||
            p === dataDir + "/langs" || p.indexOf(dataDir + "/langs/") === 0 ||
            p === dataDir + "/docs" || p.indexOf(dataDir + "/docs/") === 0) {
            return true
        }
        return false
    }

    function isItemModifiable(itemPath) {
        var p = normalizePath(itemPath)
        if (isItemProtectedSelf(p)) return false
        if (p === "/fs/images/fmods_mods_data" ||
            p === "/fs/usb0" || p === "/fs/usb1" || p === "/fs/usb2" || p === "/fs/usb3") {
            return false
        }
        return isDirWritable(p)
    }

    function isOtherModFolder(itemPath, isDir) {
        if (!isDir) return false
        var p = normalizePath(itemPath)
        var prefix = "/fs/images/fmods_mods_data/"
        if (p.indexOf(prefix) !== 0) return false
        var rest = p.substring(prefix.length)
        return rest.indexOf("/") < 0 && rest !== "syncfiles"
    }

    function getExt(name) {
        var n = String(name || "").toLowerCase()
        var idx = n.lastIndexOf(".")
        return idx >= 0 ? n.substring(idx + 1) : ""
    }

    function isImageExt(ext) {
        return ext === "png" || ext === "bmp" || ext === "jpg" || ext === "jpeg"
    }

    function isTextExt(ext) {
        return ext === "txt" || ext === "log" || ext === "json" || ext === "qml" ||
               ext === "sh"  || ext === "md"  || ext === "cfg"  || ext === "ini" ||
               ext === "conf" || ext === "xml" || ext === "csv"
    }

    function iconForItem(name, isDir) {
        if (isDir) return "assets/folder.png"
        var ext = getExt(name)
        if (isImageExt(ext)) return "assets/file_img.png"
        if (isTextExt(ext))  return "assets/file_txt.png"
        return "assets/file_other.png"
    }

    function formatBytes(bytes) {
        var b = Number(bytes) || 0
        if (b < 1024) return b + " B"
        if (b < 1048576) return (b / 1024).toFixed(1) + " KB"
        if (b < 1073741824) return (b / 1048576).toFixed(1) + " MB"
        return (b / 1073741824).toFixed(2) + " GB"
    }

    function formatKb(kb) {
        var k = Number(kb) || 0
        if (k < 1024) return k + " KB"
        if (k < 1048576) return (k / 1024).toFixed(0) + " MB"
        return (k / 1048576).toFixed(2) + " GB"
    }

    function showToast(msg, isErr) {
        toastText = msg
        toastIsError = !!isErr
        toastTimer.restart()
    }

    // --------------------------------------------------------------------------
    // Navigation & Tri
    // --------------------------------------------------------------------------
    function navigateTo(path) {
        var target = normalizePath(path)
        selectedPath = ""
        selectedName = ""
        selectedIsDir = false
        currentPath = target
        folderModel.folder = "file://" + target
    }

    function goParent() {
        var p = normalizePath(currentPath)
        if (p === "/fs" || p === "/") return
        // Bloque au niveau racine securisee des raccourcis
        if (p === "/fs/mp" || p === "/fs/rwdata" || p === "/fs/images" ||
            p === "/fs/usb0" || p === "/fs/usb1" || p === "/fs/usb2" || p === "/fs/usb3") {
            return
        }
        var idx = p.lastIndexOf("/")
        if (idx > 0) {
            navigateTo(p.substring(0, idx))
        }
    }

    function canGoParent() {
        var p = normalizePath(currentPath)
        return !(p === "/fs/mp" || p === "/fs/rwdata" || p === "/fs/images" ||
                 p === "/fs/usb0" || p === "/fs/usb1" || p === "/fs/usb2" || p === "/fs/usb3" ||
                 p === "/fs" || p === "/")
    }

    function refreshFolder() {
        var saved = currentPath
        folderModel.folder = ""
        folderModel.folder = "file://" + saved
    }

    function cycleSort() {
        if (sortMode === 0 && !sortReversed) {
            sortReversed = true
        } else if (sortMode === 0 && sortReversed) {
            sortMode = 1; sortReversed = true
        } else if (sortMode === 1) {
            sortMode = 2; sortReversed = false
        } else {
            sortMode = 0; sortReversed = false
        }
        folderModel.sortField = sortMode === 0 ? FolderListModel.Name : (sortMode === 1 ? FolderListModel.Size : FolderListModel.Type)
        folderModel.sortReversed = sortReversed
    }

    function sortLabel() {
        var base = sortMode === 0 ? i18n.t("sort_name") : (sortMode === 1 ? i18n.t("sort_size") : i18n.t("sort_type"))
        return base + (sortReversed ? " v" : " ^")
    }

    function buildBreadcrumbs() {
        var p = normalizePath(currentPath)
        var parts = p.split("/")
        var res = []
        var acc = ""
        for (var i = 0; i < parts.length; i++) {
            if (parts[i].length === 0) continue
            acc += "/" + parts[i]
            // On n'expose pas /fs cliquable tout seul pour eviter de sortir des zones
            if (acc === "/fs") continue
            res.push({ label: parts[i], path: acc })
        }
        return res
    }

    // --------------------------------------------------------------------------
    // Client IPC Demon (/fs/tmpfs/syncfiles/)
    // --------------------------------------------------------------------------
    function sendDaemonCmd(action, arg1, arg2) {
        if (daemonBusy) return false
        var reqId = String(Date.now())
        pendingReqId = reqId
        pendingAction = action
        daemonBusy = true

        var payload = reqId + "\n" + action + "\n" + (arg1 || "") + "\n" + (arg2 || "") + "\n__END__\n"
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("PUT", "file://" + cmdPath, false)
            xhr.send(payload)
            pollTimer.start()
            return true
        } catch (e) {
            daemonBusy = false
            pendingReqId = ""
            showToast(i18n.t("ERR_IO"), true)
            return false
        }
    }

    function readDaemonStatus() {
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "file://" + statusPath, false)
            xhr.send(null)
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText && xhr.responseText.length > 0) {
                var st = JSON.parse(xhr.responseText)
                daemonOnline = true
                daemonPid = st.pid || 0
                if (st.storage) {
                    imagesAvailKb = st.storage.imagesAvailKb || 0
                    usbList = st.storage.usbs || []
                }

                if (pendingReqId !== "" && st.reqId === pendingReqId && st.state !== "busy") {
                    var act = pendingAction
                    pendingReqId = ""
                    pendingAction = ""
                    daemonBusy = false
                    pollTimer.stop()

                    if (st.state === "error") {
                        showToast(i18n.t(st.code || "ERR_IO"), true)
                    } else if (st.state === "done") {
                        if (act === "READ_HEAD" || act === "READ_TAIL") {
                            viewer.onSliceLoaded(slicePath, act === "READ_TAIL")
                        } else if (act === "SCAN") {
                            handlePostScan()
                        } else {
                            if (act === "MOVE") {
                                clipboardPath = ""
                                clipboardName = ""
                                clipboardOp = ""
                            }
                            selectedPath = ""
                            selectedName = ""
                            refreshFolder()
                        }
                    }
                }
            }
        } catch (e) {}
    }

    property bool openUsbAfterScan: false

    function requestUsbShortcut() {
        openUsbAfterScan = true
        if (!sendDaemonCmd("SCAN", "", "")) {
            openUsbAfterScan = false
        }
    }

    function handlePostScan() {
        if (!openUsbAfterScan) return
        openUsbAfterScan = false

        var mounted = []
        for (var i = 0; i < usbList.length; i++) {
            if (usbList[i].mounted) mounted.push(usbList[i])
        }
        if (mounted.length === 0) {
            showToast(i18n.t("usb_none"), true)
        } else if (mounted.length === 1) {
            navigateTo(mounted[0].path)
        } else {
            usbPopupOpen = true
        }
    }

    function openFileInViewer(filePath, fileName, fileSize) {
        var ext = getExt(fileName)
        if (isImageExt(ext)) {
            if (fileSize > 10485760) {
                showToast(i18n.t("viewer_img_too_big"), true)
                return
            }
            // Construit la liste des images du dossier courant pour navigation Prev/Next
            var imgs = []
            var startIdx = 0
            for (var i = 0; i < folderModel.count; i++) {
                if (!folderModel.get(i, "fileIsDir")) {
                    var fn = folderModel.get(i, "fileName")
                    if (isImageExt(getExt(fn))) {
                        var fp = normalizePath(currentPath) + "/" + fn
                        if (fp === filePath) startIdx = imgs.length
                        imgs.push({ name: fn, path: fp, size: folderModel.get(i, "fileSize") })
                    }
                }
            }
            viewer.openImage(imgs, startIdx)
        } else if (isTextExt(ext)) {
            viewer.openText(filePath, fileName, fileSize)
        } else {
            showToast(fileName + " (" + formatBytes(fileSize) + ")", false)
        }
    }

    // --------------------------------------------------------------------------
    // Timers & Modele de fichiers
    // --------------------------------------------------------------------------
    FolderListModel {
        id: folderModel
        folder: "file://" + root.currentPath
        showDirs: true
        showFiles: true
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: true
        sortField: FolderListModel.Name
        sortReversed: false
    }

    Timer {
        id: pollTimer
        interval: 250
        repeat: true
        running: false
        onTriggered: root.readDaemonStatus()
    }

    Timer {
        id: toastTimer
        interval: 3200
        repeat: false
        onTriggered: root.toastText = ""
    }

    Component.onCompleted: {
        readDaemonStatus()
        sendDaemonCmd("SCAN", "", "")
    }

    // --------------------------------------------------------------------------
    // Zone utile : 800 x 406 px sous la barre titre native Ford (APP_HIDETITLE=false)
    // --------------------------------------------------------------------------
    Item {
        id: mainArea
        anchors.fill: parent
        anchors.topMargin: 74

        // ======================================================================
        // LIGNE 1 : Barre Raccourcis + Badge RO/RW + A propos (46 px)
        // ======================================================================
        Rectangle {
            id: topShortcutsBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 46
            color: root.cBar
            border.color: root.cBorder
            border.width: 1

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: [
                        { id: "usb",  label: i18n.t("shortcut_usb"),  icon: "assets/usb.png" },
                        { id: "mods", label: i18n.t("shortcut_mods"), icon: "assets/folder.png" },
                        { id: "mp",   label: i18n.t("shortcut_mp"),   icon: "assets/lock_ro.png" },
                        { id: "rw",   label: i18n.t("shortcut_rw"),   icon: "assets/lock_ro.png" }
                    ]

                    Rectangle {
                        height: 34
                        width: scRow.implicitWidth + 18
                        radius: 6
                        property bool active: (modelData.id === "usb"  && root.currentPath.indexOf("/fs/usb") === 0) ||
                                              (modelData.id === "mods" && root.currentPath.indexOf("/fs/images/fmods_mods_data") === 0) ||
                                              (modelData.id === "mp"   && root.currentPath.indexOf("/fs/mp") === 0) ||
                                              (modelData.id === "rw"   && root.currentPath.indexOf("/fs/rwdata") === 0)
                        color: scArea.pressed ? root.cSelected : (active ? root.cAccent : root.cRowB)
                        border.color: active ? root.cAccent : root.cBorder
                        border.width: 1

                        Row {
                            id: scRow
                            anchors.centerIn: parent
                            spacing: 5
                            Image {
                                source: modelData.icon
                                width: 18; height: 18
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: modelData.label
                                color: active ? root.cAccentText : root.cText
                                font.pixelSize: 15
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: scArea
                            anchors.fill: parent
                            onClicked: {
                                if (modelData.id === "usb") root.requestUsbShortcut()
                                else if (modelData.id === "mods") root.navigateTo("/fs/images/fmods_mods_data")
                                else if (modelData.id === "mp") root.navigateTo("/fs/mp")
                                else if (modelData.id === "rw") root.navigateTo("/fs/rwdata")
                            }
                        }
                    }
                }
            }

            // Badge securite RO / RW + Bouton A propos a droite
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    property bool writable: root.isDirWritable(root.currentPath)
                    height: 30
                    width: rwBadgeRow.implicitWidth + 16
                    radius: 15
                    color: writable ? root.cRwBg : root.cRoBg
                    border.color: writable ? root.cRwText : root.cRoText
                    border.width: 1

                    Row {
                        id: rwBadgeRow
                        anchors.centerIn: parent
                        spacing: 5
                        Image {
                            source: "assets/lock_ro.png"
                            width: 15; height: 15
                            visible: !parent.parent.writable
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: parent.parent.writable ? i18n.t("badge_rw") : i18n.t("badge_ro")
                            color: parent.parent.writable ? root.cRwText : root.cRoText
                            font.pixelSize: 13
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                Rectangle {
                    height: 34
                    width: aboutLbl.implicitWidth + 20
                    radius: 6
                    color: aboutArea.pressed ? root.cSelected : root.cRowB
                    border.color: root.cBorder
                    border.width: 1

                    Text {
                        id: aboutLbl
                        anchors.centerIn: parent
                        text: i18n.t("shortcut_about")
                        color: root.cText
                        font.pixelSize: 14
                        font.bold: true
                    }

                    MouseArea {
                        id: aboutArea
                        anchors.fill: parent
                        onClicked: {
                            root.readDaemonStatus()
                            root.aboutOpen = true
                        }
                    }
                }
            }
        }

        // ======================================================================
        // LIGNE 2 : Parent + Fil d'Ariane + Tri + Nouveau Dossier (42 px)
        // ======================================================================
        Rectangle {
            id: navBar
            anchors.top: topShortcutsBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 42
            color: root.cRowB
            border.color: root.cBorder
            border.width: 1

            Rectangle {
                id: parentBtn
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                width: 78
                radius: 6
                opacity: root.canGoParent() ? 1.0 : 0.4
                color: parentArea.pressed ? root.cSelected : root.cBar
                border.color: root.cBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "< " + i18n.t("btn_parent")
                    color: root.cText
                    font.pixelSize: 14
                    font.bold: true
                }

                MouseArea {
                    id: parentArea
                    anchors.fill: parent
                    enabled: root.canGoParent()
                    onClicked: root.goParent()
                }
            }

            // Fil d'Ariane scrollable horizontalement
            Flickable {
                id: crumbFlick
                anchors.left: parentBtn.right
                anchors.leftMargin: 8
                anchors.right: toolsRow.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                clip: true
                contentWidth: crumbRow.width
                contentHeight: 32
                flickableDirection: Flickable.HorizontalFlick

                Row {
                    id: crumbRow
                    height: 32
                    spacing: 4

                    Repeater {
                        model: root.buildBreadcrumbs()
                        Row {
                            spacing: 4
                            height: 32
                            Text {
                                text: "/"
                                color: root.cMuted
                                font.pixelSize: 14
                                anchors.verticalCenter: parent.verticalCenter
                                visible: index > 0
                            }
                            Rectangle {
                                height: 28
                                width: Math.min(180, cTxt.implicitWidth + 14)
                                radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: cArea.pressed ? root.cSelected : "transparent"
                                Text {
                                    id: cTxt
                                    anchors.centerIn: parent
                                    width: parent.width - 8
                                    elide: Text.ElideMiddle
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.label
                                    color: (modelData.path === root.currentPath) ? root.cAccent : root.cText
                                    font.pixelSize: 14
                                    font.bold: modelData.path === root.currentPath
                                }
                                MouseArea {
                                    id: cArea
                                    anchors.fill: parent
                                    onClicked: root.navigateTo(modelData.path)
                                }
                            }
                        }
                    }
                }
            }

            Row {
                id: toolsRow
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    height: 32
                    width: sortTxt.implicitWidth + 16
                    radius: 6
                    color: sortArea.pressed ? root.cSelected : root.cBar
                    border.color: root.cBorder
                    border.width: 1
                    Text {
                        id: sortTxt
                        anchors.centerIn: parent
                        text: root.sortLabel()
                        color: root.cText
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        id: sortArea
                        anchors.fill: parent
                        onClicked: root.cycleSort()
                    }
                }

                Rectangle {
                    height: 32
                    width: refTxt.implicitWidth + 16
                    radius: 6
                    color: refArea.pressed ? root.cSelected : root.cBar
                    border.color: root.cBorder
                    border.width: 1
                    Text {
                        id: refTxt
                        anchors.centerIn: parent
                        text: i18n.t("btn_refresh")
                        color: root.cText
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        id: refArea
                        anchors.fill: parent
                        onClicked: {
                            root.refreshFolder()
                            root.sendDaemonCmd("SCAN", "", "")
                        }
                    }
                }

                Rectangle {
                    property bool canMkdir: root.isDirWritable(root.currentPath)
                    height: 32
                    width: mkTxt.implicitWidth + 18
                    radius: 6
                    opacity: canMkdir ? 1.0 : 0.4
                    color: mkArea.pressed ? root.cSelected : (canMkdir ? root.cAccent : root.cBar)
                    border.color: canMkdir ? root.cAccent : root.cBorder
                    border.width: 1
                    Text {
                        id: mkTxt
                        anchors.centerIn: parent
                        text: i18n.t("btn_new_folder")
                        color: parent.canMkdir ? root.cAccentText : root.cMuted
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        id: mkArea
                        anchors.fill: parent
                        enabled: parent.canMkdir
                        onClicked: {
                            root.kbInitialText = ""
                            root.kbMode = "MKDIR"
                        }
                    }
                }
            }
        }

        // ======================================================================
        // ZONE CENTRALE : Liste Fichiers Tactile (lignes 52 px)
        // ======================================================================
        ListView {
            id: fileList
            anchors.top: navBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: contextBar.visible ? contextBar.top : parent.bottom
            clip: true
            model: folderModel

            delegate: Rectangle {
                id: rowItem
                width: fileList.width
                height: 52
                property string itemPath: root.normalizePath(root.currentPath) + "/" + fileName
                property bool isSelected: root.selectedPath === itemPath
                color: isSelected ? root.cSelected : (index % 2 === 0 ? root.cRowA : root.cRowB)

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: root.cBorder
                }

                // Zone principale : Tap pour ouvrir dossier ou visionneuse
                MouseArea {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: selectBtn.left
                    onClicked: {
                        if (fileIsDir) {
                            root.navigateTo(rowItem.itemPath)
                        } else {
                            root.openFileInViewer(rowItem.itemPath, fileName, fileSize)
                        }
                    }
                }

                Image {
                    id: typeIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    source: root.iconForItem(fileName, fileIsDir)
                }

                Text {
                    id: nameLabel
                    anchors.left: typeIcon.right
                    anchors.leftMargin: 12
                    anchors.right: metaLabel.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: fileName
                    color: root.cText
                    font.pixelSize: 18
                    font.bold: fileIsDir
                    elide: Text.ElideRight
                }

                Text {
                    id: metaLabel
                    anchors.right: selectBtn.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: fileIsDir ? i18n.t("folder_label") : root.formatBytes(fileSize)
                    color: root.cMuted
                    font.pixelSize: 14
                }

                // Bouton tactile explicite a droite pour selectionner / agir
                Rectangle {
                    id: selectBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    height: 36
                    radius: 6
                    color: rowItem.isSelected ? root.cAccent : (selArea.pressed ? root.cSelected : root.cBar)
                    border.color: rowItem.isSelected ? root.cAccent : root.cBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: rowItem.isSelected ? i18n.t("act_cancel") : i18n.t("act_btn")
                        color: rowItem.isSelected ? root.cAccentText : root.cText
                        font.pixelSize: 14
                        font.bold: true
                    }

                    MouseArea {
                        id: selArea
                        anchors.fill: parent
                        onClicked: {
                            if (rowItem.isSelected) {
                                root.selectedPath = ""
                                root.selectedName = ""
                                root.selectedIsDir = false
                            } else {
                                root.selectedPath = rowItem.itemPath
                                root.selectedName = fileName
                                root.selectedIsDir = fileIsDir
                            }
                        }
                    }
                }
            }

            // Etat dossier vide
            Text {
                anchors.centerIn: parent
                visible: folderModel.count === 0
                text: i18n.t("empty_folder")
                color: root.cMuted
                font.pixelSize: 18
            }
        }

        // ======================================================================
        // BARRE BASSE CONTEXTUELLE (Selection OU Presse-papier) (52 px)
        // ======================================================================
        Rectangle {
            id: contextBar
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 52
            visible: root.selectedPath !== "" || root.clipboardPath !== ""
            color: root.cBar
            border.color: root.cAccent
            border.width: 1

            // Mode 1 : Actions sur element selectionne
            Item {
                anchors.fill: parent
                visible: root.selectedPath !== ""

                property bool canModify: root.isItemModifiable(root.selectedPath)

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: selActionsRow.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.selectedName
                    color: root.cText
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideMiddle
                }

                Row {
                    id: selActionsRow
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // COPIER (autorise meme depuis une zone RO !)
                    Rectangle {
                        height: 36; width: 90; radius: 6
                        color: cpArea.pressed ? root.cSelected : root.cAccent
                        Text { anchors.centerIn: parent; text: i18n.t("act_copy"); color: root.cAccentText; font.pixelSize: 14; font.bold: true }
                        MouseArea {
                            id: cpArea
                            anchors.fill: parent
                            onClicked: {
                                root.clipboardPath = root.selectedPath
                                root.clipboardName = root.selectedName
                                root.clipboardOp = "COPY"
                                root.selectedPath = ""
                                root.selectedName = ""
                            }
                        }
                    }

                    // COUPER (zone RW uniquement)
                    Rectangle {
                        height: 36; width: 86; radius: 6
                        visible: parent.parent.canModify
                        color: cutArea.pressed ? root.cSelected : root.cRowB
                        border.color: root.cBorder; border.width: 1
                        Text { anchors.centerIn: parent; text: i18n.t("act_cut"); color: root.cText; font.pixelSize: 14; font.bold: true }
                        MouseArea {
                            id: cutArea
                            anchors.fill: parent
                            onClicked: {
                                root.clipboardPath = root.selectedPath
                                root.clipboardName = root.selectedName
                                root.clipboardOp = "MOVE"
                                root.selectedPath = ""
                                root.selectedName = ""
                            }
                        }
                    }

                    // RENOMMER (zone RW uniquement)
                    Rectangle {
                        height: 36; width: 102; radius: 6
                        visible: parent.parent.canModify
                        color: renArea.pressed ? root.cSelected : root.cRowB
                        border.color: root.cBorder; border.width: 1
                        Text { anchors.centerIn: parent; text: i18n.t("act_rename"); color: root.cText; font.pixelSize: 14; font.bold: true }
                        MouseArea {
                            id: renArea
                            anchors.fill: parent
                            onClicked: {
                                root.kbInitialText = root.selectedName
                                root.kbMode = "RENAME"
                            }
                        }
                    }

                    // SUPPRIMER (zone RW uniquement + confirmation obligatoire)
                    Rectangle {
                        height: 36; width: 104; radius: 6
                        visible: parent.parent.canModify
                        color: root.cDanger
                        Text { anchors.centerIn: parent; text: i18n.t("act_delete"); color: "#FFFFFF"; font.pixelSize: 14; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.deleteConfirmOpen = true
                        }
                    }
                }
            }

            // Mode 2 : Presse-papier actif (Coller ici)
            Item {
                anchors.fill: parent
                visible: root.selectedPath === "" && root.clipboardPath !== ""
                property bool canPasteHere: root.isDirWritable(root.currentPath)

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: clipBtns.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: (root.clipboardOp === "MOVE" ? i18n.t("clip_move") : i18n.t("clip_copy")) + " " + root.clipboardName
                    color: root.cText
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideMiddle
                }

                Row {
                    id: clipBtns
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        height: 36; width: 136; radius: 6
                        opacity: parent.parent.canPasteHere ? 1.0 : 0.45
                        color: pasteArea.pressed ? root.cSelected : (parent.parent.canPasteHere ? root.cRwText : root.cRowB)
                        border.color: parent.parent.canPasteHere ? root.cRwText : root.cBorder
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: i18n.t("act_paste")
                            color: parent.parent.parent.canPasteHere ? "#FFFFFF" : root.cMuted
                            font.pixelSize: 14
                            font.bold: true
                        }
                        MouseArea {
                            id: pasteArea
                            anchors.fill: parent
                            onClicked: {
                                if (!parent.parent.parent.canPasteHere) {
                                    root.showToast(i18n.t("err_ro_zone"), true)
                                    return
                                }
                                root.sendDaemonCmd(root.clipboardOp, root.clipboardPath, root.currentPath)
                            }
                        }
                    }

                    Rectangle {
                        height: 36; width: 92; radius: 6
                        color: clrArea.pressed ? root.cSelected : root.cRowB
                        border.color: root.cBorder; border.width: 1
                        Text { anchors.centerIn: parent; text: i18n.t("act_clear"); color: root.cText; font.pixelSize: 14; font.bold: true }
                        MouseArea {
                            id: clrArea
                            anchors.fill: parent
                            onClicked: {
                                root.clipboardPath = ""
                                root.clipboardName = ""
                                root.clipboardOp = ""
                            }
                        }
                    }
                }
            }
        }

        // ======================================================================
        // Toast / Overlay Busy
        // ======================================================================
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: contextBar.visible ? 60 : 14
            width: Math.min(720, toastLbl.implicitWidth + 36)
            height: 38
            radius: 19
            visible: root.toastText !== ""
            color: root.toastIsError ? root.cDanger : "#1A2B3C"
            border.color: root.toastIsError ? "#FF9B9B" : root.cAccent
            border.width: 1
            z: 40

            Text {
                id: toastLbl
                anchors.centerIn: parent
                text: root.toastText
                color: "#FFFFFF"
                font.pixelSize: 15
                font.bold: true
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "#99000000"
            visible: root.daemonBusy
            z: 50
            MouseArea { anchors.fill: parent }

            Rectangle {
                anchors.centerIn: parent
                width: 340; height: 96; radius: 12
                color: root.cBar
                border.color: root.cAccent; border.width: 2
                Text {
                    anchors.centerIn: parent
                    text: i18n.t("busy_working")
                    color: root.cText
                    font.pixelSize: 18
                    font.bold: true
                }
            }
        }

        // ======================================================================
        // Composants Etape 3 (Visionneuse, Clavier tactile, Modales)
        // ======================================================================
        SyncFilesViewer {
            id: viewer
            anchors.fill: parent
            appRoot: root
            i18n: i18n
            z: 60
        }

        SyncFilesKeyboard {
            id: keyboard
            anchors.fill: parent
            appRoot: root
            i18n: i18n
            visible: root.kbMode !== ""
            z: 70
            onAccepted: {
                if (root.kbMode === "MKDIR") {
                    root.sendDaemonCmd("MKDIR", root.currentPath, textValue)
                } else if (root.kbMode === "RENAME") {
                    root.sendDaemonCmd("RENAME", root.selectedPath, textValue)
                }
                root.kbMode = ""
            }
            onCancelled: {
                root.kbMode = ""
            }
        }

        SyncFilesDialogs {
            id: dialogs
            anchors.fill: parent
            appRoot: root
            i18n: i18n
            z: 80
        }
    }
}
