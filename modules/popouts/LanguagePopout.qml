import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

PopoutPanel {
    id: root

    panelWidth: 320

    Component.onCompleted: Keyboard.refresh()

    PanelHeader {
        Layout.fillWidth: true
        appIcon: "keyboard"
        iconTone: Colors.hue6
        title: "Keyboard layout"
        subtitle: Keyboard.currentName
    }

    PopupList {
        Layout.fillWidth: true
        maxHeight: 240
        spacing: 2

        Repeater {
            model: Keyboard.layouts

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index

                readonly property bool current: Keyboard.activeIndex === index

                width: parent ? parent.width : 0
                height: 46
                radius: 10
                color: current
                    ? Colors.withAlpha(Colors.accent, 0.14)
                    : (rowMouse.containsMouse ? Colors.withAlpha(Colors.foreground, 0.07) : "transparent")

                Behavior on color { ColorAnimation { duration: Config.animMs } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 10
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 28
                        radius: 8
                        color: row.current ? Colors.hue6 : Colors.withAlpha(Colors.hue6, 0.12)

                        StyledText {
                            anchors.centerIn: parent
                            text: row.modelData.label
                            color: row.current ? Colors.background : Colors.hue6
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            text: row.modelData.name
                            strong: row.current
                            color: row.current ? Colors.hue6 : Colors.foreground
                            font.pixelSize: 13
                            Layout.fillWidth: true
                        }
                        StyledText {
                            text: row.modelData.code + (row.modelData.variant ? " · " + row.modelData.variant : "")
                            muted: true
                            font.pixelSize: 10
                            Layout.fillWidth: true
                        }
                    }

                    Icon {
                        visible: row.current
                        text: Icons.check
                        size: 16
                        tone: Colors.hue6
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Keyboard.select(row.index);
                        Ui.closePopout();
                    }
                }
            }
        }
    }

    StyledText {
        visible: Keyboard.layouts.length <= 1
        Layout.fillWidth: true
        text: "Only one layout is configured in Hyprland (input.kb_layout)."
        muted: true
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    StyledText {
        visible: Keyboard.error !== ""
        Layout.fillWidth: true
        text: Keyboard.error
        color: Colors.error
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    StyledText {
        Layout.fillWidth: true
        text: Config.keyboard.click_to_cycle
            ? "Clicking the bar badge cycles layouts. Right-click always opens this selector. Layouts come from your Hyprland configuration."
            : "Clicking the bar badge opens this selector. Layouts are read from your Hyprland configuration and update when you cycle them with your keybinding."
        muted: true
        font.pixelSize: 10
        wrapMode: Text.Wrap
    }
}
