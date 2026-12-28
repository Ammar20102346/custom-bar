pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Loads the Lua-generated runtime.json and reacts to live changes.
// config.lua is watched directly as well: when it changes, shellctl rebuilds
// runtime.json, which is picked up here and applied live without a restart.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property string xdgConfig: Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")
    readonly property string xdgState: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    readonly property string xdgCache: Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")
    readonly property string rootDir: Quickshell.shellDir
    readonly property string stateDir: xdgState + "/custom-bar"
    readonly property string cacheDir: xdgCache + "/custom-bar"
    readonly property string thumbsDir: cacheDir + "/thumbs"
    readonly property string runtimePath: stateDir + "/runtime.json"
    readonly property string shellctlPath: rootDir + "/shellctl"
    readonly property string configLuaPath: rootDir + "/config.lua"
    readonly property string walColorsPath: xdgCache + "/wal/colors.json"
    readonly property string hyprlandLuaPath: xdgConfig + "/hypr/hyprland.lua"

    readonly property var defaults: ({
        bar: {
            position: "left",
            thickness: 52,
            margin: 8,
            radius: 18,
            opacity: 0.92,
            auto_hide: false,
            icon_size: 20,
        },
        animations: {
            enabled: true,
            duration: 200,
            reduced_motion: false,
        },
        clock: {
            hour_12: true,
            show_seconds: false,
            hijri_enabled: true,
            hijri_day_adjustment: 0,
        },
        workspaces: {
            scroll: true,
            show_numbers: false,
        },
        wallpaper: {
            directory: "",
            shortcut: "",
            recursive: true,
        },
        volume: {
            max: 100,
            step: 5,
        },
        brightness: {
            step: 5,
        },
        keyboard: {
            click_to_cycle: false,
        },
        setup: {
            needs_setup: false,
            reasons: [],
            directory_ok: false,
            image_count: 0,
            shortcut_valid: false,
            shortcut_conflict: false,
            shortcut_suggestions: [],
        },
        session: {
            logout_argv: ["hyprctl", "dispatch", "hl.dsp.exit()"],
            logout_kind: "hyprland-lua",
            restart_argv: ["systemctl", "reboot"],
            shutdown_argv: ["systemctl", "poweroff"],
        },
        paths: {},
        warnings: [],
    })

    property var data: defaults
    property bool loaded: false
    property string lastError: ""
    property bool buildRunning: false
    property bool buildAgain: false
    property int buildFailures: 0
    property bool _bootstrapped: false

    readonly property var bar: data.bar
    readonly property var animations: data.animations
    readonly property var clock: data.clock
    readonly property var workspaces: data.workspaces
    readonly property var wallpaper: data.wallpaper
    readonly property var volume: data.volume
    readonly property var brightness: data.brightness
    readonly property var keyboard: data.keyboard
    readonly property var setup: data.setup
    readonly property var session: data.session
    readonly property var warnings: data.warnings || []

    readonly property string position: bar.position
    readonly property bool isVertical: position === "left" || position === "right"
    readonly property int animMs: (animations.enabled && !animations.reduced_motion) ? Math.round(animations.duration) : 0
    readonly property bool reducedMotion: animations.reduced_motion || !animations.enabled

    function parseRuntime(raw: string): void {
        try {
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object" || obj.version !== 1)
                throw new Error("unsupported runtime.json format");
            const d = root.defaults;
            root.data = {
                bar: Object.assign({}, d.bar, obj.bar || {}),
                animations: Object.assign({}, d.animations, obj.animations || {}),
                clock: Object.assign({}, d.clock, obj.clock || {}),
                workspaces: Object.assign({}, d.workspaces, obj.workspaces || {}),
                wallpaper: Object.assign({}, d.wallpaper, obj.wallpaper || {}),
                volume: Object.assign({}, d.volume, obj.volume || {}),
                brightness: Object.assign({}, d.brightness, obj.brightness || {}),
                keyboard: Object.assign({}, d.keyboard, obj.keyboard || {}),
                setup: Object.assign({}, d.setup, obj.setup || {}),
                session: Object.assign({}, d.session, obj.session || {}),
                paths: obj.paths || {},
                warnings: Array.isArray(obj.warnings) ? obj.warnings : [],
                generated_at: obj.generated_at || "",
            };
            root.loaded = true;
            root._bootstrapped = true;
            root.buildFailures = 0;
            if (root.lastError === "" && root.warnings.length > 0)
                console.log("custom-bar: config warnings:\n  " + root.warnings.join("\n  "));
        } catch (e) {
            console.warn("custom-bar: could not parse runtime.json: " + e);
        }
    }

    // Re-read runtime.json and colors.json (IPC `shell reload`).
    function reloadRuntime(): void {
        runtimeFile.reload();
    }

    // Debounced rebuild of runtime.json after config.lua changes.
    function configChanged(): void {
        configDebounce.restart();
    }

    function requestBuild(): void {
        if (buildProc.running) {
            root.buildAgain = true;
            return;
        }
        buildProc.running = true;
    }

    function applyBuildResult(exitCode: int, errText: string): void {
        if (exitCode === 0) {
            root.lastError = "";
            // runtime.json's FileView watcher applies the new values.
            runtimeFile.reload();
        } else {
            root.buildFailures++;
            root.lastError = errText.trim() || "config.lua contains errors";
            console.warn("custom-bar: config.lua was not applied (running shell is unaffected):\n" + root.lastError);
        }
    }

    FileView {
        id: runtimeFile
        path: root.runtimePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseRuntime(text())
        onLoadFailed: error => {
            if (!root.loaded)
                root.requestBuild();
        }
    }

    FileView {
        id: configFile
        path: root.configLuaPath
        watchChanges: true
        onFileChanged: root.configChanged()
    }

    Timer {
        id: configDebounce
        interval: 200
        repeat: false
        onTriggered: root.requestBuild()
    }

    Process {
        id: buildProc
        command: [root.shellctlPath, "build", "--quiet"]
        stdout: StdioCollector {
            id: buildOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: buildErr
            waitForEnd: true
        }
        onExited: (exitCode, exitStatus) => {
            root.applyBuildResult(exitCode, buildErr.text);
            if (root.buildAgain) {
                root.buildAgain = false;
                buildDebounce.restart();
            }
        }
    }

    Timer {
        id: buildDebounce
        interval: 60
        repeat: false
        onTriggered: root.requestBuild()
    }

    Component.onCompleted: {
        // Safety net: if runtime.json never arrives (e.g. shellctl issue),
        // try once after startup so the shell can still recover.
        if (Quickshell.env("CUSTOM_BAR_DEBUG") === "1")
            console.log("custom-bar: Config root=" + root.rootDir + " state=" + root.stateDir);
    }
}
