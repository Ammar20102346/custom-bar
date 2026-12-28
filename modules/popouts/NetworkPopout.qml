import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

PopoutPanel {
    id: root

    panelWidth: 388

    readonly property bool wifiScanning: Net.wifiDevice ? Net.wifiDevice.scannerEnabled === true : false

    Component.onCompleted: Net.refresh()
    Component.onDestruction: Net.stopScan()

    PanelHeader {
        Layout.fillWidth: true
        appIcon: Net.iconName
        iconTone: Colors.hue2
        title: "Network"
        subtitle: Net.summary

        Toggle {
            visible: Net.hasWifi
            checked: Net.wifiEnabled
            switchEnabled: Net.hasWifi && Net.wifiHardwareEnabled
            onToggled: value => Net.setWifiEnabled(value)
        }
    }

    // Hardware-blocked notice
    StyledText {
        visible: Net.hasWifi && !Net.wifiHardwareEnabled
        Layout.fillWidth: true
        text: "Wi-Fi is disabled by a hardware switch or rfkill."
        color: Colors.warning
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    // ---- current connection card -------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        visible: Net.connectedNetwork !== null || Net.wiredConnected
        implicitHeight: currentRow.implicitHeight + 22
        radius: 12
        color: Colors.withAlpha(Colors.foreground, 0.055)
        border.width: 1
        border.color: Colors.withAlpha(Colors.accent, 0.18)

        RowLayout {
            id: currentRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 11
                color: Colors.withAlpha(Colors.hue2, 0.16)

                AppIcon {
                    anchors.centerIn: parent
                    name: Net.connectedNetwork !== null ? "wifi" : "ethernet"
                    size: 20
                    tone: Colors.hue2
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    text: Net.connectedNetwork !== null
                        ? Net.connectedNetwork.name
                        : ((Net.wiredNetwork && Net.wiredNetwork.name) ? Net.wiredNetwork.name : "Ethernet")
                    strong: true
                    font.pixelSize: 14
                    Layout.fillWidth: true
                }

                StyledText {
                    text: {
                        const dev = Net.connectedNetwork !== null ? Net.wifiDevice : Net.wiredDevice;
                        const nm = dev && dev.name ? dev.name : "";
                        const ip = Net.connectedNetwork !== null ? Net.wifiIp : Net.wiredIp;
                        const parts = [];
                        if (ip !== "") parts.push("IP " + ip);
                        if (nm !== "") parts.push(nm);
                        if (Net.connectedNetwork !== null && Net.wifiSignal > 0) parts.push(Net.wifiSignal + "% signal");
                        if (Net.connectedNetwork === null && Net.wiredDevice && Net.wiredDevice.linkSpeed > 0) parts.push(Net.wiredDevice.linkSpeed + " Mb/s");
                        return parts.length > 0 ? parts.join(" · ") : "Connected";
                    }
                    muted: true
                    font.pixelSize: 11
                    Layout.fillWidth: true
                }
            }

            PanelButton {
                small: true
                label: "Disconnect"
                onClicked: {
                    if (Net.connectedNetwork !== null) Net.disconnectWifi();
                    else Net.disconnectWired();
                }
            }
        }
    }

    // ---- not connected state ------------------------------------------------
    StyledText {
        visible: Net.connectedNetwork === null && !Net.wiredConnected
        Layout.fillWidth: true
        text: {
            if (Net.state === "connecting") return "Connecting…";
            if (Net.state === "disabled") return Net.hasWifi ? "Wi-Fi is off. Turn it on with the switch above." : "No network devices found.";
            return Net.hasWifi ? "Not connected. Choose a network below." : "Not connected.";
        }
        muted: true
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    // ---- Wi-Fi networks -----------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Colors.withAlpha(Colors.foreground, 0.08)
        visible: Net.hasWifi
    }

    RowLayout {
        Layout.fillWidth: true
        visible: Net.hasWifi
        spacing: 8

        StyledText {
            text: "WI-FI NETWORKS"
            muted: true
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 0.9
            Layout.fillWidth: true
        }

        Spinner {
            visible: root.wifiScanning
            size: 12
            tone: Colors.accent
        }

        PanelButton {
            small: true
            label: root.wifiScanning ? "Stop" : "Scan"
            buttonEnabled: Net.wifiEnabled
            onClicked: {
                if (root.wifiScanning) Net.stopScan();
                else Net.requestScan();
            }
        }
    }

    StyledText {
        visible: Net.hasWifi && !Net.wifiEnabled
        Layout.fillWidth: true
        text: "Wi-Fi is disabled. Enable it to see available networks."
        muted: true
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    RowLayout {
        visible: Net.hasWifi && Net.wifiEnabled && Net.sortedNetworks.length === 0
        Layout.fillWidth: true
        spacing: 8

        Spinner { visible: root.wifiScanning; size: 13; tone: Colors.accent }
        StyledText {
            text: root.wifiScanning ? "Scanning for networks…" : "No networks found. Press Scan to search again."
            muted: true
            font.pixelSize: 12
            Layout.fillWidth: true
        }
    }

    PopupList {
        Layout.fillWidth: true
        visible: Net.hasWifi && Net.wifiEnabled && Net.sortedNetworks.length > 0
        maxHeight: 286
        spacing: 2

        Repeater {
            model: Net.sortedNetworks

            delegate: Item {
                id: netWrap
                required property var modelData
                width: parent ? parent.width : 0
                implicitHeight: netRowItem.implicitHeight

                NetworkRow {
                    id: netRowItem
                    width: parent.width
                    net: netWrap.modelData
                }
            }
        }
    }

    // ---- Ethernet -----------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Colors.withAlpha(Colors.foreground, 0.08)
        visible: Net.wiredDevice !== null
    }

    RowLayout {
        Layout.fillWidth: true
        visible: Net.wiredDevice !== null
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            radius: 10
            color: Net.wiredConnected ? Colors.withAlpha(Colors.accent, 0.16) : Colors.withAlpha(Colors.foreground, 0.06)

            AppIcon {
                anchors.centerIn: parent
                name: "ethernet"
                size: 17
                tone: Net.wiredConnected ? Colors.hue2 : Colors.muted
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                text: "Ethernet"
                strong: true
                font.pixelSize: 13
                Layout.fillWidth: true
            }
            StyledText {
                text: {
                    const d = Net.wiredDevice;
                    if (!d) return "";
                    if (Net.wiredConnected) {
                        const parts = [];
                        if (Net.wiredIp !== "") parts.push("IP " + Net.wiredIp);
                        if (d.linkSpeed > 0) parts.push(d.linkSpeed + " Mb/s");
                        parts.push(d.name || "wired");
                        return parts.join(" · ");
                    }
                    return d.hasLink ? "Cable connected, not configured" : "No cable connected";
                }
                muted: true
                font.pixelSize: 11
                Layout.fillWidth: true
            }
        }

        PanelButton {
            visible: Net.wiredConnected
            small: true
            label: "Disconnect"
            onClicked: Net.disconnectWired()
        }
    }
}
