import QtQuick

// Lightweight layered shadow (several rounded rects with decreasing opacity).
// Works reliably on transparent layer-shell surfaces without GPU effects.
Item {
    id: root

    property Item target: null
    property real radius: 20
    property real spread: 16
    property real offsetY: 5
    property color tone: "#000000"
    property real strength: 1.0

    Repeater {
        model: 5
        Rectangle {
            required property int index
            readonly property real f: (index + 1) / 5.0
            x: root.target ? root.target.x - f * root.spread : 0
            y: root.target ? root.target.y - f * root.spread + f * root.offsetY : 0
            width: root.target ? root.target.width + 2 * f * root.spread : 0
            height: root.target ? root.target.height + 2 * f * root.spread : 0
            radius: root.radius + f * root.spread
            color: root.tone
            opacity: root.strength * (0.085 - 0.055 * f)
            antialiasing: true
        }
    }
}
