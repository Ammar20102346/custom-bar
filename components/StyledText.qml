import QtQuick
import qs.services

// Body text with reliable font fallbacks. Fontconfig resolves missing glyphs
// (Arabic -> Noto Sans Arabic, CJK -> Noto Sans CJK, emoji -> Noto Color Emoji).
Text {
    id: root

    property bool strong: false
    property bool muted: false
    property bool dim: false
    property color tone: muted ? Colors.muted : Colors.foreground

    color: tone
    opacity: dim ? 0.65 : 1.0
    font.family: "Noto Sans"
    font.pixelSize: 13
    font.weight: strong ? Font.DemiBold : Font.Normal
    font.preferShaping: true
    textFormat: Text.PlainText
    wrapMode: Text.NoWrap
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter

    Behavior on color { ColorAnimation { duration: Colors.animDuration } }
    Behavior on opacity { NumberAnimation { duration: Config.animMs; easing.type: Easing.OutCubic } }
}
