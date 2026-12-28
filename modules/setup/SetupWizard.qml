pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// First-launch setup wizard (also opened by `shellctl setup`).
// 1. Pick the wallpaper folder (embedded graphical folder chooser + validation)
// 2. Record the wallpaper-selector shortcut (live Hyprland conflict detection)
// Saving updates config.lua safely, writes the managed Hyprland binding file
// and an idempotent include, then reloads Hyprland.
PanelWindow {
    id: win

    required property ShellScreen targetScreen

    readonly property string screenName: win.targetScreen ? win.targetScreen.name : ""
    readonly property real screenW: win.targetScreen ? win.targetScreen.width : 1920
    readonly property real screenH: win.targetScreen ? win.targetScreen.height : 1080
    property bool shown: false
    property real presence: 0
    property bool _closing: false

    property int step: 1
    property string recursiveArg: "true"

    // Folder browser state
    property string chosenDir: ""
    property string browserPath: ""
    property string browserParent: ""
    property bool browserLoading: false
    property string browserError: ""
    property var browserDirs: []
    property bool dirCheckChecking: false
    property var dirCheck: ({ ok: false, image_count: 0, error: "" })
    property int _dirCheckSeq: 0

    // Shortcut state
    property string rawShortcut: ""
    property bool capturing: false
    property string shortcutState: "idle" // idle | checking | ok | invalid | conflict
    property string shortcutNormalized: ""
    property string shortcutMessage: ""
    property var shortcutSuggestions: []
    property var probeSuggestions: []
    property int _shortcutSeq: 0

    // Save state
    property bool saving: false
    property string saveError: ""
    property var saveSuggestions: []

    readonly property bool canSave: root.step === 2 && root.shortcutState === "ok"
        && root.shortcutNormalized !== "" && root.chosenDir !== "" && !root.saving

    screen: win.targetScreen
    visible: win.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "custom-bar-setup"
    WlrLayershell.keyboardFocus: (win.shown && !win._closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    function syncFromUi(): void {
        const want = Ui.setupOpen && Ui.setupScreen === win.screenName;
        if (want) {
            if (!win.shown) {
                win.shown = true;
                win._closing = false;
                win.presence = 0;
                win.initialize();
                if (Config.animMs <= 0) win.presence = 1;
                else enterAnim.restart();
            }
            rootScope.forceActiveFocus();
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
        win.saving = false;
        win.capturing = false;
    }

    function closeWizard(): void {
        if (win.saving) return;
        win.capturing = false;
        Ui.closeSetup();
    }

    function initialize(): void {
        const d = Config.wallpaper.directory || "";
        const s = Config.wallpaper.shortcut || "";
        win.step = 1;
        win.chosenDir = d;
        win.recursiveArg = Config.wallpaper.recursive ? "true" : "false";
        win.saving = false;
        win.saveError = "";
        win.saveSuggestions = [];
        win.capturing = false;
        win.rawShortcut = "";
        win.shortcutState = "idle";
        win.shortcutNormalized = "";
        win.shortcutMessage = "";
        win.shortcutSuggestions = [];
        win.probeSuggestions = [];
        win.browserError = "";
        win.dirCheck = { ok: false, image_count: 0, error: "" };
        win.dirCheckChecking = false;
        win.browserDirs = [];
        win.browserPath = d !== "" ? d : Config.home;

        win.navigate(win.browserPath);

        // Probe SUPER + W so we can proactively suggest an alternative when it
        // is already occupied (it is not selected automatically).
        probeProc.command = [Config.shellctlPath, "shortcut-check", "SUPER + W", "--json"];
        probeProc.running = true;

        if (s !== "") {
            win.rawShortcut = s;
            win.checkShortcut(s);
        }
    }

    // ---- folder browser ------------------------------------------------------

    function navigate(path: string): void {
        if (path === "" || win.browserLoading) return;
        win.browserLoading = true;
        win.browserError = "";
        dirsProc.command = [Config.shellctlPath, "dirs", path, "--json"];
        dirsProc.running = true;
    }

    function handleDirs(code: int, text: string): void {
        win.browserLoading = false;
        let obj = null;
        try { obj = JSON.parse(text.trim()); } catch (e) { obj = null; }
        if (!obj || !obj.ok) {
            win.browserError = (obj && obj.error) ? obj.error : "Could not open this folder";
            win.browserDirs = [];
            return;
        }
        win.browserPath = obj.path || win.browserPath;
        win.browserParent = obj.parent || "";
        win.browserDirs = obj.dirs || [];
        win.checkCurrentDir();
    }

    function checkCurrentDir(): void {
        win._dirCheckSeq++;
        const seq = win._dirCheckSeq;
        win.dirCheckChecking = true;
        win.dirCheck = { ok: false, image_count: 0, error: "" };
        checkDirProc.command = [Config.shellctlPath, "check-dir", win.browserPath, "--recursive", win.recursiveArg, "--json"];
        checkDirProc.seq = seq;
        checkDirProc.running = true;
    }

    function handleDirCheck(code: int, text: string, seq: int): void {
        if (seq !== win._dirCheckSeq) return;
        win.dirCheckChecking = false;
        let obj = null;
        try { obj = JSON.parse(text.trim()); } catch (e) { obj = null; }
        if (!obj) {
            win.dirCheck = { ok: false, image_count: 0, error: "Unexpected response while validating the folder" };
            return;
        }
        win.dirCheck = { ok: obj.ok === true, image_count: obj.image_count || 0, error: obj.error || "" };
    }

    function useCurrentFolder(): void {
        if (!win.dirCheck.ok || win.dirCheckChecking) return;
        win.chosenDir = win.browserPath;
        win.step = 2;
        win.capturing = false;
        rootScope.forceActiveFocus();
        if (win.rawShortcut !== "" && win.shortcutState === "idle")
            win.checkShortcut(win.rawShortcut);
    }

    // ---- shortcut handling -----------------------------------------------------

    function checkShortcut(sc: string): void {
        win._shortcutSeq++;
        const seq = win._shortcutSeq;
        win.shortcutState = "checking";
        win.shortcutMessage = "";
        win.shortcutSuggestions = [];
        shortcutProc.command = [Config.shellctlPath, "shortcut-check", sc, "--json"];
        shortcutProc.seq = seq;
        shortcutProc.running = true;
    }

    function handleShortcutCheck(text: string, seq: int): void {
        if (seq !== win._shortcutSeq) return;
        let obj = null;
        try { obj = JSON.parse(text.trim()); } catch (e) { obj = null; }
        if (!obj) {
            win.shortcutState = "invalid";
            win.shortcutMessage = "Could not validate this shortcut";
            return;
        }
        if (obj.ok) {
            win.shortcutState = "ok";
            win.shortcutNormalized = obj.normalized || "";
            win.shortcutMessage = obj.managed ? "Available (replaces your current managed shortcut)" : "Available";
            win.shortcutSuggestions = [];
        } else if (obj.conflict) {
            win.shortcutState = "conflict";
            win.shortcutNormalized = obj.normalized || "";
            win.shortcutMessage = obj.conflict_detail || "This shortcut is already used in Hyprland";
            win.shortcutSuggestions = obj.suggestions || [];
        } else {
            win.shortcutState = "invalid";
            win.shortcutNormalized = "";
            win.shortcutMessage = obj.error || "Invalid shortcut";
            win.shortcutSuggestions = [];
        }
    }

    function applySuggestion(s: string): void {
        win.rawShortcut = s;
        win.saveError = "";
        win.saveSuggestions = [];
        win.capturing = false;
        win.checkShortcut(s);
    }

    function keyName(event): string {
        const k = event.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k);
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k);
        if (k >= Qt.Key_F1 && k <= Qt.Key_F24) return "F" + (k - Qt.Key_F1 + 1);
        switch (k) {
        case Qt.Key_Space: return "space";
        case Qt.Key_Return: case Qt.Key_Enter: return "Return";
        case Qt.Key_Tab: return "Tab";
        case Qt.Key_Backspace: return "BackSpace";
        case Qt.Key_Delete: return "Delete";
        case Qt.Key_Insert: return "Insert";
        case Qt.Key_Home: return "Home";
        case Qt.Key_End: return "End";
        case Qt.Key_PageUp: return "Page_Up";
        case Qt.Key_PageDown: return "Page_Down";
        case Qt.Key_Left: return "left";
        case Qt.Key_Right: return "right";
        case Qt.Key_Up: return "up";
        case Qt.Key_Down: return "down";
        case Qt.Key_Print: return "Print";
        case Qt.Key_Minus: return "minus";
        case Qt.Key_Equal: return "equal";
        case Qt.Key_Comma: return "comma";
        case Qt.Key_Period: return "period";
        case Qt.Key_Slash: return "slash";
        case Qt.Key_Backslash: return "backslash";
        case Qt.Key_Semicolon: return "semicolon";
        case Qt.Key_Apostrophe: return "apostrophe";
        case Qt.Key_QuoteLeft: return "grave";
        case Qt.Key_BracketLeft: return "bracketleft";
        case Qt.Key_BracketRight: return "bracketright";
        }
        return "";
    }

    function isModifierKey(k: int): bool {
        return k === Qt.Key_Shift || k === Qt.Key_Control || k === Qt.Key_Alt || k === Qt.Key_Meta
            || k === Qt.Key_AltGr || k === Qt.Key_Super_L || k === Qt.Key_Super_R
            || k === Qt.Key_Shift_L || k === Qt.Key_Shift_R || k === Qt.Key_Control_L || k === Qt.Key_Control_R
            || k === Qt.Key_Alt_L || k === Qt.Key_Alt_R || k === Qt.Key_Meta_L || k === Qt.Key_Meta_R
            || k === Qt.Key_CapsLock || k === Qt.Key_NumLock;
    }

    function handleRecordedKey(event): bool {
        if (!win.capturing) return false;
        if (event.isAutoRepeat) return true;
        if (win.isModifierKey(event.key)) return true;
        if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
            win.capturing = false;
            rootScope.forceActiveFocus();
            return true;
        }
        const name = win.keyName(event);
        if (name === "") return true; // ignore unsupported keys while recording
        const mods = [];
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
        if (event.modifiers & Qt.AltModifier) mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
        mods.push(name);
        win.capturing = false;
        win.rawShortcut = mods.join(" + ");
        win.saveError = "";
        win.saveSuggestions = [];
        win.checkShortcut(win.rawShortcut);
        rootScope.forceActiveFocus();
        return true;
    }

    // ---- save ------------------------------------------------------------------

    function save(): void {
        if (!win.canSave) return;
        win.saving = true;
        win.saveError = "";
        win.saveSuggestions = [];
        saveProc.command = [
            Config.shellctlPath, "setup-save",
            "--dir", win.chosenDir,
            "--shortcut", win.shortcutNormalized,
            "--recursive", win.recursiveArg,
            "--json",
        ];
        saveProc.running = true;
    }

    function handleSave(text: string): void {
        win.saving = false;
        let obj = null;
        try { obj = JSON.parse(text.trim()); } catch (e) { obj = null; }
        if (!obj) {
            win.saveError = "Unexpected response from shellctl. Check the terminal output.";
            return;
        }
        if (obj.ok) {
            win.saveError = "";
            Ui.closeSetup();
            return;
        }
        win.saveError = obj.error || "Could not save the setup";
        win.saveSuggestions = obj.suggestions || [];
        if (obj.field === "shortcut" && obj.suggestions && obj.suggestions.length > 0) {
            win.shortcutState = "conflict";
            win.shortcutMessage = obj.error || "Conflicting shortcut";
            win.shortcutSuggestions = obj.suggestions;
        }
        if (obj.field === "directory") {
            win.saveError = obj.error || "Invalid folder";
        }
    }

    Connections {
        target: Ui
        function onSetupOpenChanged(): void { win.syncFromUi(); }
        function onSetupScreenChanged(): void { win.syncFromUi(); }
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

    // ---- processes -------------------------------------------------------------

    Process {
        id: dirsProc
        stdout: StdioCollector { id: dirsOut; waitForEnd: true }
        onExited: (code, status) => win.handleDirs(code, dirsOut.text)
    }

    Process {
        id: checkDirProc
        property int seq: 0
        stdout: StdioCollector { id: checkDirOut; waitForEnd: true }
        onExited: (code, status) => win.handleDirCheck(code, checkDirOut.text, seq)
    }

    Process {
        id: shortcutProc
        property int seq: 0
        stdout: StdioCollector { id: shortcutOut; waitForEnd: true }
        onExited: (code, status) => win.handleShortcutCheck(shortcutOut.text, seq)
    }

    Process {
        id: probeProc
        stdout: StdioCollector { id: probeOut; waitForEnd: true }
        onExited: (code, status) => {
            try {
                const obj = JSON.parse(probeOut.text.trim());
                if (obj && !obj.ok && obj.conflict && obj.suggestions) win.probeSuggestions = obj.suggestions;
            } catch (e) {}
        }
    }

    Process {
        id: saveProc
        stdout: StdioCollector { id: saveOut; waitForEnd: true }
        onExited: (code, status) => win.handleSave(saveOut.text)
    }

    // ---- UI ---------------------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)
        opacity: win.presence

        // Swallow backdrop clicks (the wizard should not close by accident).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: { rootScope.forceActiveFocus(); win.capturing = false; }
        }
    }

    FocusScope {
        id: rootScope
        anchors.fill: parent
        focus: true
        opacity: win.presence

        Keys.onEscapePressed: event => {
            if (!win.capturing) win.closeWizard();
            event.accepted = true;
        }

        Item {
            id: cardWrap
            anchors.centerIn: parent
            width: Math.min(win.screenW - 96, 800)
            height: card.height
            scale: 0.96 + 0.04 * win.presence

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
                width: parent.width
                height: (win.step === 1 ? step1Column.implicitHeight : step2Column.implicitHeight) + 56
                radius: 26
                color: Colors.surface
                border.width: 1
                border.color: Colors.withAlpha(Colors.accent, 0.25)

                Behavior on height { NumberAnimation { duration: Config.reducedMotion ? 0 : 180; easing.type: Easing.OutCubic } }

                // ---------- Step 1: wallpaper folder ----------
                ColumnLayout {
                    id: step1Column
                    x: 28
                    y: 28
                    width: parent.width - 56
                    spacing: 14
                    opacity: win.step === 1 ? 1 : 0
                    visible: opacity > 0.01
                    enabled: win.step === 1
                    transform: Translate { x: win.step === 1 ? 0 : -16 }

                    Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : 150; easing.type: Easing.OutCubic } }
                    Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            radius: 14
                            color: Colors.withAlpha(Colors.accent, 0.16)
                            Icon { anchors.centerIn: parent; text: Icons.wallpaper; size: 22; tone: Colors.accent }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            StyledText { text: "Welcome to custom-bar"; muted: true; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.6 }
                            StyledText { text: "Choose your wallpaper folder"; strong: true; font.pixelSize: 19 }
                        }
                        StyledText { text: "Step 1 of 2"; muted: true; font.pixelSize: 11 }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "Pick the folder that contains your wallpaper images. Supported formats: JPG, JPEG, PNG and WebP. "
                            + (Config.wallpaper.recursive ? "Subfolders are included (wallpaper.recursive = true)." : "Subfolders are not included (wallpaper.recursive = false).")
                        muted: true
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }

                    // Folder path bar
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 12
                        color: Colors.withAlpha(Colors.background, 0.75)
                        border.width: 1
                        border.color: Colors.withAlpha(Colors.foreground, 0.09)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            Icon { text: Icons.folderOpen; size: 16; tone: Colors.accent }
                            StyledText {
                                Layout.fillWidth: true
                                text: win.browserPath === "" ? "…" : win.browserPath
                                font.pixelSize: 12
                                elide: Text.ElideMiddle
                            }
                            PanelButton {
                                small: true
                                tone: "ghost"
                                label: "Up"
                                icon: Icons.chevronUp
                                buttonEnabled: win.browserParent !== "" && !win.browserLoading
                                onClicked: win.navigate(win.browserParent)
                            }
                        }
                    }

                    // Quick locations + folder list
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        PanelButton { small: true; icon: Icons.home; label: "Home"; onClicked: win.navigate(Config.home) }
                        PanelButton { small: true; icon: Icons.imageOutline; label: "Pictures"; onClicked: win.navigate(Config.home + "/Pictures") }
                        PanelButton { small: true; icon: Icons.folder; label: "Downloads"; onClicked: win.navigate(Config.home + "/Downloads") }
                        Item { Layout.fillWidth: true }
                        StyledText {
                            visible: win.browserLoading
                            text: "Reading folder…"
                            muted: true
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 236
                        radius: 14
                        color: Colors.withAlpha(Colors.background, 0.55)
                        border.width: 1
                        border.color: Colors.withAlpha(Colors.foreground, 0.07)
                        clip: true

                        RowLayout {
                            visible: win.browserLoading
                            anchors.centerIn: parent
                            spacing: 10
                            Spinner { size: 15; tone: Colors.accent }
                            StyledText { text: "Reading folder…"; muted: true; font.pixelSize: 12 }
                        }

                        StyledText {
                            visible: !win.browserLoading && win.browserError !== ""
                            anchors.centerIn: parent
                            width: parent.width - 40
                            text: win.browserError
                            color: Colors.error
                            font.pixelSize: 12
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            visible: !win.browserLoading && win.browserError === "" && win.browserDirs.length === 0
                            anchors.centerIn: parent
                            text: "No subfolders here. You can select this folder."
                            muted: true
                            font.pixelSize: 12
                        }

                        Flickable {
                            visible: !win.browserLoading && win.browserError === "" && win.browserDirs.length > 0
                            anchors.fill: parent
                            anchors.margins: 8
                            contentWidth: width
                            contentHeight: folderCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: folderCol
                                width: parent.width - 4
                                spacing: 2

                                Repeater {
                                    model: win.browserDirs

                                    delegate: Rectangle {
                                        id: folderRow
                                        required property var modelData
                                        readonly property bool hovered: folderMouse.containsMouse

                                        width: parent.width
                                        height: 38
                                        radius: 10
                                        color: Colors.withAlpha(Colors.foreground, hovered ? 0.09 : 0.0)

                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 10

                                            Icon { text: Icons.folder; size: 16; tone: Colors.accent; dim: !folderRow.hovered }
                                            StyledText { text: folderRow.modelData.name; font.pixelSize: 13; Layout.fillWidth: true }
                                            Icon { text: Icons.chevronRight; size: 14; tone: Colors.muted; dim: !folderRow.hovered }
                                        }

                                        MouseArea {
                                            id: folderMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                win.capturing = false;
                                                win.navigate(folderRow.modelData.path);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Validation status of the current folder
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: statusContent.implicitHeight + 22
                        radius: 12
                        color: win.dirCheck.ok
                            ? Colors.withAlpha(Colors.accent, 0.10)
                            : (win.dirCheckChecking ? Colors.withAlpha(Colors.foreground, 0.05)
                                : Colors.withAlpha(Colors.error, 0.08))
                        border.width: 1
                        border.color: win.dirCheck.ok
                            ? Colors.withAlpha(Colors.accent, 0.3)
                            : (win.dirCheckChecking ? Colors.withAlpha(Colors.foreground, 0.08) : Colors.withAlpha(Colors.error, 0.28))

                        RowLayout {
                            id: statusContent
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Spinner { visible: win.dirCheckChecking; size: 15; tone: Colors.accent }
                            Icon {
                                visible: !win.dirCheckChecking
                                text: win.dirCheck.ok ? Icons.checkCircle : Icons.alertCircleOutline
                                size: 17
                                tone: win.dirCheck.ok ? Colors.accent : Colors.error
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: win.dirCheckChecking
                                    ? "Checking folder…"
                                    : (win.dirCheck.ok
                                        ? ("This folder is valid · " + win.dirCheck.image_count + " supported image" + (win.dirCheck.image_count === 1 ? "" : "s") + " found")
                                        : (win.dirCheck.error !== "" ? win.dirCheck.error : "This folder cannot be used"))
                                color: win.dirCheckChecking ? Colors.muted : (win.dirCheck.ok ? Colors.foreground : Colors.error)
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    // Bottom buttons
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 10

                        PanelButton {
                            label: "Cancel"
                            buttonEnabled: !win.saving
                            onClicked: win.closeWizard()
                        }
                        Item { Layout.fillWidth: true }
                        PanelButton {
                            tone: "accent"
                            label: "Use this folder"
                            icon: Icons.chevronRight
                            buttonEnabled: win.dirCheck.ok && !win.dirCheckChecking && !win.browserLoading
                            onClicked: win.useCurrentFolder()
                        }
                    }
                }

                // ---------- Step 2: shortcut ----------
                ColumnLayout {
                    id: step2Column
                    x: 28
                    y: 28
                    width: parent.width - 56
                    spacing: 14
                    opacity: win.step === 2 ? 1 : 0
                    visible: opacity > 0.01
                    enabled: win.step === 2
                    transform: Translate { x: win.step === 2 ? 0 : 16 }

                    Behavior on opacity { NumberAnimation { duration: Config.reducedMotion ? 0 : 150; easing.type: Easing.OutCubic } }
                    Behavior on x { NumberAnimation { duration: Config.reducedMotion ? 0 : 170; easing.type: Easing.OutCubic } }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            radius: 14
                            color: Colors.withAlpha(Colors.accent, 0.16)
                            Icon { anchors.centerIn: parent; text: Icons.keyboard; size: 22; tone: Colors.accent }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            StyledText { text: "WALLPAPER SELECTOR SHORTCUT"; muted: true; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.6 }
                            StyledText { text: "Record a key combination"; strong: true; font.pixelSize: 19 }
                        }
                        StyledText { text: "Step 2 of 2"; muted: true; font.pixelSize: 11 }
                    }

                    // Chosen folder recap
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 11
                        color: Colors.withAlpha(Colors.background, 0.6)
                        border.width: 1
                        border.color: Colors.withAlpha(Colors.foreground, 0.07)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 8
                            Icon { text: Icons.folderOpen; size: 15; tone: Colors.accent }
                            StyledText { text: win.chosenDir; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideMiddle }
                            StyledText { text: win.dirCheck.image_count + " images"; muted: true; font.pixelSize: 11 }
                        }
                    }

                    // Recorder box
                    FocusScope {
                        id: recorderFocus
                        Layout.fillWidth: true
                        Layout.preferredHeight: 96
                        focus: win.capturing

                        Keys.onPressed: event => {
                            if (win.handleRecordedKey(event)) event.accepted = true;
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: win.capturing ? Colors.withAlpha(Colors.accent, 0.10) : Colors.withAlpha(Colors.background, 0.65)
                            border.width: win.capturing ? 2 : 1
                            border.color: win.capturing ? Colors.accent : Colors.withAlpha(Colors.foreground, 0.12)

                            Behavior on color { ColorAnimation { duration: Config.animMs } }
                            Behavior on border.color { ColorAnimation { duration: Config.animMs } }

                            // Keycaps / placeholder
                            Row {
                                visible: !win.capturing && win.rawShortcut !== ""
                                anchors.centerIn: parent
                                spacing: 8

                                Repeater {
                                    model: win.rawShortcut.split(" + ").filter(t => t.length > 0)

                                    delegate: Row {
                                        id: tokenRow
                                        required property string modelData
                                        required property int index
                                        spacing: 8

                                        Rectangle {
                                            width: Math.max(44, keyLabel.implicitWidth + 22)
                                            height: 36
                                            radius: 9
                                            color: Colors.withAlpha(Colors.foreground, 0.09)
                                            border.width: 1
                                            border.color: Colors.withAlpha(Colors.foreground, 0.16)

                                            StyledText {
                                                id: keyLabel
                                                anchors.centerIn: parent
                                                text: tokenRow.modelData
                                                strong: true
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        StyledText {
                                            visible: tokenRow.index < tokenRow.parent.children.length - 1
                                            text: "+"
                                            muted: true
                                            font.pixelSize: 14
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: win.capturing || win.rawShortcut === ""
                                anchors.centerIn: parent
                                spacing: 4

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    Icon { text: Icons.keyboardOutline; size: 19; tone: win.capturing ? Colors.accent : Colors.muted }
                                    StyledText {
                                        text: win.capturing ? "Listening… press modifiers + a key" : "Click here, then press your key combination"
                                        color: win.capturing ? Colors.accent : Colors.foreground
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: win.capturing ? "For example: SUPER + ALT + W  ·  Esc cancels recording" : "At least one of SUPER, CTRL or ALT is required"
                                    muted: true
                                    font.pixelSize: 11
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.saveError = "";
                                win.saveSuggestions = [];
                                win.capturing = true;
                                recorderFocus.forceActiveFocus();
                            }
                        }
                    }

                    // Shortcut check result
                    Rectangle {
                        visible: win.rawShortcut !== "" && win.shortcutState !== "idle"
                        Layout.fillWidth: true
                        Layout.preferredHeight: resultCol.implicitHeight + 22
                        radius: 12
                        color: win.shortcutState === "ok"
                            ? Colors.withAlpha(Colors.accent, 0.10)
                            : (win.shortcutState === "checking"
                                ? Colors.withAlpha(Colors.foreground, 0.05)
                                : Colors.withAlpha(Colors.error, 0.08))
                        border.width: 1
                        border.color: win.shortcutState === "ok"
                            ? Colors.withAlpha(Colors.accent, 0.3)
                            : (win.shortcutState === "checking" ? Colors.withAlpha(Colors.foreground, 0.08) : Colors.withAlpha(Colors.error, 0.28))

                        ColumnLayout {
                            id: resultCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 11
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 9

                                Spinner { visible: win.shortcutState === "checking"; size: 14; tone: Colors.accent }
                                Icon {
                                    visible: win.shortcutState !== "checking"
                                    text: win.shortcutState === "ok" ? Icons.checkCircle : Icons.alertCircleOutline
                                    size: 17
                                    tone: win.shortcutState === "ok" ? Colors.accent : Colors.error
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: win.shortcutState === "checking"
                                        ? "Checking for conflicts with Hyprland bindings…"
                                        : (win.shortcutState === "ok"
                                            ? ("Shortcut available: " + win.shortcutNormalized + " — " + win.shortcutMessage)
                                            : win.shortcutMessage)
                                    color: win.shortcutState === "ok" ? Colors.foreground : (win.shortcutState === "checking" ? Colors.muted : Colors.error)
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                }
                            }

                            ColumnLayout {
                                visible: win.shortcutSuggestions.length > 0
                                Layout.fillWidth: true
                                spacing: 6

                                StyledText {
                                    text: win.shortcutState === "conflict"
                                        ? "Existing bindings are never overwritten. Suggested alternatives (click to use):"
                                        : "Suggested alternatives:"
                                    muted: true
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: win.shortcutSuggestions

                                        delegate: PanelButton {
                                            id: suggBtn
                                            required property string modelData
                                            small: true
                                            tone: "ghost"
                                            label: suggBtn.modelData
                                            onClicked: win.applySuggestion(suggBtn.modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Proactive hint when nothing recorded yet (SUPER+W occupied)
                    ColumnLayout {
                        visible: win.rawShortcut === "" && win.probeSuggestions.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        StyledText {
                            Layout.fillWidth: true
                            text: "SUPER + W is already used by another binding in your Hyprland configuration. A safe suggestion:"
                            muted: true
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: win.probeSuggestions
                                delegate: PanelButton {
                                    id: probeBtn
                                    required property string modelData
                                    small: true
                                    tone: "ghost"
                                    label: probeBtn.modelData
                                    onClicked: win.applySuggestion(probeBtn.modelData)
                                }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "Saving adds a separate managed binding file at ~/.config/hypr/custom-bar/bindings.lua and a guarded include in ~/.config/hypr/hyprland.lua (a backup is created first). Your existing bindings are left untouched."
                        muted: true
                        font.pixelSize: 10
                        wrapMode: Text.Wrap
                    }

                    // Save error
                    Rectangle {
                        visible: win.saveError !== ""
                        Layout.fillWidth: true
                        Layout.preferredHeight: saveErrCol.implicitHeight + 20
                        radius: 12
                        color: Colors.withAlpha(Colors.error, 0.1)
                        border.width: 1
                        border.color: Colors.withAlpha(Colors.error, 0.3)

                        ColumnLayout {
                            id: saveErrCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 6

                            StyledText {
                                Layout.fillWidth: true
                                text: win.saveError
                                color: Colors.error
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            Flow {
                                visible: win.saveSuggestions.length > 0
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: win.saveSuggestions
                                    delegate: PanelButton {
                                        id: saveSuggBtn
                                        required property string modelData
                                        small: true
                                        tone: "ghost"
                                        label: saveSuggBtn.modelData
                                        onClicked: win.applySuggestion(saveSuggBtn.modelData)
                                    }
                                }
                            }
                        }
                    }

                    // Bottom buttons
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 10

                        PanelButton {
                            label: "Back"
                            icon: Icons.chevronLeft
                            buttonEnabled: !win.saving
                            onClicked: {
                                win.capturing = false;
                                win.step = 1;
                                win.saveError = "";
                                win.saveSuggestions = [];
                                rootScope.forceActiveFocus();
                                win.checkCurrentDir();
                            }
                        }
                        PanelButton {
                            label: "Cancel"
                            buttonEnabled: !win.saving
                            onClicked: win.closeWizard()
                        }
                        Item { Layout.fillWidth: true }
                        PanelButton {
                            tone: "accent"
                            label: win.saving ? "Saving…" : "Save and finish"
                            icon: win.saving ? "" : Icons.check
                            busy: win.saving
                            buttonEnabled: win.canSave
                            onClicked: win.save()
                        }
                    }
                }

                // Saving overlay
                Rectangle {
                    visible: win.saving
                    anchors.fill: parent
                    radius: parent.radius
                    color: Colors.withAlpha(Colors.background, 0.55)

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 10
                        Spinner { size: 18; tone: Colors.accent }
                        StyledText { text: "Saving settings and reloading Hyprland…"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    }
                }
            }
        }
    }

    Component.onCompleted: syncFromUi()
}
