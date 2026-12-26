import QtQuick 2.6

Item {
    id: dialogs

    property var appRoot: null
    property var i18n: null

    property string readmeText: ""

    function loadReadme() {
        if (!i18n) return
        var base = i18n.dataDir + "/docs"
        var txt = ""
        if (i18n.activeLang === "fr") {
            txt = i18n.readTextFile(base + "/README_FR.md")
        } else if (i18n.activeLang === "de") {
            txt = i18n.readTextFile(base + "/README_DE.md")
        }
        if (!txt || txt.length === 0) {
            txt = i18n.readTextFile(base + "/README.md")
        }
        readmeText = txt || "SyncFiles v" + (appRoot ? appRoot.modVersion : "1.0") + "\nby GaRy delaMer"
    }

    Connections {
        target: appRoot
        onAboutOpenChanged: {
            if (appRoot.aboutOpen) dialogs.loadReadme()
        }
    }

    // ==========================================================================
    // 1. MODALE SELECTEUR MULTI-USB
    // ==========================================================================
    Rectangle {
        anchors.fill: parent
        color: "#AA040912"
        visible: appRoot ? appRoot.usbPopupOpen : false

        MouseArea { anchors.fill: parent }

        Rectangle {
            anchors.centerIn: parent
            width: 500
            height: 310
            radius: 10
            color: appRoot.cBg
            border.color: appRoot.cAccent
            border.width: 2

            Text {
                anchors.top: parent.top
                anchors.topMargin: 14
                anchors.horizontalCenter: parent.horizontalCenter
                text: i18n.t("usb_select_title")
                color: appRoot.cText
                font.pixelSize: 18
                font.bold: true
            }

            Column {
                anchors.top: parent.top
                anchors.topMargin: 54
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 18
                spacing: 8

                Repeater {
                    model: appRoot ? appRoot.usbList : []
                    Rectangle {
                        width: parent.width
                        height: 46
                        radius: 6
                        visible: modelData.mounted
                        color: usbRowArea.pressed ? appRoot.cSelected : appRoot.cBar
                        border.color: appRoot.cBorder
                        border.width: 1

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            Image { source: "assets/usb.png"; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: modelData.path
                                color: appRoot.cText
                                font.pixelSize: 16
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: appRoot.formatKb(modelData.availKb) + " " + i18n.t("usb_free") + "  ·  " + (modelData.rw ? "RW" : i18n.t("usb_ro"))
                            color: modelData.rw ? appRoot.cRwText : appRoot.cRoText
                            font.pixelSize: 14
                            font.bold: true
                        }

                        MouseArea {
                            id: usbRowArea
                            anchors.fill: parent
                            onClicked: {
                                appRoot.usbPopupOpen = false
                                appRoot.navigateTo(modelData.path)
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                anchors.horizontalCenter: parent.horizontalCenter
                width: 140; height: 38; radius: 6
                color: appRoot.cRowB
                border.color: appRoot.cBorder; border.width: 1
                Text { anchors.centerIn: parent; text: i18n.t("btn_close"); color: appRoot.cText; font.pixelSize: 15; font.bold: true }
                MouseArea { anchors.fill: parent; onClicked: appRoot.usbPopupOpen = false }
            }
        }
    }

    // ==========================================================================
    // 2. MODALE CONFIRMATION DE SUPPRESSION
    // ==========================================================================
    Rectangle {
        anchors.fill: parent
        color: "#AA040912"
        visible: appRoot ? appRoot.deleteConfirmOpen : false

        MouseArea { anchors.fill: parent }

        Rectangle {
            anchors.centerIn: parent
            width: 580
            height: 290
            radius: 10
            color: appRoot.cBg
            border.color: appRoot.cDanger
            border.width: 2

            property bool warnOtherMod: appRoot ? appRoot.isOtherModFolder(appRoot.selectedPath, appRoot.selectedIsDir) : false

            Text {
                anchors.top: parent.top
                anchors.topMargin: 16
                anchors.horizontalCenter: parent.horizontalCenter
                text: i18n.t("confirm_delete_title")
                color: appRoot.cDanger
                font.pixelSize: 20
                font.bold: true
            }

            Text {
                anchors.top: parent.top
                anchors.topMargin: 56
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 24
                horizontalAlignment: Text.AlignHCenter
                text: i18n.t("confirm_delete_body")
                color: appRoot.cText
                font.pixelSize: 16
            }

            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 94
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 24
                height: 48
                radius: 6
                color: appRoot.cBar
                border.color: appRoot.cBorder

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: appRoot ? appRoot.selectedPath : ""
                    color: appRoot.cText
                    font.pixelSize: 15
                    font.bold: true
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 154
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 24
                height: 44
                radius: 6
                visible: parent.warnOtherMod
                color: appRoot.cRoBg
                border.color: appRoot.cRoText

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    text: i18n.t("confirm_other_mod")
                    color: appRoot.cRoText
                    font.pixelSize: 14
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 28

                Rectangle {
                    width: 170; height: 46; radius: 8
                    color: cancelDel.pressed ? appRoot.cSelected : appRoot.cRowB
                    border.color: appRoot.cBorder; border.width: 1
                    Text { anchors.centerIn: parent; text: i18n.t("act_cancel"); color: appRoot.cText; font.pixelSize: 16; font.bold: true }
                    MouseArea {
                        id: cancelDel
                        anchors.fill: parent
                        onClicked: appRoot.deleteConfirmOpen = false
                    }
                }

                Rectangle {
                    width: 170; height: 46; radius: 8
                    color: appRoot.cDanger
                    Text { anchors.centerIn: parent; text: i18n.t("btn_confirm_delete"); color: "#FFFFFF"; font.pixelSize: 16; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            appRoot.deleteConfirmOpen = false
                            appRoot.sendDaemonCmd("DELETE", appRoot.selectedPath, "")
                        }
                    }
                }
            }
        }
    }

    // ==========================================================================
    // 3. MODALE A PROPOS / PARAMETRES / README
    // ==========================================================================
    Rectangle {
        anchors.fill: parent
        color: appRoot ? appRoot.cBg : "#08111E"
        visible: appRoot ? appRoot.aboutOpen : false

        MouseArea { anchors.fill: parent }

        // Colonne gauche : Langue, Theme, Statut demon
        Rectangle {
            id: leftPane
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.margins: 10
            width: 318
            radius: 8
            color: appRoot.cBar
            border.color: appRoot.cBorder

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                Text {
                    text: i18n.t("about_title") + "  v" + appRoot.modVersion
                    color: appRoot.cAccent
                    font.pixelSize: 18
                    font.bold: true
                }
                Text {
                    text: "by GaRy delaMer"
                    color: appRoot.cMuted
                    font.pixelSize: 13
                }

                // Langue
                Text { text: i18n.t("about_lang"); color: appRoot.cText; font.pixelSize: 14; font.bold: true }
                Row {
                    spacing: 6
                    Repeater {
                        model: [
                            { code: "auto", label: i18n.t("opt_auto") },
                            { code: "en",   label: "EN" },
                            { code: "fr",   label: "FR" },
                            { code: "de",   label: "DE" }
                        ]
                        Rectangle {
                            width: 68; height: 34; radius: 6
                            property bool active: i18n.langMode === modelData.code
                            color: active ? appRoot.cAccent : appRoot.cRowB
                            border.color: active ? appRoot.cAccent : appRoot.cBorder
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: parent.active ? "#FFFFFF" : appRoot.cText
                                font.pixelSize: 13; font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    i18n.setLangMode(modelData.code)
                                    dialogs.loadReadme()
                                }
                            }
                        }
                    }
                }

                // Theme
                Text { text: i18n.t("about_theme"); color: appRoot.cText; font.pixelSize: 14; font.bold: true }
                Row {
                    spacing: 6
                    Repeater {
                        model: [
                            { code: "auto",  label: i18n.t("opt_auto") },
                            { code: "day",   label: i18n.t("opt_day") },
                            { code: "night", label: i18n.t("opt_night") }
                        ]
                        Rectangle {
                            width: 92; height: 34; radius: 6
                            property bool active: i18n.themeMode === modelData.code
                            color: active ? appRoot.cAccent : appRoot.cRowB
                            border.color: active ? appRoot.cAccent : appRoot.cBorder
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: parent.active ? "#FFFFFF" : appRoot.cText
                                font.pixelSize: 13; font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: i18n.setThemeMode(modelData.code)
                            }
                        }
                    }
                }

                // Infos demon & partition /fs/images
                Rectangle {
                    width: parent.width
                    height: 66
                    radius: 6
                    color: appRoot.cRowB
                    border.color: appRoot.cBorder

                    Column {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4
                        Text {
                            text: i18n.t("about_daemon") + ": " + (appRoot.daemonOnline ? (i18n.t("status_active") + " (PID " + appRoot.daemonPid + ")") : i18n.t("status_inactive"))
                            color: appRoot.daemonOnline ? appRoot.cRwText : appRoot.cDanger
                            font.pixelSize: 13; font.bold: true
                        }
                        Text {
                            text: i18n.t("about_images_free") + ": " + appRoot.formatKb(appRoot.imagesAvailKb)
                            color: appRoot.cText
                            font.pixelSize: 13
                        }
                    }
                }

                Item { width: 1; height: 6 }

                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 6
                    color: appRoot.cAccent
                    Text { anchors.centerIn: parent; text: i18n.t("btn_close"); color: "#FFFFFF"; font.pixelSize: 15; font.bold: true }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: appRoot.aboutOpen = false
                    }
                }
            }
        }

        // Colonne droite : Lecteur README multilingue
        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: leftPane.right
            anchors.right: parent.right
            anchors.margins: 10
            radius: 8
            color: appRoot.cBar
            border.color: appRoot.cBorder

            Text {
                id: docTitle
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: 12
                text: i18n.t("about_readme")
                color: appRoot.cAccent
                font.pixelSize: 16
                font.bold: true
            }

            Flickable {
                id: readmeFlick
                anchors.top: docTitle.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: readmeBody.paintedHeight + 12

                Text {
                    id: readmeBody
                    width: readmeFlick.width - 10
                    text: dialogs.readmeText
                    textFormat: Text.PlainText
                    color: appRoot.cText
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 4
                width: 4; radius: 2
                color: appRoot.cAccent
                visible: readmeFlick.contentHeight > readmeFlick.height
                y: readmeFlick.y + readmeFlick.visibleArea.yPosition * readmeFlick.height
                height: Math.max(24, readmeFlick.height * readmeFlick.visibleArea.heightRatio)
            }
        }
    }
}
