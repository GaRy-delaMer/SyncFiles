import QtQuick 2.6

Item {
    id: root

    property var target: null
    property bool horizontal: false
    property color barColor: "#2e9bff"
    property color trackColor: "#228ea6c2"

    readonly property bool needed: target !== null && (horizontal
        ? (target.contentWidth > target.width + 1)
        : (target.contentHeight > target.height + 1))

    visible: needed
    z: 10

    anchors.top: horizontal ? undefined : (target ? target.top : undefined)
    anchors.bottom: target ? target.bottom : undefined
    anchors.left: horizontal ? (target ? target.left : undefined) : undefined
    anchors.right: target ? target.right : undefined
    anchors.margins: 2

    width: horizontal ? undefined : 6
    height: horizontal ? 6 : undefined

    Rectangle {
        anchors.fill: parent
        radius: 3
        color: root.trackColor
    }

    Rectangle {
        radius: 3
        color: root.barColor
        opacity: 0.85

        x: root.horizontal && root.target
            ? Math.max(0, Math.min(root.width - width, root.target.visibleArea.xPosition * root.width))
            : 0
        y: !root.horizontal && root.target
            ? Math.max(0, Math.min(root.height - height, root.target.visibleArea.yPosition * root.height))
            : 0

        width: root.horizontal && root.target
            ? Math.max(24, Math.min(root.width, root.width * root.target.visibleArea.widthRatio))
            : root.width
        height: !root.horizontal && root.target
            ? Math.max(24, Math.min(root.height, root.height * root.target.visibleArea.heightRatio))
            : root.height
    }
}
