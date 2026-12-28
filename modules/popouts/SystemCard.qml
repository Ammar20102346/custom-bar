import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// Rounded metric card used inside the system monitor popout.
Rectangle {
    id: root

    property string iconName: "system"
    property color tone: Colors.hue4
    property string title: ""
    property string subtitle: ""
    property string valueText: ""
    property real fraction: 0
    property bool showBar: true
    default property alias details: extra.data

    readonly property real clamped: Math.max(0, Math.min(1, root.fraction))

    radius: 14
    color: Colors.withAlpha(Colors.foreground, 0.045)
    border.width: 1
    border.color: Colors.withAlpha(Colors.accent, 0.16)
    implicitWidth: 0
    implicitHeight: body.implicitHeight + 28

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 10
                color: Colors.withAlpha(root.tone, 0.16)

                AppIcon {
                    anchors.centerIn: parent
                    name: root.iconName
                    size: 19
                    tone: root.tone
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    text: root.title
                    strong: true
                    font.pixelSize: 13
                    Layout.fillWidth: true
                }
                StyledText {
                    text: root.subtitle
                    muted: true
                    font.pixelSize: 10
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            StyledText {
                text: root.valueText
                strong: true
                font.pixelSize: 24
                font.weight: Font.DemiBold
                color: root.tone
                Layout.alignment: Qt.AlignVCenter
            }
        }

        Rectangle {
            visible: root.showBar
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? 7 : 0
            radius: 3.5
            color: Colors.withAlpha(Colors.foreground, 0.08)

            Rectangle {
                visible: root.clamped > 0.004
                height: parent.height
                width: Math.max(height, parent.width * root.clamped)
                radius: parent.radius
                color: root.tone
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            }
        }

        ColumnLayout {
            id: extra
            Layout.fillWidth: true
            spacing: 6
        }
    }
}
