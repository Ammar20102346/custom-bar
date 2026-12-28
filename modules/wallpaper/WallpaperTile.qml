import QtQuick
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// Wallpaper grid tile. Shows the image immediately (original image decoded
// asynchronously at thumbnail size) and swaps to the disk-cached thumbnail as
// soon as it is generated, so nothing ever sits on a blocking loading state.
Item {
    id: root

    required property var item
    required property int tileIndex
    property bool selected: false
    property bool hovered: mouse.containsMouse

    signal activated()
    signal doubleActivated()

    readonly property string thumb: Wallpapers.thumbs[item.path] || ""
    readonly property bool hasThumb: thumb !== ""
    readonly property string imgSource: Wallpapers.toUrl(hasThumb ? thumb : item.path)
    readonly property real imageH: height - 30

    Component.onCompleted: Wallpapers.requestThumb(item.path)

    Rectangle {
        id: frame
        x: 0
        y: 0
        width: parent.width
        height: root.imageH
        radius: 14
        clip: true
        color: Colors.withAlpha(Colors.surfaceHigh, 0.75)
        border.width: root.selected ? 2 : 1
        border.color: root.selected ? Colors.accent : (root.hovered ? Colors.withAlpha(Colors.accent, 0.45) : Colors.withAlpha(Colors.foreground, 0.08))
        scale: root.hovered && !Config.reducedMotion ? 1.015 : 1.0

        Behavior on border.color { ColorAnimation { duration: Config.animMs } }
        Behavior on scale { NumberAnimation { duration: Config.reducedMotion ? 0 : 140; easing.type: Easing.OutCubic } }

        // Quiet fallback while the image is decoding (no blocking spinner).
        Icon {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready
            text: Icons.imageOutline
            size: 24
            tone: Colors.muted
            opacity: 0.45
        }

        Image {
            id: img
            anchors.fill: parent
            asynchronous: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
            source: root.imgSource
            sourceSize.width: 480
            sourceSize.height: 300
            opacity: status === Image.Ready ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : 110; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            anchors.fill: parent
            visible: root.selected
            color: Colors.withAlpha(Colors.accent, 0.10)
        }

        // Selected check badge
        Rectangle {
            visible: root.selected
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            width: 24
            height: 24
            radius: 12
            color: Colors.accent

            Icon { anchors.centerIn: parent; text: Icons.check; size: 13; tone: Colors.accentForeground }
        }
    }

    StyledText {
        anchors.top: frame.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        text: root.item.name
        font.pixelSize: 11
        color: root.selected ? Colors.accent : (root.hovered ? Colors.foreground : Colors.muted)
        elide: Text.ElideMiddle
        horizontalAlignment: Text.AlignHCenter
        font.weight: root.selected ? Font.DemiBold : Font.Normal
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
        onDoubleClicked: root.doubleActivated()
    }
}
