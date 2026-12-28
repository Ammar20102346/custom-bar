import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

PopoutPanel {
    id: root

    panelWidth: 340

    PanelHeader {
        Layout.fillWidth: true
        appIcon: Audio.iconName
        iconTone: Colors.accent
        title: "Volume"
        subtitle: Audio.available ? Audio.deviceName : "No output device"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        StyledText {
            text: Audio.available ? (Audio.percent + "%") : "--"
            strong: true
            font.pixelSize: 30
            font.weight: Font.DemiBold
            color: Audio.muted ? Colors.muted : Colors.foreground
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                text: Audio.muted ? "Muted" : (Audio.percent > 100 ? "Boosted" : "Output volume")
                muted: true
                font.pixelSize: 11
            }
            StyledText {
                visible: Audio.percent > 100
                text: "up to " + Audio.maxPercent + "%"
                muted: true
                font.pixelSize: 11
            }
        }

        PanelButton {
            icon: Audio.muted ? Icons.volumeMute : Icons.volumeHigh
            label: Audio.muted ? "Unmute" : "Mute"
            tone: Audio.muted ? "accent" : "default"
            buttonEnabled: Audio.available
            onClicked: Audio.toggleMute()
        }
    }

    Slider {
        Layout.fillWidth: true
        from: 0
        to: Audio.maxPercent
        value: Math.min(Audio.percent, Audio.maxPercent)
        stepSize: 1
        sliderEnabled: Audio.available
        onMoved: value => Audio.setPercent(value)
    }

    RowLayout {
        Layout.fillWidth: true

        StyledText { text: "0%"; muted: true; font.pixelSize: 10 }
        Item { Layout.fillWidth: true }
        StyledText {
            visible: Audio.percent > 100
            text: "boost"
            color: Colors.warning
            font.pixelSize: 10
        }
        Item { Layout.fillWidth: true }
        StyledText { text: Audio.maxPercent + "%"; muted: true; font.pixelSize: 10 }
    }

    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Colors.withAlpha(Colors.foreground, 0.08)
    }

    StyledText {
        visible: Audio.sinks.length > 0
        text: "OUTPUT DEVICE"
        muted: true
        font.pixelSize: 10
        font.weight: Font.DemiBold
        font.letterSpacing: 0.9
    }

    PopupList {
        Layout.fillWidth: true
        maxHeight: 170
        spacing: 2

        Repeater {
            model: Audio.sinks

            delegate: Rectangle {
                id: sinkRow
                required property var modelData
                readonly property bool current: Audio.sink !== null && modelData.id === Audio.sink.id
                width: parent ? parent.width : 0
                height: 40
                radius: 10
                color: current
                    ? Colors.withAlpha(Colors.accent, 0.14)
                    : (rowMouse.containsMouse ? Colors.withAlpha(Colors.foreground, 0.07) : "transparent")

                Behavior on color { ColorAnimation { duration: Config.animMs } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    AppIcon {
                        name: "speaker"
                        size: 16
                        tone: sinkRow.current ? Colors.accent : Colors.muted
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            text: sinkRow.modelData.description || sinkRow.modelData.nickname || sinkRow.modelData.name || "Output device"
                            color: sinkRow.current ? Colors.accent : Colors.foreground
                            font.pixelSize: 12
                            font.weight: sinkRow.current ? Font.DemiBold : Font.Normal
                            Layout.fillWidth: true
                        }
                        StyledText {
                            visible: text !== ""
                            text: {
                                const d = sinkRow.modelData;
                                return (d.nickname && d.nickname !== d.description) ? d.nickname : (d.name || "");
                            }
                            muted: true
                            font.pixelSize: 10
                            Layout.fillWidth: true
                        }
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Audio.setDefaultSink(sinkRow.modelData)
                }
            }
        }
    }

    StyledText {
        visible: !Audio.available
        Layout.fillWidth: true
        text: "No PipeWire output device was found. Make sure PipeWire and WirePlumber are running."
        muted: true
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
}
