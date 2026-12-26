import QtQuick 2.6

Rectangle {
    id: viewer
    visible: mode !== ""
    color: appRoot ? appRoot.cBg : "#08111E"

    property var appRoot: null
    property var i18n: null

    property string mode: ""          // "" | "image" | "text"
    property var imageList: []
    property int imageIndex: 0
    property bool zoom2x: false

    property string textPath: ""
    property string textName: ""
    property int textSize: 0
    property string textContent: ""
    property bool textWrap: true
    property int textPixelSize: 15
    property bool isTruncated: false
    property bool sliceIsTail: true

    property int directReadMaxBytes: 131072

    MouseArea {
        anchors.fill: parent
    }

    function openImage(list, idx) {
        mode = "image"
        imageList = list || []
        imageIndex = Math.max(0, Math.min(idx || 0, imageList.length - 1))
        zoom2x = false
    }

    function currentImgObj() {
        if (imageList && imageIndex >= 0 && imageIndex < imageList.length) {
            return imageList[imageIndex]
        }
        return null
    }

    function openText(filePath, fileName, fileSize) {
        mode = "text"
        textPath = filePath
        textName = fileName
        textSize = fileSize || 0
        textContent = ""
        textFlick.contentY = 0
        textFlick.contentX = 0

        if (textSize > directReadMaxBytes) {
            isTruncated = true
            sliceIsTail = true
            appRoot.sendDaemonCmd("READ_TAIL", filePath, "")
        } else {
            isTruncated = false
            textContent = i18n.readTextFile(filePath)
        }
    }

    function onSliceLoaded(sliceFilePath, isTail) {
        if (mode !== "text") return
        sliceIsTail = isTail
        textContent = i18n.readTextFile(sliceFilePath)
        textFlick.contentY = 0
        textFlick.contentX = 0
    }

    function closeViewer() {
        mode = ""
        imageList = []
        textContent = ""
    }

    // --------------------------------------------------------------------------
    // Barre superieure (44 px)
    // --------------------------------------------------------------------------
    Rectangle {
        id: viewerTop
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 44
        color: appRoot ? appRoot.cBar : "#101E30"
        border.color: appRoot ? appRoot.cBorder : "#1E3A5A"
        border.width: 1

        // Titre fichier
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: viewerControls.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: appRoot ? appRoot.cText : "#F0F6FC"
            font.pixelSize: 15
            font.bold: true
            elide: Text.ElideMiddle
            text: {
                if (viewer.mode === "image") {
                    var obj = viewer.currentImgObj()
                    if (!obj) return ""
                    return obj.name + "  (" + (viewer.imageIndex + 1) + "/" + viewer.imageList.length + " · " + appRoot.formatBytes(obj.size) + ")"
                }
                return viewer.textName + "  (" + appRoot.formatBytes(viewer.textSize) + ")"
            }
        }

        Row {
            id: viewerControls
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Boutons Image
            Rectangle {
                height: 32; width: 72; radius: 6
                visible: viewer.mode === "image" && viewer.imageList.length > 1
                opacity: viewer.imageIndex > 0 ? 1.0 : 0.4
                color: appRoot ? appRoot.cRowB : "#132238"
                border.color: appRoot ? appRoot.cBorder : "#1E3A5A"
                Text { anchors.centerIn: parent; text: "< " + i18n.t("viewer_prev"); color: appRoot.cText; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    enabled: viewer.imageIndex > 0
                    onClicked: {
                        viewer.zoom2x = false
                        viewer.imageIndex = viewer.imageIndex - 1
                    }
                }
            }

            Rectangle {
                height: 32; width: 72; radius: 6
                visible: viewer.mode === "image" && viewer.imageList.length > 1
                opacity: viewer.imageIndex < viewer.imageList.length - 1 ? 1.0 : 0.4
                color: appRoot ? appRoot.cRowB : "#132238"
                border.color: appRoot ? appRoot.cBorder : "#1E3A5A"
                Text { anchors.centerIn: parent; text: i18n.t("viewer_next") + " >"; color: appRoot.cText; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    enabled: viewer.imageIndex < viewer.imageList.length - 1
                    onClicked: {
                        viewer.zoom2x = false
                        viewer.imageIndex = viewer.imageIndex + 1
                    }
                }
            }

            Rectangle {
                height: 32; width: 76; radius: 6
                visible: viewer.mode === "image"
                color: viewer.zoom2x ? appRoot.cAccent : appRoot.cRowB
                border.color: viewer.zoom2x ? appRoot.cAccent : appRoot.cBorder
                Text {
                    anchors.centerIn: parent
                    text: i18n.t("viewer_zoom") + (viewer.zoom2x ? " 2x" : " 1x")
                    color: viewer.zoom2x ? "#FFFFFF" : appRoot.cText
                    font.pixelSize: 13; font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: viewer.zoom2x = !viewer.zoom2x
                }
            }

            // Boutons Texte
            Rectangle {
                height: 32; width: 98; radius: 6
                visible: viewer.mode === "text" && viewer.isTruncated
                color: appRoot ? appRoot.cAccent : "#2E9BFF"
                Text {
                    anchors.centerIn: parent
                    text: viewer.sliceIsTail ? i18n.t("viewer_head") : i18n.t("viewer_tail")
                    color: "#FFFFFF"; font.pixelSize: 13; font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        var cmd = viewer.sliceIsTail ? "READ_HEAD" : "READ_TAIL"
                        appRoot.sendDaemonCmd(cmd, viewer.textPath, "")
                    }
                }
            }

            Rectangle {
                height: 32; width: 72; radius: 6
                visible: viewer.mode === "text"
                color: viewer.textWrap ? appRoot.cAccent : appRoot.cRowB
                border.color: viewer.textWrap ? appRoot.cAccent : appRoot.cBorder
                Text {
                    anchors.centerIn: parent
                    text: i18n.t("viewer_wrap")
                    color: viewer.textWrap ? "#FFFFFF" : appRoot.cText
                    font.pixelSize: 13; font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: viewer.textWrap = !viewer.textWrap
                }
            }

            Rectangle {
                height: 32; width: 40; radius: 6
                visible: viewer.mode === "text"
                color: appRoot ? appRoot.cRowB : "#132238"
                border.color: appRoot ? appRoot.cBorder : "#1E3A5A"
                Text { anchors.centerIn: parent; text: "A-"; color: appRoot.cText; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { if (viewer.textPixelSize > 11) viewer.textPixelSize -= 2 }
                }
            }

            Rectangle {
                height: 32; width: 40; radius: 6
                visible: viewer.mode === "text"
                color: appRoot ? appRoot.cRowB : "#132238"
                border.color: appRoot ? appRoot.cBorder : "#1E3A5A"
                Text { anchors.centerIn: parent; text: "A+"; color: appRoot.cText; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { if (viewer.textPixelSize < 23) viewer.textPixelSize += 2 }
                }
            }

            // Fermer
            Rectangle {
                height: 32; width: 78; radius: 6
                color: appRoot ? appRoot.cDanger : "#D9383A"
                Text { anchors.centerIn: parent; text: i18n.t("btn_close"); color: "#FFFFFF"; font.pixelSize: 13; font.bold: true }
                MouseArea {
                    anchors.fill: parent
                    onClicked: viewer.closeViewer()
                }
            }
        }
    }

    // --------------------------------------------------------------------------
    // Zone Image
    // --------------------------------------------------------------------------
    Flickable {
        id: imgFlick
        anchors.top: viewerTop.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: viewer.mode === "image"
        clip: true
        contentWidth: viewer.zoom2x ? width * 2 : width
        contentHeight: viewer.zoom2x ? height * 2 : height
        boundsBehavior: Flickable.StopAtBounds

        Image {
            id: imgView
            width: imgFlick.contentWidth
            height: imgFlick.contentHeight
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectFit
            sourceSize.width: viewer.zoom2x ? 1600 : 800
            sourceSize.height: viewer.zoom2x ? 960 : 480
            source: {
                if (viewer.mode !== "image") return ""
                var obj = viewer.currentImgObj()
                return obj ? ("file://" + obj.path) : ""
            }
        }

        Text {
            anchors.centerIn: parent
            visible: imgView.status === Image.Loading || imgView.status === Image.Error
            text: imgView.status === Image.Error ? i18n.t("ERR_IO") : "..."
            color: appRoot ? appRoot.cMuted : "#8CA6C4"
            font.pixelSize: 20
            font.bold: true
        }
    }

    // --------------------------------------------------------------------------
    // Zone Texte / Logs
    // --------------------------------------------------------------------------
    Rectangle {
        id: truncBanner
        anchors.top: viewerTop.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: (viewer.mode === "text" && viewer.isTruncated) ? 26 : 0
        visible: height > 0
        color: appRoot ? appRoot.cRoBg : "#3A280A"
        Text {
            anchors.centerIn: parent
            text: i18n.t("viewer_large_note") + " (" + (viewer.sliceIsTail ? i18n.t("viewer_tail") : i18n.t("viewer_head")) + ")"
            color: appRoot ? appRoot.cRoText : "#FFB838"
            font.pixelSize: 13
            font.bold: true
        }
    }

    Flickable {
        id: textFlick
        anchors.top: truncBanner.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 8
        anchors.rightMargin: 16
        visible: viewer.mode === "text"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: viewer.textWrap ? width : Math.max(width, textBody.paintedWidth + 16)
        contentHeight: textBody.paintedHeight + 16

        Text {
            id: textBody
            width: viewer.textWrap ? textFlick.width : undefined
            text: viewer.textContent
            textFormat: Text.PlainText
            color: appRoot ? appRoot.cText : "#F0F6FC"
            font.family: "monospace"
            font.pixelSize: viewer.textPixelSize
            wrapMode: viewer.textWrap ? Text.WordWrap : Text.NoWrap
        }
    }

    // Barre de defilement visuelle droite
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 4
        width: 5
        radius: 2
        color: appRoot ? appRoot.cAccent : "#2E9BFF"
        visible: viewer.mode === "text" && textFlick.contentHeight > textFlick.height
        y: textFlick.y + textFlick.visibleArea.yPosition * textFlick.height
        height: Math.max(24, textFlick.height * textFlick.visibleArea.heightRatio)
    }
}
