import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// One Bluetooth device row (inline component reused for connected/paired/nearby).
Rectangle {
    id: row

    property var device: null
    property string mode: "paired" // connected | paired | nearby

    readonly property var action: (row.device && Bluetooth.actionFor(row.device.address)) || null
    readonly property bool running: row.action !== null && row.action.phase === "running"
    readonly property bool failed: row.action !== null && row.action.phase === "failed"
    readonly property bool isConnected: row.device ? row.device.connected === true : false
    readonly property string deviceName: row.device ? (row.device.name || row.device.deviceName || row.device.address || "Unknown device") : ""
    readonly property string address: row.device && row.device.address ? row.device.address : ""
    readonly property string glyph: Icons.forBluetoothIcon(row.device && row.device.icon ? row.device.icon : "")
    readonly property string subtitle: {
        if (row.failed) return row.action.message || "Operation failed";
        if (!row.action) return row.mode === "connected" ? "Connected" : (row.mode === "paired" ? "Paired" : row.address);
        if (row.action.action === "pair") return "Pairing…";
        if (row.action.action === "connect") return "Connecting…";
        if (row.action.action === "disconnect") return "Disconnecting…";
        return row.address;
    }
    readonly property color subtitleColor: row.failed ? Colors.error : (row.running ? Colors.accent : Colors.muted)

    implicitHeight: 58
    height: 58
    radius: 12
    color: Colors.withAlpha(Colors.foreground, 0.045)
    border.width: row.failed ? 1 : 0
    border.color: Colors.withAlpha(Colors.error, 0.35)

    Behavior on color { ColorAnimation { duration: Config.animMs } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            radius: 10
            color: row.isConnected ? Colors.withAlpha(Colors.accent, 0.18) : Colors.withAlpha(Colors.foreground, 0.06)

            Icon {
                anchors.centerIn: parent
                text: row.glyph
                size: 17
                tone: row.isConnected ? Colors.accent : Colors.muted
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledText {
                    text: row.deviceName
                    strong: row.isConnected
                    color: row.isConnected ? Colors.accent : Colors.foreground
                    font.pixelSize: 13
                    Layout.fillWidth: true
                    Layout.maximumWidth: 190
                }
            }

            StyledText {
                text: row.subtitle
                color: row.subtitleColor
                font.pixelSize: 11
                Layout.fillWidth: true
            }
        }

        // Battery level when available
        StyledText {
            visible: row.isConnected && row.device && row.device.batteryAvailable === true
            text: row.device && row.device.batteryAvailable ? (Math.round(row.device.battery * 100) + "%") : ""
            muted: true
            font.pixelSize: 11
        }

        // Actions
        PanelButton {
            visible: row.mode === "connected"
            small: true
            label: row.running ? "Disconnecting" : (row.failed ? "Retry" : "Disconnect")
            busy: row.running
            onClicked: {
                if (row.failed) Bluetooth.retryAction(row.device);
                else Bluetooth.disconnectDevice(row.device);
            }
        }

        PanelButton {
            visible: row.mode === "paired"
            small: true
            tone: row.failed ? "danger" : "default"
            label: row.running ? "Connecting" : (row.failed ? "Retry" : "Connect")
            busy: row.running
            onClicked: {
                if (row.failed) Bluetooth.retryAction(row.device);
                else Bluetooth.connectDevice(row.device);
            }
        }

        RowLayout {
            visible: row.mode === "nearby"
            spacing: 4

            PanelButton {
                small: true
                tone: row.failed ? "danger" : "default"
                label: row.running ? "Pairing" : (row.failed ? "Retry" : "Pair")
                busy: row.running && row.action && row.action.action === "pair"
                onClicked: {
                    if (row.failed) Bluetooth.retryAction(row.device);
                    else Bluetooth.pairDevice(row.device);
                }
            }
            PanelButton {
                visible: row.running && row.action && row.action.action === "pair"
                small: true
                tone: "ghost"
                label: "Cancel"
                onClicked: Bluetooth.cancelPair(row.device)
            }
        }
    }
}
