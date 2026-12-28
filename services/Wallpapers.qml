pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Wallpaper selector backend: listing, cached thumbnails, apply pipeline
// (via shellctl: awww + pywal -n + live palette refresh) and restore.
Singleton {
    id: root

    property var items: []
    property bool loading: false
    property bool loadedOnce: false
    property bool truncated: false
    property string error: ""
    property string directory: ""
    property var thumbs: ({}) // original path -> thumbnail path ("" = unavailable)
    property var pendingThumbs: ({})
    property var _thumbQueue: []
    property bool _thumbBusy: false
    property string _thumbCurrent: ""
    property bool applying: false
    property string applyError: ""
    property string lastApplied: ""
    property bool restoring: false
    property int generation: 0
    property string _pendingPath: ""
    readonly property int applyDelayMs: 220

    signal applied(string image)
    signal refreshed()

    function toUrl(path: string): string {
        if (!path) return "";
        const parts = path.split("/");
        for (let i = 0; i < parts.length; i++) parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }

    function refresh(): void {
        if (listProc.running) { root._refreshAgain = true; return; }
        const dir = Config.wallpaper.directory || "";
        root.directory = dir;
        if (dir === "") {
            root.items = [];
            root.error = "No wallpaper folder configured";
            root.loading = false;
            root.loadedOnce = true;
            root.generation++;
            return;
        }
        root.loading = true;
        root.error = "";
        root.thumbs = ({});
        root.pendingThumbs = ({});
        root._thumbQueue = [];
        listProc.command = [
            Config.shellctlPath, "images", dir,
            "--recursive", Config.wallpaper.recursive ? "true" : "false",
            "--json",
        ];
        listProc.running = true;
    }

    property bool _refreshAgain: false

    function requestThumb(path: string): void {
        if (!path) return;
        if (root.thumbs[path] !== undefined) return;
        if (root.pendingThumbs[path]) return;
        const pend = Object.assign({}, root.pendingThumbs);
        pend[path] = true;
        root.pendingThumbs = pend;
        root._thumbQueue.push(path);
        root._pumpThumbs();
    }

    function _pumpThumbs(): void {
        if (root._thumbBusy || thumbProc.running) return;
        if (root._thumbQueue.length === 0) return;
        const path = root._thumbQueue.shift();
        root._thumbCurrent = path;
        root._thumbBusy = true;
        thumbProc.command = [Config.shellctlPath, "thumb", path, "--json"];
        thumbProc.running = true;
    }

    // Starts the wallpaper pipeline shortly after being called so the
    // selector UI can animate away first; the wallpaper then changes.
    function apply(path: string): void {
        if (root.applying || !path) return;
        root.applying = true;
        root.applyError = "";
        root._pendingPath = path;
        applyDelay.restart();
    }

    Timer {
        id: applyDelay
        interval: root.applyDelayMs
        repeat: false
        onTriggered: {
            const path = root._pendingPath;
            root._pendingPath = "";
            if (path === "") { root.applying = false; return; }
            applyProc.command = [Config.shellctlPath, "wallpaper", path, "--json"];
            applyProc.running = true;
        }
    }

    function restoreLast(): void {
        if (root.restoring) return;
        root.restoring = true;
        restoreProc.running = true;
    }

    function _onListDone(code: int, text: string, err: string): void {
        root.loading = false;
        root.loadedOnce = true;
        if (code === 0) {
            try {
                const obj = JSON.parse(text);
                if (obj && obj.ok) {
                    root.items = obj.images || [];
                    root.truncated = obj.truncated === true;
                    root.error = "";
                } else {
                    root.items = [];
                    root.error = (obj && obj.error) ? obj.error : "Could not scan the wallpaper folder";
                }
            } catch (e) {
                root.items = [];
                root.error = "Unexpected output while scanning wallpapers";
            }
        } else {
            root.items = [];
            root.error = err.trim() || "Could not scan the wallpaper folder";
        }
        root.generation++;
        root.refreshed();
        if (root._refreshAgain) {
            root._refreshAgain = false;
            root.refresh();
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector { id: listOut; waitForEnd: true }
        stderr: StdioCollector { id: listErr; waitForEnd: true }
        onExited: (code, status) => root._onListDone(code, listOut.text, listErr.text)
    }

    Process {
        id: thumbProc
        stdout: StdioCollector { id: thumbOut; waitForEnd: true }
        stderr: StdioCollector { id: thumbErr; waitForEnd: true }
        onExited: (code, status) => {
            const path = root._thumbCurrent;
            let result = "";
            if (code === 0) {
                try {
                    const obj = JSON.parse(thumbOut.text);
                    if (obj && obj.ok && obj.path) result = obj.path;
                } catch (e) {}
            }
            if (path !== "") {
                const t = Object.assign({}, root.thumbs);
                t[path] = result;
                root.thumbs = t;
                const p = Object.assign({}, root.pendingThumbs);
                delete p[path];
                root.pendingThumbs = p;
            }
            root._thumbBusy = false;
            root._thumbCurrent = "";
            // Defer starting the next process so it starts after this one's
            // onExited handler has fully completed (avoids a stalled queue).
            Qt.callLater(root._pumpThumbs);
        }
    }

    Process {
        id: applyProc
        stdout: StdioCollector { id: applyOut; waitForEnd: true }
        stderr: StdioCollector { id: applyErr; waitForEnd: true }
        onExited: (code, status) => {
            root.applying = false;
            let ok = false;
            let msg = "";
            let image = "";
            try {
                const obj = JSON.parse(applyOut.text);
                ok = obj && obj.ok === true;
                msg = (obj && obj.error) ? obj.error : "";
                image = (obj && obj.image) ? obj.image : "";
            } catch (e) {
                msg = applyErr.text.trim() || "Unexpected response from shellctl";
            }
            if (ok) {
                root.applyError = "";
                root.lastApplied = image;
                Colors.reload();
                root.applied(image);
            } else {
                root.applyError = msg || applyErr.text.trim() || "Could not apply wallpaper";
            }
        }
    }

    Process {
        id: restoreProc
        command: [Config.shellctlPath, "wallpaper-restore", "--json"]
        stdout: StdioCollector { id: restoreOut; waitForEnd: true }
        stderr: StdioCollector { id: restoreErr; waitForEnd: true }
        onExited: (code, status) => {
            root.restoring = false;
            if (code === 0) {
                try {
                    const obj = JSON.parse(restoreOut.text);
                    if (obj && obj.ok && (obj.restored || obj.already || obj.palette)) Colors.reload();
                } catch (e) {}
            }
        }
    }
}
