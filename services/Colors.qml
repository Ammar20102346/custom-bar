pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Pywal palette source of truth: ~/.cache/wal/colors.json (watched safely).
// Maps Pywal colors to semantic, contrast-checked properties and animates
// color transitions. Falls back to a readable built-in palette if missing.
Singleton {
    id: root

    readonly property string walPath: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "/") + "/.cache")) + "/wal/colors.json"

    property color background: "#15181d"
    property color foreground: "#e6e8ec"
    property color surface: "#1e232a"
    property color surfaceHigh: "#272d36"
    property color accent: "#d9b26f"
    property color accentForeground: "#1a1408"
    property color muted: "#9aa1ad"
    property color border: "#3a4250"
    property color warning: "#e6b450"
    property color error: "#f07178"
    property color success: "#8fd18c"
    // Additional Pywal hues (color1..color6), contrast-adjusted for icon use.
    property color hue1: "#e06c75"
    property color hue2: "#98c379"
    property color hue3: "#e5c07b"
    property color hue4: "#61afef"
    property color hue5: "#c678dd"
    property color hue6: "#56b6c2"
    property color shadow: "#000000"
    property color scrim: "#000000"

    property bool usingFallback: true
    property var raw: ({})
    property int generation: 0
    property bool _loadRetryPending: false

    readonly property int animDuration: Config.animMs

    Behavior on background { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on foreground { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on surface { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on surfaceHigh { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on accent { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on accentForeground { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on muted { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on border { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on warning { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on error { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on success { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue1 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue2 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue3 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue4 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue5 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }
    Behavior on hue6 { ColorAnimation { duration: root.animDuration; easing.type: Easing.InOutQuad } }

    // ---- color helpers -----------------------------------------------------

    function withAlpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function mix(a: color, b: color, t: real): color {
        return Qt.rgba(
            a.r + (b.r - a.r) * t,
            a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t,
            1.0
        );
    }

    function _linear(v: real): real {
        return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    }

    function luminance(c: color): real {
        return 0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);
    }

    function contrast(a: color, b: color): real {
        const la = luminance(a), lb = luminance(b);
        const hi = Math.max(la, lb), lo = Math.min(la, lb);
        return (hi + 0.05) / (lo + 0.05);
    }

    function saturation(c: color): real {
        const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b);
        return mx === 0 ? 0 : (mx - mn) / mx;
    }

    // Blend `fg` toward white or black until it reaches `minRatio` against `bg`.
    function ensureContrast(fg: color, bg: color, minRatio: real): color {
        if (contrast(fg, bg) >= minRatio) return fg;
        const towardWhite = Qt.rgba(1, 1, 1, 1);
        const towardBlack = Qt.rgba(0, 0, 0, 1);
        const target = contrast(towardWhite, bg) >= contrast(towardBlack, bg) ? towardWhite : towardBlack;
        for (let i = 1; i <= 20; i++) {
            const c = mix(fg, target, i / 20);
            if (contrast(c, bg) >= minRatio) return c;
        }
        return target;
    }

    function _parseHex(s): var {
        if (typeof s !== "string") return null;
        const t = s.trim();
        if (!/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(t)) return null;
        return Qt.color(t);
    }

    function _candidate(c, fallback): color {
        return c !== null ? c : fallback;
    }

    function toUrl(path: string): string {
        if (!path) return "";
        const parts = path.split("/");
        for (let i = 0; i < parts.length; i++) parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }

    // ---- palette loading ---------------------------------------------------

    function loadFromJson(rawText: string): void {
        let obj;
        try {
            obj = JSON.parse(rawText);
        } catch (e) {
            // Possibly a partially written file: retry shortly.
            if (!root._loadRetryPending) {
                root._loadRetryPending = true;
                retryTimer.restart();
            }
            return;
        }
        if (!obj || typeof obj !== "object" || !obj.special || typeof obj.special !== "object" || !obj.colors || typeof obj.colors !== "object")
            return;
        try {
            root.applyPalette(obj);
        } catch (e) {
            console.warn("custom-bar: palette parse error: " + e);
        }
    }

    function applyPalette(obj: var): void {
        const sp = obj.special, cols = obj.colors;
        const fbBg = Qt.color("#15181d"), fbFg = Qt.color("#e6e8ec");
        let bg = _candidate(_parseHex(sp.background), _candidate(_parseHex(cols.color0), fbBg));
        const fgRaw = _candidate(_parseHex(sp.foreground), _candidate(_parseHex(cols.color7), fbFg));
        const surface = mix(bg, fgRaw, 0.075);
        const surfaceHigh = mix(bg, fgRaw, 0.14);
        const fg = ensureContrast(fgRaw, bg, 7.0);

        // Choose the most expressive Pywal color as the accent.
        let best = null, bestScore = -1;
        for (let i = 1; i <= 6; i++) {
            const c = _parseHex(cols["color" + i]);
            if (c === null) continue;
            const con = contrast(c, bg);
            if (con < 1.35) continue;
            const score = saturation(c) * 1.15 + Math.min(con, 8) * 0.055;
            if (score > bestScore) {
                bestScore = score;
                best = c;
            }
        }
        let accent = best !== null ? best : Qt.color("#d9b26f");
        accent = ensureContrast(accent, surface, 4.2);
        accent = ensureContrast(accent, bg, 4.2);

        const accentFg = contrast(Qt.rgba(0, 0, 0, 1), accent) >= contrast(Qt.rgba(1, 1, 1, 1), accent)
            ? Qt.rgba(0.05, 0.05, 0.06, 1) : Qt.rgba(1, 1, 1, 1);
        const muted = ensureContrast(mix(fg, bg, 0.42), surface, 4.5);
        const border = mix(bg, accent, 0.32);

        const warning = ensureContrast(_candidate(_parseHex(cols.color3), Qt.color("#e6b450")), surface, 4.5);
        const error = ensureContrast(_candidate(_parseHex(cols.color1), Qt.color("#f07178")), surface, 4.5);
        const success = ensureContrast(_candidate(_parseHex(cols.color2), Qt.color("#8fd18c")), surface, 4.5);

        root.raw = obj;
        root.usingFallback = false;
        root.background = bg;
        root.foreground = fg;
        root.surface = surface;
        root.surfaceHigh = surfaceHigh;
        root.accent = accent;
        root.accentForeground = accentFg;
        root.muted = muted;
        root.border = border;
        root.warning = warning;
        root.error = error;
        root.success = success;

        const hueFallbacks = ["#e06c75", "#98c379", "#e5c07b", "#61afef", "#c678dd", "#56b6c2"];
        const hues = [];
        for (let hi = 1; hi <= 6; hi++) {
            let hc = _candidate(_parseHex(cols["color" + hi]), Qt.color(hueFallbacks[hi - 1]));
            hc = ensureContrast(hc, surface, 4.2);
            hc = ensureContrast(hc, bg, 3.6);
            hues[hi] = hc;
        }
        root.hue1 = hues[1];
        root.hue2 = hues[2];
        root.hue3 = hues[3];
        root.hue4 = hues[4];
        root.hue5 = hues[5];
        root.hue6 = hues[6];
        root.generation++;
    }

    function reload(): void {
        paletteFile.reload();
    }

    FileView {
        id: paletteFile
        path: root.walPath
        watchChanges: true
        onFileChanged: {
            root._loadRetryPending = false;
            reload();
        }
        onLoaded: root.loadFromJson(text())
        onLoadFailed: error => {
            // Missing palette: keep the readable fallback; watchChanges will
            // pick the file up when Pywal writes it.
        }
    }

    Timer {
        id: retryTimer
        interval: 150
        repeat: false
        onTriggered: {
            root._loadRetryPending = false;
            paletteFile.reload();
        }
    }

    Component.onCompleted: {
        // Apply fallback derivation immediately so colors are consistent even
        // before colors.json has been loaded.
        root.surface = mix(root.background, root.foreground, 0.075);
        root.surfaceHigh = mix(root.background, root.foreground, 0.14);
        root.border = mix(root.background, root.accent, 0.32);
    }
}
