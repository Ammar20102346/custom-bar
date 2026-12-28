import QtQuick

// Soft gradient shadow on one side of a card, fading toward the screen
// interior. Used by the bar so the shadow/blur never wraps all sides and never
// reserves layout space (Hyprland ignores it for blur via ignore_alpha).
Item {
    id: root

    property Item target: null
    property string side: "left"   // bar edge: left | right | top | bottom
    property real radius: 18
    property real spread: 28
    property color tone: "#000000"
    property real strength: 1.0
    readonly property int layers: 14

    Repeater {
        model: root.layers

        delegate: Rectangle {
            required property int index
            readonly property real t: (index + 1) / root.layers
            readonly property real offset: Math.max(1, Math.round(root.spread * t))
            readonly property real falloff: Math.pow(1 - t * 0.92, 1.6)

            x: root.target
                ? root.target.x + (root.side === "left" ? offset : root.side === "right" ? -offset : 0)
                : 0
            y: root.target
                ? root.target.y + (root.side === "top" ? offset : root.side === "bottom" ? -offset : 0)
                : 0
            width: root.target ? root.target.width : 0
            height: root.target ? root.target.height : 0
            radius: root.radius
            color: root.tone
            opacity: root.strength * 0.034 * falloff
            antialiasing: true
        }
    }
}
