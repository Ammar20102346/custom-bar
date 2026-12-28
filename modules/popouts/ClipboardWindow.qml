pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// Clipboard history popup (custom-bar replacement for clipvault's Caelestia UI,
// opened with SUPER+X / `shellctl toggle-clipboard` / `qs ... ipc call clipboard toggle`).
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

    readonly property var shownItems: {
        const src = Clipvault.items || [];
        const q = win.query.trim().toLowerCase();
        if (q === "") return src;
        const out = [];
        for (let i = 0; i < src.length; i++) {
            const it = src[i];
            if (!it) continue;
            const blob = (String(it.preview || "") + " " + String(it.kind || "") + " "
                + String(it.mime || "") + " " + (it.image ? Clipvault.imageTitle(it.image) : "")
                + " #" + String(it.id)).toLowerCase();
            if (blob.indexOf(q) >= 0) out.push(it);
        }
        return out;
    }

    screen: win.targetScreen
    visible: win.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-clipboard"
    WlrLayershell.keyboardFocus: (win.shown && !win._closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    function focusSearch(): void {
        Qt.callLater(() => {
            if (!win.shown || win._closing) return;
            searchInput.forceActiveFocus();
            list.currentIndex = win.shownItems.length > 0 ? 0 : -1;
        });
    }

    function syncFromUi(): void {
        const want = Ui.clipboardOpen && Ui.clipboardScreen === win.screenName;
        if (want) {
            if (!win.shown) {
                win.shown = true;
                win._closing = false;
                win.presence = 0;
                win.query = "";
                Clipvault.error = "";
                Clipvault.refresh();
                if (Config.animMs <= 0) win.presence = 1;
                else enterAnim.restart();
                win.focusSearch();
            } else if (win._closing) {
                // Reopened while the exit animation is still running.
                win._closing = false;
                exitAnim.stop();
                if (Config.animMs <= 0) win.presence = 1;
                else enterAnim.restart();
                win.focusSearch();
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

    function closeClipboard(): void {
        if (win._closing) return;
        Ui.closeClipboard();
    }

    function copyIndex(idx: int): void {
        if (idx < 0 || idx >= win.shownItems.length) return;
        const it = win.shownItems[idx];
        if (it) Clipvault.copyItem(it.id);
    }

    function copyCurrent(): void {
        win.copyIndex(list.currentIndex);
    }

    onQueryChanged: {
        list.currentIndex = win.shownItems.length > 0 ? 0 : -1;
        if (list.contentY !== 0) list.positionViewAtBeginning();
    }

    Connections {
        target: Ui
        function onClipboardOpenChanged(): void { win.syncFromUi(); }
        function onClipboardScreenChanged(): void { win.syncFromUi(); }
    }

    Connections {
        target: Clipvault
        function onCopied(id): void {
            if (win.shown) Ui.closeClipboard();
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

    // Dimmed backdrop: click outside closes.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: win.presence

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: win.closeClipboard()
        }
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true
        opacity: win.presence

        Keys.onEscapePressed: event => {
            win.closeClipboard();
            event.accepted = true;
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(win.screenW - 96, 680)
            height: Math.min(win.screenH - 120, 620)
            radius: 24
            color: Colors.surface
            border.width: 1
            border.color: Colors.withAlpha(Colors.accent, 0.24)
            scale: 0.96 + 0.04 * win.presence

            // Swallow clicks inside the card.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: event => event.accepted = true
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                // ---------- header ----------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        radius: 13
                        color: Colors.withAlpha(Colors.accent, 0.16)
                        AppIcon { anchors.centerIn: parent; name: "clipboard"; size: 21; tone: Colors.accent }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        StyledText {
                            text: "Clipboard"
                            strong: true
                            font.pixelSize: 18
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                const n = win.shownItems.length;
                                const total = Clipvault.total || (Clipvault.items || []).length;
                                const parts = [];
                                parts.push(win.query.trim() === ""
                                    ? (n + (n === 1 ? " item" : " items"))
                                    : (n + " of " + total));
                                parts.push("click an item to copy");
                                return parts.join(" · ");
                            }
                            muted: true
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Spinner {
                        visible: Clipvault.loading || Clipvault.copying
                        size: 15
                        tone: Colors.accent
                    }

                    // Search field
                    Rectangle {
                        Layout.preferredWidth: Math.min(230, win.screenW * 0.2)
                        Layout.preferredHeight: 36
                        radius: 10
                        color: Colors.withAlpha(Colors.background, 0.75)
                        border.width: 1
                        border.color: searchInput.activeFocus ? Colors.withAlpha(Colors.accent, 0.6) : Colors.withAlpha(Colors.foreground, 0.1)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 6

                            Icon { text: Icons.search; size: 14; tone: Colors.muted }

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
                                }
                                onAccepted: if (win.shownItems.length > 0) win.copyCurrent();
                                Keys.onDownPressed: event => {
                                    list.forceActiveFocus();
                                    if (list.currentIndex < 0 && list.count > 0) list.currentIndex = 0;
                                    event.accepted = true;
                                }
                                Keys.onEscapePressed: event => {
                                    if (text !== "") {
                                        text = "";
                                        win.query = "";
                                    } else {
                                        win.closeClipboard();
                                    }
                                    event.accepted = true;
                                }

                                StyledText {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchInput.text.length === 0
                                    text: "Search clipboard…"
                                    muted: true
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }

                    // Refresh
                    Item {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: Colors.withAlpha(Colors.foreground, refreshMouse.containsMouse ? 0.12 : 0.05)
                        }
                        Icon { anchors.centerIn: parent; text: Icons.refresh; size: 14; tone: Colors.muted }
                        MouseArea {
                            id: refreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Clipvault.refresh()
                        }
                    }

                    // Close
                    Item {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: Colors.withAlpha(Colors.foreground, closeMouse.containsMouse ? 0.12 : 0.05)
                        }
                        Icon { anchors.centerIn: parent; text: Icons.close; size: 14; tone: Colors.muted }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.closeClipboard()
                        }
                    }
                }

                StyledText {
                    visible: Clipvault.error !== ""
                    Layout.fillWidth: true
                    text: Clipvault.error
                    color: Colors.error
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                // ---------- list ----------
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: list
                        anchors.fill: parent
                        anchors.rightMargin: 7
                        clip: true
                        focus: true
                        spacing: 6
                        model: win.shownItems
                        currentIndex: count > 0 ? 0 : -1
                        boundsBehavior: Flickable.StopAtBounds
                        keyNavigationWraps: true
                        onCountChanged: {
                            if (count === 0) currentIndex = -1;
                            else if (currentIndex < 0) currentIndex = 0;
                            else if (currentIndex >= count) currentIndex = count - 1;
                        }

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index

                            readonly property bool selected: row.index === list.currentIndex
                            readonly property bool isImage: row.modelData.kind === "image"
                                && row.modelData.image !== null && row.modelData.image !== undefined

                            width: list.width
                            height: 66
                            radius: 12
                            color: row.selected
                                ? Colors.withAlpha(Colors.accent, 0.16)
                                : (rowMouse.containsMouse ? Colors.withAlpha(Colors.foreground, 0.06)
                                                           : Colors.withAlpha(Colors.foreground, 0.025))
                            border.width: 1
                            border.color: row.selected
                                ? Colors.withAlpha(Colors.accent, 0.35)
                                : Colors.withAlpha(Colors.foreground, 0.05)

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 46
                                    Layout.preferredHeight: 46
                                    radius: 10
                                    clip: true
                                    color: Colors.withAlpha(Colors.background, 0.65)
                                    border.width: 1
                                    border.color: Colors.withAlpha(Colors.foreground, 0.08)

                                    Image {
                                        id: clipImage
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        visible: row.isImage && status === Image.Ready
                                        asynchronous: true
                                        cache: true
                                        smooth: true
                                        sourceSize.width: 96
                                        sourceSize.height: 96
                                        fillMode: Image.PreserveAspectCrop
                                        source: row.isImage ? row.modelData.image.file_url : ""
                                    }

                                    AppIcon {
                                        visible: !(row.isImage && clipImage.status === Image.Ready)
                                        anchors.centerIn: parent
                                        name: "clipboard"
                                        size: 20
                                        tone: Colors.hue4
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Clipvault.itemTitle(row.modelData)
                                        strong: !row.isImage
                                        font.pixelSize: 13
                                        maximumLineCount: 2
                                        wrapMode: Text.Wrap
                                        elide: Text.ElideRight
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Clipvault.itemMeta(row.modelData)
                                        muted: true
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    list.currentIndex = row.index;
                                    Clipvault.copyItem(row.modelData.id);
                                }
                            }
                        }

                        Keys.onReturnPressed: event => { win.copyCurrent(); event.accepted = true; }
                        Keys.onEnterPressed: event => { win.copyCurrent(); event.accepted = true; }
                        Keys.onEscapePressed: event => { win.closeClipboard(); event.accepted = true; }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                win.closeClipboard();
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

                    // Thin scrollbar
                    Rectangle {
                        visible: list.contentHeight > list.height + 0.5
                        width: 4
                        radius: 2
                        color: Colors.foreground
                        opacity: 0.25
                        anchors.right: parent.right
                        height: Math.max(24, list.height * list.height / Math.max(1, list.contentHeight))
                        y: Math.max(0, Math.min(list.height - height,
                            list.visibleArea.yPosition * list.height))
                    }

                    // Empty / loading state
                    ColumnLayout {
                        visible: !Clipvault.loading && win.shownItems.length === 0
                        anchors.centerIn: parent
                        spacing: 8

                        AppIcon {
                            Layout.alignment: Qt.AlignHCenter
                            name: "clipboard"
                            size: 30
                            tone: Colors.muted
                            opacity: 0.6
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: win.query.trim() !== "" ? "No clipboard items match your search"
                                : ((Clipvault.items || []).length === 0 && Clipvault.error === ""
                                    ? "Clipboard history is empty" : "No clipboard items")
                            muted: true
                            font.pixelSize: 12
                        }
                    }

                    RowLayout {
                        visible: Clipvault.loading && (Clipvault.items || []).length === 0
                        anchors.centerIn: parent
                        spacing: 8
                        Spinner { size: 16; tone: Colors.accent }
                        StyledText { text: "Loading clipboard history…"; muted: true; font.pixelSize: 12 }
                    }
                }

                // ---------- footer ----------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: "↑↓ Navigate · Enter Copy · Click Copy · Esc Close"
                        muted: true
                        font.pixelSize: 10
                    }
                    StyledText {
                        visible: Clipvault.copying
                        text: "Copying…"
                        color: Colors.accent
                        font.pixelSize: 10
                    }
                }
            }
        }
    }
}
