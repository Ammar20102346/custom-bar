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
        appIcon: Brightness.iconName
        iconTone: Colors.hue3
        title: "Brightness"
        subtitle: Brightness.backendLabel
    }

    // Detecting backend
    RowLayout {
        visible: Brightness.backend === "detecting"
        Layout.fillWidth: true
        spacing: 10

        Spinner { size: 16; tone: Colors.accent }
        StyledText {
            text: "Detecting brightness control…"
            muted: true
            font.pixelSize: 12
            Layout.fillWidth: true
        }
    }

    // Unavailable: clear message, never a fake slider
    ColumnLayout {
        visible: Brightness.backend === "unavailable"
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            AppIcon {
                name: "brightness-off"
                size: 20
                tone: Colors.hue3
                opacity: 0.6
            }
            StyledText {
                text: "Brightness control is unavailable"
                strong: true
                font.pixelSize: 13
                Layout.fillWidth: true
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Brightness.unavailableReason
            muted: true
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        StyledText {
            Layout.fillWidth: true
            text: "On a desktop monitor, enable DDC/CI in the monitor menu and allow your user to access the i2c device (for example a udev rule for /dev/i2c-*). On laptops, a backlight device must be exposed by the kernel."
            muted: true
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PanelButton {
                icon: Icons.refresh
                label: "Retry detection"
                onClicked: Brightness.detect()
            }
        }
    }

    // Available controls
    ColumnLayout {
        visible: Brightness.available
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                text: Brightness.available ? (Math.round(Brightness.percent) + "%") : "--"
                strong: true
                font.pixelSize: 30
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }

            StyledText {
                visible: Brightness.setting
                text: "Applying…"
                muted: true
                font.pixelSize: 11
            }
        }

        Slider {
            Layout.fillWidth: true
            from: 0
            to: 100
            value: Brightness.percent
            stepSize: 1
            sliderEnabled: Brightness.available
            onMoved: value => Brightness.setPercent(value)
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText { text: "1%"; muted: true; font.pixelSize: 10 }
            Item { Layout.fillWidth: true }
            StyledText {
                text: Brightness.backend === "ddc" ? "Debounced for DDC/CI" : "Backlight"
                muted: true
                font.pixelSize: 10
            }
            Item { Layout.fillWidth: true }
            StyledText { text: "100%"; muted: true; font.pixelSize: 10 }
        }

        StyledText {
            visible: Brightness.lastError !== ""
            Layout.fillWidth: true
            text: Brightness.lastError
            color: Colors.error
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
