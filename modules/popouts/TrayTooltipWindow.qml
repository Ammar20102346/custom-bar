pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services

// Small click-through hover label for system tray icons. Positioned just
// inside the bar on the correct side for every bar edge, clamped to screen.
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    readonly property string screenName: win.targetScreen ? win.targetScreen.name : ""
    readonly property string side: Config.bar.position
    readonly property real screenW: win.targetScreen ? win.targetScreen.width : 1920
    readonly property real screenH: win.targetScreen ? win.targetScreen.height : 1080
    readonly property bool shown: Ui.trayTooltipVisible && Ui.trayTooltipScreen === win.screenName
        && Ui.trayTooltipTitle !== ""

    readonly property real titleW: titleMetrics.advanceWidth
    readonly property real descW: Ui.trayTooltipDescription !== "" ? descMetrics.advanceWidth : 0
    readonly property real tipW: Math.min(320, Math.max(56, Math.ceil(Math.max(titleW, descW)) + 24))
    readonly property real tipH: Math.max(32, contentCol.implicitHeight + 16)

    readonly property var pos: {
        const m = Config.bar.margin, t = Config.bar.thickness, gap = 12, edge = 4;
        const sw = win.screenW, sh = win.screenH, w = win.tipW, h = win.tipH;
        const ax = Ui.trayTooltipAnchorX, ay = Ui.trayTooltipAnchorY;
        let x = 0, y = 0;
        if (win.side === "left") {
            x = m + t + gap;
            y = Math.max(edge, Math.min(sh - edge - h, ay - h / 2));
        } else if (win.side === "right") {
            x = sw - m - t - gap - w;
            y = Math.max(edge, Math.min(sh - edge - h, ay - h / 2));
        } else if (win.side === "top") {
            x = Math.max(edge, Math.min(sw - edge - w, ax - w / 2));
            y = m + t + gap;
        } else {
            x = Math.max(edge, Math.min(sw - edge - w, ax - w / 2));
            y = sh - m - t - gap - h;
        }
        return { x: Math.round(x), y: Math.round(y) };
    }

    readonly property color shadowColor: Colors.shadow
    screen: win.targetScreen
    visible: win.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-tooltip"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors.top: true
    anchors.left: true
    margins.top: win.pos.y
    margins.left: win.pos.x
    implicitWidth: win.tipW
    implicitHeight: win.tipH

    Region { id: emptyMask }
    mask: emptyMask

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: Colors.surface
        border.width: 1
        border.color: Colors.withAlpha(Colors.accent, 0.28)
    }

    Column {
        id: contentCol
        anchors.centerIn: parent
        width: win.tipW - 24
        spacing: 2

        StyledText {
            id: titleLabel
            width: parent.width
            text: Ui.trayTooltipTitle
            strong: true
            font.pixelSize: 12
            elide: Text.ElideRight
        }

        StyledText {
            id: descLabel
            width: parent.width
            visible: Ui.trayTooltipDescription !== ""
            text: Ui.trayTooltipDescription
            muted: true
            font.pixelSize: 10
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    TextMetrics {
        id: titleMetrics
        font: titleLabel.font
        text: Ui.trayTooltipTitle
    }
    TextMetrics {
        id: descMetrics
        font: descLabel.font
        text: Ui.trayTooltipDescription
    }
}
