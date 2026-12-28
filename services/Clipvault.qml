pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history backend for the custom-bar clipboard popout (SUPER+X).
// Talks to the user's clipvault CLI (clipvault list/copy) directly, so the
// popup works standalone without any external shell integration.
Singleton {
    id: root

    property bool loading: false
    property bool loadedOnce: false
    property bool copying: false
    property string error: ""
    property string copyError: ""
    property var items: []
    property int total: 0

    signal copied(int id)

    function refresh(): void {
        if (listProc.running) return;
        root.loading = true;
        root.error = "";
        listProc.running = true;
    }

    function copyItem(id: int): void {
        if (copyProc.running) return;
        root.copying = true;
        root.copyError = "";
        copyProc.targetId = id;
        copyProc.command = ["clipvault", "copy", String(id)];
        copyProc.running = true;
    }

    function relativeTime(ms): string {
        if (!ms || ms <= 0) return "";
        const now = Date.now();
        const diff = Math.max(0, now - ms);
        const sec = Math.floor(diff / 1000);
        if (sec < 10) return "just now";
        if (sec < 60) return sec + " sec ago";
        const min = Math.floor(sec / 60);
        if (min < 60) return min + (min === 1 ? " min ago" : " min ago");
        const hours = Math.floor(min / 60);
        if (hours < 24) return hours + (hours === 1 ? " hour ago" : " hours ago");
        const d = new Date(ms);
        const pad2 = n => (n < 10 ? "0" : "") + n;
        return d.getFullYear() === new Date(now).getFullYear()
            ? pad2(d.getDate()) + "/" + pad2(d.getMonth() + 1) + " " + pad2(d.getHours()) + ":" + pad2(d.getMinutes())
            : d.getFullYear() + "/" + pad2(d.getMonth() + 1) + "/" + pad2(d.getDate());
    }

    function formatBytes(n): string {
        if (n === null || n === undefined || !isFinite(n)) return "";
        if (n < 1024) return Math.round(n) + " B";
        const units = ["KiB", "MiB", "GiB", "TiB"];
        let v = n, i = -1;
        do { v /= 1024; i++; } while (v >= 1024 && i < units.length - 1);
        return (v >= 10 ? v.toFixed(0) : v.toFixed(1)) + " " + units[i];
    }

    function imageTitle(info): string {
        if (!info) return "Image";
        const fmt = String(info.format || "image").toUpperCase();
        return fmt + " · " + info.width + "×" + info.height;
    }

    function itemTitle(item): string {
        if (!item) return "";
        if (item.kind === "image") {
            return root.imageTitle(item.image);
        }
        const p = String(item.preview || "").replace(/\s+/g, " ").trim();
        return p !== "" ? p : "(empty text)";
    }

    function itemMeta(item): string {
        if (!item) return "";
        const parts = [];
        if (item.kind === "image" && item.image) parts.push(root.formatBytes(item.image.byte_size));
        else parts.push(root.formatBytes(item.byte_size));
        const t = root.relativeTime(item.last_used_at_ms || item.created_at_ms);
        if (t !== "") parts.push(t);
        if (item.use_count > 1) parts.push("used " + item.use_count + "×");
        return parts.filter(x => x && x !== "0 B").join(" · ");
    }

    Process {
        id: listProc
        command: ["clipvault", "list", "--json", "--limit", "200"]
        stdout: StdioCollector { id: listOut; waitForEnd: true }
        stderr: StdioCollector { id: listErr; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            root.loading = false;
            if (exitCode !== 0) {
                root.error = listErr.text.trim() || "clipvault is not available";
                root.items = [];
                root.loadedOnce = true;
                return;
            }
            try {
                const obj = JSON.parse(listOut.text);
                root.items = Array.isArray(obj.items) ? obj.items : [];
                root.total = Number(obj.total) || root.items.length;
                root.error = "";
                root.loadedOnce = true;
            } catch (e) {
                root.error = "Could not parse clipboard history output";
            }
        }
    }

    Process {
        id: copyProc
        property int targetId: -1
        stdout: StdioCollector { id: copyOut; waitForEnd: true }
        stderr: StdioCollector { id: copyErr; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            root.copying = false;
            if (exitCode === 0) {
                root.copyError = "";
                root.copied(copyProc.targetId);
            } else {
                root.copyError = copyErr.text.trim() || "Could not copy item";
                root.error = root.copyError;
            }
        }
    }
}
