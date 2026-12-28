pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// Full-screen wallpaper selector: responsive thumbnail grid, search/filter,
// keyboard + mouse navigation, larger preview, and apply via shellctl
// (awww + Pywal without wallpaper handling + live palette refresh).
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    readonly property string screenName: win.targetScreen ? win.targetScreen.name : ""
    readonly property real screenW: win.targetScreen ? win.targetScreen.width : 1920
    readonly property real screenH: win.targetScreen ? win.targetScreen.height : 1080
    property bool shown: false
    property real presence: 0
    property bool _closing: false
    property string query: ""
    property string previewPath: ""

    readonly property var filtered: {
        const q = win.query.trim().toLowerCase();
        const src = Wallpapers.items || [];
        if (q === "") return src;
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const it = src[i];
            if (!it) continue;
            if ((it.name || "").toLowerCase().indexOf(q) >= 0 || (it.dir || "").toLowerCase().indexOf(q) >= 0)
                out.push(it);
        }
        return out;
    }

    readonly property var previewItem: {
        const list = win.filtered;
        if (list.length === 0) return null;
        let idx = grid.currentIndex;
        if (idx < 0 || idx >= list.length) idx = 0;
        return list[idx];
    }

    screen: win.targetScreen
    visible: win.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-wallpaper"
    WlrLayershell.keyboardFocus: (win.shown && !win._closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    function syncFromUi(): void {
        const want = Ui.wallpaperOpen && Ui.wallpaperScreen === win.screenName;
        if (want) {
            if (!win.shown) {
                win.shown = true;
                win._closing = false;
                win.presence = 0;
                win.query = "";
                win.previewPath = "";
                Wallpapers.applyError = "";
                grid.currentIndex = 0;
                Wallpapers.refresh();
                if (Config.animMs <= 0) win.presence = 1;
                else enterAnim.restart();
                Qt.callLater(() => { if (win.shown) grid.forceActiveFocus(); });
            }
        } else if (win.shown && !win._closing) {
            win._closing = true;
            if (Config.animMs <= 0) win.finishClose();
            else exitAnim.restart();
        }
    }

    function finishClose(): void {
        exitAnim.stop();
        win.shown = false;
        win._closing = false;
        win.presence = 0;
    }

    function closeSelector(): void {
        if (win._closing) return;
        Ui.closeWallpaper();
    }

    function applySelected(): void {
        const it = win.previewItem;
        if (!it || Wallpapers.applying) return;
        // Dismiss the selector first; the wallpaper (and palette) change right
        // after the exit animation has started.
        Wallpapers.apply(it.path);
        Ui.closeWallpaper();
    }

    Connections {
        target: Ui
        function onWallpaperOpenChanged(): void { win.syncFromUi(); }
        function onWallpaperScreenChanged(): void { win.syncFromUi(); }
    }

    Connections {
        target: Wallpapers
        function onApplied(image): void {
            if (win.shown) Ui.closeWallpaper();
        }
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: win; property: "presence"; from: 0; to: 1; duration: Config.animMs; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: win; property: "presence"; to: 0; duration: Math.max(80, Math.round(Config.animMs * 0.8)); easing.type: Easing.InCubic }
        onFinished: { if (win._closing) win.finishClose(); }
    }

    // Dimmed backdrop: click outside the card closes the selector.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.6)
        opacity: win.presence

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: win.closeSelector()
        }
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true
        opacity: win.presence

        Keys.onEscapePressed: event => {
            win.closeSelector();
            event.accepted = true;
        }

        Item {
            id: cardWrap
            anchors.centerIn: parent
            width: Math.min(win.screenW - 96, 1340)
            height: Math.min(win.screenH - 84, 920)
            scale: 0.965 + 0.035 * win.presence

            LayeredShadow {
                target: card
                radius: 26
                spread: 28
                offsetY: 8
                tone: Colors.shadow
                strength: 1.35
            }

            Rectangle {
                id: card
                anchors.fill: parent
                radius: 26
                color: Colors.surface
                border.width: 1
                border.color: Colors.withAlpha(Colors.accent, 0.24)

                // Swallow clicks inside the card so they never reach the backdrop.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    propagateComposedEvents: false
                    onPressed: event => event.accepted = true
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 14

                    // ---------- Header ----------
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            radius: 14
                            color: Colors.withAlpha(Colors.accent, 0.16)
                            Icon { anchors.centerIn: parent; text: Icons.wallpaper; size: 21; tone: Colors.accent }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                text: "Wallpapers"
                                strong: true
                                font.pixelSize: 19
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: {
                                    const total = (Wallpapers.items || []).length;
                                    const shownN = win.filtered.length;
                                    const count = win.query.trim() === "" ? (total + (total === 1 ? " image" : " images")) : (shownN + " of " + total + " images");
                                    return count + " · " + (Config.wallpaper.directory || "no folder configured") + (Config.wallpaper.recursive ? " (recursive)" : "");
                                }
                                muted: true
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                        }

                        // Search field
                        Rectangle {
                            Layout.preferredWidth: Math.min(300, win.screenW * 0.22)
                            Layout.preferredHeight: 38
                            radius: 11
                            color: Colors.withAlpha(Colors.background, 0.75)
                            border.width: 1
                            border.color: searchInput.activeFocus ? Colors.withAlpha(Colors.accent, 0.6) : Colors.withAlpha(Colors.foreground, 0.1)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 6
                                spacing: 6

                                Icon { text: Icons.search; size: 15; tone: Colors.muted }

                                TextInput {
                                    id: searchInput
                                    Layout.fillWidth: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Colors.foreground
                                    selectionColor: Colors.accent
                                    selectedTextColor: Colors.accentForeground
                                    font.family: "Noto Sans"
                                    font.pixelSize: 12
                                    clip: true
                                    text: win.query
                                    onTextChanged: {
                                        if (text !== win.query) win.query = text;
                                        grid.currentIndex = 0;
                                    }
                                    onAccepted: grid.forceActiveFocus()
                                    Keys.onDownPressed: event => { grid.forceActiveFocus(); if (grid.currentIndex < 0 && grid.count > 0) grid.currentIndex = 0; event.accepted = true; }
                                    Keys.onTabPressed: event => { grid.forceActiveFocus(); event.accepted = true; }
                                    Keys.onEscapePressed: event => {
                                        if (text !== "") {
                                            text = "";
                                            win.query = "";
                                        } else {
                                            win.closeSelector();
                                        }
                                        event.accepted = true;
                                    }

                                    StyledText {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchInput.text.length === 0
                                        text: "Search by filename…"
                                        muted: true
                                        font.pixelSize: 12
                                    }
                                }

                                Item {
                                    visible: searchInput.text.length > 0
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    Rectangle { anchors.fill: parent; radius: 7; color: Colors.withAlpha(Colors.foreground, clearMouse.containsMouse ? 0.14 : 0.0) }
                                    Icon { anchors.centerIn: parent; text: Icons.close; size: 12; tone: Colors.muted }
                                    MouseArea {
                                        id: clearMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { searchInput.text = ""; win.query = ""; searchInput.forceActiveFocus(); }
                                    }
                                }
                            }
                        }

                        // Close button
                        Item {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: Colors.withAlpha(Colors.foreground, closeMouse.containsMouse ? 0.12 : 0.05)
                            }
                            Icon { anchors.centerIn: parent; text: Icons.close; size: 15; tone: Colors.muted }
                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.closeSelector()
                            }
                        }
                    }

                    // ---------- Body ----------
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 18

                        // Left: grid area
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumWidth: 0

                            // Loading state
                            ColumnLayout {
                                visible: Wallpapers.loading && (Wallpapers.items || []).length === 0
                                anchors.centerIn: parent
                                spacing: 10
                                Spinner { Layout.alignment: Qt.AlignHCenter; size: 24; tone: Colors.accent }
                                StyledText { text: "Scanning wallpaper folder…"; muted: true; font.pixelSize: 13 }
                            }

                            // Error state
                            ColumnLayout {
                                visible: !Wallpapers.loading && Wallpapers.error !== "" && (Wallpapers.items || []).length === 0
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 40, 420)
                                spacing: 10

                                Icon { Layout.alignment: Qt.AlignHCenter; text: Icons.alertCircleOutline; size: 34; tone: Colors.error }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: Wallpapers.error
                                    font.pixelSize: 13
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: "Choose another wallpaper folder in the setup wizard:"
                                    muted: true
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                                PanelButton {
                                    Layout.alignment: Qt.AlignHCenter
                                    icon: Icons.tune
                                    label: "Open setup wizard"
                                    onClicked: {
                                        Ui.openSetup(Ui.defaultScreenName());
                                    }
                                }
                                PanelButton {
                                    Layout.alignment: Qt.AlignHCenter
                                    tone: "ghost"
                                    icon: Icons.refresh
                                    label: "Try again"
                                    onClicked: Wallpapers.refresh()
                                }
                            }

                            // Empty folder state
                            ColumnLayout {
                                visible: Wallpapers.loadedOnce && !Wallpapers.loading && Wallpapers.error === "" && (Wallpapers.items || []).length === 0
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 40, 420)
                                spacing: 8

                                Icon { Layout.alignment: Qt.AlignHCenter; text: Icons.imageOutline; size: 36; tone: Colors.muted }
                                StyledText { text: "No supported images found"; strong: true; font.pixelSize: 14; Layout.alignment: Qt.AlignHCenter }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: "Add JPG, JPEG, PNG or WebP files to this folder" + (Config.wallpaper.recursive ? " (subfolders are included)" : "") + ", or pick another folder in the setup wizard."
                                    muted: true
                                    font.pixelSize: 12
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                }
                                PanelButton {
                                    Layout.alignment: Qt.AlignHCenter
                                    icon: Icons.refresh
                                    label: "Rescan"
                                    onClicked: Wallpapers.refresh()
                                }
                            }

                            // No search results
                            ColumnLayout {
                                visible: (Wallpapers.items || []).length > 0 && win.filtered.length === 0
                                anchors.centerIn: parent
                                spacing: 8
                                Icon { Layout.alignment: Qt.AlignHCenter; text: Icons.search; size: 30; tone: Colors.muted }
                                StyledText { text: "No images match “" + win.query + "”"; font.pixelSize: 13; Layout.alignment: Qt.AlignHCenter }
                                PanelButton {
                                    Layout.alignment: Qt.AlignHCenter
                                    small: true
                                    tone: "ghost"
                                    label: "Clear search"
                                    onClicked: { searchInput.text = ""; win.query = ""; searchInput.forceActiveFocus(); }
                                }
                            }

                            // Thumbnail grid
                            GridView {
                                id: grid
                                anchors.fill: parent
                                visible: win.filtered.length > 0
                                clip: true
                                focus: true
                                boundsBehavior: Flickable.StopAtBounds
                                cacheBuffer: 700
                                keyNavigationWraps: true
                                readonly property bool wide: width > 650
                                cellWidth: Math.max(170, Math.floor(width / Math.max(1, Math.floor(width / 236))))
                                cellHeight: Math.round(cellWidth * 0.565) + 38
                                model: win.filtered

                                delegate: Item {
                                    id: tileWrap
                                    required property var modelData
                                    required property int index

                                    width: grid.cellWidth
                                    height: grid.cellHeight

                                    WallpaperTile {
                                        anchors.fill: parent
                                        anchors.leftMargin: 5
                                        anchors.rightMargin: 5
                                        anchors.topMargin: 4
                                        anchors.bottomMargin: 4
                                        item: tileWrap.modelData
                                        tileIndex: tileWrap.index
                                        selected: grid.currentIndex === tileWrap.index || (grid.currentIndex < 0 && tileWrap.index === 0)
                                        onActivated: {
                                            grid.currentIndex = tileWrap.index;
                                            grid.forceActiveFocus();
                                        }
                                        onDoubleActivated: {
                                            grid.currentIndex = tileWrap.index;
                                            win.applySelected();
                                        }
                                    }
                                }

                                Keys.onReturnPressed: event => { win.applySelected(); event.accepted = true; }
                                Keys.onEnterPressed: event => { win.applySelected(); event.accepted = true; }
                                Keys.onEscapePressed: event => { win.closeSelector(); event.accepted = true; }
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Escape) {
                                        win.closeSelector();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Slash) {
                                        searchInput.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Backspace && win.query !== "") {
                                        win.query = win.query.slice(0, -1);
                                        searchInput.text = win.query;
                                        event.accepted = true;
                                    } else if (event.text.length === 1 && event.text.charCodeAt(0) >= 32
                                               && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
                                        searchInput.text = win.query + event.text;
                                        win.query = searchInput.text;
                                        searchInput.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                }
                            }

                            // Subtle scroll/progress hint while rescanning with existing items
                            RowLayout {
                                visible: Wallpapers.loading && (Wallpapers.items || []).length > 0
                                anchors.right: parent.right
                                anchors.top: parent.top
                                spacing: 6
                                Spinner { size: 12; tone: Colors.accent }
                                StyledText { text: "Rescanning…"; muted: true; font.pixelSize: 10 }
                            }
                        }

                        // Right: preview panel
                        Rectangle {
                            Layout.preferredWidth: 326
                            Layout.minimumWidth: 290
                            Layout.maximumWidth: 326
                            Layout.fillHeight: true
                            radius: 18
                            color: Colors.withAlpha(Colors.background, 0.55)
                            border.width: 1
                            border.color: Colors.withAlpha(Colors.foreground, 0.07)

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 190
                                    radius: 14
                                    clip: true
                                    color: Colors.withAlpha(Colors.surfaceHigh, 0.75)
                                    border.width: 1
                                    border.color: Colors.withAlpha(Colors.foreground, 0.08)

                                    Image {
                                        id: previewImage
                                        anchors.fill: parent
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                        fillMode: Image.PreserveAspectCrop
                                        source: win.previewItem ? Wallpapers.toUrl(win.previewItem.path) : ""
                                        sourceSize.width: 720
                                        sourceSize.height: 440
                                        opacity: status === Image.Ready ? 1.0 : 0.0
                                        Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : 160; easing.type: Easing.OutCubic } }
                                    }

                                    Column {
                                        visible: win.previewItem !== null && previewImage.status !== Image.Ready
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: 18; tone: Colors.accent }
                                        StyledText { text: "Loading preview…"; muted: true; font.pixelSize: 11 }
                                    }

                                    Column {
                                        visible: win.previewItem === null
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: Icons.imageOutline; size: 30; tone: Colors.muted; dim: true }
                                        StyledText { text: "Select an image"; muted: true; font.pixelSize: 12 }
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: win.previewItem ? win.previewItem.name : "No image selected"
                                    strong: true
                                    font.pixelSize: 14
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: win.previewItem ? win.previewItem.dir : ""
                                    muted: true
                                    font.pixelSize: 10
                                    elide: Text.ElideMiddle
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: {
                                        const it = win.previewItem;
                                        if (!it) return "";
                                        let size = "";
                                        if (it.size >= 1048576) size = (it.size / 1048576).toFixed(1) + " MB";
                                        else if (it.size >= 1024) size = Math.round(it.size / 1024) + " KB";
                                        else size = it.size + " B";
                                        return String(it.ext || "").toUpperCase() + " · " + size;
                                    }
                                    muted: true
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }

                                Item { Layout.fillHeight: true }

                                Rectangle {
                                    visible: Wallpapers.applyError !== ""
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: applyErrText.implicitHeight + 16
                                    radius: 10
                                    color: Colors.withAlpha(Colors.error, 0.12)
                                    border.width: 1
                                    border.color: Colors.withAlpha(Colors.error, 0.3)

                                    StyledText {
                                        id: applyErrText
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.margins: 8
                                        text: Wallpapers.applyError
                                        color: Colors.error
                                        font.pixelSize: 11
                                        wrapMode: Text.Wrap
                                    }
                                }

                                // Primary apply button
                                Rectangle {
                                    id: applyBtn
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 44
                                    radius: 12
                                    readonly property bool canApply: win.previewItem !== null && !Wallpapers.applying
                                    color: !canApply ? Colors.withAlpha(Colors.accent, 0.35)
                                        : (applyMouse.containsMouse ? Colors.mix(Colors.accent, Colors.foreground, 0.12) : Colors.accent)
                                    scale: applyMouse.pressed && canApply ? 0.985 : 1.0

                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Spinner { visible: Wallpapers.applying; size: 15; tone: Colors.accentForeground }
                                        Icon { visible: !Wallpapers.applying; text: Icons.wallpaper; size: 17; tone: Colors.accentForeground }
                                        StyledText {
                                            text: Wallpapers.applying ? "Applying wallpaper…" : "Set wallpaper"
                                            color: Colors.accentForeground
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    MouseArea {
                                        id: applyMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: applyBtn.canApply
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.applySelected()
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: "awww sets the wallpaper; Pywal runs once with -n (no wallpaper handling) and the bar recolors live."
                                    muted: true
                                    font.pixelSize: 10
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    // ---------- Footer hints ----------
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Icon { text: Icons.infoOutline; size: 12; tone: Colors.muted; dim: true }
                        StyledText {
                            Layout.fillWidth: true
                            text: "←↑↓→ Navigate   ·   Enter / double-click Set wallpaper   ·   / Search   ·   Esc Close"
                            muted: true
                            font.pixelSize: 10
                        }
                        StyledText {
                            visible: Wallpapers.truncated
                            text: "Showing the first 5000 images"
                            color: Colors.warning
                            font.pixelSize: 10
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: syncFromUi()
}
