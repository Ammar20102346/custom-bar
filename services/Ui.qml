pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Central UI state: exactly one regular popout at a time, plus the session
// drawer, wallpaper selector and setup wizard. Every regular popout opens on
// hover after a short delay, stays open while the pointer is over the icon or
// the panel, and closes after moving away unless it was pinned by a click.
Singleton {
    id: root

    // Regular popout:
    // "" | "clock" | "volume" | "brightness" | "bluetooth" | "network" | "language" | "system" | "tray"
    property string activePopout: ""
    property bool popoutPinned: false
    property real anchorX: 0
    property real anchorY: 0
    property string anchorScreen: ""
    property string anchorSide: "left"
    property int openSerial: 0

    // System tray DBusMenu context menu state.
    property var trayMenuHandle: null
    property string trayMenuKey: ""
    property string trayMenuTitle: ""
    property string trayMenuOwner: ""
    property int _traySeq: 0

    property bool sessionOpen: false
    property string sessionScreen: ""
    property bool sessionPulling: false
    property real sessionPullProgress: 0
    property bool wallpaperOpen: false
    property string wallpaperScreen: ""
    property bool setupOpen: false
    property string setupScreen: ""
    property bool clipboardOpen: false
    property string clipboardScreen: ""
    property bool _startupChecked: false

    // System tray hover tooltip.
    property bool trayTooltipVisible: false
    property string trayTooltipTitle: ""
    property string trayTooltipDescription: ""
    property real trayTooltipAnchorX: 0
    property real trayTooltipAnchorY: 0
    property string trayTooltipScreen: ""

    readonly property bool anyPopout: activePopout !== ""
    readonly property bool modalOpen: sessionOpen || wallpaperOpen || setupOpen || clipboardOpen

    property string _hoveredButtonName: ""
    property string _hoveredPanelName: ""
    property string _pendingHoverName: ""
    property real _pendingAnchorX: 0
    property real _pendingAnchorY: 0
    property string _pendingScreen: ""

    signal popoutOpened(string name)

    // ---- regular popouts ---------------------------------------------------

    function showTrayTooltip(title: string, description: string, ax: real, ay: real, screenName: string): void {
        if (root.modalOpen || title === "") return;
        root.trayTooltipTitle = title;
        root.trayTooltipDescription = description || "";
        root.trayTooltipAnchorX = ax;
        root.trayTooltipAnchorY = ay;
        root.trayTooltipScreen = screenName;
        root.trayTooltipVisible = true;
    }

    function hideTrayTooltip(screenName): void {
        if (screenName === undefined || screenName === null || screenName === ""
            || root.trayTooltipScreen === screenName)
            root.trayTooltipVisible = false;
    }

    function openPopout(name: string, ax: real, ay: real, screenName: string, pinned: bool): void {
        if (root.modalOpen) return;
        root.hideTrayTooltip("");
        hoverOpenTimer.stop();
        hoverCloseTimer.stop();
        root.anchorX = ax;
        root.anchorY = ay;
        root.anchorScreen = screenName;
        root.anchorSide = Config.bar.position;
        root.popoutPinned = pinned;
        if (root.activePopout !== name) {
            root._hoveredPanelName = "";
            root.activePopout = name;
            root.popoutOpened(name);
        }
        root.openSerial++;
    }

    // Click on a regular module icon: toggle pinned state for that panel.
    function togglePopout(name: string, ax: real, ay: real, screenName: string): void {
        if (root.activePopout === name && root.popoutPinned) {
            root.closePopout();
        } else if (root.activePopout === name && !root.popoutPinned) {
            // Hover-opened popout: clicking its bar icon pins it.
            root.anchorX = ax;
            root.anchorY = ay;
            root.anchorScreen = screenName;
            root.anchorSide = Config.bar.position;
            root.popoutPinned = true;
            hoverOpenTimer.stop();
            hoverCloseTimer.stop();
        } else {
            root.openPopout(name, ax, ay, screenName, true);
        }
    }

    // Clock-specific click: hover preview -> pin, pinned -> close.
    function clockClick(ax: real, ay: real, screenName: string): void {
        root.togglePopout("clock", ax, ay, screenName);
    }

    // Pin a hover-opened popout without closing it.
    function pinPopout(): void {
        if (root.activePopout === "") return;
        if (!root.popoutPinned) {
            root.popoutPinned = true;
            hoverOpenTimer.stop();
            hoverCloseTimer.stop();
        }
    }

    function closePopout(): void {
        hoverOpenTimer.stop();
        hoverCloseTimer.stop();
        root._hoveredButtonName = "";
        root._hoveredPanelName = "";
        root._pendingHoverName = "";
        if (root.activePopout === "tray") root.trayMenuOwner = "";
        if (root.activePopout !== "") {
            root.activePopout = "";
            root.popoutPinned = false;
        }
    }

    // Open/switch a tray item DBusMenu in the regular popout window. Clicking
    // the same tray menu icon again closes it.
    function openTrayMenu(item, ax: real, ay: real, screenName: string): void {
        if (root.modalOpen) return;
        if (!item || !item.hasMenu || !item.menu) return;
        root.hideTrayTooltip("");
        const owner = String(item.id || item.title || "") + "|" + String(item.title || "");
        if (root.activePopout === "tray" && root.trayMenuOwner === owner) {
            root.closePopout();
            return;
        }
        root.trayMenuHandle = item.menu;
        root.trayMenuOwner = owner;
        root.trayMenuTitle = item.title || item.tooltipTitle || item.id || "Menu";
        root.trayMenuKey = owner + "#" + (++root._traySeq);
        root.openPopout("tray", ax, ay, screenName, true);
    }

    // Hover on any regular bar module button (clock, volume, brightness,
    // bluetooth, network, language, system).
    function moduleButtonHover(name: string, inside: bool, ax: real, ay: real, screenName: string): void {
        if (inside) {
            root._hoveredButtonName = name;
            hoverCloseTimer.stop();
            if (root.modalOpen) return;
            root._pendingHoverName = name;
            root._pendingAnchorX = ax;
            root._pendingAnchorY = ay;
            root._pendingScreen = screenName;
            if (root.activePopout === name) {
                hoverOpenTimer.stop();
            } else {
                // Hovering another icon always opens/switches to that tab,
                // even if the current tab (e.g. the system monitor) is pinned.
                hoverOpenTimer.restart();
            }
        } else {
            if (root._hoveredButtonName === name) root._hoveredButtonName = "";
            if (root._pendingHoverName === name && root.activePopout !== name) {
                hoverOpenTimer.stop();
                root._pendingHoverName = "";
            }
            root.schedulePopoutClose();
        }
    }

    // Backwards-compatible clock helper.
    function clockButtonHover(inside: bool, ax: real, ay: real, screenName: string): void {
        root.moduleButtonHover("clock", inside, ax, ay, screenName);
    }

    // Hover on a popout panel itself (keeps it open while moving into it).
    function setPanelHover(name: string, inside: bool): void {
        if (inside) {
            root._hoveredPanelName = name;
            hoverCloseTimer.stop();
        } else {
            if (root._hoveredPanelName === name) root._hoveredPanelName = "";
            root.schedulePopoutClose();
        }
    }

    function schedulePopoutClose(): void {
        const cur = root.activePopout;
        if (cur !== "" && !root.popoutPinned
            && root._hoveredButtonName !== cur
            && root._hoveredPanelName !== cur)
            hoverCloseTimer.restart();
    }

    function scheduleClockClose(): void {
        root.schedulePopoutClose();
    }

    Timer {
        id: hoverOpenTimer
        interval: 320
        repeat: false
        onTriggered: {
            const name = root._pendingHoverName;
            if (root.modalOpen || name === "" || root._pendingScreen === "") return;
            if (root.activePopout === name) return;
            if (root._hoveredButtonName !== name) return;
            root.openPopout(name, root._pendingAnchorX, root._pendingAnchorY, root._pendingScreen, false);
        }
    }

    Timer {
        id: hoverCloseTimer
        interval: 260
        repeat: false
        onTriggered: {
            const cur = root.activePopout;
            if (cur !== "" && !root.popoutPinned
                && root._hoveredButtonName !== cur
                && root._hoveredPanelName !== cur)
                root.closePopout();
        }
    }

    // ---- session drawer ----------------------------------------------------

    function openSession(screenName: string): void {
        root.closePopout();
        root.wallpaperOpen = false;
        root.setupOpen = false;
        root.clipboardOpen = false;
        root.hideTrayTooltip("");
        root.anchorScreen = screenName;
        root.sessionScreen = screenName;
        root.sessionPulling = false;
        root.sessionPullProgress = 0;
        root.sessionOpen = true;
    }

    function toggleSession(screenName: string): void {
        if (root.sessionOpen) root.closeSession();
        else root.openSession(screenName);
    }

    function closeSession(): void {
        root.sessionOpen = false;
        root.sessionPulling = false;
        root.sessionPullProgress = 0;
    }

    // Interactive pull from the right screen edge: the panel follows the
    // pointer while the edge handle is dragged left.
    function beginSessionPull(screenName: string): void {
        root.closePopout();
        root.wallpaperOpen = false;
        root.setupOpen = false;
        root.clipboardOpen = false;
        root.hideTrayTooltip("");
        root.anchorScreen = screenName;
        root.sessionScreen = screenName;
        root.sessionPulling = true;
        root.sessionPullProgress = 0;
        root.sessionOpen = true;
    }

    function updateSessionPull(progress: real): void {
        if (!root.sessionPulling) return;
        root.sessionPullProgress = Math.max(0, Math.min(1, progress));
    }

    function endSessionPull(commit: bool): void {
        if (!root.sessionPulling) return;
        root.sessionPulling = false;
        if (commit) {
            root.sessionOpen = true;
            root.sessionPullProgress = 1;
        } else {
            root.sessionOpen = false;
            root.sessionPullProgress = 0;
        }
    }

    // ---- wallpaper selector ------------------------------------------------

    function openWallpaper(screenName: string): void {
        root.closePopout();
        root.sessionOpen = false;
        root.setupOpen = false;
        root.clipboardOpen = false;
        root.hideTrayTooltip("");
        root.wallpaperScreen = screenName;
        root.wallpaperOpen = true;
    }

    function toggleWallpaper(screenName: string): void {
        if (root.wallpaperOpen) root.closeWallpaper();
        else root.openWallpaper(screenName);
    }

    function closeWallpaper(): void {
        root.wallpaperOpen = false;
    }

    // ---- clipboard history (SUPER+X / clipvault) ---------------------------

    function openClipboard(screenName: string): void {
        root.closePopout();
        root.sessionOpen = false;
        root.wallpaperOpen = false;
        root.setupOpen = false;
        root.hideTrayTooltip("");
        root.clipboardScreen = screenName;
        root.clipboardOpen = true;
    }

    function toggleClipboard(screenName: string): void {
        if (root.clipboardOpen) root.closeClipboard();
        else root.openClipboard(screenName);
    }

    function closeClipboard(): void {
        root.clipboardOpen = false;
    }

    // ---- setup wizard ------------------------------------------------------

    function openSetup(screenName: string): void {
        root.closePopout();
        root.sessionOpen = false;
        root.wallpaperOpen = false;
        root.clipboardOpen = false;
        root.hideTrayTooltip("");
        root.setupScreen = screenName;
        root.setupOpen = true;
    }

    function closeSetup(): void {
        root.setupOpen = false;
    }

    function closeAll(): void {
        root.closePopout();
        root.closeSession();
        root.closeWallpaper();
        root.closeClipboard();
        root.closeSetup();
        root.hideTrayTooltip("");
    }

    function defaultScreenName(): string {
        if (Quickshell.screens.length === 0) return "";
        // Prefer the screen with keyboard focus, fall back to the first.
        const m = Hypr.focusedMonitor;
        if (m) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                const sm = Hypr.monitorFor(Quickshell.screens[i]);
                if (sm && sm.id === m.id) return Quickshell.screens[i].name;
            }
        }
        return Quickshell.screens[0].name;
    }

    // ---- startup / config watching ----------------------------------------

    function maybeOpenSetup(): void {
        if (root._startupChecked) return;
        if (!Config.loaded) return;
        root._startupChecked = true;
        if (Config.setup.needs_setup) {
            console.log("custom-bar: setup needed (" + (Config.setup.reasons || []).join("; ") + ")");
            root.openSetup(root.defaultScreenName());
        }
    }

    Connections {
        target: Config
        function onLoadedChanged(): void {
            root.maybeOpenSetup();
        }
        function onDataChanged(): void {
            // Bar moved while a popout is open: its anchor edge no longer
            // matches, so close it cleanly instead of misplacing it.
            if (root.activePopout !== "" && root.anchorSide !== Config.bar.position)
                root.closePopout();
            if (root.setupOpen && Config.loaded && !Config.setup.needs_setup && root._startupChecked) {
                // Config was fixed externally while the wizard is open.
                // Keep the wizard open if the user is mid-edit; nothing to do.
            }
        }
    }

    Component.onCompleted: {
        if (Quickshell.env("CUSTOM_BAR_FORCE_SETUP") === "1") {
            root.setupOpen = true;
            root.setupScreen = root.defaultScreenName();
            root._startupChecked = true;
        } else {
            bootstrapTimer.restart();
        }
    }

    Timer {
        id: bootstrapTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (Config.loaded) root.maybeOpenSetup();
            else bootstrapRetry.restart();
        }
    }
    Timer {
        id: bootstrapRetry
        interval: 400
        repeat: false
        onTriggered: {
            if (Config.loaded) root.maybeOpenSetup();
            else if (!root._startupChecked && bootstrapTries++ < 12) bootstrapTimer.restart();
        }
    }
    property int bootstrapTries: 0
}
