pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.modules.popouts

// One anchored popout surface per screen. The layer-shell window is sized and
// positioned next to the originating icon, stays inside the screen, and opens
// on the correct side for every bar edge. Only one regular popout exists at a
// time; opening another switches content in place.
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    property string displayName: ""
    property bool displayActive: false
    property real presence: 0
    property real anchorX: 0
    property real anchorY: 0
    property string side: "left"
    property bool pinned: false
    property bool _enterPending: false
    property bool _exitPending: false

    readonly property string screenName: win.targetScreen ? win.targetScreen.name : ""
    readonly property real screenW: win.targetScreen ? win.targetScreen.width : 1920
    readonly property real screenH: win.targetScreen ? win.targetScreen.height : 1080
    readonly property real pad: 20
    readonly property real arrowSpace: 10
    readonly property var panelItem: loader.item
    readonly property real cardW: panelItem ? panelItem.cardW : 340
    readonly property real cardH: panelItem ? panelItem.cardH : 220

    readonly property var geo: {
        const cw = cardW, ch = cardH, m = Config.bar.margin, t = Config.bar.thickness, gap = 10, edge = 6;
        const sw = win.screenW, sh = win.screenH;
        let wx = 0, wy = 0, ww = cw + 2 * pad, wh = ch + 2 * pad, arrow = 60;
        if (side === "left") {
            const cardX = m + t + gap;
            const cardY = Math.max(edge, Math.min(Math.max(edge, sh - edge - ch), anchorY - ch / 2));
            arrow = Math.max(28, Math.min(Math.max(28, ch - 28), anchorY - cardY));
            ww = cw + 2 * pad + arrowSpace;
            wh = ch + 2 * pad;
            wx = cardX - pad - arrowSpace;
            wy = cardY - pad;
        } else if (side === "right") {
            const cardRight = sw - (m + t + gap);
            const cardX = cardRight - cw;
            const cardY = Math.max(edge, Math.min(Math.max(edge, sh - edge - ch), anchorY - ch / 2));
            arrow = Math.max(28, Math.min(Math.max(28, ch - 28), anchorY - cardY));
            ww = cw + 2 * pad + arrowSpace;
            wh = ch + 2 * pad;
            wx = cardX - pad;
            wy = cardY - pad;
        } else if (side === "top") {
            const cardY = m + t + gap;
            const cardX = Math.max(edge, Math.min(Math.max(edge, sw - edge - cw), anchorX - cw / 2));
            arrow = Math.max(28, Math.min(Math.max(28, cw - 28), anchorX - cardX));
            ww = cw + 2 * pad;
            wh = ch + 2 * pad + arrowSpace;
            wx = cardX - pad;
            wy = cardY - pad - arrowSpace;
        } else {
            const cardBottom = sh - (m + t + gap);
            const cardX = Math.max(edge, Math.min(Math.max(edge, sw - edge - cw), anchorX - cw / 2));
            const cardY = cardBottom - ch;
            arrow = Math.max(28, Math.min(Math.max(28, cw - 28), anchorX - cardX));
            ww = cw + 2 * pad;
            wh = ch + 2 * pad + arrowSpace;
            wx = cardX - pad;
            wy = cardY - pad;
        }
        return { x: Math.round(wx), y: Math.round(wy), w: Math.round(ww), h: Math.round(wh), arrow: arrow };
    }

    readonly property real slideX: side === "left" ? -12 : side === "right" ? 12 : 0
    readonly property real slideY: side === "top" ? -12 : side === "bottom" ? 12 : 0

    screen: win.targetScreen
    visible: displayActive
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-popout"
    WlrLayershell.keyboardFocus: (win.displayActive && win.pinned) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.left: true
    margins.top: geo.y
    margins.left: geo.x
    implicitWidth: geo.w
    implicitHeight: geo.h

    function playEnter(): void {
        if (!loader.item) { win._enterPending = true; return; }
        win._enterPending = false;
        if (Config.animMs <= 0) {
            win.presence = 1;
            return;
        }
        win.presence = 0;
        enterAnim.restart();
    }

    function finishExit(): void {
        exitAnim.stop();
        win.displayActive = false;
        win.displayName = "";
        win.presence = 0;
        win._exitPending = false;
    }

    function syncFromUi(): void {
        const name = Ui.activePopout;
        const shouldShow = name !== "" && Ui.anchorScreen === win.screenName && !Ui.sessionOpen && !Ui.wallpaperOpen && !Ui.setupOpen;
        if (shouldShow) {
            const changed = win.displayName !== name;
            const wasActive = win.displayActive;
            win.displayName = name;
            win.anchorX = Ui.anchorX;
            win.anchorY = Ui.anchorY;
            win.side = Ui.anchorSide;
            win.pinned = Ui.popoutPinned;
            win._exitPending = false;
            exitAnim.stop();
            if (!wasActive) {
                win.displayActive = true;
                win.playEnter();
            } else if (changed) {
                win.playEnter();
            }
        } else if (win.displayActive) {
            if (Config.animMs <= 0) {
                win.finishExit();
            } else {
                win._exitPending = true;
                exitAnim.restart();
            }
        }
        if (win.displayActive && win.pinned && loader.item)
            loader.item.forceActiveFocus();
    }

    Connections {
        target: Ui
        function onActivePopoutChanged(): void { win.syncFromUi(); }
        function onAnchorScreenChanged(): void { win.syncFromUi(); }
        function onOpenSerialChanged(): void { win.syncFromUi(); }
        function onPopoutPinnedChanged(): void {
            win.pinned = Ui.popoutPinned;
            if (win.displayActive && win.pinned && loader.item)
                loader.item.forceActiveFocus();
        }
        function onSessionOpenChanged(): void { win.syncFromUi(); }
        function onWallpaperOpenChanged(): void { win.syncFromUi(); }
        function onSetupOpenChanged(): void { win.syncFromUi(); }
    }

    Connections {
        target: Config
        function onDataChanged(): void {
            win.anchorX = Ui.anchorX;
            win.anchorY = Ui.anchorY;
            if (win.displayActive && win.anchorSide !== undefined && Ui.anchorSide !== Config.bar.position)
                Ui.closePopout();
        }
    }

    property string anchorSide: Ui.anchorSide

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "presence"; from: 0; to: 1; duration: Config.animMs; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: win; property: "presence"; to: 0; duration: Math.max(80, Math.round(Config.animMs * 0.8)); easing.type: Easing.InCubic }
        onFinished: {
            if (win._exitPending) {
                win._exitPending = false;
                win.displayActive = false;
                win.displayName = "";
            }
        }
    }

    Loader {
        id: loader
        anchors.fill: parent
        focus: true
        active: win.displayActive && win.displayName !== ""
        opacity: win.presence
        scale: 0.955 + 0.045 * win.presence
        transformOrigin: win.side === "left" ? Item.Left : win.side === "right" ? Item.Right : win.side === "top" ? Item.Top : Item.Bottom
        transform: Translate {
            x: win.slideX * (1 - win.presence)
            y: win.slideY * (1 - win.presence)
        }
        sourceComponent: win.displayName === "volume" ? volumeComp
            : win.displayName === "brightness" ? brightnessComp
            : win.displayName === "bluetooth" ? bluetoothComp
            : win.displayName === "network" ? networkComp
            : win.displayName === "language" ? languageComp
            : win.displayName === "clock" ? clockComp
            : win.displayName === "system" ? systemComp
            : win.displayName === "tray" ? trayComp
            : null

        onLoaded: {
            const item = loader.item;
            item.side = Qt.binding(() => win.side);
            item.arrowOffset = Qt.binding(() => win.geo.arrow);
            item.pinned = Qt.binding(() => win.pinned);
            item.hoverChanged.connect(inside => Ui.setPanelHover(win.displayName, inside));
            if (win._enterPending) win.playEnter();
            if (win.pinned) item.forceActiveFocus();
        }
    }

    Component { id: volumeComp; VolumePopout { panelWidth: 340; } }
    Component { id: brightnessComp; BrightnessPopout { panelWidth: 340; } }
    Component { id: bluetoothComp; BluetoothPopout { panelWidth: 360; } }
    Component { id: networkComp; NetworkPopout { panelWidth: 388; } }
    Component { id: languageComp; LanguagePopout { panelWidth: 320; } }
    Component { id: clockComp; ClockPopout { panelWidth: 360; } }
    Component { id: systemComp; SystemPopout { panelWidth: 620; } }
    Component { id: trayComp; TrayMenuPopout { panelWidth: 236; } }
}
