import QtQuick
import QtQuick.Layouts
import qs.services

// Shared card used by every regular popout.
// - Draws a rounded popout anchored with a diamond arrow pointing at its icon.
// - Children are placed inside a ColumnLayout (use Layout.* attached props).
// - `side` is the bar edge; arrowOffset is computed by PopoutWindow.
Item {
    id: root

    property real panelWidth: 340
    property string side: "left" // left | right | top | bottom (bar edge)
    property real arrowOffset: 64
    property bool pinned: false

    readonly property real pad: 20          // transparent room for the soft shadow
    readonly property real arrowSpace: 10   // room for the arrow pointing at the bar
    readonly property real inset: 18        // inner content padding
    readonly property real cardW: panelWidth
    readonly property real cardH: Math.max(44, inner.implicitHeight + inset * 2)
    readonly property real cardX: pad + (side === "left" ? arrowSpace : 0)
    readonly property real cardY: pad + (side === "top" ? arrowSpace : 0)
    readonly property real cardRadius: Math.min(22, Math.max(12, Config.bar.radius + 4))
    readonly property color panelColor: Colors.surface
    readonly property color panelBorder: Colors.withAlpha(Colors.accent, 0.24)

    default property alias content: inner.data
    signal hoverChanged(bool inside)

    implicitWidth: cardW + pad * 2 + ((side === "left" || side === "right") ? arrowSpace : 0)
    implicitHeight: cardH + pad * 2 + ((side === "top" || side === "bottom") ? arrowSpace : 0)

    LayeredShadow {
        target: card
        radius: root.cardRadius
        spread: 16
        offsetY: 5
        tone: Colors.shadow
        strength: 1.0
    }

    // Arrow pointing toward the originating icon (drawn behind the card).
    Rectangle {
        id: arrow
        width: 14
        height: 14
        rotation: 45
        color: root.panelColor
        border.width: 1
        border.color: root.panelBorder
        z: 1
        x: root.side === "left" ? root.cardX - width / 2
            : root.side === "right" ? root.cardX + root.cardW - width / 2
            : root.cardX + root.arrowOffset - width / 2
        y: (root.side === "left" || root.side === "right")
            ? root.cardY + root.arrowOffset - height / 2
            : (root.side === "top" ? root.cardY - height / 2 : root.cardY + root.cardH - height / 2)
    }

    Rectangle {
        id: card
        x: root.cardX
        y: root.cardY
        width: root.cardW
        height: root.cardH
        radius: root.cardRadius
        color: root.panelColor
        border.width: 1
        border.color: root.panelBorder
        z: 2

        Behavior on color { ColorAnimation { duration: Colors.animDuration } }
        Behavior on border.color { ColorAnimation { duration: Colors.animDuration } }

        // Clicking on the card no longer pins a hover-opened popout: controls
        // inside (sliders, toggles, lists) can be used freely and the panel
        // still closes when the pointer moves away. Pin it via its bar icon.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
        }

        Item {
            id: body
            anchors.fill: parent
            anchors.margins: root.inset

            ColumnLayout {
                id: inner
                anchors.fill: parent
                spacing: 12
            }
        }
    }

    HoverHandler {
        id: hover
        onHoveredChanged: root.hoverChanged(hovered)
    }

    focus: true
    Keys.onEscapePressed: event => {
        Ui.closePopout();
        event.accepted = true;
    }
}
