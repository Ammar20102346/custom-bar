pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Transparent click catcher shown while a regular popout is open on this
// screen. It sits below the overlay popout window and covers everything except
// the bar strip, so:
//   - clicking anywhere outside the popout closes it (first click is consumed)
//   - the bar itself stays fully interactive (switching popouts takes one click)
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    readonly property string side: Config.bar.position
    readonly property real exclude: Config.bar.margin + Config.bar.thickness + 22
    readonly property bool wanted: Ui.anyPopout && (win.targetScreen ? Ui.anchorScreen === win.targetScreen.name : false) && !Ui.modalOpen

    screen: win.targetScreen
    visible: win.wanted
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "custom-bar-catcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    margins.top: win.side === "top" ? win.exclude : 0
    margins.bottom: win.side === "bottom" ? win.exclude : 0
    margins.left: win.side === "left" ? win.exclude : 0
    margins.right: win.side === "right" ? win.exclude : 0

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: {
            if (win.wanted) Ui.closePopout();
        }
    }
}
