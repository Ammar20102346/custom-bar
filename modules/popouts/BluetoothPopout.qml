import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

PopoutPanel {
    id: root

    panelWidth: 360

    Component.onDestruction: Bluetooth.stopScan()

    PanelHeader {
        Layout.fillWidth: true
        appIcon: Bluetooth.iconName
        iconTone: Colors.hue5
        title: "Bluetooth"
        subtitle: {
            if (Bluetooth.loading) return "Checking adapter…";
            if (Bluetooth.unavailable) return "No adapter available";
            if (Bluetooth.blocked) return "Blocked by rfkill";
            return (Bluetooth.enabled ? "On" : "Off") + " · " + Bluetooth.adapterName;
        }

        Toggle {
            checked: Bluetooth.enabled
            switchEnabled: !Bluetooth.loading && !Bluetooth.unavailable && !Bluetooth.blocked && !Bluetooth.busy
            onToggled: value => {
                if (value !== Bluetooth.enabled) Bluetooth.togglePower();
            }
        }
    }

    // Loading / unavailable / blocked / disabled states
    RowLayout {
        visible: Bluetooth.loading
        Layout.fillWidth: true
        spacing: 10

        Spinner { size: 15; tone: Colors.accent }
        StyledText { text: "Looking for a Bluetooth adapter…"; muted: true; font.pixelSize: 12; Layout.fillWidth: true }
    }

    ColumnLayout {
        visible: Bluetooth.unavailable || Bluetooth.blocked || (!Bluetooth.enabled && !Bluetooth.loading)
        Layout.fillWidth: true
        spacing: 6

        StyledText {
            Layout.fillWidth: true
            text: Bluetooth.unavailable
                ? "No Bluetooth adapter was found. Make sure bluetooth.service is running and the adapter is available."
                : Bluetooth.blocked
                    ? "Bluetooth is blocked by a hardware/software switch (rfkill). Unblock it to use Bluetooth."
                    : "Bluetooth is turned off. Use the switch above to turn it on."
            muted: true
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }
    }

    // ---- enabled content ---------------------------------------------------
    ColumnLayout {
        visible: Bluetooth.enabled && !Bluetooth.loading
        Layout.fillWidth: true
        spacing: 10

        // Connected devices
        StyledText {
            text: "CONNECTED"
            muted: true
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 0.9
        }

        StyledText {
            visible: Bluetooth.connectedDevices.length === 0
            text: "No connected devices"
            muted: true
            font.pixelSize: 12
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: Bluetooth.connectedDevices.length > 0

            Repeater {
                model: Bluetooth.connectedDevices
                delegate: Item {
                    id: connectedWrap
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: connectedRow.implicitHeight

                    BluetoothRow {
                        id: connectedRow
                        width: parent.width
                        device: connectedWrap.modelData
                        mode: "connected"
                    }
                }
            }
        }

        // Paired devices
        StyledText {
            visible: Bluetooth.pairedDevices.length > 0
            text: "PAIRED"
            muted: true
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 0.9
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: Bluetooth.pairedDevices.length > 0

            Repeater {
                model: Bluetooth.pairedDevices
                delegate: Item {
                    id: pairedWrap
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: pairedRow.implicitHeight

                    BluetoothRow {
                        id: pairedRow
                        width: parent.width
                        device: pairedWrap.modelData
                        mode: "paired"
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Colors.withAlpha(Colors.foreground, 0.08)
        }

        // Nearby devices
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                text: "NEARBY DEVICES"
                muted: true
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 0.9
                Layout.fillWidth: true
            }

            Spinner {
                visible: Bluetooth.discovering
                size: 12
                tone: Colors.accent
            }
            PanelButton {
                small: true
                label: Bluetooth.discovering ? "Stop" : "Scan"
                onClicked: Bluetooth.toggleScan()
            }
        }

        RowLayout {
            visible: Bluetooth.discovering && Bluetooth.nearbyDevices.length === 0
            Layout.fillWidth: true
            spacing: 8

            Spinner { size: 13; tone: Colors.accent }
            StyledText { text: "Scanning for nearby devices…"; muted: true; font.pixelSize: 12; Layout.fillWidth: true }
        }

        StyledText {
            visible: !Bluetooth.discovering && Bluetooth.nearbyDevices.length === 0
            Layout.fillWidth: true
            text: "No nearby devices. Press Scan to search."
            muted: true
            font.pixelSize: 12
        }

        PopupList {
            Layout.fillWidth: true
            visible: Bluetooth.nearbyDevices.length > 0
            maxHeight: 220
            spacing: 4

            Repeater {
                model: Bluetooth.nearbyDevices
                delegate: Item {
                    id: nearbyWrap
                    required property var modelData
                    width: parent ? parent.width : 0
                    implicitHeight: nearbyRow.implicitHeight

                    BluetoothRow {
                        id: nearbyRow
                        width: parent.width
                        device: nearbyWrap.modelData
                        mode: "nearby"
                    }
                }
            }
        }
    }
}
