import QtQuick
import qs.components
import qs.services

// Bar icon button: custom vector icon tinted with a palette colour, tinted
// hover/active background, optional status dot and connecting pulse.
BarButton {
    id: root

    property string iconName: "power"
    property color tone: Colors.accent
    property bool showDot: false
    property color dotColor: root.tone
    property bool dim: false
    property bool pulse: false
    property real iconSize: Config.bar.icon_size

    readonly property color displayTone: root.active
        ? Colors.mix(root.tone, Colors.foreground, 0.12)
        : (root.hovered ? Colors.mix(root.tone, Colors.foreground, 0.32) : root.tone)

    highlightColor: root.tone

    QtObject {
        id: pulseDriver
        property real value: 1.0
    }

    SequentialAnimation {
        running: root.pulse && Config.animations.enabled && !Config.animations.reduced_motion
        loops: Animation.Infinite
        NumberAnimation { target: pulseDriver; property: "value"; from: 1.0; to: 0.42; duration: 520; easing.type: Easing.InOutSine }
        NumberAnimation { target: pulseDriver; property: "value"; from: 0.42; to: 1.0; duration: 520; easing.type: Easing.InOutSine }
    }

    AppIcon {
        anchors.centerIn: parent
        name: root.iconName
        size: root.iconSize
        tone: root.displayTone
        opacity: root.dim ? 0.42 : (root.pulse ? pulseDriver.value : 1.0)
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        visible: root.showDot
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        width: 4
        height: 4
        radius: 2
        color: root.dotColor
    }
}
