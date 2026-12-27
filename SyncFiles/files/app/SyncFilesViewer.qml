import QtQuick 2.6

Rectangle {
    id: root
    color: colors ? colors.bg : "#0a1320"

    property var colors: null
    property var i18n: null

    signal requestSlice(string path, string mode)
    signal closed()

    property string mode: ""              // "image" ou "text"
    property string filePath: ""
    property string fileName: ""
    property real fileSize: 0
    property var imageList: []
    property int imageIndex: 0

    // Image options
    property bool imgZoomed: false
    property bool imgTooLarge: false
    property bool showInfo: false
    property real maxImageBytes: 10485760 // 10 Mo

    // Text options
    property real maxDirectTextBytes: 131072 // 128 Ko
    property string textContent: ""
    property bool textLoading: false
    property bool textError: false
    property bool textWrap: true
    property int textFontSize: 13
    property bool textIsLarge: false
    property string textSliceMode: "tail"
    property string slicePath: "/fs/tmpfs/syncfiles/slice.txt"

    function t(key, fb) {
        return i18n ? i18n.tr(key, fb) : (fb || key)
    }

    function tf(key, a0) {
        return i18n ? i18n.trf(key, a0) : key
    }

    function fmtSize(bytes) {
        var b = Number(bytes || 0)
        if (b < 1024) return b + " B"
        if (b < 1048576) return (b / 1024).toFixed(1) + " KB"
        return (b / 1048576).toFixed(2) + " MB"
    }

    function openImage(path, name, sizeBytes, list, index) {
        mode = "image"
        filePath = path
        fileName = name
        fileSize = Number(sizeBytes || 0)
        imageList = list || []
        imageIndex = index || 0
        imgZoomed = false
        showInfo = false
        imgTooLarge = (fileSize > maxImageBytes)
        imgFlick.contentX = 0
        imgFlick.contentY = 0
        visible = true
    }

    function stepImage(delta) {
        if (!imageList || imageList.length <= 1) return
        var nextIdx = (imageIndex + delta + imageList.length) % imageList.length
        var it = imageList[nextIdx]
        openImage(it.path, it.name, it.size, imageList, nextIdx)
    }

    function openText(path, name, sizeBytes) {
        mode = "text"
        filePath = path
        fileName = name
        fileSize = Number(sizeBytes || 0)
        textContent = ""
        textError = false
        textIsLarge = (fileSize > maxDirectTextBytes)
        textSliceMode = "tail"
        textFlick.contentX = 0
        textFlick.contentY = 0
        visible = true

        if (textIsLarge) {
            textLoading = true
            requestSlice(path, "tail")
        } else {
            loadTextDirect(path)
        }
    }

    function loadTextDirect(path) {
        textLoading = true
        textError = false
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + path, false)
            x.send(null)
            if (x.status === 0 || x.status === 200) {
                textContent = String(x.responseText || "")
                textLoading = false
            } else {
                textError = true
                textLoading = false
                textContent = t("viewer_error", "Unable to read file.")
            }
        } catch (e) {
            textError = true
            textLoading = false
            textContent = t("viewer_error", "Unable to read file.")
        }
    }

    function loadSlice(path, sliceMode) {
        if (mode !== "text" || filePath !== path) return
        textSliceMode = sliceMode
        textLoading = false
        textError = false
        try {
            var x = new XMLHttpRequest()
            x.open("GET", "file://" + slicePath, false)
            x.send(null)
            if (x.status === 0 || x.status === 200) {
                textContent = String(x.responseText || "")
                textFlick.contentX = 0
                textFlick.contentY = 0
            } else {
                textError = true
                textContent = t("viewer_error", "Unable to read file.")
            }
        } catch (e) {
            textError = true
            textContent = t("viewer_error", "Unable to read file.")
        }
    }

    function showLoadError(msg) {
        textLoading = false
        textError = true
        textContent = msg || t("viewer_error", "Unable to read file.")
    }

    function closeViewer() {
        visible = false
        mode = ""
        textContent = ""
        closed()
    }

    // Bloque les taps vers la liste en dessous
    MouseArea { anchors.fill: parent }

    // --- Barre superieure Visionneuse (46 px) ---
    Rectangle {
        id: topBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 46
        color: colors ? colors.panel : "#111e30"

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: colors ? colors.border : "#284463"
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: topControls.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.fileName
            color: colors ? colors.text : "#ffffff"
            font.pixelSize: 15
            font.bold: true
            elide: Text.ElideMiddle
        }

        Row {
            id: topControls
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Controles Image
            Rectangle {
                width: 62; height: 34; radius: 7
                visible: root.mode === "image" && root.imageList.length > 1
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: "<"; color: colors ? colors.text : "#fff"; font.pixelSize: 16; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.stepImage(-1) }
            }

            Rectangle {
                width: 62; height: 34; radius: 7
                visible: root.mode === "image" && root.imageList.length > 1
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: ">"; color: colors ? colors.text : "#fff"; font.pixelSize: 16; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.stepImage(1) }
            }

            Rectangle {
                width: 74; height: 34; radius: 7
                visible: root.mode === "image" && !root.imgTooLarge
                color: root.imgZoomed ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text {
                    anchors.centerIn: parent
                    text: root.imgZoomed ? "2x" : "1x"
                    color: root.imgZoomed ? "#ffffff" : (colors ? colors.text : "#fff")
                    font.pixelSize: 13; font.bold: true
                }
                MouseArea { anchors.fill: parent; onClicked: root.imgZoomed = !root.imgZoomed }
            }

            Rectangle {
                width: 62; height: 34; radius: 7
                visible: root.mode === "image"
                color: root.showInfo ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text {
                    anchors.centerIn: parent
                    text: t("btn_info", "Info")
                    color: root.showInfo ? "#ffffff" : (colors ? colors.text : "#fff")
                    font.pixelSize: 13; font.bold: true
                }
                MouseArea { anchors.fill: parent; onClicked: root.showInfo = !root.showInfo }
            }

            // Controles Texte
            Rectangle {
                width: 66; height: 34; radius: 7
                visible: root.mode === "text" && root.textIsLarge
                color: root.textSliceMode === "head" ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: t("btn_head", "Start"); color: root.textSliceMode === "head" ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.textLoading = true
                        root.requestSlice(root.filePath, "head")
                    }
                }
            }

            Rectangle {
                width: 62; height: 34; radius: 7
                visible: root.mode === "text" && root.textIsLarge
                color: root.textSliceMode === "tail" ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: t("btn_tail", "End"); color: root.textSliceMode === "tail" ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.textLoading = true
                        root.requestSlice(root.filePath, "tail")
                    }
                }
            }

            Rectangle {
                width: 62; height: 34; radius: 7
                visible: root.mode === "text"
                color: root.textWrap ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: t("btn_wrap", "Wrap"); color: root.textWrap ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 12; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.textWrap = !root.textWrap }
            }

            Rectangle {
                width: 42; height: 34; radius: 7
                visible: root.mode === "text"
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: "A-"; color: colors ? colors.text : "#fff"; font.pixelSize: 13; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: if (root.textFontSize > 10) root.textFontSize -= 2 }
            }

            Rectangle {
                width: 42; height: 34; radius: 7
                visible: root.mode === "text"
                color: colors ? colors.panelAlt : "#172840"
                border.width: 1; border.color: colors ? colors.border : "#284463"
                Text { anchors.centerIn: parent; text: "A+"; color: colors ? colors.text : "#fff"; font.pixelSize: 13; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: if (root.textFontSize < 22) root.textFontSize += 2 }
            }

            // Bouton Fermer
            Rectangle {
                width: 78; height: 34; radius: 7
                color: colors ? colors.danger : "#e74c3c"
                Text { anchors.centerIn: parent; text: t("btn_close", "Close"); color: "#ffffff"; font.pixelSize: 13; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: root.closeViewer() }
            }
        }
    }

    // --- Zone Image ---
    Flickable {
        id: imgFlick
        anchors.top: topBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.mode === "image"
        clip: true
        contentWidth: root.imgZoomed ? width * 2 : width
        contentHeight: root.imgZoomed ? height * 2 : height
        boundsBehavior: Flickable.StopAtBounds

        Image {
            id: imgView
            width: imgFlick.contentWidth
            height: imgFlick.contentHeight
            source: (root.mode === "image" && !root.imgTooLarge) ? ("file://" + root.filePath) : ""
            asynchronous: true
            cache: false
            smooth: true
            fillMode: Image.PreserveAspectFit
            sourceSize.width: root.imgZoomed ? 1600 : 800
            sourceSize.height: root.imgZoomed ? 960 : 480
        }

        Text {
            anchors.centerIn: parent
            text: t("viewer_too_large_img", "Image too large (> 10 MB).")
            color: colors ? colors.roText : "#fbd38d"
            font.pixelSize: 16
            font.bold: true
            visible: root.imgTooLarge
            horizontalAlignment: Text.AlignHCenter
            width: imgFlick.width - 40
            wrapMode: Text.WordWrap
        }

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            width: infoCol.implicitWidth + 24
            height: infoCol.implicitHeight + 16
            radius: 10
            color: colors ? colors.overlay : "#dd0a1320"
            border.width: 1
            border.color: colors ? colors.border : "#284463"
            visible: root.showInfo

            Column {
                id: infoCol
                anchors.centerIn: parent
                spacing: 3
                Text { text: root.filePath; color: "#ffffff"; font.pixelSize: 12; width: 520; elide: Text.ElideLeft }
                Text {
                    text: fmtSize(root.fileSize) + "  |  " + (root.imageList.length > 0 ? ((root.imageIndex + 1) + "/" + root.imageList.length) : "1/1")
                    color: "#cbd5e1"
                    font.pixelSize: 12
                }
            }
        }
    }

    // --- Bandeau info gros fichier texte ---
    Rectangle {
        id: largeBanner
        anchors.top: topBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 28
        visible: root.mode === "text" && root.textIsLarge
        color: colors ? colors.roBg : "#3b2a10"
        Text {
            anchors.centerIn: parent
            text: tf("viewer_large_text", fmtSize(root.fileSize))
            color: colors ? colors.roText : "#fbd38d"
            font.pixelSize: 12
            font.bold: true
        }
    }

    // --- Zone Texte ---
    Flickable {
        id: textFlick
        anchors.top: largeBanner.visible ? largeBanner.bottom : topBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.mode === "text"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: root.textWrap ? width : Math.max(width, textBody.paintedWidth + 24)
        contentHeight: Math.max(height, textBody.paintedHeight + 24)

        Text {
            id: textBody
            x: 10
            y: 8
            width: root.textWrap ? (textFlick.width - 20) : undefined
            text: root.textLoading ? t("viewer_loading", "Loading...") : root.textContent
            color: root.textError ? (colors ? colors.danger : "#e74c3c") : (colors ? colors.text : "#eef4fb")
            font.family: "monospace"
            font.pixelSize: root.textFontSize
            textFormat: Text.PlainText
            wrapMode: root.textWrap ? Text.WrapAnywhere : Text.NoWrap
        }
    }
}
