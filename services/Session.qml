pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Session actions for the power drawer. Commands come from runtime.json
// (detected by shellctl from the installed Hyprland version).
Singleton {
    id: root

    property string requestedAction: "" // "restart" | "shutdown" | "logout"
    property bool running: false
    property string error: ""
    property string completedAction: ""

    function argvFor(action: string): var {
        if (action === "restart") return Config.session.restart_argv || ["systemctl", "reboot"];
        if (action === "shutdown") return Config.session.shutdown_argv || ["systemctl", "poweroff"];
        if (action === "logout") return Config.session.logout_argv || ["hyprctl", "dispatch", "hl.dsp.exit()"];
        return [];
    }

    function labelFor(action: string): string {
        if (action === "restart") return "Restart";
        if (action === "shutdown") return "Shut down";
        if (action === "logout") return "Log out";
        return action;
    }

    function run(action: string): void {
        if (root.running) return;
        const argv = root.argvFor(action);
        if (!argv || argv.length === 0) {
            root.error = "No command configured for this action";
            return;
        }
        root.error = "";
        root.completedAction = "";
        root.requestedAction = action;
        root.running = true;
        proc.command = argv;
        proc.running = true;
    }

    function clear(): void {
        if (root.running) return;
        root.error = "";
        root.requestedAction = "";
        root.completedAction = "";
    }

    Process {
        id: proc
        stdout: StdioCollector { id: out; waitForEnd: true }
        stderr: StdioCollector { id: err; waitForEnd: true }
        onExited: (code, status) => {
            root.running = false;
            if (code === 0) {
                root.completedAction = root.requestedAction;
                root.error = "";
            } else {
                const e = err.text.trim() || out.text.trim();
                root.error = e !== "" ? e : ("Command failed (exit code " + code + ")");
            }
        }
    }
}
