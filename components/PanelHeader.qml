import QtQuick
import QtQuick.Layouts
import qs.services

// Shared popout header: accent icon, title, optional subtitle, trailing slot.
RowLayout {
    id: root

    property string appIcon: ""
    property color iconTone: Colors.accent
    property string title: ""
    property string subtitle: ""
    default property alias trailing: trail.data

    spacing: 10

    AppIcon {
        visible: root.appIcon !== ""
        name: root.appIcon
        size: 20
        tone: root.iconTone
        Layout.alignment: Qt.AlignVCenter
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 1

        StyledText {
            text: root.title
            strong: true
            font.pixelSize: 15
            Layout.fillWidth: true
        }
        StyledText {
            visible: root.subtitle !== ""
            text: root.subtitle
            muted: true
            font.pixelSize: 11
            Layout.fillWidth: true
        }
    }

    RowLayout {
        id: trail
        spacing: 8
        Layout.alignment: Qt.AlignVCenter
    }
}
