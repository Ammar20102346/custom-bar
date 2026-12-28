import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.components
import qs.services
import "../../components/Icons.js" as Icons

// One Wi-Fi network row with inline hidden password input for protected
// networks. Passwords stay in memory only: they are forwarded once to
// WifiNetwork.connectWithPsk() and cleared; nothing is logged or written.
Rectangle {
    id: root

    required property var net

    property bool showPassword: false
    property bool forcePassword: false
    property string psk: ""
    property string localError: ""

    readonly property bool connected: net && net.connected === true
    readonly property bool connecting: net && (net.state === ConnectionState.Connecting || net.stateChanging === true)
    readonly property bool secured: net ? !Net.isOpenSecurity(net.security) : false
    readonly property bool known: net ? net.known === true : false
    readonly property string failure: net ? Net.failureFor(net.name) : ""
    readonly property int signal: net ? Math.max(0, Math.min(100, Math.round((Number(net.signalStrength) || 0) * 100))) : 0
    readonly property string stateLine: {
        if (root.connecting) return "Connecting…";
        if (root.failure !== "") return root.failure;
        if (root.localError !== "") return root.localError;
        if (root.connected) return "Connected";
        if (root.known) return "Saved";
        return root.secured ? "Secured" : "Open";
    }
    readonly property color stateColor: (root.connecting) ? Colors.accent
        : (root.failure !== "" || root.localError !== "") ? Colors.error
        : root.connected ? Colors.success
        : Colors.muted

    implicitHeight: mainColumn.implicitHeight
    height: implicitHeight
    radius: 12
    color: root.connected ? Colors.withAlpha(Colors.accent, 0.10)
        : (root.showPassword ? Colors.withAlpha(Colors.foreground, 0.06) : "transparent")

    Behavior on color { ColorAnimation { duration: Config.animMs } }

    function beginConnect(): void {
        root.localError = "";
        if (root.connecting) return;
        if (root.secured && (!root.known || root.forcePassword || root.failure !== "")) {
            root.showPassword = true;
            passInput.forceActiveFocus();
            return;
        }
        if (!Net.connectNetwork(root.net, ""))
            root.localError = "Could not start the connection";
    }

    function submitPassword(): void {
        root.localError = "";
        if (root.psk.length === 0) {
            root.localError = "Enter the Wi-Fi password";
            return;
        }
        // Copy and immediately drop the reference from the input field.
        const secret = root.psk;
        root.psk = "";
        root.showPassword = false;
        if (!Net.connectNetwork(root.net, secret)) {
            root.localError = "Could not start the connection";
            root.showPassword = true;
        }
    }

    function cancelPassword(): void {
        root.psk = "";
        root.localError = "";
        root.forcePassword = false;
        root.showPassword = false;
    }

    Connections {
        target: root.net
        function onConnectionFailed(reason): void {
            Net.noteFailure(root.net.name, reason);
            root.localError = "";
            if (root.secured) {
                root.forcePassword = true;
                root.showPassword = true;
                passInput.forceActiveFocus();
            }
        }
        function onConnectedChanged(): void {
            if (root.net.connected) {
                root.psk = "";
                root.showPassword = false;
                root.forcePassword = false;
                root.localError = "";
                Net.clearFailure(root.net.name);
            }
        }
    }

    ColumnLayout {
        id: mainColumn
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        // Main line
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            spacing: 10

            Row {
                Layout.preferredWidth: 20
                Layout.alignment: Qt.AlignVCenter
                spacing: 2.5

                Repeater {
                    model: 4

                    delegate: Rectangle {
                        required property int index
                        readonly property int bars: root.signal >= 75 ? 4 : (root.signal >= 50 ? 3 : (root.signal >= 25 ? 2 : (root.signal > 0 ? 1 : 0)))
                        width: 2.6
                        height: 5 + index * 3.2
                        radius: 1.3
                        anchors.bottom: parent.bottom
                        color: index < bars ? (root.connected ? Colors.hue2 : Colors.foreground) : Colors.withAlpha(Colors.foreground, 0.16)
                        opacity: index < bars ? 1.0 : 0.8
                        Behavior on color { ColorAnimation { duration: Config.animMs } }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    StyledText {
                        text: root.net.name
                        strong: root.connected
                        color: root.connected ? Colors.hue2 : Colors.foreground
                        font.pixelSize: 13
                        Layout.fillWidth: true
                        Layout.maximumWidth: 170
                    }
                    Icon {
                        visible: root.secured
                        text: Icons.lock
                        size: 11
                        tone: Colors.muted
                    }
                }

                StyledText {
                    text: root.stateLine
                    color: root.stateColor
                    font.pixelSize: 11
                    Layout.fillWidth: true
                }
            }

            // Signal percentage
            StyledText {
                visible: !root.connected && !root.connecting
                text: root.signal + "%"
                muted: true
                font.pixelSize: 11
            }

            RowLayout {
                visible: root.connecting
                spacing: 6

                Spinner { size: 12; tone: Colors.accent }
            }

            PanelButton {
                visible: !root.connecting && root.connected
                small: true
                label: "Disconnect"
                onClicked: {
                    try { root.net.disconnect(); } catch (e) { root.localError = "Could not disconnect"; }
                }
            }

            PanelButton {
                visible: !root.connecting && !root.connected
                small: true
                tone: root.showPassword ? "accent" : "default"
                label: root.showPassword ? "Cancel" : "Connect"
                onClicked: {
                    if (root.showPassword) root.cancelPassword();
                    else root.beginConnect();
                }
            }
        }

        // Hidden password input for protected networks
        Rectangle {
            visible: root.showPassword
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? passwordColumn.implicitHeight + 20 : 0
            Layout.bottomMargin: visible ? 8 : 0
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            radius: 10
            color: Colors.withAlpha(Colors.surfaceHigh, 0.8)
            border.width: 1
            border.color: Colors.withAlpha(Colors.accent, 0.25)

            ColumnLayout {
                id: passwordColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 8
                        color: Colors.withAlpha(Colors.background, 0.85)
                        border.width: 1
                        border.color: passInput.activeFocus ? Colors.withAlpha(Colors.accent, 0.65) : Colors.withAlpha(Colors.foreground, 0.10)

                        TextInput {
                            id: passInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: showPsk.checked ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            color: Colors.foreground
                            selectionColor: Colors.accent
                            selectedTextColor: Colors.accentForeground
                            font.family: "Noto Sans"
                            font.pixelSize: 12
                            clip: true
                            text: root.psk
                            onTextChanged: if (text !== root.psk) root.psk = text
                            onAccepted: root.submitPassword()
                            onActiveFocusChanged: if (activeFocus) root.localError = ""

                            StyledText {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: passInput.text.length === 0
                                text: "Wi-Fi password for " + root.net.name
                                muted: true
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }

                    // Show / hide password
                    Item {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: Colors.withAlpha(Colors.foreground, eyeMouse.containsMouse ? 0.12 : 0.0)
                        }
                        Icon {
                            anchors.centerIn: parent
                            text: showPsk.checked ? Icons.eyeOff : Icons.eye
                            size: 15
                            tone: Colors.muted
                        }
                        MouseArea {
                            id: eyeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: showPsk.checked = !showPsk.checked
                        }
                        QtObject {
                            id: showPsk
                            property bool checked: false
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: root.localError !== "" ? root.localError
                            : (root.failure !== "" ? root.failure : "Sent only to NetworkManager; never saved in files or logs.")
                        color: (root.localError !== "" || root.failure !== "") ? Colors.error : Colors.muted
                        font.pixelSize: 10
                        wrapMode: Text.Wrap
                    }

                    PanelButton {
                        small: true
                        label: "Cancel"
                        tone: "ghost"
                        onClicked: root.cancelPassword()
                    }
                    PanelButton {
                        small: true
                        tone: "accent"
                        icon: Icons.lock
                        label: "Connect"
                        onClicked: root.submitPassword()
                    }
                }
            }
        }
    }
}
