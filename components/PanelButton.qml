import QtQuick
import QtQuick.Layouts
import qs.services

// Small pill button for panel actions (Connect, Scan, Cancel, …).
Rectangle {
    id: root

    property string label: ""
    property string icon: ""
    property string tone: "default" // default | accent | danger | ghost
    property bool small: false
    property bool large: false
    property bool busy: false
    property bool buttonEnabled: true
    property bool hovered: mouse.containsMouse

    signal clicked()

    readonly property bool isAccent: root.tone === "accent"
    readonly property bool isDanger: root.tone === "danger"
    readonly property bool isGhost: root.tone === "ghost"
    readonly property color fg: !buttonEnabled ? Colors.muted
        : isAccent ? Colors.accentForeground
        : isDanger ? Colors.error
        : isGhost ? Colors.accent
        : Colors.foreground

    implicitWidth: row.implicitWidth + (small ? 18 : (large ? 30 : 24))
    implicitHeight: small ? 26 : (large ? 40 : 32)
    radius: small ? 8 : (large ? 12 : 10)
    opacity: buttonEnabled ? 1.0 : 0.55

    color: isAccent
        ? (hovered && buttonEnabled ? Colors.mix(Colors.accent, Colors.foreground, 0.12) : Colors.accent)
        : isDanger
            ? Colors.withAlpha(Colors.error, hovered && buttonEnabled ? 0.24 : 0.14)
            : isGhost
                ? Colors.withAlpha(Colors.accent, hovered && buttonEnabled ? 0.16 : 0.0)
                : Colors.withAlpha(Colors.foreground, hovered && buttonEnabled ? 0.14 : 0.07)
    border.width: (isDanger || isAccent) ? 1 : 0
    border.color: isDanger ? Colors.withAlpha(Colors.error, 0.35) : "transparent"
    scale: mouse.pressed ? 0.96 : 1.0

    Behavior on color { ColorAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Spinner {
            visible: root.busy
            size: root.small ? 11 : (root.large ? 15 : 13)
            tone: root.fg
        }
        Icon {
            visible: !root.busy && root.icon !== ""
            text: root.icon
            tone: root.fg
            size: root.small ? 12 : (root.large ? 16 : 14)
        }
        StyledText {
            visible: root.label !== ""
            text: root.label
            color: root.fg
            font.pixelSize: root.small ? 11 : (root.large ? 13.5 : 12)
            font.weight: Font.DemiBold
            elide: Text.ElideNone
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.buttonEnabled && !root.busy
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
