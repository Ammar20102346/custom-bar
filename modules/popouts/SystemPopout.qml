import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// Large live hardware dashboard: CPU, GPU, RAM/swap, disks and temperatures.
PopoutPanel {
    id: root

    panelWidth: 620

    Component.onCompleted: SystemStats.start()
    Component.onDestruction: SystemStats.stop()

    readonly property var shownDisks: SystemStats.disks.slice(0, 4)
    readonly property var mainDisk: {
        const ds = SystemStats.disks || [];
        for (let i = 0; i < ds.length; i++) {
            if (ds[i].mount === "/") return ds[i];
        }
        return ds.length > 0 ? ds[0] : null;
    }
    readonly property real mainDiskPct: mainDisk && mainDisk.total > 0
        ? Math.max(0, Math.min(100, mainDisk.used / mainDisk.total * 100)) : NaN

    function pctText(v: real): string {
        return isFinite(v) ? Math.round(v) + "%" : "—";
    }

    function diskPct(d): real {
        if (!d || !(d.total > 0)) return 0;
        return Math.max(0, Math.min(100, d.used / d.total * 100));
    }

    function mountLabel(mount: string): string {
        if (mount === "/") return "/ (root)";
        return mount;
    }

    PanelHeader {
        Layout.fillWidth: true
        appIcon: "system"
        iconTone: Colors.hue4
        title: "System monitor"
        subtitle: {
            const parts = [];
            if (SystemStats.cpuCores > 0) parts.push(SystemStats.cpuCores + " threads");
            if (SystemStats.gpuName !== "") parts.push(SystemStats.gpuName);
            return parts.length > 0 ? parts.join(" · ") : "Hardware overview";
        }

        RowLayout {
            spacing: 6
            Rectangle {
                width: 8
                height: 8
                radius: 4
                color: SystemStats.available ? Colors.success : Colors.muted
            }
            StyledText {
                text: SystemStats.available ? "LIVE" : "WAIT"
                color: SystemStats.available ? Colors.success : Colors.muted
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
            }
        }
    }

    // ---- CPU + GPU ---------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        SystemCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 286
            Layout.fillHeight: true
            iconName: "cpu"
            tone: Colors.hue4
            title: "Processor"
            subtitle: SystemStats.cpuModel !== "" ? SystemStats.cpuModel : "CPU"
            valueText: root.pctText(SystemStats.cpuUsage)
            fraction: SystemStats.cpuPercent / 100

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledText {
                    text: "TEMP " + SystemStats.formatTemp(SystemStats.cpuTemp)
                    color: SystemStats.tempColor(SystemStats.cpuTemp, Colors.hue1)
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                StyledText {
                    text: (SystemStats.cpuCores > 0 ? SystemStats.cpuCores + " threads" : "")
                        + (isFinite(SystemStats.load1) ? " · load " + SystemStats.load1.toFixed(2) : "")
                    muted: true
                    font.pixelSize: 10
                }
            }
        }

        SystemCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 286
            Layout.fillHeight: true
            iconName: "gpu"
            tone: Colors.hue5
            title: "Graphics"
            subtitle: SystemStats.gpuName !== "" ? SystemStats.gpuName : "GPU unavailable"
            valueText: root.pctText(SystemStats.gpuUsage)
            fraction: SystemStats.gpuPercent / 100

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledText {
                    text: SystemStats.gpuMemTotal > 0
                        ? ("VRAM " + SystemStats.formatBytes(SystemStats.gpuMemUsed) + " / " + SystemStats.formatBytes(SystemStats.gpuMemTotal))
                        : "VRAM —"
                    muted: true
                    font.pixelSize: 10
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                StyledText {
                    text: "TEMP " + SystemStats.formatTemp(SystemStats.gpuTemp)
                        + (isFinite(SystemStats.gpuPower) ? " · " + Math.round(SystemStats.gpuPower) + " W" : "")
                    color: SystemStats.tempColor(SystemStats.gpuTemp, Colors.hue1)
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    // ---- RAM + storage -----------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        SystemCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 286
            Layout.fillHeight: true
            iconName: "memory"
            tone: Colors.hue2
            title: "Memory"
            subtitle: "RAM and swap"
            valueText: root.pctText(SystemStats.memTotal > 0 ? SystemStats.memPercent : NaN)
            fraction: SystemStats.memPercent / 100

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledText {
                    text: SystemStats.memTotal > 0
                        ? (SystemStats.formatBytes(SystemStats.memUsed) + " / " + SystemStats.formatBytes(SystemStats.memTotal) + " RAM")
                        : "RAM —"
                    muted: true
                    font.pixelSize: 10
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                StyledText {
                    text: SystemStats.swapTotal > 0
                        ? ("Swap " + SystemStats.formatBytes(SystemStats.swapUsed) + " / " + SystemStats.formatBytes(SystemStats.swapTotal))
                        : "No swap"
                    muted: true
                    font.pixelSize: 10
                }
            }
        }

        SystemCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 286
            Layout.fillHeight: true
            iconName: "disk"
            tone: Colors.hue3
            title: "Storage"
            subtitle: root.shownDisks.length + (root.shownDisks.length === 1 ? " filesystem" : " filesystems")
                + (isFinite(SystemStats.nvmeTemp) ? " · NVMe " + SystemStats.formatTemp(SystemStats.nvmeTemp) : "")
            valueText: root.pctText(root.mainDiskPct)
            showBar: false
            fraction: 0

            Repeater {
                model: root.shownDisks

                delegate: ColumnLayout {
                    id: diskRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        StyledText {
                            text: root.mountLabel(diskRow.modelData.mount)
                            strong: true
                            font.pixelSize: 11
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        StyledText {
                            text: SystemStats.formatBytes(diskRow.modelData.used) + " / "
                                + SystemStats.formatBytes(diskRow.modelData.total)
                                + " · " + Math.round(root.diskPct(diskRow.modelData)) + "%"
                            muted: true
                            font.pixelSize: 10
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: 2.5
                        color: Colors.withAlpha(Colors.foreground, 0.08)

                        Rectangle {
                            visible: root.diskPct(diskRow.modelData) > 0.4
                            height: parent.height
                            width: parent.width * root.diskPct(diskRow.modelData) / 100
                            radius: parent.radius
                            color: Colors.hue3
                            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }

            StyledText {
                visible: SystemStats.available && root.shownDisks.length === 0
                text: "No mounted block devices found"
                muted: true
                font.pixelSize: 10
            }
        }
    }

    StyledText {
        visible: SystemStats.lastError !== ""
        Layout.fillWidth: true
        text: SystemStats.lastError
        color: Colors.error
        font.pixelSize: 10
        wrapMode: Text.Wrap
    }
}
