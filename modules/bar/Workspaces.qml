pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Hyprland workspaces from IPC/events (no polling).
// Shapes and colours follow the Pywal palette: each workspace gets its own
// palette hue; active = tinted pill + animated slide, occupied = filled dot,
// empty = hollow ring, urgent = pulsing error colour.
Item {
    id: root

    required property ShellScreen screen
    property bool vertical: true

    readonly property real cell: 26
    readonly property int maxCells: vertical ? 9 : 12
    readonly property var all: Hypr.visibleWorkspaces()
    readonly property int activeId: Hypr.activeWorkspaceId(root.screen)
    readonly property int activeFullIndex: {
        for (let i = 0; i < all.length; i++) if (all[i].id === activeId) return i;
        return -1;
    }
    readonly property int windowStart: {
        if (all.length <= maxCells) return 0;
        const center = Math.max(0, activeFullIndex);
        return Math.max(0, Math.min(all.length - maxCells, center - Math.floor(maxCells / 2)));
    }
    readonly property var shown: {
        if (all.length <= maxCells) return all;
        return all.slice(windowStart, windowStart + maxCells);
    }
    readonly property int activeIndex: {
        for (let i = 0; i < shown.length; i++) if (shown[i].id === activeId) return i;
        return -1;
    }
    readonly property color activeColor: root.activeId > 0 ? root.hueFor(root.activeId) : Colors.accent

    implicitWidth: vertical ? 38 : Math.max(0, shown.length * cell)
    implicitHeight: vertical ? Math.max(0, shown.length * cell) : 38

    function hueFor(id: int): color {
        const idx = (Math.max(1, id) - 1) % 6;
        if (idx === 0) return Colors.hue2;
        if (idx === 1) return Colors.hue3;
        if (idx === 2) return Colors.hue4;
        if (idx === 3) return Colors.hue5;
        if (idx === 4) return Colors.hue6;
        return Colors.hue1;
    }

    function occupied(id: int): bool {
        return Hypr.workspaceHasWindows(id);
    }

    function urgent(id: int): bool {
        return Hypr.workspaceUrgent(id);
    }

    // Animated active-workspace indicator (tinted with the active workspace hue).
    Rectangle {
        visible: root.activeIndex >= 0
        width: root.vertical ? 32 : root.cell - 2
        height: root.vertical ? root.cell - 2 : 32
        radius: 10
        color: Colors.withAlpha(root.activeColor, 0.17)
        border.width: 1
        border.color: Colors.withAlpha(root.activeColor, 0.48)
        x: root.vertical ? (root.width - width) / 2 : (root.activeIndex < 0 ? 0 : root.activeIndex * root.cell + 1)
        y: root.vertical ? (root.activeIndex < 0 ? 0 : root.activeIndex * root.cell + 1) : (root.height - height) / 2

        Behavior on x { enabled: !Config.reducedMotion; NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: !Config.reducedMotion; NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Config.animMs } }
        Behavior on border.color { ColorAnimation { duration: Config.animMs } }
    }

    Item {
        anchors.fill: parent

        Repeater {
            model: root.shown

            delegate: Item {
                id: cellItem
                required property var modelData
                required property int index

                readonly property int wsId: modelData.id
                readonly property bool isActive: index === root.activeIndex
                readonly property bool isOccupied: root.occupied(wsId)
                readonly property bool isUrgent: root.urgent(wsId)
                readonly property bool isHovered: mouse.containsMouse
                readonly property color tint: root.hueFor(wsId)

                x: root.vertical ? 0 : index * root.cell
                y: root.vertical ? index * root.cell : 0
                width: root.vertical ? root.width : root.cell
                height: root.vertical ? root.cell : root.height

                Rectangle {
                    anchors.centerIn: parent
                    width: root.vertical ? 34 : 22
                    height: root.vertical ? 22 : 34
                    radius: 8
                    color: Colors.withAlpha(cellItem.tint, cellItem.isHovered ? 0.10 : 0.0)
                    Behavior on color { ColorAnimation { duration: 140 } }
                }

                // Number label (workspaces.show_numbers = true)
                StyledText {
                    visible: Config.workspaces.show_numbers
                    anchors.centerIn: parent
                    text: String(cellItem.wsId)
                    font.pixelSize: 12
                    font.family: "JetBrainsMono Nerd Font"
                    font.weight: cellItem.isActive ? Font.Bold : Font.Medium
                    color: cellItem.isUrgent ? Colors.error
                        : (cellItem.isActive || cellItem.isOccupied) ? cellItem.tint
                        : Colors.muted
                    opacity: cellItem.isUrgent ? (0.55 + 0.45 * pulse.value)
                        : (cellItem.isActive || cellItem.isOccupied) ? 1.0 : 0.55
                }

                // Dot (workspaces.show_numbers = false)
                Rectangle {
                    visible: !Config.workspaces.show_numbers
                    anchors.centerIn: parent
                    width: cellItem.isActive ? 10 : (cellItem.isOccupied ? 8 : 7)
                    height: width
                    radius: width / 2
                    color: cellItem.isUrgent ? Colors.error
                        : (cellItem.isActive || cellItem.isOccupied) ? cellItem.tint
                        : "transparent"
                    opacity: cellItem.isUrgent ? (0.55 + 0.45 * pulse.value)
                        : (cellItem.isActive || cellItem.isOccupied) ? 1.0 : 0.6
                    border.width: (cellItem.isUrgent || cellItem.isActive || cellItem.isOccupied) ? 0 : 1.5
                    border.color: Colors.withAlpha(Colors.foreground, 0.5)

                    Behavior on width { NumberAnimation { duration: Config.reducedMotion ? 0 : 140; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Config.animMs } }
                }

                // Active dot glow ring
                Rectangle {
                    visible: cellItem.isActive && !Config.workspaces.show_numbers && !cellItem.isUrgent
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    radius: 8
                    color: "transparent"
                    border.width: 1.2
                    border.color: Colors.withAlpha(cellItem.tint, 0.35)
                }

                // Urgent pulse driver (only runs when needed and motion is allowed).
                QtObject {
                    id: pulse
                    property real value: 1.0
                }
                SequentialAnimation {
                    running: cellItem.isUrgent && Config.animations.enabled && !Config.animations.reduced_motion
                    loops: Animation.Infinite
                    NumberAnimation { target: pulse; property: "value"; from: 1.0; to: 0.0; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { target: pulse; property: "value"; from: 0.0; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hypr.workspace(cellItem.wsId)
                    onWheel: wheel => {
                        if (!Config.workspaces.scroll) return;
                        Hypr.workspaceCycle(wheel.angleDelta.y > 0 ? -1 : 1);
                    }
                }
            }
        }
    }
}
