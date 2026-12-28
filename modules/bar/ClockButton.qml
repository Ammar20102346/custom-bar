import QtQuick
import Quickshell
import qs.components
import qs.services

// Compact clock button. One clean line in every orientation (time only in
// vertical bars; AM/PM shown in horizontal bars and in the popout).
// Hovering opens the clock/calendar popout after a short delay; click pins it.
BarButton {
    id: root

    property bool vertical: true

    readonly property date now: clock.date
    readonly property string timeText: Qt.formatTime(clock.date, Config.clock.show_seconds
        ? (Config.clock.hour_12 ? "h:mm:ss" : "HH:mm:ss")
        : (Config.clock.hour_12 ? "h:mm" : "HH:mm"))
    readonly property string ampm: clock.date.getHours() < 12 ? "AM" : "PM"

    implicitWidth: vertical ? 40 : (timeRow.implicitWidth + 22)
    implicitHeight: 40
    radius: 12
    hoverScale: 1.03
    highlightColor: Colors.accent

    SystemClock {
        id: clock
        precision: Config.clock.show_seconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    Row {
        id: timeRow
        anchors.centerIn: parent
        spacing: 4

        StyledText {
            text: root.timeText
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: root.vertical ? (Config.clock.show_seconds ? 8 : 12) : 13
            font.weight: Font.DemiBold
            color: root.active ? Colors.accent : Colors.foreground
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            Behavior on color { ColorAnimation { duration: Config.animMs } }
        }

        StyledText {
            visible: !root.vertical && Config.clock.hour_12
            text: root.ampm
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 9
            font.weight: Font.DemiBold
            color: root.active ? Colors.accent : Colors.muted
            anchors.verticalCenter: parent.verticalCenter
            Behavior on color { ColorAnimation { duration: Config.animMs } }
        }
    }
}
