pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.components
import qs.services

// One system-tray icon button. Left click activates (or opens the menu when
// the item is menu-only), right click opens the DBusMenu when available,
// middle click secondary-activates and the wheel is forwarded to the item.
BarButton {
    id: root

    required property var item
    property var barHost: null
    property string screenName: ""

    readonly property bool attention: root.item !== null && root.item !== undefined
        && root.item.status === Status.NeedsAttention
    readonly property string iconSrc: Tray.itemIcon(root.item)

    implicitWidth: 38
    implicitHeight: 38
    radius: 10
    hoverScale: 1.05
    highlightColor: Colors.accent

    function openTrayMenu(): void {
        if (!root.item || !root.item.hasMenu || !root.item.menu || !root.barHost) return;
        Ui.hideTrayTooltip("");
        const a = root.barHost.anchorFor(root);
        Ui.openTrayMenu(root.item, a.x, a.y, root.screenName);
    }

    function showHoverTooltip(): void {
        if (!root.item || !root.barHost || Ui.modalOpen) return;
        const a = root.barHost.anchorFor(root);
        Ui.showTrayTooltip(Tray.itemLabel(root.item), Tray.itemDescription(root.item), a.x, a.y, root.screenName);
    }

    onHoverChanged: inside => {
        if (inside) root.showHoverTooltip();
        else Ui.hideTrayTooltip(root.screenName);
    }
    onVisibleChanged: {
        if (!root.visible) Ui.hideTrayTooltip(root.screenName);
    }

    IconImage {
        id: trayIcon
        anchors.centerIn: parent
        implicitSize: Math.max(14, Math.min(22, Config.bar.icon_size + 1))
        source: root.iconSrc
        asynchronous: true
        mipmap: true
        visible: root.iconSrc !== "" && status === Image.Ready
    }

    AppIcon {
        visible: !trayIcon.visible
        anchors.centerIn: parent
        name: "tray"
        size: Math.max(14, Math.min(20, Config.bar.icon_size))
        tone: root.hovered ? Colors.accent : Colors.muted
    }

    Rectangle {
        visible: root.attention
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        width: 5
        height: 5
        radius: 2.5
        color: Colors.hue1
    }

    onClicked: {
        if (!root.item) return;
        Ui.hideTrayTooltip("");
        if (String(root.item.id || "").toLowerCase() === "clipvault") {
            Ui.toggleClipboard(root.screenName);
        } else if (root.item.hasMenu) {
            root.openTrayMenu();
        } else {
            root.item.activate();
        }
    }
    onRightClicked: {
        if (!root.item) return;
        if (root.item.hasMenu) root.openTrayMenu();
        else root.item.secondaryActivate();
    }
    onMiddleClicked: {
        if (root.item) root.item.secondaryActivate();
    }
    onWheeled: delta => {
        if (root.item) root.item.scroll(delta, false);
    }
}
