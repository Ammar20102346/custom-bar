import QtQuick
import qs.services

// Smooth custom slider. External `value` changes animate the fill/knob;
// dragging reports through moved(value) without breaking the value binding.
Item {
    id: root

    property real from: 0
    property real to: 100
    property real value: 0
    property real stepSize: 0
    property bool sliderEnabled: true
    property color fillColor: Colors.accent
    property color trackColor: Colors.withAlpha(Colors.foreground, 0.13)
    property real _dragRatio: 0
    property bool pressed: mouse.pressed

    signal moved(real value)
    signal interactingChanged(bool interacting)

    readonly property real _computedRatio: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0
    readonly property real ratio: (mouse.pressed && sliderEnabled) ? _dragRatio : _computedRatio
    readonly property real inset: 9
    readonly property real travel: Math.max(1, width - inset * 2)
    readonly property real knobCenter: inset + ratio * travel

    implicitHeight: 30

    function _valueAt(mx: real): real {
        const r = Math.max(0, Math.min(1, (mx - inset) / travel));
        let v = from + r * (to - from);
        if (stepSize > 0) v = Math.round(v / stepSize) * stepSize;
        return Math.max(from, Math.min(to, v));
    }

    Rectangle {
        id: track
        x: root.inset
        width: root.travel
        height: 8
        radius: 4
        anchors.verticalCenter: parent.verticalCenter
        color: root.sliderEnabled ? root.trackColor : Colors.withAlpha(Colors.foreground, 0.06)
        Behavior on color { ColorAnimation { duration: Config.animMs } }
    }

    Rectangle {
        id: fill
        x: root.inset
        height: 8
        radius: 4
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(root.travel, root.knobCenter - root.inset))
        color: root.sliderEnabled ? root.fillColor : Colors.withAlpha(Colors.foreground, 0.25)
        opacity: root.sliderEnabled ? 1.0 : 0.6

        Behavior on width { enabled: !mouse.pressed; NumberAnimation { duration: Config.reducedMotion ? 0 : 130; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Config.animMs } }
    }

    Rectangle {
        id: knob
        width: 18
        height: 18
        radius: 9
        y: (parent.height - height) / 2
        x: root.knobCenter - width / 2
        color: root.sliderEnabled ? Colors.foreground : Colors.muted
        border.width: 2
        border.color: root.sliderEnabled ? root.fillColor : Colors.withAlpha(Colors.foreground, 0.25)
        scale: mouse.pressed ? 1.18 : (hover.hovered && root.sliderEnabled && !Config.reducedMotion ? 1.1 : 1.0)
        opacity: root.sliderEnabled ? 1.0 : 0.55

        Behavior on x { enabled: !mouse.pressed; NumberAnimation { duration: Config.reducedMotion ? 0 : 130; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Config.reducedMotion ? 0 : 120; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Config.animMs } }
        Behavior on border.color { ColorAnimation { duration: Config.animMs } }
    }

    HoverHandler { id: hover; enabled: root.sliderEnabled }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.sliderEnabled
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => {
            root._dragRatio = Math.max(0, Math.min(1, (event.x - root.inset) / root.travel));
            root.interactingChanged(true);
            root.moved(root._valueAt(event.x));
        }
        onPositionChanged: event => {
            if (!pressed) return;
            root._dragRatio = Math.max(0, Math.min(1, (event.x - root.inset) / root.travel));
            root.moved(root._valueAt(event.x));
        }
        onReleased: root.interactingChanged(false)
        onCanceled: root.interactingChanged(false)
    }
}
