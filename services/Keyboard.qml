pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Keyboard layouts configured in Hyprland (event-driven via Hyprland IPC).
// Supports any XKB layout configured by the user, not only English/Arabic.
Singleton {
    id: root

    property var layouts: []
    property int activeIndex: 0
    property string mainKeyboard: ""
    property bool ready: false
    property string error: ""
    property string activeKeymap: ""
    property bool _pendingRefresh: false

    readonly property int count: layouts.length
    readonly property string currentLabel: (activeIndex >= 0 && activeIndex < layouts.length) ? layouts[activeIndex].label : "--"
    readonly property string currentName: (activeIndex >= 0 && activeIndex < layouts.length) ? layouts[activeIndex].name : "Keyboard layout"
    readonly property string currentCode: (activeIndex >= 0 && activeIndex < layouts.length) ? layouts[activeIndex].code : ""

    // Short labels for common XKB layout codes. Anything else falls back to
    // the first two letters of the code in uppercase.
    readonly property var labelMap: ({
        us: "EN", gb: "EN", au: "EN", nz: "EN", ca: "CA", ie: "EN",
        ara: "AR", ar: "AR", fa: "FA", ir: "FA", ur: "UR", pk: "UR", he: "HE", il: "HE",
        ru: "RU", ua: "UK", by: "BE", kz: "KK",
        de: "DE", at: "DE", ch: "CH", fr: "FR", be: "BE", es: "ES", latam: "ES",
        it: "IT", pt: "PT", br: "PT", nl: "NL", se: "SV", no: "NO", dk: "DA", fi: "FI",
        is: "IS", pl: "PL", cs: "CS", cz: "CS", sk: "SK", hu: "HU", ro: "RO", bg: "BG",
        gr: "EL", el: "EL", tr: "TR", hr: "HR", rs: "SR", si: "SL", lt: "LT", lv: "LV", ee: "ET",
        in: "IN", hi: "HI", bn: "BN", ta: "TA", te: "TE", th: "TH", vn: "VI",
        jp: "JA", kr: "KO", cn: "ZH", tw: "ZH", hk: "ZH", mn: "MN", ge: "KA", am: "AM",
    })

    readonly property var nameMap: ({
        us: "English (US)", gb: "English (UK)", au: "English (AU)", ca: "Canadian",
        ara: "Arabic", ar: "Arabic", fa: "Persian", ir: "Persian", ur: "Urdu",
        he: "Hebrew", il: "Hebrew", ru: "Russian", ua: "Ukrainian", by: "Belarusian",
        de: "German", at: "German (Austria)", ch: "Swiss", fr: "French", be: "Belgian",
        es: "Spanish", latam: "Spanish (Latin America)", it: "Italian", pt: "Portuguese",
        br: "Portuguese (Brazil)", nl: "Dutch", se: "Swedish", no: "Norwegian",
        dk: "Danish", fi: "Finnish", is: "Icelandic", pl: "Polish", cs: "Czech",
        cz: "Czech", sk: "Slovak", hu: "Hungarian", ro: "Romanian", bg: "Bulgarian",
        gr: "Greek", el: "Greek", tr: "Turkish", hr: "Croatian", rs: "Serbian",
        si: "Slovenian", lt: "Lithuanian", lv: "Latvian", ee: "Estonian",
        in: "Indian", hi: "Hindi", bn: "Bengali", ta: "Tamil", te: "Telugu",
        th: "Thai", vn: "Vietnamese", jp: "Japanese", kr: "Korean", cn: "Chinese",
        tw: "Chinese (Taiwan)", hk: "Chinese (Hong Kong)", mn: "Mongolian", ge: "Georgian",
    })

    function labelFor(code: string): string {
        const base = (code || "").toLowerCase().split(/[^a-z]/)[0] || "";
        if (base === "") return (code || "??").slice(0, 2).toUpperCase();
        return root.labelMap[base] || base.slice(0, 2).toUpperCase();
    }

    function nameFor(code: string, variant: string): string {
        const base = (code || "").toLowerCase().split(/[^a-z]/)[0] || "";
        const n = root.nameMap[base] || (code ? code.toUpperCase() : "Layout");
        return variant && variant !== "" ? (n + " (" + variant + ")") : n;
    }

    function parseDevices(jsonText: string): bool {
        let obj;
        try {
            obj = JSON.parse(jsonText);
        } catch (e) {
            return false;
        }
        const kbs = (obj && obj.keyboards) ? obj.keyboards : [];
        if (kbs.length === 0) return false;
        let main = null;
        for (let i = 0; i < kbs.length; i++) {
            if (kbs[i] && kbs[i].main === true) { main = kbs[i]; break; }
        }
        if (!main) main = kbs[0];
        root.mainKeyboard = main.name || "";
        const codes = String(main.layout || "").split(",").map(s => s.trim()).filter(s => s.length > 0);
        const variants = String(main.variant || "").split(",").map(s => s.trim());
        if (codes.length === 0) return false;
        const activeIdx = Math.max(0, Math.min(codes.length - 1, Number(main.active_layout_index) || 0));
        const activeName = main.active_keymap || "";
        const out = [];
        for (let i = 0; i < codes.length; i++) {
            const variant = variants[i] || "";
            let name = root.nameFor(codes[i], variant);
            if (i === activeIdx && activeName !== "") name = activeName;
            out.push({
                index: i,
                code: codes[i],
                variant: variant,
                label: root.labelFor(codes[i]),
                name: name,
            });
        }
        root.layouts = out;
        root.activeIndex = activeIdx;
        root.activeKeymap = activeName;
        root.ready = true;
        root.error = "";
        return true;
    }

    function parseOption(jsonText: string): bool {
        let obj;
        try { obj = JSON.parse(jsonText); } catch (e) { return false; }
        const codes = String(obj && obj.str ? obj.str : "").split(",").map(s => s.trim()).filter(s => s.length > 0);
        if (codes.length === 0) return false;
        const out = [];
        for (let i = 0; i < codes.length; i++) {
            out.push({ index: i, code: codes[i], variant: "", label: root.labelFor(codes[i]), name: root.nameFor(codes[i], "") });
        }
        root.layouts = out;
        root.activeIndex = Math.min(root.activeIndex, out.length - 1);
        root.ready = true;
        return true;
    }

    function refresh(): void {
        if (deviceProc.running) { root._pendingRefresh = true; return; }
        deviceProc.running = true;
    }

    function select(index: int): void {
        if (index < 0 || index >= root.layouts.length) return;
        if (selectProc.running) return;
        const prev = root.activeIndex;
        root.activeIndex = index; // optimistic
        selectProc.command = ["hyprctl", "switchxkblayout", "all", String(index)];
        selectProc.running = true;
        root._selectPrev = prev;
    }

    function cycle(): void {
        if (root.layouts.length < 2) return;
        root.select((root.activeIndex + 1) % root.layouts.length);
    }

    property int _selectPrev: 0

    function onActiveLayoutEvent(data: string): void {
        const idx = data.lastIndexOf(",");
        if (idx <= 0) return;
        const kb = data.slice(0, idx);
        const keymap = data.slice(idx + 1);
        if (root.mainKeyboard !== "" && kb !== root.mainKeyboard) return;
        root.activeKeymap = keymap;
        layoutDebounce.restart();
    }

    Process {
        id: deviceProc
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector { id: deviceOut; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            let ok = false;
            if (exitCode === 0) ok = root.parseDevices(deviceOut.text);
            if (!ok) {
                if (!optionProc.running) optionProc.running = true;
            }
            if (root._pendingRefresh) { root._pendingRefresh = false; layoutDebounce.restart(); }
        }
    }

    Process {
        id: optionProc
        command: ["hyprctl", "-j", "getoption", "input:kb_layout"]
        stdout: StdioCollector { id: optionOut; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && root.parseOption(optionOut.text)) {
                root.error = "";
            } else if (!root.ready) {
                root.error = "Could not read keyboard layouts from Hyprland";
            }
        }
    }

    Process {
        id: selectProc
        stdout: StdioCollector { id: selectOut; waitForEnd: true }
        stderr: StdioCollector { id: selectErr; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.activeIndex = root._selectPrev;
                root.error = selectErr.text.trim() || "Could not switch keyboard layout";
            } else {
                root.error = "";
                layoutDebounce.restart();
            }
        }
    }

    Timer {
        id: layoutDebounce
        interval: 90
        repeat: false
        onTriggered: root.refresh()
    }

    Connections {
        target: Hypr
        function onRawEvent(event): void {
            if (event.name === "activelayout") root.onActiveLayoutEvent(event.data);
            else if (event.name === "configreloaded") layoutDebounce.restart();
        }
    }

    Component.onCompleted: root.refresh()
}
