pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// Right-edge session surface. One always-mapped overlay window handles both:
//   1. the subtle pull-handle at the right edge (input region limited to the
//      handle while idle), which when dragged left pulls the panel out
//      interactively — the card position/opacity follows the pointer 1:1;
//      releasing past ~28% completes the open, otherwise it slides back;
//   2. the compact, draggable session card itself (same scale/fade/slide feel
//      as the other popouts) with Restart / Shutdown / Log out and a
//      confirmation step.
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    readonly property string screenName: win.targetScreen ? win.targetScreen.name : ""
    readonly property real screenW: win.targetScreen ? win.targetScreen.width : 1920
    readonly property real screenH: win.targetScreen ? win.targetScreen.height : 1080

    readonly property real cardW: 384
    readonly property real baseX: win.screenW - win.cardW - 16

    // Pull handle geometry (right screen edge, vertically centred).
    readonly property real hitW: 34
    readonly property real hitH: 168
    readonly property real hitX: win.screenW - win.hitW
    readonly property real hitY: Math.round((win.screenH - win.hitH) / 2)
    // Hide the idle pull-handle over fullscreen windows on this screen.
    readonly property bool fullscreenOnScreen: {
        const mon = Hypr.monitorFor(win.targetScreen);
        return !!(mon && mon.activeWorkspace && mon.activeWorkspace.hasFullscreen === true);
    }
    readonly property bool handleVisible: win.screenName !== "" && !Ui.sessionOpen && !win._closing
        && !Ui.modalOpen && !Ui.anyPopout && !win.fullscreenOnScreen

    property bool shown: false
    property bool _closing: false
    property real presence: 0
    property string confirmAction: ""
    property int focusIndex: 0
    property real dragOffset: 0
    property real dragStartOffset: 0
    property real _pressGlobalX: 0
    property bool _dismissByDrag: false
    property bool _dragging: false
    property bool pullMode: false
    readonly property real slideDistance: win.pullMode ? (win.cardW + 56) : 24

    // Interactive pull-from-edge gesture state
    property bool pulling: false
    property bool _moved: false
    property real pull: 0.0
    readonly property real pullDistance: 240
    readonly property real commitThreshold: 0.28

    readonly property string actionLabel: confirmAction === "restart" ? "Restart"
        : confirmAction === "shutdown" ? "Shut down"
        : confirmAction === "logout" ? "Log out" : ""
    readonly property string actionTitle: confirmAction === "restart" ? "Restart this computer?"
        : confirmAction === "shutdown" ? "Shut down this computer?"
        : confirmAction === "logout" ? "Log out of this session?" : ""
    readonly property string actionIcon: confirmAction === "restart" ? "restart"
        : confirmAction === "shutdown" ? "shutdown"
        : confirmAction === "logout" ? "logout" : "power"
    readonly property color actionColor: confirmAction === "shutdown" ? Colors.error
        : confirmAction === "restart" ? Colors.accent : Colors.hue4
    readonly property string actionDetail: confirmAction === "restart"
            ? "All running applications will be closed. Unsaved work may be lost."
        : confirmAction === "shutdown"
            ? "The computer will power off. Unsaved work may be lost."
        : confirmAction === "logout"
            ? "The Hyprland session will end and you will return to the login screen."
        : ""

    screen: win.targetScreen
    visible: win.screenName !== ""
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-session"
    WlrLayershell.keyboardFocus: (win.shown && !win._closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    // ---- input regions ------------------------------------------------------
    // Idle: only the handle area accepts pointer events (everything else is
    // click-through). Pulling / open / closing: the whole surface is active
    // (outside-click catcher + panel). Hidden by a modal/popout: empty region.
    Region { id: emptyMask }
    Region {
        id: handleMask
        x: win.hitX
        y: win.hitY
        width: win.hitW
        height: win.hitH
        radius: 12
    }
    Region {
        id: fullMask
        x: 0
        y: 0
        width: win.screenW
        height: win.screenH
    }
    mask: (win.shown || win._closing || Ui.sessionOpen || win.pulling || Ui.sessionPulling)
        ? fullMask
        : (win.handleVisible ? handleMask : emptyMask)

    // ---- state --------------------------------------------------------------

    function syncFromUi(): void {
        const want = Ui.sessionOpen && Ui.sessionScreen === win.screenName;
        if (want) {
            if (!win.shown) {
                win.shown = true;
                win._closing = false;
                win.confirmAction = "";
                win.focusIndex = 0;
                win.dragOffset = 0;
                win._dismissByDrag = false;
                win._dragging = false;
                Session.clear();
                if (Ui.sessionPulling) {
                    win.pullMode = true;
                    win.presence = Ui.sessionPullProgress;
                } else {
                    win.pullMode = false;
                    win.presence = 0;
                    if (Config.animMs <= 0) win.presence = 1;
                    else enterAnim.restart();
                }
            } else if (Ui.sessionPulling) {
                win.pullMode = true;
                win.presence = Ui.sessionPullProgress;
            } else if (win.pullMode) {
                win.pullMode = false;
                if (Config.animMs <= 0) win.presence = 1;
                else completePullAnim.restart();
            }
            focusTimer.restart();
            Qt.callLater(() => { if (win.shown && !win._closing) rootScope.forceActiveFocus(); });
        } else if (win.shown && !win._closing) {
            win._closing = true;
            win._dismissByDrag = false;
            win._dragging = false;
            if (Config.animMs <= 0) win.finishClose();
            else exitAnim.restart();
        }
    }

    function finishClose(): void {
        exitAnim.stop();
        win.shown = false;
        win._closing = false;
        win.presence = 0;
        win.confirmAction = "";
        win.dragOffset = 0;
        win._dismissByDrag = false;
        win._dragging = false;
        win.pullMode = false;
        win.pulling = false;
        win.pull = 0;
    }

    function requestClose(): void {
        if (Session.running) return;
        Ui.closeSession();
    }

    function confirmCurrent(): void {
        if (win.confirmAction === "" || Session.running) return;
        Session.run(win.confirmAction);
    }

    function beginAction(id: string): void {
        if (Session.running) return;
        Session.clear();
        win.dragOffset = 0;
        win.confirmAction = id;
        confirmScope.forceActiveFocus();
    }

    function cancelConfirm(): void {
        if (Session.running) return;
        Session.clear();
        win.confirmAction = "";
        rootScope.forceActiveFocus();
    }

    Connections {
        target: Ui
        function onSessionOpenChanged(): void { win.syncFromUi(); }
        function onSessionScreenChanged(): void { win.syncFromUi(); }
        function onSessionPullProgressChanged(): void {
            if (win.shown && win.pullMode && Ui.sessionPulling)
                win.presence = Ui.sessionPullProgress;
        }
        function onSessionPullingChanged(): void {
            win.syncFromUi();
        }
    }

    Timer {
        id: focusTimer
        interval: 70
        repeat: false
        onTriggered: {
            if (!win.shown || win._closing) return;
            if (win.confirmAction === "") rootScope.forceActiveFocus();
            else confirmScope.forceActiveFocus();
        }
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "presence"; to: 1; duration: Config.animMs; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: completePullAnim
        NumberAnimation { target: win; property: "presence"; to: 1; duration: Math.max(90, Math.round(Config.animMs * 0.7)); easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: win; property: "presence"; to: 0; duration: Math.max(80, Math.round(Config.animMs * 0.8)); easing.type: Easing.InCubic }
        NumberAnimation { target: win; property: "dragOffset"; to: win._dismissByDrag ? 150 : 0; duration: Math.max(80, Math.round(Config.animMs * 0.8)); easing.type: Easing.InCubic }
        onFinished: {
            if (win._closing) win.finishClose();
        }
    }

    NumberAnimation {
        id: snapBackAnim
        target: win
        property: "dragOffset"
        to: 0
        duration: Config.reducedMotion ? 0 : 180
        easing.type: Easing.OutCubic
    }

    // ---- outside-click catcher (active only while the panel is open) --------
    MouseArea {
        anchors.fill: parent
        enabled: win.shown && !win.pulling
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: win.requestClose()
    }

    // ---- compact session card -------------------------------------------------
    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: win.shown && !win.pulling
        visible: win.shown || win._closing

        Keys.onEscapePressed: event => {
            if (win.confirmAction !== "" && !Session.running) win.cancelConfirm();
            else win.requestClose();
            event.accepted = true;
        }
        Keys.onPressed: event => {
            if (win.confirmAction === "" && !Session.running) {
                if (event.key === Qt.Key_Down) {
                    win.focusIndex = (win.focusIndex + 1) % 3;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    win.focusIndex = (win.focusIndex + 2) % 3;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    const ids = ["restart", "shutdown", "logout"];
                    win.beginAction(ids[win.focusIndex]);
                    event.accepted = true;
                }
            }
        }

        Item {
            id: visual
            x: win.baseX + win.dragOffset + (1 - win.presence) * win.slideDistance
            y: Math.max(14, Math.min(win.screenH - card.height - 14, (win.screenH - card.height) / 2))
            width: win.cardW
            height: card.height
            opacity: win.presence
            scale: 0.95 + 0.05 * win.presence
            transformOrigin: Item.Right

            Behavior on y { NumberAnimation { duration: Config.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }

            LayeredShadow {
                target: card
                radius: card.radius
                spread: 18
                offsetY: 5
                tone: Colors.shadow
                strength: 1.0
            }

            Rectangle {
                id: card
                x: 0
                y: 0
                width: win.cardW
                height: contentCol.implicitHeight + 44
                radius: 24
                color: Colors.surface
                border.width: 1
                border.color: Colors.withAlpha(Colors.accent, 0.24)

                Behavior on color { ColorAnimation { duration: Config.animMs } }
                Behavior on border.color { ColorAnimation { duration: Config.animMs } }
                Behavior on height { NumberAnimation { duration: Config.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }

                // Drag surface (behind controls) — grab any empty area or the grip.
                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    enabled: !Session.running && win.shown
                    cursorShape: win._dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                    onPressed: event => {
                        win.dragStartOffset = win.dragOffset;
                        win._pressGlobalX = dragArea.mapToItem(null, event.x, event.y).x;
                        win._dragging = false;
                        snapBackAnim.stop();
                    }
                    onPositionChanged: event => {
                        if (!pressed) return;
                        const gx = dragArea.mapToItem(null, event.x, event.y).x;
                        const dx = gx - win._pressGlobalX;
                        if (!win._dragging && Math.abs(dx) > 5) win._dragging = true;
                        if (win._dragging)
                            win.dragOffset = Math.max(-18, Math.min(win.cardW + 30, win.dragStartOffset + dx));
                    }
                    onReleased: {
                        if (!win._dragging) return;
                        win._dragging = false;
                        if (win.dragOffset > 84) {
                            win._dismissByDrag = true;
                            Ui.closeSession();
                        } else {
                            snapBackAnim.restart();
                        }
                    }
                    onCanceled: {
                        win._dragging = false;
                        snapBackAnim.restart();
                    }
                }

                // Visual grip on the left side (passive; drags pass through to dragArea).
                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: 42
                    radius: 2
                    color: Colors.withAlpha(Colors.accent, 0.5)
                }

                FocusScope {
                    id: scope
                    anchors.fill: parent
                    anchors.leftMargin: 28
                    anchors.rightMargin: 24
                    anchors.topMargin: 20
                    anchors.bottomMargin: 18
                    focus: true

                    Keys.onEscapePressed: event => {
                        if (win.confirmAction !== "" && !Session.running) win.cancelConfirm();
                        else win.requestClose();
                        event.accepted = true;
                    }
                    Keys.onPressed: event => {
                        if (win.confirmAction === "" && !Session.running) {
                            if (event.key === Qt.Key_Down) {
                                win.focusIndex = (win.focusIndex + 1) % 3;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up) {
                                win.focusIndex = (win.focusIndex + 2) % 3;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                                const ids = ["restart", "shutdown", "logout"];
                                win.beginAction(ids[win.focusIndex]);
                                event.accepted = true;
                            }
                        }
                    }

                    ColumnLayout {
                        id: contentCol
                        anchors.fill: parent
                        spacing: 14

                        // Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 42
                                Layout.preferredHeight: 42
                                radius: 13
                                color: Colors.withAlpha(Colors.accent, 0.16)

                                AppIcon {
                                    anchors.centerIn: parent
                                    name: "power"
                                    size: 21
                                    tone: Colors.accent
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    text: "Session"
                                    strong: true
                                    font.pixelSize: 19
                                }
                                StyledText {
                                    text: "Restart, shut down or log out"
                                    muted: true
                                    font.pixelSize: 12
                                }
                            }

                            Item {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    color: Colors.withAlpha(Colors.foreground, closeMouse.containsMouse ? 0.12 : 0.05)
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    text: Icons.close
                                    size: 15
                                    tone: Colors.muted
                                }
                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !Session.running
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.requestClose()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Colors.withAlpha(Colors.foreground, 0.08)
                        }

                        // Stage: actions <-> confirmation
                        Item {
                            id: stage
                            Layout.fillWidth: true
                            implicitHeight: win.confirmAction === "" ? actionsView.implicitHeight : confirmCol.implicitHeight
                            clip: true

                            readonly property bool confirming: win.confirmAction !== ""

                            Column {
                                id: actionsView
                                width: parent.width
                                spacing: 8
                                opacity: stage.confirming ? 0 : 1
                                x: stage.confirming ? -16 : 0
                                visible: opacity > 0.01

                                Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.round(Config.animMs * 0.8); easing.type: Easing.OutCubic } }
                                Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.round(Config.animMs * 0.9); easing.type: Easing.OutCubic } }

                                StyledText {
                                    text: "POWER ACTIONS"
                                    muted: true
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1
                                    bottomPadding: 2
                                }

                                Repeater {
                                    model: [
                                        { id: "restart", label: "Restart", detail: "Reboot the computer", icon: "restart", color: Colors.accent },
                                        { id: "shutdown", label: "Shutdown", detail: "Power off the computer", icon: "shutdown", color: Colors.error },
                                        { id: "logout", label: "Log out", detail: "End the Hyprland session", icon: "logout", color: Colors.hue4 },
                                    ]

                                    delegate: Rectangle {
                                        id: actionRow
                                        required property var modelData
                                        required property int index
                                        readonly property bool hovered: actionMouse.containsMouse
                                        readonly property bool keyFocused: win.focusIndex === index

                                        width: actionsView.width
                                        height: 64
                                        radius: 16
                                        color: Colors.withAlpha(actionRow.modelData.color, actionRow.keyFocused ? 0.16 : (actionRow.hovered ? 0.12 : 0.055))
                                        border.width: 1
                                        border.color: (actionRow.hovered || actionRow.keyFocused)
                                            ? Colors.withAlpha(actionRow.modelData.color, 0.5)
                                            : Colors.withAlpha(Colors.foreground, 0.06)
                                        scale: actionMouse.pressed ? 0.985 : 1.0

                                        Behavior on color { ColorAnimation { duration: 150 } }
                                        Behavior on border.color { ColorAnimation { duration: 150 } }
                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 40
                                                Layout.preferredHeight: 40
                                                radius: 12
                                                color: Colors.withAlpha(actionRow.modelData.color, 0.15)

                                                AppIcon {
                                                    anchors.centerIn: parent
                                                    name: actionRow.modelData.icon
                                                    size: 20
                                                    tone: actionRow.modelData.color
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                StyledText {
                                                    text: actionRow.modelData.label
                                                    strong: true
                                                    font.pixelSize: 16
                                                }
                                                StyledText {
                                                    text: actionRow.modelData.detail
                                                    muted: true
                                                    font.pixelSize: 12
                                                }
                                            }

                                            Icon {
                                                text: Icons.chevronRight
                                                size: 15
                                                tone: actionRow.hovered || actionRow.keyFocused ? actionRow.modelData.color : Colors.muted
                                            }
                                        }

                                        MouseArea {
                                            id: actionMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.beginAction(actionRow.modelData.id)
                                        }
                                    }
                                }
                            }

                            FocusScope {
                                id: confirmScope
                                width: parent.width
                                height: confirmCol.implicitHeight
                                focus: stage.confirming
                                opacity: stage.confirming ? 1 : 0
                                x: stage.confirming ? 0 : 16
                                visible: opacity > 0.01

                                Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.round(Config.animMs * 0.85); easing.type: Easing.OutCubic } }
                                Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : Math.round(Config.animMs * 0.95); easing.type: Easing.OutCubic } }

                                Keys.onEscapePressed: event => {
                                    win.cancelConfirm();
                                    event.accepted = true;
                                }
                                Keys.onPressed: event => {
                                    if (!Session.running && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
                                        win.confirmCurrent();
                                        event.accepted = true;
                                    }
                                }

                                ColumnLayout {
                                    id: confirmCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    spacing: 12

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 58
                                        Layout.preferredHeight: 58
                                        radius: 18
                                        color: Colors.withAlpha(win.actionColor, 0.14)
                                        border.width: 1
                                        border.color: Colors.withAlpha(win.actionColor, 0.32)

                                        AppIcon {
                                            anchors.centerIn: parent
                                            name: win.actionIcon
                                            size: 28
                                            tone: win.actionColor
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: win.actionTitle
                                        strong: true
                                        font.pixelSize: 19
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: win.actionDetail
                                        muted: true
                                        font.pixelSize: 13
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.WordWrap
                                    }

                                    RowLayout {
                                        visible: Session.running
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 8

                                        Spinner { size: 14; tone: Colors.accent }
                                        StyledText {
                                            text: "Running " + win.actionLabel.toLowerCase() + "…"
                                            muted: true
                                            font.pixelSize: 12
                                        }
                                    }

                                    Rectangle {
                                        visible: Session.error !== ""
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: errorText.implicitHeight + 18
                                        radius: 10
                                        color: Colors.withAlpha(Colors.error, 0.12)
                                        border.width: 1
                                        border.color: Colors.withAlpha(Colors.error, 0.3)

                                        StyledText {
                                            id: errorText
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.margins: 9
                                            text: Session.error
                                            color: Colors.error
                                            font.pixelSize: 11
                                            wrapMode: Text.Wrap
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        spacing: 10

                                        PanelButton {
                                            Layout.fillWidth: true
                                            large: true
                                            label: "Cancel"
                                            buttonEnabled: !Session.running
                                            onClicked: win.cancelConfirm()
                                        }

                                        PanelButton {
                                            Layout.fillWidth: true
                                            large: true
                                            tone: win.confirmAction === "shutdown" ? "danger" : "accent"
                                            icon: ""
                                            label: Session.running ? (win.actionLabel + "…") : win.actionLabel
                                            busy: Session.running
                                            onClicked: win.confirmCurrent()
                                        }
                                    }
                                }
                            }
                        }

                        // Footer hint
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Icon {
                                text: Icons.infoOutline
                                size: 13
                                tone: Colors.muted
                                dim: true
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: win.confirmAction === ""
                                    ? "Esc or click outside to close · drag sideways to dismiss"
                                    : "Confirmation is required before running this action"
                                muted: true
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- right-edge pull handle -------------------------------------------------
    Item {
        id: handleItem
        x: win.hitX
        y: win.hitY
        width: win.hitW
        height: win.hitH
        opacity: (win.handleVisible || win.pulling) ? 1 : 0
        visible: opacity > 0.001
        z: 10

        Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : 150; easing.type: Easing.OutCubic } }

        property bool hovered: handleMouse.containsMouse

        Rectangle {
            id: tab

            width: (handleItem.hovered || win.pulling) ? 12 : 7
            height: 92 + Math.round(win.pull * 20)
            radius: 6
            x: win.hitW - width - Math.round(win.pull * 22)
            y: (parent.height - height) / 2
            color: Colors.withAlpha(Colors.hue4, (handleItem.hovered || win.pulling) ? (0.72 + 0.28 * win.pull) : 0.55)
            border.width: 1
            border.color: Colors.withAlpha(Colors.accent, 0.35 + 0.5 * win.pull)

            Behavior on width { NumberAnimation { duration: Config.reducedMotion ? 0 : 150; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: Config.reducedMotion ? 0 : 80; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Config.animMs } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Column {
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: 3
                    Rectangle {
                        width: 3
                        height: 3
                        radius: 1.5
                        color: Colors.withAlpha(Colors.background, 0.8)
                    }
                }
            }
        }

        MouseArea {
            id: handleMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: win.handleVisible || win.pulling
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            cursorShape: win.pulling ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onPressed: event => {
                if (!win.handleVisible) return;
                win.pulling = true;
                win._moved = false;
                win.pull = 0;
                win._pressGlobalX = handleMouse.mapToItem(null, event.x, event.y).x;
                Ui.beginSessionPull(win.screenName !== "" ? win.screenName : Ui.defaultScreenName());
            }
            onPositionChanged: event => {
                if (!pressed || !win.pulling) return;
                const gx = handleMouse.mapToItem(null, event.x, event.y).x;
                const dx = win._pressGlobalX - gx;
                if (Math.abs(dx) > 5) win._moved = true;
                const p = Math.max(0, Math.min(1, dx / win.pullDistance));
                win.pull = p;
                Ui.updateSessionPull(p);
            }
            onReleased: {
                if (!win.pulling) return;
                win.pulling = false;
                const commit = !win._moved || win.pull >= win.commitThreshold;
                win.pull = 0;
                Ui.endSessionPull(commit);
            }
            onCanceled: {
                if (!win.pulling) return;
                win.pulling = false;
                win.pull = 0;
                Ui.endSessionPull(false);
            }
        }
    }

    Component.onCompleted: syncFromUi()
}
