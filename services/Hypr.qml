pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Thin wrapper around Quickshell.Hyprland (IPC + events, no polling).
// Handles both Hyprland 0.57+ Lua configs and legacy dispatcher syntax.
Singleton {
    id: root

    readonly property bool usingLua: Hyprland.usingLua
    readonly property var workspaces: Hyprland.workspaces ? Hyprland.workspaces.values : []
    readonly property var monitors: Hyprland.monitors ? Hyprland.monitors.values : []
    readonly property var toplevels: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var focusedWorkspace: Hyprland.focusedWorkspace
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property var activeToplevel: Hyprland.activeToplevel

    signal rawEvent(var event)

    Connections {
        target: Hyprland
        function onRawEvent(event): void {
            root.rawEvent(event);
        }
    }

    function monitorFor(screen): var {
        if (!screen) return null;
        return Hyprland.monitorFor(screen);
    }

    function dispatch(request: string): void {
        if (request) Hyprland.dispatch(request);
    }

    function workspace(id: int): void {
        if (usingLua) root.dispatch("hl.dsp.focus({ workspace = " + Number(id) + " })");
        else root.dispatch("workspace " + Number(id));
    }

    // dir > 0: next existing workspace; dir < 0: previous.
    function workspaceCycle(dir: int): void {
        const sel = dir > 0 ? "e+1" : "e-1";
        if (usingLua) root.dispatch('hl.dsp.focus({ workspace = "' + sel + '" })');
        else root.dispatch("workspace " + sel);
    }

    function activeWorkspaceId(screen): int {
        const mon = root.monitorFor(screen);
        if (mon && mon.activeWorkspace) return mon.activeWorkspace.id;
        return -1;
    }

    // Workspaces to display: all existing workspaces (id > 0) plus empty slots
    // for ids 1..max(5, highest existing) so empty workspaces are visible and
    // clickable. Returns lightweight descriptors { id }.
    function visibleWorkspaces(): var {
        let maxId = 0;
        const existing = {};
        const list = root.workspaces;
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            if (!w || w.id <= 0) continue;
            existing[w.id] = true;
            if (w.id > maxId) maxId = w.id;
        }
        const count = Math.max(5, maxId);
        const out = [];
        for (let id = 1; id <= count; id++) out.push({ id: id, exists: existing[id] === true });
        return out;
    }

    function workspaceHasWindows(wsId: int): bool {
        const list = root.toplevels;
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t && t.workspace && t.workspace.id === wsId) return true;
        }
        return false;
    }

    function workspaceUrgent(wsId: int): bool {
        const list = root.toplevels;
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (t && t.urgent && t.workspace && t.workspace.id === wsId) return true;
        }
        const listW = root.workspaces;
        for (let j = 0; j < listW.length; j++) {
            if (listW[j] && listW[j].id === wsId && listW[j].urgent) return true;
        }
        return false;
    }
}
