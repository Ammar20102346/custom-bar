import QtQuick
import qs.services

// Compact scrollable list container. Put rows directly inside.
Flickable {
    id: root

    property real maxHeight: 280
    property real spacing: 4
    default property alias content: col.data

    readonly property real contentH: col.implicitHeight
    readonly property bool scrollable: contentH > maxHeight + 0.5

    implicitHeight: Math.min(maxHeight, contentH)
    contentWidth: width
    contentHeight: contentH
    clip: true
    interactive: scrollable
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: col
        width: root.width - (root.scrollable ? 9 : 0)
        spacing: root.spacing
    }

    Rectangle {
        visible: root.scrollable
        width: 3
        radius: 1.5
        color: Colors.foreground
        opacity: 0.28
        x: root.width - 5
        height: Math.max(24, root.height * root.height / Math.max(1, root.contentH))
        y: Math.max(0, Math.min(root.height - height, (root.contentY / Math.max(1, root.contentH - root.height)) * (root.height - height)))
    }
}
