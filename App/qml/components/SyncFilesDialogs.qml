import QtQuick 2.6

Rectangle {
    id: root
    color: colors ? colors.overlay : "#dd060c14"

    property var colors: null
    property var i18n: null
    property var daemonStatus: null
    property bool daemonAlive: false
    property string daemonErr: ""
    property string themeMode: "auto"
    property string sidebarPos: "left"
    property string modVersion: "2.0"

    signal confirmDelete(string path)
    signal selectUsb(string path)
    signal changeLang(string mode)
    signal changeTheme(string mode)
    signal changeSidebarPos(string pos)
    signal requestScan()

    property string activeDialog: ""
    property string delPath: ""
    property string delName: ""
    property bool delIsDir: false
    property bool delIsOtherMod: false
    property var usbList: []
    property string readmeText: ""
    property string docsDir: "/fs/images/fmods_apps_data/SyncFiles/docs"

    function t(key, fb) {
        return i18n ? i18n.tr(key, fb) : (fb || key)
    }

    function fmtKb(kb) {
        var k = Number(kb || 0)
        if (k <= 0) return "0 MB"
        if (k >= 1048576) return (k / 1048576).toFixed(2) + " GB"
        return (k / 1024).toFixed(1) + " MB"
    }

    function openDelete(path, name, isDir, isOtherMod) {
        delPath = path
        delName = name
        delIsDir = Boolean(isDir)
        delIsOtherMod = Boolean(isOtherMod)
        activeDialog = "delete"
        visible = true
    }

    function openUsbPicker(list) {
        usbList = list || []
        activeDialog = "usb"
        visible = true
    }

    function openAbout() {
        activeDialog = "about"
        visible = true
    }

    function openReadme() {
        var eff = i18n ? i18n.effectiveLang : "en"
        var candidates = []
        if (eff === "fr") candidates.push(docsDir + "/README_FR.md")
        if (eff === "de") candidates.push(docsDir + "/README_DE.md")
        candidates.push(docsDir + "/README.md")

        var loaded = ""
        for (var i = 0; i < candidates.length; i++) {
            try {
                var x = new XMLHttpRequest()
                x.open("GET", "file://" + candidates[i], false)
                x.send(null)
                if ((x.status === 0 || x.status === 200) && x.responseText) {
                    loaded = String(x.responseText)
                    break
                }
            } catch (e) {}
        }
        readmeText = loaded ? loaded : "SyncFiles v" + modVersion + " by GaRy delaMer\nREADME not found in " + docsDir
        readmeFlick.contentY = 0
        activeDialog = "readme"
    }

    function closeAll() {
        visible = false
        activeDialog = ""
    }

    MouseArea { anchors.fill: parent }

    // --- 1. Modale Suppression ---
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 620)
        height: root.delIsOtherMod ? 290 : 240
        radius: 14
        visible: root.activeDialog === "delete"
        color: colors ? colors.panel : "#111e30"
        border.width: 2
        border.color: colors ? colors.danger : "#e74c3c"

        Column {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 18
            spacing: 10

            Text {
                text: t("dlg_delete_title", "Confirm deletion")
                color: colors ? colors.danger : "#e74c3c"
                font.pixelSize: 20
                font.bold: true
            }

            Text {
                width: parent.width
                text: t("dlg_delete_msg", "Delete this item permanently?")
                color: colors ? colors.text : "#ffffff"
                font.pixelSize: 15
                wrapMode: Text.WordWrap
            }

            Rectangle {
                width: parent.width
                height: 44
                radius: 8
                color: colors ? colors.bg : "#0a1320"
                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.delPath
                    color: colors ? colors.textMuted : "#cbd5e1"
                    font.pixelSize: 13
                    elide: Text.ElideLeft
                }
            }

            Rectangle {
                width: parent.width
                height: 44
                radius: 8
                visible: root.delIsOtherMod
                color: colors ? colors.roBg : "#3b2a10"
                border.width: 1
                border.color: colors ? colors.roBorder : "#f39c12"
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    text: t("dlg_delete_other_mod", "Warning: belongs to another mod/app!")
                    color: colors ? colors.roText : "#fbd38d"
                    font.pixelSize: 13
                    font.bold: true
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 20

            Rectangle {
                width: 170; height: 46; radius: 10
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: t("btn_cancel", "Cancel"); color: colors ? colors.text : "#fff"; font.pixelSize: 16; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.closeAll() }
            }

            Rectangle {
                width: 170; height: 46; radius: 10
                color: colors ? colors.danger : "#e74c3c"
                Text { anchors.centerIn: parent; text: t("btn_yes_delete", "Delete"); color: "#ffffff"; font.pixelSize: 16; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var p = root.delPath
                        root.closeAll()
                        root.confirmDelete(p)
                    }
                }
            }
        }
    }

    // --- 2. Selecteur USB (avec scrollbar si beaucoup de ports) ---
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 520)
        height: Math.min(parent.height - 28, 360)
        radius: 14
        visible: root.activeDialog === "usb"
        color: colors ? colors.panel : "#111e30"
        border.width: 2
        border.color: colors ? colors.accent : "#2e9bff"

        Text {
            id: usbTitle
            anchors.top: parent.top
            anchors.topMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            text: t("dlg_usb_title", "Select USB drive")
            color: colors ? colors.text : "#fff"
            font.pixelSize: 18
            font.bold: true
        }

        ListView {
            id: usbPickerList
            anchors.top: usbTitle.bottom
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: usbCloseBtn.top
            anchors.bottomMargin: 12
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            clip: true
            spacing: 8
            model: root.usbList

            delegate: Rectangle {
                width: usbPickerList.width - 8
                height: 46
                radius: 8
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1
                border.color: modelData.rw ? (colors ? colors.rwBorder : "#2ecc71") : (colors ? colors.roBorder : "#f39c12")

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "USB " + modelData.port.replace("usb", "") + " (" + modelData.path + ")  ·  " + (modelData.rw ? t("label_usb_rw", "RW") : t("label_usb_ro", "RO"))
                    color: colors ? colors.text : "#fff"
                    font.pixelSize: 14
                    font.bold: true
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.fmtKb(modelData.availKb)
                    color: colors ? colors.textMuted : "#cbd5e1"
                    font.pixelSize: 13
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var p = modelData.path
                        root.closeAll()
                        root.selectUsb(p)
                    }
                }
            }
        }

        SyncFilesScrollBar {
            target: usbPickerList
            barColor: colors ? colors.accent : "#2e9bff"
        }

        Rectangle {
            id: usbCloseBtn
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.horizontalCenter: parent.horizontalCenter
            width: 140; height: 40; radius: 8
            color: colors ? colors.panelAlt : "#172840"
            border.width: 1; border.color: colors ? colors.border : "#284463"
            Text { anchors.centerIn: parent; text: t("btn_close", "Close"); color: colors ? colors.text : "#fff"; font.pixelSize: 14; font.bold: true }
            MouseArea { anchors.fill: parent; onClicked: root.closeAll() }
        }
    }

    // --- 3. A propos & Reglages ---
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 720)
        height: Math.min(parent.height - 24, 424)
        radius: 14
        visible: root.activeDialog === "about"
        color: colors ? colors.panel : "#111e30"
        border.width: 2
        border.color: colors ? colors.border : "#284463"

        Column {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 18
            spacing: 12

            Item {
                width: parent.width
                height: 36
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "SyncFiles v" + root.modVersion + "  —  " + t("dlg_about_title", "About & Settings")
                    color: colors ? colors.text : "#ffffff"
                    font.pixelSize: 18
                    font.bold: true
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 86; height: 34; radius: 8
                    color: colors ? colors.panelAlt : "#172840"
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: t("btn_close", "Close"); color: colors ? colors.text : "#fff"; font.pixelSize: 13; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.closeAll() }
                }
            }

            // Langue
            Row {
                spacing: 8
                Text {
                    width: 140
                    anchors.verticalCenter: parent.verticalCenter
                    text: t("dlg_about_lang", "Language")
                    color: colors ? colors.textMuted : "#8ea6c2"
                    font.pixelSize: 15
                    font.bold: true
                }
                Repeater {
                    model: [
                        { id: "auto", label: t("lang_auto", "Auto") },
                        { id: "en", label: "EN" },
                        { id: "fr", label: "FR" },
                        { id: "de", label: "DE" }
                    ]
                    Rectangle {
                        width: 96; height: 38; radius: 8
                        property bool active: i18n && i18n.langMode === modelData.id
                        color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                        border.width: 1; border.color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.border : "#284463")
                        Text { anchors.centerIn: parent; text: modelData.label; color: active ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 14; font.bold: true }
                        MouseArea { anchors.fill: parent; onClicked: root.changeLang(modelData.id) }
                    }
                }
            }

            // Theme
            Row {
                spacing: 8
                Text {
                    width: 140
                    anchors.verticalCenter: parent.verticalCenter
                    text: t("dlg_about_theme", "Theme")
                    color: colors ? colors.textMuted : "#8ea6c2"
                    font.pixelSize: 15
                    font.bold: true
                }
                Repeater {
                    model: [
                        { id: "auto", label: t("theme_auto", "Auto") },
                        { id: "dark", label: t("theme_dark", "Night") },
                        { id: "light", label: t("theme_light", "Day") }
                    ]
                    Rectangle {
                        width: 112; height: 38; radius: 8
                        property bool active: root.themeMode === modelData.id
                        color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                        border.width: 1; border.color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.border : "#284463")
                        Text { anchors.centerIn: parent; text: modelData.label; color: active ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 14; font.bold: true }
                        MouseArea { anchors.fill: parent; onClicked: root.changeTheme(modelData.id) }
                    }
                }
            }

            // Position panneau lateral (Gauche / Droite)
            Row {
                spacing: 8
                Text {
                    width: 140
                    anchors.verticalCenter: parent.verticalCenter
                    text: t("dlg_about_sidebar", "Sidebar")
                    color: colors ? colors.textMuted : "#8ea6c2"
                    font.pixelSize: 15
                    font.bold: true
                }
                Repeater {
                    model: [
                        { id: "left", label: t("side_left", "Left") },
                        { id: "right", label: t("side_right", "Right") }
                    ]
                    Rectangle {
                        width: 132; height: 38; radius: 8
                        property bool active: root.sidebarPos === modelData.id
                        color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                        border.width: 1; border.color: active ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.border : "#284463")
                        Text { anchors.centerIn: parent; text: modelData.label; color: active ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 14; font.bold: true }
                        MouseArea { anchors.fill: parent; onClicked: root.changeSidebarPos(modelData.id) }
                    }
                }
            }

            // Statut Demon + Espace /fs/images
            Rectangle {
                width: parent.width
                height: 82
                radius: 10
                color: colors ? colors.bg : "#0a1320"
                border.width: 1
                border.color: colors ? colors.border : "#284463"

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: aboutScanBtn.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: t("dlg_about_daemon", "Helper") + " : " + (root.daemonAlive ? (t("daemon_active", "Active") + " (PID " + (daemonStatus && daemonStatus.pid ? daemonStatus.pid : "?") + ")") : (t("daemon_offline", "Offline") + (root.daemonErr ? " [" + root.daemonErr + "]" : "")))
                        color: root.daemonAlive ? (colors ? colors.rwText : "#86efac") : (colors ? colors.danger : "#e74c3c")
                        font.pixelSize: 14
                        font.bold: true
                    }
                    Text {
                        text: t("dlg_about_images_free", "Free (/fs/images)") + " : " + (daemonStatus && daemonStatus.storage ? root.fmtKb(daemonStatus.storage.imagesAvailKb) : "—")
                        color: colors ? colors.text : "#eef4fb"
                        font.pixelSize: 14
                    }
                }

                Rectangle {
                    id: aboutScanBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 112; height: 40; radius: 8
                    color: colors ? colors.panelAlt : "#172840"
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: t("btn_refresh", "Scan"); color: colors ? colors.text : "#fff"; font.pixelSize: 14; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.requestScan() }
                }
            }

            // Bouton README + Signature
            Item {
                width: parent.width
                height: 44

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 190; height: 42; radius: 8
                    color: colors ? colors.accent : "#2e9bff"
                    Text { anchors.centerIn: parent; text: t("dlg_about_readme", "Documentation"); color: "#ffffff"; font.pixelSize: 15; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.openReadme() }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "by GaRy delaMer  |  FMods Community"
                    color: colors ? colors.textMuted : "#8ea6c2"
                    font.pixelSize: 13
                }
            }
        }
    }

    // --- 4. Lecteur README integre (avec scrollbar) ---
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 24, 760)
        height: Math.min(parent.height - 24, 440)
        radius: 14
        visible: root.activeDialog === "readme"
        color: colors ? colors.panel : "#111e30"
        border.width: 2
        border.color: colors ? colors.border : "#284463"

        Item {
            id: rmHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: "SyncFiles — " + t("dlg_about_readme", "Documentation")
                color: colors ? colors.text : "#fff"
                font.pixelSize: 16
                font.bold: true
            }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 86; height: 32; radius: 7
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: t("btn_close", "Close"); color: colors ? colors.text : "#fff"; font.pixelSize: 13; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.activeDialog = "about" }
            }
        }

        Flickable {
            id: readmeFlick
            anchors.top: rmHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: rmBody.paintedHeight + 20

            Text {
                id: rmBody
                width: readmeFlick.width - 10
                text: root.readmeText
                color: colors ? colors.text : "#eef4fb"
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
        }

        SyncFilesScrollBar {
            target: readmeFlick
            barColor: colors ? colors.accent : "#2e9bff"
        }
    }
}
