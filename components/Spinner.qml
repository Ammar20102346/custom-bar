import QtQuick
import qs.services

// Small rotating arc used for loading / connecting states.
Item {
    id: root

    property color tone: Colors.accent
    property real size: 16
    readonly property bool animate: Config.animations.enabled && !Config.animations.reduced_motion

    implicitWidth: size
    implicitHeight: size

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const cx = width / 2, cy = height / 2;
            const r = Math.min(width, height) / 2 - 1.5;
            const c = root.tone;
            ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")";
            ctx.lineWidth = 2;
            ctx.lineCap = "round";
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 1.5, false);
            ctx.stroke();
        }
    }

    RotationAnimator {
        target: canvas
        from: 0
        to: 360
        duration: 900
        loops: Animation.Infinite
        running: root.visible && root.animate
    }

    onToneChanged: canvas.requestPaint()
    Connections {
        target: Colors
        function onAccentChanged(): void { canvas.requestPaint(); }
    }
}
