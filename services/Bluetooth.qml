pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../components/Icons.js" as Icons

// BlueZ integration through Quickshell's native Bluetooth service (D-Bus API,
// no fragile bluetoothctl parsing). Tracks operation states and timeouts so
// connecting / pairing failures are shown clearly.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    property bool _initTimedOut: false
    readonly property bool unavailable: adapter === null && root._initTimedOut
    readonly property bool loading: adapter === null && !root._initTimedOut
    readonly property bool enabled: adapter ? adapter.enabled === true : false
    readonly property bool blocked: adapter ? adapter.state === BluetoothAdapterState.Blocked : false
    readonly property bool busy: adapter ? (adapter.state === BluetoothAdapterState.Enabling || adapter.state === BluetoothAdapterState.Disabling) : false
    readonly property bool discovering: adapter ? adapter.discovering === true : false
    readonly property string adapterName: adapter && adapter.name ? adapter.name : "Bluetooth"

    readonly property var devices: {
        if (!root.adapter || !root.adapter.devices) return [];
        return root.adapter.devices.values;
    }

    function _byName(a, b): int {
        const an = (a.name || a.deviceName || a.address || "").toLowerCase();
        const bn = (b.name || b.deviceName || b.address || "").toLowerCase();
        return an < bn ? -1 : (an > bn ? 1 : 0);
    }

    readonly property var connectedDevices: root.devices.filter(d => d && d.connected === true).sort(root._byName)
    readonly property var pairedDevices: root.devices.filter(d => d && (d.paired === true || d.bonded === true) && !d.connected).sort(root._byName)
    readonly property var nearbyDevices: root.devices.filter(d => {
        if (!d || d.connected || d.paired || d.bonded || d.blocked) return false;
        return (d.name && d.name.length > 0) || (d.address && d.address.length > 0);
    }).sort(root._byName)

    readonly property string iconName: !root.enabled ? "bluetooth-off" : "bluetooth"
    readonly property string icon: !root.enabled ? Icons.bluetoothOff
        : (root.connectedDevices.length > 0 ? Icons.bluetoothConnect : Icons.bluetooth)
    readonly property bool hasConnected: root.connectedDevices.length > 0

    // address -> { action, phase: "running"|"failed", message, startedAt, seen }
    property var actions: ({})
    property bool hasActions: false

    function _recount(): void {
        root.hasActions = Object.keys(root.actions).length > 0;
    }

    function actionFor(address: string): var {
        return root.actions[address] || null;
    }

    function _setAction(address: string, action: string, phase: string, message: string, startedAt: real, seen: bool): void {
        const next = Object.assign({}, root.actions);
        next[address] = { action: action, phase: phase, message: message || "", startedAt: startedAt, seen: seen === true };
        root.actions = next;
        root._recount();
    }

    function _clearAction(address: string): void {
        if (!root.actions[address]) return;
        const next = Object.assign({}, root.actions);
        delete next[address];
        root.actions = next;
        root._recount();
    }

    function _findDevice(address: string): var {
        const list = root.devices;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].address === address) return list[i];
        }
        return null;
    }

    function togglePower(): void {
        if (!root.adapter || root.busy || root.blocked) return;
        root.adapter.enabled = !root.adapter.enabled;
    }

    function startScan(): void {
        if (!root.adapter || !root.enabled) return;
        root.adapter.discovering = true;
        scanTimer.restart();
    }

    function stopScan(): void {
        scanTimer.stop();
        if (root.adapter && root.adapter.discovering) root.adapter.discovering = false;
    }

    function toggleScan(): void {
        if (root.discovering) root.stopScan();
        else root.startScan();
    }

    function connectDevice(device): void {
        if (!device || !root.enabled || root.actionFor(device.address)?.phase === "running") return;
        root._setAction(device.address, "connect", "running", "", Date.now(), false);
        device.connect();
    }

    function disconnectDevice(device): void {
        if (!device) return;
        root._setAction(device.address, "disconnect", "running", "", Date.now(), false);
        device.disconnect();
    }

    function pairDevice(device): void {
        if (!device || !root.enabled || root.actionFor(device.address)?.phase === "running") return;
        root._setAction(device.address, "pair", "running", "", Date.now(), false);
        device.pair();
    }

    function cancelPair(device): void {
        if (!device) return;
        device.cancelPair();
        root._clearAction(device.address);
    }

    function forgetDevice(device): void {
        if (!device) return;
        root._clearAction(device.address);
        device.forget();
    }

    function retryAction(device): void {
        if (!device) return;
        const act = root.actionFor(device.address);
        root._clearAction(device.address);
        if (act && act.action === "pair") root.pairDevice(device);
        else if (act && act.action === "disconnect") root.disconnectDevice(device);
        else root.connectDevice(device);
    }

    function _monitorActions(): void {
        if (!root.hasActions) return;
        const now = Date.now();
        const addresses = Object.keys(root.actions);
        for (let i = 0; i < addresses.length; i++) {
            const addr = addresses[i];
            const act = root.actions[addr];
            if (!act || act.phase !== "running") continue;
            const d = root._findDevice(addr);
            const elapsed = now - act.startedAt;
            if (!d) {
                if (elapsed > 5000) root._setAction(addr, act.action, "failed", "Device is no longer available", act.startedAt, act.seen);
                continue;
            }
            if (act.action === "connect") {
                if (d.connected) { root._clearAction(addr); continue; }
                if (d.state === BluetoothDeviceState.Connecting) {
                    if (!act.seen) root._setAction(addr, act.action, "running", "", act.startedAt, true);
                    else if (elapsed > 15000) root._setAction(addr, act.action, "failed", "Connection timed out", act.startedAt, true);
                } else if (act.seen && d.state === BluetoothDeviceState.Disconnected && elapsed > 900) {
                    root._setAction(addr, act.action, "failed", "Could not connect to the device", act.startedAt, true);
                } else if (elapsed > 15000) {
                    root._setAction(addr, act.action, "failed", "Connection timed out", act.startedAt, act.seen);
                }
            } else if (act.action === "pair") {
                if (d.paired && !d.pairing) { root._clearAction(addr); continue; }
                if (d.pairing) {
                    if (!act.seen) root._setAction(addr, act.action, "running", "", act.startedAt, true);
                    else if (elapsed > 30000) root._setAction(addr, act.action, "failed", "Pairing timed out", act.startedAt, true);
                } else if (act.seen && elapsed > 900) {
                    root._setAction(addr, act.action, "failed", "Pairing failed", act.startedAt, true);
                } else if (elapsed > 15000) {
                    root._setAction(addr, act.action, "failed", "Pairing failed", act.startedAt, act.seen);
                }
            } else if (act.action === "disconnect") {
                if (!d.connected) { root._clearAction(addr); continue; }
                if (d.state === BluetoothDeviceState.Disconnecting) {
                    if (!act.seen) root._setAction(addr, act.action, "running", "", act.startedAt, true);
                } else if (elapsed > 8000) {
                    root._setAction(addr, act.action, "failed", "Disconnect timed out", act.startedAt, act.seen);
                }
            }
        }
    }

    Timer {
        id: scanTimer
        interval: 15000
        repeat: false
        onTriggered: root.stopScan()
    }

    Timer {
        interval: 400
        running: root.hasActions
        repeat: true
        onTriggered: root._monitorActions()
    }

    Timer {
        interval: 1800
        running: true
        repeat: false
        onTriggered: root._initTimedOut = true
    }

    Connections {
        target: root.adapter
        ignoreUnknownSignals: true
        function onEnabledChanged(): void {
            if (root.adapter && !root.adapter.enabled) {
                root.stopScan();
                root.actions = ({});
                root.hasActions = false;
            }
        }
    }
}
