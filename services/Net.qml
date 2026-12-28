pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Io
import "../components/Icons.js" as Icons

// NetworkManager integration through Quickshell's native Networking service.
// Wi-Fi passwords are passed only to WifiNetwork.connectWithPsk() in memory:
// they are never written to disk or logged.
Singleton {
    id: root

    readonly property var devices: Networking.devices ? Networking.devices.values : []

    readonly property var wifiDevice: {
        const list = root.devices;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].type === DeviceType.Wifi) return list[i];
        }
        return null;
    }
    readonly property var wiredDevice: {
        const list = root.devices;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].type === DeviceType.Wired) return list[i];
        }
        return null;
    }
    readonly property bool hasWifi: root.wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled === true
    readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled === true

    readonly property var networks: {
        if (!root.wifiDevice || !root.wifiDevice.networks) return [];
        return root.wifiDevice.networks.values;
    }

    readonly property var sortedNetworks: {
        const list = [];
        for (let i = 0; i < root.networks.length; i++) {
            const n = root.networks[i];
            if (!n) continue;
            if (!n.name || n.name.length === 0) continue;
            list.push(n);
        }
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            const ac = a.state === ConnectionState.Connecting || a.stateChanging;
            const bc = b.state === ConnectionState.Connecting || b.stateChanging;
            if (ac !== bc) return ac ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            const as = Number(a.signalStrength) || 0;
            const bs = Number(b.signalStrength) || 0;
            if (as !== bs) return bs - as;
            return (a.name || "").localeCompare(b.name || "");
        });
        return list;
    }

    readonly property var connectedNetwork: {
        for (let i = 0; i < root.networks.length; i++) {
            if (root.networks[i] && root.networks[i].connected) return root.networks[i];
        }
        return null;
    }
    readonly property bool wiredConnected: root.wiredDevice ? root.wiredDevice.connected === true : false
    readonly property bool wiredHasLink: root.wiredDevice ? root.wiredDevice.hasLink === true : false
    readonly property var wiredNetwork: root.wiredDevice ? root.wiredDevice.network : null
    readonly property int wifiSignal: root.connectedNetwork ? Math.max(0, Math.min(100, Math.round((Number(root.connectedNetwork.signalStrength) || 0) * 100))) : 0

    readonly property bool connecting: {
        if (root.wiredDevice && root.wiredDevice.state === ConnectionState.Connecting) return true;
        if (root.wifiDevice && root.wifiDevice.state === ConnectionState.Connecting) return true;
        for (let i = 0; i < root.networks.length; i++) {
            const n = root.networks[i];
            if (n && (n.state === ConnectionState.Connecting || n.stateChanging)) return true;
        }
        return false;
    }

    // "wifi" | "ethernet" | "connecting" | "disabled" | "disconnected"
    readonly property string state: {
        if (root.connecting && !root.connectedNetwork && !root.wiredConnected) return "connecting";
        if (root.connectedNetwork) return "wifi";
        if (root.wiredConnected) return "ethernet";
        if (root.hasWifi && !root.wifiEnabled) return "disabled";
        if (root.hasWifi && !root.wifiHardwareEnabled) return "disabled";
        return "disconnected";
    }
    readonly property string iconName: root.state === "wifi" ? "wifi"
        : root.state === "ethernet" ? "ethernet"
        : root.state === "connecting" ? "wifi-connecting"
        : root.state === "disabled" ? "wifi-disabled"
        : "wifi-disconnected"
    readonly property string icon: Icons.forNetwork(root.state, root.wifiSignal)

    readonly property string summary: {
        if (root.state === "wifi") return "Connected to " + (root.connectedNetwork ? root.connectedNetwork.name : "Wi-Fi");
        if (root.state === "ethernet") {
            const n = root.wiredNetwork ? root.wiredNetwork.name : "";
            return n ? ("Ethernet · " + n) : "Ethernet connected";
        }
        if (root.state === "connecting") return "Connecting…";
        if (root.state === "disabled") return root.hasWifi ? "Wi-Fi is turned off" : "Network unavailable";
        return "Not connected";
    }

    // Per-network failure messages (name -> text). Passwords are never stored here.
    property var failures: ({})
    property bool _scanActive: false
    property string wifiIp: ""
    property string wiredIp: ""

    function _parseIp(text: string): string {
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line === "" || line.indexOf("--") === 0) continue;
            const slash = line.indexOf("/");
            return slash > 0 ? line.slice(0, slash) : line;
        }
        return "";
    }

    function refreshIps(): void {
        if (root.wifiDevice && root.wifiEnabled) {
            wifiIpProc.command = ["nmcli", "-g", "IP4.ADDRESS", "device", "show", root.wifiDevice.name || ""];
            wifiIpProc.running = true;
        } else {
            root.wifiIp = "";
        }
        if (root.wiredDevice) {
            wiredIpProc.command = ["nmcli", "-g", "IP4.ADDRESS", "device", "show", root.wiredDevice.name || ""];
            wiredIpProc.running = true;
        } else {
            root.wiredIp = "";
        }
    }

    function failureFor(name: string): string {
        return root.failures[name] || "";
    }

    function clearFailure(name: string): void {
        if (!root.failures[name]) return;
        const next = Object.assign({}, root.failures);
        delete next[name];
        root.failures = next;
    }

    function noteFailure(name: string, reason: int): void {
        let msg = "Connection failed";
        if (reason === ConnectionFailReason.NoSecrets) msg = "A password is required for this network";
        else if (reason === ConnectionFailReason.WifiAuthTimeout) msg = "Incorrect password (authentication timed out)";
        else if (reason === ConnectionFailReason.WifiClientFailed) msg = "The network refused the connection";
        else if (reason === ConnectionFailReason.WifiNetworkLost) msg = "The network was lost while connecting";
        const next = Object.assign({}, root.failures);
        next[name] = msg;
        root.failures = next;
    }

    function isOpenSecurity(security: int): bool {
        return security === WifiSecurityType.Open || security === WifiSecurityType.Owe;
    }

    function setWifiEnabled(on: bool): void {
        if (!root.hasWifi) return;
        if (Networking.wifiEnabled !== on) Networking.wifiEnabled = on;
    }

    function _canPsk(network): bool {
        return network !== null && network !== undefined && typeof network.connectWithPsk === "function";
    }

    // Connect to a network. For open/known networks psk may be empty.
    // Returns true when the request was issued.
    function connectNetwork(network, psk: string): bool {
        if (!network) return false;
        root.clearFailure(network.name);
        try {
            if (root.isOpenSecurity(network.security)) {
                network.connect();
                return true;
            }
            if (psk !== "" || !network.known) {
                if (!root._canPsk(network)) return false;
                network.connectWithPsk(psk);
                return true;
            }
            network.connect();
            return true;
        } catch (e) {
            console.warn("custom-bar: network connect failed: " + e);
            return false;
        }
    }

    function disconnectWifi(): void {
        const n = root.connectedNetwork;
        if (n) {
            try { n.disconnect(); } catch (e) { console.warn("custom-bar: " + e); }
            return;
        }
        if (root.wifiDevice) {
            try { root.wifiDevice.disconnect(); } catch (e) { console.warn("custom-bar: " + e); }
        }
    }

    function disconnectWired(): void {
        if (!root.wiredDevice) return;
        try { root.wiredDevice.disconnect(); } catch (e) { console.warn("custom-bar: " + e); }
    }

    function requestScan(): void {
        if (!root.wifiDevice || !root.wifiEnabled) return;
        root.wifiDevice.scannerEnabled = true;
        root._scanActive = true;
        scanStopTimer.restart();
    }

    function stopScan(): void {
        scanStopTimer.stop();
        if (root.wifiDevice && root._scanActive) {
            root.wifiDevice.scannerEnabled = false;
            root._scanActive = false;
        }
    }

    function refresh(): void {
        // Re-read networks with a brief scan request when the panel opens.
        if (root.wifiEnabled) root.requestScan();
        root.refreshIps();
        if (typeof Networking.checkConnectivity === "function") {
            try { Networking.checkConnectivity(); } catch (e) {}
        }
    }

    Timer {
        id: scanStopTimer
        interval: 4000
        repeat: false
        onTriggered: root.stopScan()
    }

    Process {
        id: wifiIpProc
        stdout: StdioCollector { id: wifiIpOut; waitForEnd: true }
        onExited: (code, status) => {
            root.wifiIp = code === 0 ? root._parseIp(wifiIpOut.text) : "";
        }
    }

    Process {
        id: wiredIpProc
        stdout: StdioCollector { id: wiredIpOut; waitForEnd: true }
        onExited: (code, status) => {
            root.wiredIp = code === 0 ? root._parseIp(wiredIpOut.text) : "";
        }
    }

    Connections {
        target: Networking
        function onWifiEnabledChanged(): void {
            if (!Networking.wifiEnabled) {
                root.failures = ({});
                root._scanActive = false;
                root.wifiIp = "";
            } else {
                ipRefreshTimer.restart();
            }
        }
    }

    Connections {
        target: root.wifiDevice
        ignoreUnknownSignals: true
        function onConnectedChanged(): void { ipRefreshTimer.restart(); }
        function onStateChanged(): void { ipRefreshTimer.restart(); }
    }

    Connections {
        target: root.wiredDevice
        ignoreUnknownSignals: true
        function onConnectedChanged(): void { ipRefreshTimer.restart(); }
        function onStateChanged(): void { ipRefreshTimer.restart(); }
    }

    Timer {
        id: ipRefreshTimer
        interval: 400
        repeat: false
        onTriggered: root.refreshIps()
    }

    Component.onCompleted: ipRefreshTimer.restart()
}
