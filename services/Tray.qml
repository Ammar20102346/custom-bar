pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// System tray (StatusNotifierItem) bridge. Exposes the live SNI item list and
// normalises icon references (theme names, `name?path=...` entries, file paths
// and already-resolved URLs) into something QtQuick can display.
Singleton {
    id: root

    readonly property var items: SystemTray.items ? SystemTray.items.values : []
    readonly property int count: items.length

    function iconUrl(icon: string): string {
        if (!icon) return "";
        let s = String(icon);
        if (s.indexOf("?path=") >= 0) {
            const idx = s.indexOf("?path=");
            const name = s.slice(0, idx);
            const dir = s.slice(idx + 6);
            const file = name.slice(name.lastIndexOf("/") + 1);
            const themed = Quickshell.iconPath(file, true);
            if (themed) return themed;
            const cleanDir = dir.replace(/\/+$/, "");
            return "file://" + cleanDir + "/" + file;
        }
        if (s.startsWith("/")) return "file://" + s;
        if (/^(file:|image:|qrc:|data:)/.test(s)) return s;
        const resolved = Quickshell.iconPath(s, true);
        if (resolved) return resolved;
        return Quickshell.iconPath(s, "image-missing") || "";
    }

    function itemIcon(item): string {
        return item && item.icon ? root.iconUrl(item.icon) : "";
    }

    function itemLabel(item): string {
        if (!item) return "Tray item";
        return item.title || item.tooltipTitle || item.id || "Tray item";
    }

    function itemDescription(item): string {
        if (!item) return "";
        const t = root.itemLabel(item);
        const d = item.tooltipDescription || "";
        return d === t ? "" : d;
    }
}
