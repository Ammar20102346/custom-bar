pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../components/Icons.js" as Icons

// Brightness with automatic backend detection:
//   1. brightnessctl (only if a real "backlight" class device exists)
//   2. ddcutil (external monitors, VCP 10)
//   3. unavailable (clear state, no fake slider)
// DDC/CI updates are debounced and polling is slow/cached to stay responsive.
Singleton {
    id: root

    // "detecting" | "backlight" | "ddc" | "unavailable"
    property string backend: "detecting"
    property real percent: 0
    property int rawCurrent: 0
    property int rawMax: 100
    property string device: ""
    property int ddcDisplay: 0
    property string label: ""
    property string lastError: ""
    property bool setting: false
    property bool _pendingSet: false
    property real _pendingPercent: 0
    property bool _pollWanted: false

    readonly property bool available: backend === "backlight" || backend === "ddc"
    readonly property int stepPercent: Math.max(1, Math.round(Config.brightness.step))
    readonly property string iconName: !available ? (backend === "detecting" ? "brightness-low" : "brightness-off") : (percent < 34 ? "brightness-low" : "brightness")
    readonly property string icon: Icons.brightnessHigh
    readonly property string backendLabel: backend === "ddc" ? ("DDC/CI · " + label)
        : backend === "backlight" ? ("Backlight · " + label)
        : backend === "detecting" ? "Detecting…" : "Unavailable"
    readonly property string unavailableReason: "No backlight device was found with brightnessctl, and no DDC/CI monitor responded to ddcutil (VCP 10)."

    property int _setSeq: 0

    // ---- detection ---------------------------------------------------------

    function detect(): void {
        if (detectRunning) return;
        root.backend = "detecting";
        root.lastError = "";
        backlightListProc.running = true;
    }

    property bool detectRunning: false

    function parseBacklightList(text: string): bool {
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line === "") continue;
            const parts = line.split(",");
            if (parts.length < 5) continue;
            const dev = parts[0], cls = parts[1];
            if (cls !== "backlight") continue;
            root.backend = "backlight";
            root.device = dev;
            root.rawCurrent = Number(parts[2]) || 0;
            root.rawMax = Math.max(1, Number(parts[4]) || 1);
            root.percent = Math.max(0, Math.min(100, Math.round((root.rawCurrent / root.rawMax) * 100)));
            root.label = dev;
            root.lastError = "";
            root.detectRunning = false;
            root._pollWanted = false;
            return true;
        }
        return false;
    }

    function parseDdcDetect(text: string): bool {
        // Output blocks: "Display N" / "I2C bus: ..." / "DRM connector: card1-HDMI-A-1" / "Monitor: VENDOR:Model:Serial"
        const lines = text.split("\n");
        const displays = [];
        let cur = null;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            let m = line.match(/^Display\s+(\d+)/);
            if (m) {
                cur = { display: Number(m[1]), connector: "", monitor: "" };
                displays.push(cur);
                continue;
            }
            if (!cur) continue;
            m = line.match(/^DRM connector:\s*(\S+)/);
            if (m) { cur.connector = m[1]; continue; }
            m = line.match(/^Monitor:\s*(.*)$/);
            if (m) { cur.monitor = m[1].trim(); continue; }
        }
        if (displays.length === 0) return false;
        // Prefer a display whose DRM connector matches an active Hyprland monitor.
        let chosen = displays[0];
        const mons = Hypr.monitors;
        for (let d = 0; d < displays.length; d++) {
            const conn = displays[d].connector.replace(/^card\d+-/, "");
            for (let k = 0; k < mons.length; k++) {
                if (mons[k] && mons[k].name === conn) { chosen = displays[d]; break; }
            }
        }
        root._ddcChosen = chosen;
        return true;
    }

    property var _ddcChosen: null

    function _finishUnavailable(reason: string): void {
        root.backend = "unavailable";
        root.label = "";
        root.lastError = reason;
        root.detectRunning = false;
        root._pollWanted = false;
    }

    Process {
        id: backlightListProc
        command: ["brightnessctl", "-l", "-m"]
        stdout: StdioCollector { id: backlightOut; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            let ok = false;
            if (exitCode === 0) ok = root.parseBacklightList(backlightOut.text);
            if (!ok) {
                root.detectRunning = true;
                ddcDetectProc.running = true;
            }
        }
    }

    Process {
        id: ddcDetectProc
        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector { id: ddcDetectOut; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && root.parseDdcDetect(ddcDetectOut.text) && root._ddcChosen) {
                root.ddcDisplay = root._ddcChosen.display;
                const mon = root._ddcChosen.monitor || "";
                const parts = mon.split(":");
                const model = parts.length >= 2 ? parts[1].trim() : mon;
                root.label = "Display " + root.ddcDisplay + (model !== "" ? " · " + model : "");
                root.backend = "ddc";
                root.lastError = "";
                root.detectRunning = false;
                // Probe brightness immediately; if VCP 10 is unsupported, mark unavailable.
                root.refreshNow();
            } else {
                root._finishUnavailable(root.unavailableReason);
            }
        }
    }

    // ---- reading / writing -------------------------------------------------

    function parseGet(text: string): bool {
        // brightnessctl info: device,class,current,percent,max
        // ddcutil getvcp --brief: VCP 10 C <current> <max>
        if (root.backend === "backlight") {
            const parts = text.trim().split(",");
            if (parts.length < 5) return false;
            root.rawCurrent = Number(parts[2]) || 0;
            root.rawMax = Math.max(1, Number(parts[4]) || 1);
            root.percent = Math.max(0, Math.min(100, Math.round((root.rawCurrent / root.rawMax) * 100)));
            return true;
        }
        const m = text.match(/VCP\s+10\s+\w+\s+(\d+)\s+(\d+)/);
        if (!m) return false;
        root.rawCurrent = Number(m[1]);
        root.rawMax = Math.max(1, Number(m[2]));
        root.percent = Math.max(0, Math.min(100, Math.round((root.rawCurrent / root.rawMax) * 100)));
        return true;
    }

    function refreshNow(): void {
        if (root.backend !== "backlight" && root.backend !== "ddc") return;
        if (getProc.running || root.setting || setDebounce.running) {
            root._pollWanted = true;
            return;
        }
        getProc.running = true;
    }

    function _pollIfIdle(): void {
        if (!root.available || root.setting) return;
        if (getProc.running || setDebounce.running || setProc.running) return;
        getProc.running = true;
    }

    function setPercent(p: real): void {
        if (!root.available) return;
        const clamped = Math.max(1, Math.min(100, p));
        root.percent = clamped;
        root._pendingPercent = clamped;
        root._pendingSet = true;
        setDebounce.restart();
    }

    function step(delta: real): void {
        if (!root.available) return;
        root.setPercent(Math.max(1, Math.min(100, Math.round(root.percent) + delta)));
    }

    function _applyPending(): void {
        if (!root._pendingSet || !root.available) return;
        if (setProc.running) return;
        root._pendingSet = false;
        const p = root._pendingPercent;
        const raw = Math.max(1, Math.round((p / 100) * root.rawMax));
        root.setting = true;
        root._setSeq++;
        if (root.backend === "backlight") {
            setProc.command = ["brightnessctl", "-d", root.device, "-q", "set", String(raw)];
        } else {
            setProc.command = ["ddcutil", "-d", String(root.ddcDisplay), "--sleep-multiplier", "0.2", "setvcp", "10", String(raw)];
        }
        setProc.running = true;
    }

    Process {
        id: getProc
        command: root.backend === "backlight"
            ? ["brightnessctl", "-m", "-d", root.device, "info"]
            : ["ddcutil", "-d", String(root.ddcDisplay), "getvcp", "10", "--brief"]
        stdout: StdioCollector { id: getOut; waitForEnd: true }
        stderr: StdioCollector { id: getErr; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            const ok = exitCode === 0 && root.parseGet(getOut.text);
            if (!ok && root.backend === "ddc" && root._firstProbe) {
                // Display responded to detect but not to VCP 10: unavailable.
                root._finishUnavailable("This monitor does not support DDC/CI brightness (VCP 10).");
            } else if (!ok) {
                root.lastError = getErr.text.trim();
            } else {
                root.lastError = "";
                root._firstProbe = false;
            }
            if (root._pollWanted) {
                root._pollWanted = false;
                if (!setProc.running && !setDebounce.running) pollDelay.restart();
            }
        }
    }

    property bool _firstProbe: true

    Process {
        id: setProc
        stdout: StdioCollector { id: setOut; waitForEnd: true }
        stderr: StdioCollector { id: setErr; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            root.setting = false;
            if (exitCode !== 0) {
                root.lastError = setErr.text.trim() || "Brightness change failed";
                // Re-sync with the real hardware value.
                root._pendingSet = false;
                pollDelay.restart();
            } else if (root._pendingSet) {
                setDebounce.restart();
            } else {
                // Optional verification after DDC set settles (cheap, cached).
                resyncTimer.restart();
            }
        }
    }

    Timer {
        id: setDebounce
        interval: 180
        repeat: false
        onTriggered: root._applyPending()
    }

    Timer {
        id: resyncTimer
        interval: 700
        repeat: false
        onTriggered: root._pollIfIdle()
    }

    Timer {
        id: pollDelay
        interval: 250
        repeat: false
        onTriggered: root._pollIfIdle()
    }

    // Slow background poll (15s) so external changes are noticed without DDC lag.
    Timer {
        interval: 15000
        running: root.available
        repeat: true
        onTriggered: {
            if (root.available && !root.setting && !setDebounce.running && !root._pendingSet)
                root._pollIfIdle();
        }
    }

    Component.onCompleted: root.detect()
}
