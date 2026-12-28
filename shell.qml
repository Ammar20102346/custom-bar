//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.bar
import qs.modules.popouts
import qs.modules.session
import qs.modules.setup
import qs.modules.wallpaper
import qs.services

ShellRoot {
    id: root

    // Keeps PipeWire objects bound so volume/mute changes update live.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: screenScope
            required property ShellScreen modelData

            BarHost {
                screen: screenScope.modelData
            }

            PopoutWindow {
                targetScreen: screenScope.modelData
            }

            SessionDrawer {
                targetScreen: screenScope.modelData
            }

            PopoutCatcher {
                targetScreen: screenScope.modelData
            }

            TrayTooltipWindow {
                targetScreen: screenScope.modelData
            }

            SetupWizard {
                targetScreen: screenScope.modelData
            }

            WallpaperSelector {
                targetScreen: screenScope.modelData
            }

            ClipboardWindow {
                targetScreen: screenScope.modelData
            }
        }
    }

    IpcHandler {
        target: "shell"

        function ping(): string {
            return "pong";
        }
        function reload(): void {
            Config.reloadRuntime();
            Colors.reload();
        }
        // Re-read QML in place. Quickshell keeps a single instance.
        function hardReload(): void {
            Quickshell.reload(true);
        }
        function refreshPalette(): void {
            Colors.reload();
        }
        function openSetup(): void {
            Ui.openSetup(Ui.defaultScreenName());
        }
        function closeSetup(): void {
            Ui.closeSetup();
        }
        function openSession(): void {
            Ui.openSession(Ui.defaultScreenName());
        }
        function closeSession(): void {
            Ui.closeSession();
        }
        function toggleSession(): void {
            Ui.toggleSession(Ui.defaultScreenName());
        }
        function closeAll(): void {
            Ui.closeAll();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            Ui.toggleClipboard(Ui.defaultScreenName());
        }
        function open(): void {
            Ui.openClipboard(Ui.defaultScreenName());
        }
        function close(): void {
            Ui.closeClipboard();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            Ui.toggleWallpaper(Ui.defaultScreenName());
        }
        function open(): void {
            Ui.openWallpaper(Ui.defaultScreenName());
        }
        function close(): void {
            Ui.closeWallpaper();
        }
    }

    Component.onCompleted: {
        console.log("custom-bar: shell loaded");
        // Restore the last wallpaper chosen through this shell (if any).
        // If nothing was saved yet this is a fast no-op.
        Wallpapers.restoreLast();
    }
}
