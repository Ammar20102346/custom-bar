pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// One floating bar per screen. The card adapts its layout and popout direction
// to Config.bar.position (left, right, top, bottom). Supports auto-hide with a
// thin edge reveal strip.
Scope {
    id: host

    required property ShellScreen screen

    readonly property string side: Config.bar.position
    readonly property bool vertical: side === "left" || side === "right"
    readonly property real thickness: Config.bar.thickness
    readonly property real margin: Config.bar.margin
    readonly property real pad: 30
    readonly property real winInset: Math.max(0, margin - pad)
    readonly property real cardInset: margin - winInset
    readonly property real winCross: thickness + cardInset + pad
    readonly property real originX: side === "right" ? screen.width - winInset - winCross : winInset
    readonly property real originY: side === "bottom" ? screen.height - winInset - winCross : winInset

    property bool revealed: !Config.bar.auto_hide
    property bool cardHovered: false
    property bool _stripHovered: false
    property bool _lastAutoHide: Config.bar.auto_hide

    readonly property bool autoHide: Config.bar.auto_hide
    readonly property bool popoutHere: Ui.anyPopout && Ui.anchorScreen === screen.name
    readonly property bool barVisible: !autoHide || revealed || popoutHere

    function anchorFor(item): var {
        const p = item.mapToItem(null, item.width / 2, item.height / 2);
        return { x: host.originX + p.x, y: host.originY + p.y };
    }

    function openPopoutFor(name: string, item): void {
        const a = host.anchorFor(item);
        Ui.togglePopout(name, a.x, a.y, host.screen.name);
    }

    function _scheduleHide(): void {
        if (!host.autoHide || host.cardHovered || host._stripHovered || host.popoutHere) return;
        hideTimer.restart();
    }

    function _onStripEntered(): void {
        host._stripHovered = true;
        host.revealed = true;
        hideTimer.stop();
    }

    function _onStripExited(): void {
        host._stripHovered = false;
        host._scheduleHide();
    }

    Connections {
        target: Ui
        function onActivePopoutChanged(): void {
            if (host.popoutHere) hideTimer.stop();
            else host._scheduleHide();
        }
        function onAnchorScreenChanged(): void {
            if (host.popoutHere) hideTimer.stop();
            else host._scheduleHide();
        }
    }

    Connections {
        target: Config
        function onDataChanged(): void {
            const ah = Config.bar.auto_hide === true;
            if (ah !== host._lastAutoHide) {
                host._lastAutoHide = ah;
                if (ah) {
                    host.revealed = host.cardHovered || host._stripHovered || host.popoutHere;
                } else {
                    host.revealed = true;
                    hideTimer.stop();
                }
            }
        }
    }

    Component.onCompleted: {
        host._lastAutoHide = Config.bar.auto_hide === true;
        host.revealed = !host._lastAutoHide;
    }

    Timer {
        id: hideTimer
        interval: 450
        repeat: false
        onTriggered: {
            if (host.autoHide && !host.cardHovered && !host._stripHovered && !host.popoutHere)
                host.revealed = false;
        }
    }

    // ---- edge reveal strip (only used when bar.auto_hide is true) ----------
    LazyLoader {
        active: host.autoHide

        PanelWindow {
            id: stripWin
            screen: host.screen
            visible: host.autoHide && host.autoHide
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "custom-bar-reveal"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.left: host.side === "left"
            anchors.right: host.side === "right"
            anchors.top: host.side === "top" || host.side === "left" || host.side === "right"
            anchors.bottom: host.side === "bottom" || host.side === "left" || host.side === "right"
            implicitWidth: host.side === "left" || host.side === "right" ? 4 : 0
            implicitHeight: host.side === "top" || host.side === "bottom" ? 4 : 0

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onEntered: host._onStripEntered()
                onExited: host._onStripExited()
            }
        }
    }

    // ---- the bar window ----------------------------------------------------
    PanelWindow {
        id: barWindow
        screen: host.screen
        visible: host.barVisible
        color: "transparent"
        // Reserve screen space so tiled/maximized windows never slide under the
        // bar. When auto-hide is enabled the bar floats instead of reserving.
        exclusionMode: Config.bar.auto_hide ? ExclusionMode.Ignore : ExclusionMode.Normal
        // Reserve only up to the inner face of the bar card: the soft shadow
        // on the screen side is drawn over the reserved/desktop area and never
        // takes extra layout space.
        exclusiveZone: Config.bar.auto_hide ? 0 : Math.round(Config.bar.thickness + Config.bar.margin)
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "custom-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors.left: host.side === "left" || host.side === "top" || host.side === "bottom"
        anchors.right: host.side === "right" || host.side === "top" || host.side === "bottom"
        anchors.top: host.side === "top" || host.side === "left" || host.side === "right"
        anchors.bottom: host.side === "bottom" || host.side === "left" || host.side === "right"
        margins {
            top: host.winInset
            bottom: host.winInset
            left: host.winInset
            right: host.winInset
        }
        implicitWidth: host.winCross
        implicitHeight: host.winCross

        // Transparent padding around the card is for drawing only: pointer
        // events pass through everywhere except the card itself.
        Region {
            id: cardMask
            x: visual.x + card.x
            y: visual.y + card.y
            width: card.width
            height: card.height
            radius: card.radius
        }
        mask: cardMask

        Item {
            id: visual
            anchors.fill: parent
            opacity: appear
            x: (1 - appear) * (host.side === "left" ? -12 : host.side === "right" ? 12 : 0)
            y: (1 - appear) * (host.side === "top" ? -12 : host.side === "bottom" ? 12 : 0)

            property real appear: host.barVisible ? 1 : 0
            Behavior on appear { NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }

            DirectionalShadow {
                target: card
                side: host.side
                radius: card.radius
                spread: 28
                tone: Colors.shadow
                strength: 1.0
            }

            Rectangle {
                id: card
                x: host.vertical ? (host.side === "left" ? host.cardInset : host.pad) : host.cardInset
                y: host.vertical ? host.cardInset : (host.side === "top" ? host.cardInset : host.pad)
                width: host.vertical ? host.thickness : parent.width - 2 * host.cardInset
                height: host.vertical ? parent.height - 2 * host.cardInset : host.thickness
                radius: Config.bar.radius
                color: Colors.withAlpha(Colors.background, Config.bar.opacity)
                border.width: 1
                border.color: Colors.withAlpha(Colors.accent, 0.26)

                Behavior on color { ColorAnimation { duration: Config.animMs } }
                Behavior on border.color { ColorAnimation { duration: Config.animMs } }
                Behavior on radius { NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }

                HoverHandler {
                    id: cardHover
                    onHoveredChanged: {
                        host.cardHovered = hovered;
                        if (hovered) hideTimer.stop();
                        else host._scheduleHide();
                    }
                }

                Item {
                    id: contentArea
                    anchors.fill: parent
                    anchors.topMargin: host.vertical ? 8 : 4
                    anchors.bottomMargin: host.vertical ? 8 : 4
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4

                    BarContent {
                        anchors.fill: parent
                        barHost: host
                        screen: host.screen
                    }
                }
            }
        }
    }
}
