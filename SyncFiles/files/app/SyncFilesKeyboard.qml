import QtQuick 2.6

Rectangle {
    id: kb
    color: "#CC040912"

    property var appRoot: null
    property var i18n: null

    property string inputText: ""
    property bool upperCase: false
    property bool azerty: true

    signal accepted(string textValue)
    signal cancelled()

    MouseArea {
        anchors.fill: parent
    }

    onVisibleChanged: {
        if (visible) {
            inputText = appRoot ? appRoot.kbInitialText : ""
            upperCase = false
            azerty = (i18n && i18n.activeLang === "fr")
        }
    }

    function addChar(ch) {
        if (inputText.length >= 64) return
        // Filtre strict anti-caracteres interdits
        if (ch === "/" || ch === "\\" || ch === ":" || ch === "*" ||
            ch === "?" || ch === "\"" || ch === "<" || ch === ">" || ch === "|") {
            return
        }
        inputText = inputText + (upperCase ? ch.toUpperCase() : ch)
    }

    function backspace() {
        if (inputText.length > 0) {
            inputText = inputText.substring(0, inputText.length - 1)
        }
    }

    function currentRows() {
        var r0 = ["1","2","3","4","5","6","7","8","9","0","-","_"]
        var r1 = kb.azerty ? ["a","z","e","r","t","y","u","i","o","p"] : ["q","w","e","r","t","y","u","i","o","p"]
        var r2 = kb.azerty ? ["q","s","d","f","g","h","j","k","l","m"] : ["a","s","d","f","g","h","j","k","l","."]
        var r3 = kb.azerty ? ["w","x","c","v","b","n","."] : ["z","x","c","v","b","n","m"]
        return [r0, r1, r2, r3]
    }

    Rectangle {
        anchors.centerIn: parent
        width: 776
        height: 386
        radius: 10
        color: appRoot ? appRoot.cBg : "#08111E"
        border.color: appRoot ? appRoot.cAccent : "#2E9BFF"
        border.width: 2

        Column {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 7

            // Ligne saisie + titre
            Row {
                width: parent.width
                height: 46
                spacing: 8

                Text {
                    width: 148
                    height: 46
                    verticalAlignment: Text.AlignVCenter
                    text: (appRoot && appRoot.kbMode === "RENAME") ? i18n.t("kb_rename") : i18n.t("kb_new_folder")
                    color: appRoot ? appRoot.cText : "#F0F6FC"
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    width: parent.width - 332
                    height: 44
                    radius: 6
                    color: appRoot ? appRoot.cBar : "#101E30"
                    border.color: appRoot ? appRoot.cAccent : "#2E9BFF"
                    border.width: 1
                    clip: true

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: kb.inputText + "|"
                        color: appRoot ? appRoot.cText : "#F0F6FC"
                        font.pixelSize: 18
                        font.bold: true
                        elide: Text.ElideLeft
                    }
                }

                Rectangle {
                    width: 82; height: 44; radius: 6
                    color: bsArea.pressed ? appRoot.cSelected : appRoot.cRowB
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: "<-"; color: appRoot.cText; font.pixelSize: 18; font.bold: true }
                    MouseArea { id: bsArea; anchors.fill: parent; onClicked: kb.backspace() }
                }

                Rectangle {
                    width: 78; height: 44; radius: 6
                    color: clrArea.pressed ? appRoot.cSelected : appRoot.cRowB
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: "CLR"; color: appRoot.cText; font.pixelSize: 14; font.bold: true }
                    MouseArea { id: clrArea; anchors.fill: parent; onClicked: kb.inputText = "" }
                }
            }

            // 4 rangees de touches
            Repeater {
                model: kb.currentRows()
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Repeater {
                        model: modelData
                        Rectangle {
                            width: 56
                            height: 48
                            radius: 6
                            color: keyArea.pressed ? appRoot.cAccent : appRoot.cBar
                            border.color: appRoot.cBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: kb.upperCase ? modelData.toUpperCase() : modelData
                                color: keyArea.pressed ? "#FFFFFF" : appRoot.cText
                                font.pixelSize: 19
                                font.bold: true
                            }

                            MouseArea {
                                id: keyArea
                                anchors.fill: parent
                                onClicked: kb.addChar(modelData)
                            }
                        }
                    }
                }
            }

            // Rangee inferieure : Shift, Layout, Espace, Annuler, OK
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                height: 48

                Rectangle {
                    width: 96; height: 46; radius: 6
                    color: kb.upperCase ? appRoot.cAccent : appRoot.cBar
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: "MAJ"; color: kb.upperCase ? "#FFFFFF" : appRoot.cText; font.pixelSize: 15; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: kb.upperCase = !kb.upperCase }
                }

                Rectangle {
                    width: 108; height: 46; radius: 6
                    color: appRoot.cBar
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: kb.azerty ? "AZERTY" : "QWERTY"; color: appRoot.cText; font.pixelSize: 14; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: kb.azerty = !kb.azerty }
                }

                Rectangle {
                    width: 220; height: 46; radius: 6
                    color: spArea.pressed ? appRoot.cAccent : appRoot.cBar
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: "SPACE"; color: spArea.pressed ? "#FFFFFF" : appRoot.cMuted; font.pixelSize: 14; font.bold: true }
                    MouseArea { id: spArea; anchors.fill: parent; onClicked: kb.addChar(" ") }
                }

                Rectangle {
                    width: 140; height: 46; radius: 6
                    color: canArea.pressed ? appRoot.cSelected : appRoot.cRowB
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: i18n.t("act_cancel"); color: appRoot.cText; font.pixelSize: 15; font.bold: true }
                    MouseArea { id: canArea; anchors.fill: parent; onClicked: kb.cancelled() }
                }

                Rectangle {
                    width: 150; height: 46; radius: 6
                    property string trimmed: kb.inputText.replace(/^\s+|\s+$/g, "")
                    property bool valid: trimmed.length > 0 && trimmed !== "." && trimmed !== ".."
                    opacity: valid ? 1.0 : 0.45
                    color: valid ? appRoot.cRwText : appRoot.cRowB
                    Text { anchors.centerIn: parent; text: i18n.t("kb_ok"); color: "#FFFFFF"; font.pixelSize: 16; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        enabled: parent.valid
                        onClicked: kb.accepted(parent.trimmed)
                    }
                }
            }
        }
    }
}
