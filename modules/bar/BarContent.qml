pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.services

// Arranges the bar modules. Upper cluster: workspaces + clock.
// Lower cluster: status controls + power. Works for all four bar edges.
Item {
    id: root

    required property var barHost
    required property ShellScreen screen

    readonly property bool vertical: barHost.vertical
    readonly property real btnW: vertical ? Config.bar.thickness - 8 : 40
    readonly property real btnH: vertical ? 40 : Config.bar.thickness - 8
    readonly property bool popHere: Ui.anyPopout && Ui.anchorScreen === screen.name
    readonly property bool netConnected: Net.state === "wifi" || Net.state === "ethernet"
    readonly property bool netBusy: Net.state === "connecting"

    function pop(name: string, item): void {
        root.barHost.openPopoutFor(name, item);
    }

    Flow {
        id: upperFlow
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 3
        x: root.vertical ? (root.width - width) / 2 : 0
        y: root.vertical ? 0 : (root.height - height) / 2

        Workspaces {
            width: root.vertical ? root.btnW : implicitWidth
            height: root.vertical ? implicitHeight : root.btnH
            screen: root.screen
            vertical: root.vertical
        }

        ClockButton {
            id: clockBtn
            width: root.vertical ? root.btnW : implicitWidth
            height: root.vertical ? 40 : root.btnH
            vertical: root.vertical
            active: root.popHere && Ui.activePopout === "clock"
            onClicked: {
                const a = root.barHost.anchorFor(clockBtn);
                Ui.clockClick(a.x, a.y, root.screen.name);
            }
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(clockBtn);
                Ui.clockButtonHover(inside, a.x, a.y, root.screen.name);
            }
        }
    }

    Flow {
        id: statusFlow
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 3
        x: root.vertical ? (root.width - width) / 2 : root.width - width
        y: root.vertical ? root.height - height : (root.height - height) / 2

        BarIconButton {
            id: volBtn
            width: root.btnW
            height: root.btnH
            iconName: Audio.iconName
            tone: Colors.accent
            dim: !Audio.available
            active: root.popHere && Ui.activePopout === "volume"
            onClicked: root.pop("volume", volBtn)
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(volBtn);
                Ui.moduleButtonHover("volume", inside, a.x, a.y, root.screen.name);
            }
            onWheeled: delta => Audio.step(delta > 0 ? Config.volume.step : -Config.volume.step)
        }

        BarIconButton {
            id: brightBtn
            width: root.btnW
            height: root.btnH
            iconName: Brightness.iconName
            tone: Colors.hue3
            dim: !Brightness.available
            active: root.popHere && Ui.activePopout === "brightness"
            onClicked: root.pop("brightness", brightBtn)
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(brightBtn);
                Ui.moduleButtonHover("brightness", inside, a.x, a.y, root.screen.name);
            }
            onWheeled: delta => {
                if (Brightness.available) Brightness.step(delta > 0 ? Config.brightness.step : -Config.brightness.step);
            }
        }

        BarIconButton {
            id: btBtn
            width: root.btnW
            height: root.btnH
            iconName: Bluetooth.iconName
            tone: Colors.hue5
            dim: !Bluetooth.enabled
            showDot: Bluetooth.hasConnected
            dotColor: Colors.hue5
            active: root.popHere && Ui.activePopout === "bluetooth"
            onClicked: root.pop("bluetooth", btBtn)
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(btBtn);
                Ui.moduleButtonHover("bluetooth", inside, a.x, a.y, root.screen.name);
            }
        }

        BarIconButton {
            id: netBtn
            width: root.btnW
            height: root.btnH
            iconName: Net.iconName
            tone: Colors.hue2
            dim: !root.netConnected && !root.netBusy
            pulse: root.netBusy
            showDot: root.netConnected
            dotColor: Colors.hue2
            active: root.popHere && Ui.activePopout === "network"
            onClicked: root.pop("network", netBtn)
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(netBtn);
                Ui.moduleButtonHover("network", inside, a.x, a.y, root.screen.name);
            }
        }

        BarButton {
            id: langBtn
            width: root.btnW
            height: root.btnH
            highlightColor: Colors.hue6
            active: root.popHere && Ui.activePopout === "language"

            Rectangle {
                anchors.centerIn: parent
                width: 32
                height: 26
                radius: 9
                color: Colors.withAlpha(Colors.hue6, langBtn.active ? 0.26 : (langBtn.hovered ? 0.16 : 0.09))
                border.width: 1
                border.color: Colors.withAlpha(Colors.hue6, langBtn.active ? 0.55 : (langBtn.hovered ? 0.35 : 0.2))
                Behavior on color { ColorAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
            }

            StyledText {
                anchors.centerIn: parent
                text: Keyboard.currentLabel
                strong: true
                font.pixelSize: Math.max(10, Math.min(13, Config.bar.icon_size - 8))
                font.weight: Font.DemiBold
                color: langBtn.active ? Colors.mix(Colors.hue6, Colors.foreground, 0.15)
                    : (langBtn.hovered ? Colors.mix(Colors.hue6, Colors.foreground, 0.3) : Colors.hue6)
            }

            onClicked: {
                if (Config.keyboard.click_to_cycle) Keyboard.cycle();
                else root.pop("language", langBtn);
            }
            onRightClicked: root.pop("language", langBtn)
            onHoverChanged: inside => {
                const a = root.barHost.anchorFor(langBtn);
                Ui.moduleButtonHover("language", inside, a.x, a.y, root.screen.name);
            }
        }

        BarIconButton {
            id: powerBtn
            width: root.btnW
            height: root.btnH
            iconName: "power"
            tone: Config.lastError !== "" ? Colors.error : Colors.hue1
            showDot: Config.lastError !== ""
            dotColor: Colors.error
            active: Ui.sessionOpen && Ui.sessionScreen === root.screen.name
            onClicked: Ui.toggleSession(root.screen.name)
        }
    }

    // Center button: opens the large live hardware dashboard (click only).
    BarIconButton {
        id: sysBtn
        anchors.centerIn: parent
        width: root.btnW
        height: root.btnH
        iconName: "system"
        tone: Colors.hue4
        active: root.popHere && Ui.activePopout === "system"
        onClicked: root.pop("system", sysBtn)
    }

    // System tray (StatusNotifierItem) icons, placed just below the center
    // dashboard button in vertical bars (to its right in horizontal bars).
    Flow {
        id: trayFlow
        visible: Tray.count > 0
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 3
        x: root.vertical ? (root.width - width) / 2 : sysBtn.x + sysBtn.width + 12
        y: root.vertical ? sysBtn.y + sysBtn.height + 12 : (root.height - height) / 2

        Repeater {
            model: Tray.items

            delegate: TrayButton {
                required property var modelData
                item: modelData
                barHost: root.barHost
                screenName: root.screen.name
                width: root.vertical ? root.btnW : 38
                height: 38
            }
        }
    }
}
