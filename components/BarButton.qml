import QtQuick
import qs.services

// Shared icon/button surface for the bar: soft hover feedback, active tint,
// gentle press scale. Children are centered inside `holder`.
Item {
    id: root

    default property alias content: holder.data
    property bool active: false
    property bool interactive: true
    property bool hovered: mouse.containsMouse
    property real hoverScale: 1.04
    property color highlightColor: Colors.accent
    property real radius: 12
    property alias containsMouse: mouse.containsMouse

    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal wheeled(real deltaY)
    signal hoverChanged(bool inside)

    implicitWidth: 40
    implicitHeight: 40

    Item {
        id: scaleRoot
        anchors.fill: parent
        scale: !root.interactive ? 1.0 : (mouse.pressed ? 0.93 : (mouse.containsMouse && !Config.reducedMotion ? root.hoverScale : 1.0))
        Behavior on scale { NumberAnimation { duration: Config.reducedMotion ? 0 : 150; easing.type: Easing.OutCubic } }

        Rectangle {
            id: bg
            anchors.fill: parent
            radius: root.radius
            color: root.active
                ? Colors.withAlpha(root.highlightColor, mouse.containsMouse ? 0.26 : 0.18)
                : Colors.withAlpha(root.highlightColor, mouse.containsMouse ? 0.11 : 0.0)
            border.width: 1
            border.color: root.active
                ? Colors.withAlpha(root.highlightColor, 0.5)
                : Colors.withAlpha(root.highlightColor, mouse.containsMouse ? 0.22 : 0.0)

            Behavior on color { ColorAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Config.animMs } }
        }

        Item {
            id: holder
            anchors.fill: parent
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => {
            if (event.button === Qt.LeftButton) root.clicked();
            else if (event.button === Qt.RightButton) root.rightClicked();
            else if (event.button === Qt.MiddleButton) root.middleClicked();
        }
        onWheel: wheel => root.wheeled(wheel.angleDelta.y)
        onContainsMouseChanged: root.hoverChanged(containsMouse)
    }
}
