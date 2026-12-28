pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Hardware stats for the system monitor popout. Polls services/sysinfo.sh once
// per second only while the popout is open (monitoring = true) and computes
// CPU usage from /proc/stat deltas.
Singleton {
    id: root

    property bool monitoring: false
    property bool available: false
    property string lastError: ""

    readonly property string scriptPath: Config.rootDir + "/services/sysinfo.sh"

    property string cpuModel: ""
    property int cpuCores: 0
    property real cpuUsage: NaN
    property real cpuTemp: NaN
    property real load1: NaN
    property real nvmeTemp: NaN

    property real memTotal: 0      // bytes
    property real memUsed: 0       // bytes
    property real swapTotal: 0     // bytes
    property real swapUsed: 0      // bytes

    property string gpuName: ""
    property real gpuUsage: NaN
    property real gpuMemUsed: 0    // bytes
    property real gpuMemTotal: 0   // bytes
    property real gpuTemp: NaN
    property real gpuPower: NaN

    // [{ mount, fs, total, used, avail, source }]
    property var disks: []

    readonly property real memPercent: memTotal > 0 ? clampPct(memUsed / memTotal * 100) : 0
    readonly property real swapPercent: swapTotal > 0 ? clampPct(swapUsed / swapTotal * 100) : 0
    readonly property real gpuMemPercent: gpuMemTotal > 0 ? clampPct(gpuMemUsed / gpuMemTotal * 100) : 0
    readonly property real cpuPercent: isFinite(cpuUsage) ? clampPct(cpuUsage) : 0
    readonly property real gpuPercent: isFinite(gpuUsage) ? clampPct(gpuUsage) : 0

    property var _prevCpu: null
    property bool _polling: false

    function clampPct(v: real): real {
        return Math.max(0, Math.min(100, v || 0));
    }

    function formatBytes(bytes: real): string {
        if (!isFinite(bytes) || bytes <= 0) return "0 B";
        const gib = bytes / 1073741824;
        if (gib >= 1) return gib.toFixed(gib >= 100 ? 0 : 1) + " GB";
        const mib = bytes / 1048576;
        if (mib >= 1) return Math.round(mib) + " MB";
        const kib = bytes / 1024;
        if (kib >= 1) return Math.round(kib) + " KB";
        return Math.round(bytes) + " B";
    }

    function formatTemp(v: real): string {
        return isFinite(v) ? Math.round(v) + "°C" : "—";
    }

    function tempColor(v: real, base: color): color {
        if (!isFinite(v)) return Colors.muted;
        if (v >= 85) return Colors.error;
        if (v >= 72) return Colors.warning;
        return base;
    }

    function start(): void {
        root.monitoring = true;
    }

    function stop(): void {
        root.monitoring = false;
    }

    function refresh(): void {
        if (pollProc.running) return;
        pollProc.running = true;
    }

    onMonitoringChanged: {
        if (root.monitoring) {
            root._prevCpu = null;
            root.cpuUsage = NaN;
            root.refresh();
            followupTimer.restart();
            pollTimer.restart();
        } else {
            pollTimer.stop();
            followupTimer.stop();
            root._prevCpu = null;
        }
    }

    Timer {
        id: pollTimer
        interval: 1000
        repeat: true
        running: false
        onTriggered: root.refresh()
    }

    // Quick second sample so CPU usage appears ~300 ms after opening instead
    // of waiting a full second.
    Timer {
        id: followupTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (root.monitoring) root.refresh();
        }
    }

    Process {
        id: pollProc
        command: ["bash", root.scriptPath]
        stdout: StdioCollector { id: outCollector; waitForEnd: true }
        stderr: StdioCollector { id: errCollector; waitForEnd: true }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.parse(outCollector.text);
                root.lastError = "";
            } else {
                root.lastError = errCollector.text.trim() || "System stats command failed";
            }
        }
    }

    function _num(s, fallback: real): real {
        if (s === undefined || s === null) return fallback;
        const t = String(s).trim();
        if (t === "" || t === "[N/A]" || t === "N/A") return NaN;
        const n = Number(t);
        return isFinite(n) ? n : fallback;
    }

    function parse(text: string): void {
        const d = { disks: [] };
        let stat = null;
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const eq = line.indexOf("=");
            if (eq <= 0) continue;
            const key = line.slice(0, eq);
            const val = line.slice(eq + 1).trim();
            if (key === "cpu_stat") {
                stat = val.split(/\s+/).map(Number);
            } else if (key === "disk") {
                const p = val.split("|");
                if (p.length >= 6) {
                    d.disks.push({
                        mount: p[0],
                        fs: p[1],
                        total: Number(p[2]) || 0,
                        used: Number(p[3]) || 0,
                        avail: Number(p[4]) || 0,
                        source: p[5],
                    });
                }
            } else {
                d[key] = val;
            }
        }

        if (d.cpu_model !== undefined) root.cpuModel = d.cpu_model;
        if (d.cpu_cores !== undefined) root.cpuCores = Math.round(_num(d.cpu_cores, 0));
        root.cpuTemp = _num(d.cpu_temp, NaN);
        root.nvmeTemp = _num(d.nvme_temp, NaN);
        root.load1 = _num(d.load1, NaN);

        const mt = _num(d.mem_total_kb, 0) * 1024;
        const ma = _num(d.mem_avail_kb, 0) * 1024;
        root.memTotal = mt;
        root.memUsed = Math.max(0, mt - ma);
        const st = _num(d.swap_total_kb, 0) * 1024;
        const sf = _num(d.swap_free_kb, 0) * 1024;
        root.swapTotal = st;
        root.swapUsed = Math.max(0, st - sf);

        root.gpuName = d.gpu_name !== undefined ? d.gpu_name : "";
        root.gpuUsage = _num(d.gpu_util, NaN);
        root.gpuMemUsed = _num(d.gpu_mem_used, 0) * 1048576;
        root.gpuMemTotal = _num(d.gpu_mem_total, 0) * 1048576;
        root.gpuTemp = _num(d.gpu_temp, NaN);
        root.gpuPower = _num(d.gpu_power, NaN);

        root.disks = d.disks;

        // CPU usage from consecutive /proc/stat samples.
        if (stat && stat.length >= 4 && isFinite(stat[0])) {
            const idle = stat[3] + (stat[4] || 0);
            let total = 0;
            const n = Math.min(stat.length, 8);
            for (let j = 0; j < n; j++) total += stat[j];
            if (root._prevCpu) {
                const dt = total - root._prevCpu.total;
                const di = idle - root._prevCpu.idle;
                if (dt > 0) root.cpuUsage = Math.max(0, Math.min(100, 100 * (1 - di / dt)));
            }
            root._prevCpu = { total: total, idle: idle };
        }

        root.available = true;
    }
}
