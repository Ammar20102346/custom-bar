pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../components/Icons.js" as Icons

// Output volume via Quickshell's native PipeWire service (no wpctl polling).
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink && sink.audio ? sink.audio : null
    readonly property real rawVolume: audio ? audio.volume : 0
    readonly property bool muted: audio ? audio.muted : false
    readonly property int percent: Math.round(rawVolume * 100)
    readonly property int maxPercent: Math.max(10, Math.round(Config.volume.max))
    readonly property int stepPercent: Math.max(1, Math.round(Config.volume.step))
    readonly property bool available: sink !== null && audio !== null
    readonly property string deviceName: sink ? (sink.description || sink.nickname || sink.name || "Output device") : "No output device"
    readonly property string deviceDetail: sink ? (sink.nickname && sink.nickname !== sink.description ? sink.nickname : (sink.name || "")) : ""

    readonly property string iconName: !available || percent <= 0
        ? "volume-mute"
        : (muted ? "volume-mute" : (percent < 34 ? "volume-low" : (percent < 67 ? "volume-medium" : "volume-high")))
    readonly property string icon: Icons.volumeHigh

    readonly property var sinks: {
        const nodes = Pipewire.nodes ? Pipewire.nodes.values : [];
        const out = [];
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.isSink && !n.isStream && n.audio) out.push(n);
        }
        return out;
    }

    function setPercent(p: real): void {
        if (!root.audio) return;
        const clamped = Math.max(0, Math.min(root.maxPercent, p));
        root.audio.volume = clamped / 100.0;
    }

    function step(deltaPercent: real): void {
        if (!root.audio) return;
        const next = Math.max(0, Math.min(root.maxPercent, root.percent + deltaPercent));
        root.audio.volume = next / 100.0;
        if (next > 0 && root.audio.muted) root.audio.muted = false;
    }

    function toggleMute(): void {
        if (!root.audio) return;
        root.audio.muted = !root.audio.muted;
    }

    function setDefaultSink(node): void {
        if (!node) return;
        Pipewire.preferredDefaultAudioSink = node;
    }
}
