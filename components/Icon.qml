import QtQuick
import qs.services

// Nerd Font icon glyph.
Text {
    id: root

    property color tone: Colors.foreground
    property real size: Config.bar.icon_size
    property bool dim: false

    color: tone
    opacity: dim ? 0.45 : 1.0
    font.family: "JetBrainsMono Nerd Font"
    font.pixelSize: Math.round(size)
    textFormat: Text.PlainText
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.QtRendering

    Behavior on color { ColorAnimation { duration: Colors.animDuration } }
    Behavior on opacity { NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
}
