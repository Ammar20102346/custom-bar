pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// DBusMenu context menu for a system-tray item. Reuses the regular popout
// window (anchored at the tray icon, outside-click/Escape close) and supports
// one or more nested submenu levels with a Back row.
PopoutPanel {
    id: root

    panelWidth: 236

    property var menuStack: []
    property var currentHandle: Ui.trayMenuHandle

    function resetMenu(): void {
        root.menuStack = [];
        root.currentHandle = Ui.trayMenuHandle;
    }

    function pushMenu(entry): void {
        const s = root.menuStack.slice();
        s.push(root.currentHandle);
        root.menuStack = s;
        root.currentHandle = entry;
    }

    function popMenu(): void {
        if (root.menuStack.length === 0) return;
        const s = root.menuStack.slice();
        const prev = s.pop();
        root.menuStack = s;
        root.currentHandle = prev;
    }

    Component.onCompleted: root.resetMenu()

    Connections {
        target: Ui
        function onTrayMenuKeyChanged(): void { root.resetMenu(); }
    }

    QsMenuOpener {
        id: opener
        menu: root.currentHandle
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.menuStack.length > 0 || Ui.trayMenuTitle !== ""

        Item {
            visible: root.menuStack.length > 0
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: colorsMouse.containsMouse ? Colors.withAlpha(Colors.foreground, 0.1) : "transparent"
            }
            Icon { anchors.centerIn: parent; text: Icons.chevronLeft; size: 14; tone: Colors.foreground }
            MouseArea {
                id: colorsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.popMenu()
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Ui.trayMenuTitle !== "" ? Ui.trayMenuTitle : "Menu"
            strong: true
            font.pixelSize: 13
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        Repeater {
            model: opener.children

            delegate: Item {
                id: rowWrap
                required property QsMenuEntry modelData
                Layout.fillWidth: true
                implicitHeight: rowWrap.modelData.isSeparator ? 9 : 34

                Rectangle {
                    visible: rowWrap.modelData.isSeparator
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: Colors.withAlpha(Colors.foreground, 0.1)
                }

                Rectangle {
                    visible: !rowWrap.modelData.isSeparator
                    anchors.fill: parent
                    radius: 9
                    color: rowMouse.containsMouse && rowWrap.modelData.enabled
                        ? Colors.withAlpha(Colors.accent, 0.14) : "transparent"
                }

                RowLayout {
                    visible: !rowWrap.modelData.isSeparator
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    IconImage {
                        visible: rowWrap.modelData.icon !== ""
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: rowWrap.modelData.icon !== "" ? Tray.iconUrl(rowWrap.modelData.icon) : ""
                        asynchronous: true
                        mipmap: true
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: rowWrap.modelData.text !== "" ? rowWrap.modelData.text : " "
                        color: rowWrap.modelData.enabled ? Colors.foreground : Colors.muted
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Icon {
                        visible: rowWrap.modelData.checkState !== Qt.Unchecked
                        text: Icons.check
                        size: 13
                        tone: Colors.accent
                    }

                    Icon {
                        visible: rowWrap.modelData.hasChildren
                        text: Icons.chevronRight
                        size: 13
                        tone: Colors.muted
                    }
                }

                MouseArea {
                    id: rowMouse
                    visible: !rowWrap.modelData.isSeparator
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: rowWrap.modelData.enabled
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (rowWrap.modelData.hasChildren) {
                            root.pushMenu(rowWrap.modelData);
                        } else if (rowWrap.modelData.text === "Open clipboard"
                                   && Ui.trayMenuOwner.indexOf("clipvault") === 0) {
                            // clipvault's own `open` targets Caelestia; use the
                            // built-in custom-bar clipboard popup instead.
                            const scr = Ui.anchorScreen;
                            Ui.closePopout();
                            Ui.openClipboard(scr);
                        } else {
                            rowWrap.modelData.triggered();
                            Ui.closePopout();
                        }
                    }
                }
            }
        }

        StyledText {
            visible: opener.children.length === 0
            Layout.fillWidth: true
            text: "No menu items"
            muted: true
            font.pixelSize: 11
        }
    }
}
