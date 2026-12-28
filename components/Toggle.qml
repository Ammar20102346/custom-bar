import QtQuick
import qs.services

// Animated switch used for Wi-Fi / Bluetooth power.
Item {
    id: root

    property bool checked: false
    property bool switchEnabled: true
    property color activeColor: Colors.accent

    signal toggled(bool value)

    implicitWidth: 44
    implicitHeight: 24

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: root.checked
            ? (root.switchEnabled ? root.activeColor : Colors.withAlpha(Colors.muted, 0.5))
            : Colors.withAlpha(Colors.foreground, hover.hovered && root.switchEnabled ? 0.22 : 0.15)
        border.width: root.checked ? 0 : 1
        border.color: Colors.withAlpha(Colors.foreground, 0.12)
        opacity: root.switchEnabled ? 1.0 : 0.6

        Behavior on color { ColorAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: knob
        width: 18
        height: 18
        radius: 9
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Colors.accentForeground : Colors.foreground
        scale: mouse.pressed ? 0.92 : 1.0

        Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.max(80, Config.animMs * 0.85); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Config.animMs } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
    }

    HoverHandler { id: hover; enabled: root.switchEnabled }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.switchEnabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
