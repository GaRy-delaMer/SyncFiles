import QtQuick 2.6

Rectangle {
    id: root
    color: colors ? colors.overlay : "#dd060c14"

    property var colors: null
    property var i18n: null

    signal accepted(string text, string mode, string targetPath)
    signal cancelled()

    property string titleText: ""
    property string inputText: ""
    property string opMode: ""
    property string targetPath: ""
    property bool isAzerty: true
    property bool isUpper: false
    property bool isInvalid: false

    property var rowsAzerty: [
        ["1","2","3","4","5","6","7","8","9","0","-","_"],
        ["a","z","e","r","t","y","u","i","o","p"],
        ["q","s","d","f","g","h","j","k","l","m"],
        ["w","x","c","v","b","n",".","(",")"]
    ]
    property var rowsQwerty: [
        ["1","2","3","4","5","6","7","8","9","0","-","_"],
        ["q","w","e","r","t","y","u","i","o","p"],
        ["a","s","d","f","g","h","j","k","l"],
        ["z","x","c","v","b","n","m",".","(",")"]
    ]

    function t(key, fb) {
        return i18n ? i18n.tr(key, fb) : (fb || key)
    }

    function open(title, initialText, mode, path) {
        titleText = title || ""
        inputText = String(initialText || "")
        opMode = mode || ""
        targetPath = path || ""
        isUpper = false
        validate()
        visible = true
    }

    function validate() {
        var s = inputText
        if (s.length === 0 || s === "." || s === "..") {
            isInvalid = true
            return
        }
        isInvalid = /[\/\\:\*\?"<>\|]/.test(s)
    }

    function appendChar(ch) {
        if (/[\/\\:\*\?"<>\|]/.test(ch)) return
        if (inputText.length >= 120) return
        inputText = inputText + (isUpper ? ch.toUpperCase() : ch)
        validate()
    }

    function backspace() {
        if (inputText.length > 0) {
            inputText = inputText.substring(0, inputText.length - 1)
            validate()
        }
    }

    MouseArea { anchors.fill: parent }

    Rectangle {
        anchors.centerIn: parent
        width: 780
        height: 392
        radius: 14
        color: colors ? colors.panel : "#111e30"
        border.width: 2
        border.color: colors ? colors.border : "#284463"

        // --- Header ---
        Item {
            id: kbHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: root.titleText
                color: colors ? colors.text : "#ffffff"
                font.pixelSize: 16
                font.bold: true
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: 86; height: 32; radius: 7
                    color: colors ? colors.panelAlt : "#172840"
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: root.isAzerty ? "AZERTY" : "QWERTY"; color: colors ? colors.text : "#fff"; font.pixelSize: 12; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.isAzerty = !root.isAzerty }
                }

                Rectangle {
                    width: 90; height: 32; radius: 7
                    color: colors ? colors.panelAlt : "#172840"
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: t("btn_cancel", "Cancel"); color: colors ? colors.text : "#fff"; font.pixelSize: 13; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.visible = false
                            root.cancelled()
                        }
                    }
                }

                Rectangle {
                    width: 84; height: 32; radius: 7
                    color: root.isInvalid ? (colors ? colors.panelAlt : "#172840") : (colors ? colors.accent : "#2e9bff")
                    opacity: root.isInvalid ? 0.45 : 1.0
                    Text { anchors.centerIn: parent; text: t("btn_ok", "OK"); color: root.isInvalid ? (colors ? colors.textMuted : "#8ea6c2") : "#ffffff"; font.pixelSize: 14; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.isInvalid
                        onClicked: {
                            root.visible = false
                            root.accepted(root.inputText, root.opMode, root.targetPath)
                        }
                    }
                }
            }
        }

        // --- Champ saisie ---
        Rectangle {
            id: inputBox
            anchors.top: kbHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 46
            radius: 8
            color: colors ? colors.bg : "#0a1320"
            border.width: 2
            border.color: root.isInvalid ? (colors ? colors.danger : "#e74c3c") : (colors ? colors.accent : "#2e9bff")

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.inputText + "|"
                color: colors ? colors.text : "#ffffff"
                font.pixelSize: 18
                font.family: "monospace"
                elide: Text.ElideLeft
            }
        }

        // --- Touches ---
        Column {
            anchors.top: inputBox.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 6

            Repeater {
                model: root.isAzerty ? root.rowsAzerty : root.rowsQwerty
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 5
                    Repeater {
                        model: modelData
                        Rectangle {
                            width: 58
                            height: 50
                            radius: 7
                            color: keyMa.pressed ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                            border.width: 1
                            border.color: colors ? colors.border : "#284463"
                            Text {
                                anchors.centerIn: parent
                                text: root.isUpper ? String(modelData).toUpperCase() : String(modelData)
                                color: keyMa.pressed ? "#ffffff" : (colors ? colors.text : "#eef4fb")
                                font.pixelSize: 19
                                font.bold: true
                            }
                            MouseArea {
                                id: keyMa
                                anchors.fill: parent
                                onClicked: root.appendChar(String(modelData))
                            }
                        }
                    }
                }
            }

            // Ligne basse
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Rectangle {
                    width: 104; height: 50; radius: 7
                    color: root.isUpper ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: "SHIFT"; color: root.isUpper ? "#ffffff" : (colors ? colors.text : "#fff"); font.pixelSize: 14; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.isUpper = !root.isUpper }
                }

                Rectangle {
                    width: 280; height: 50; radius: 7
                    color: spMa.pressed ? (colors ? colors.accent : "#2e9bff") : (colors ? colors.panelAlt : "#172840")
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: t("kb_space", "SPACE"); color: colors ? colors.text : "#fff"; font.pixelSize: 14; font.bold: true }
                    MouseArea { id: spMa; anchors.fill: parent; onClicked: root.appendChar(" ") }
                }

                Rectangle {
                    width: 104; height: 50; radius: 7
                    color: colors ? colors.panelAlt : "#172840"
                    border.width: 1; border.color: colors ? colors.border : "#284463"
                    Text { anchors.centerIn: parent; text: t("kb_del", "DEL"); color: colors ? colors.text : "#fff"; font.pixelSize: 14; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.backspace() }
                }

                Rectangle {
                    width: 96; height: 50; radius: 7
                    color: colors ? colors.dangerBg : "#4a1b1b"
                    border.width: 1; border.color: colors ? colors.danger : "#e74c3c"
                    Text { anchors.centerIn: parent; text: t("kb_clr", "CLR"); color: colors ? colors.text : "#fff"; font.pixelSize: 14; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.inputText = ""
                            root.validate()
                        }
                    }
                }
            }
        }
    }
}
