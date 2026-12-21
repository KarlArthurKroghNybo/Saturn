import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme

// Saturn: runs `wallpaper.postHook` from ~/.config/caelestia/config.json after the
// committed wallpaper changes. Upstream dropped the CLI's wallpaper post hook when
// wallpaper handling moved into caelestia-lib, so the shell now fires it for every
// source (launcher, Nexus, `caelestia wallpaper set`). WALLPAPER_PATH is passed
// in the environment, as the old CLI hook did.
Scope {
    id: root

    property string lastPath: ""

    function runHook(path: string): void {
        const hook = config.wallpaper.postHook;
        if (!hook)
            return;

        Quickshell.execDetached({
            command: ["sh", "-c", hook],
            environment: {
                WALLPAPER_PATH: path
            }
        });
    }

    Component.onCompleted: lastPath = Wallpapers.currentCommitted

    Connections {
        target: Wallpapers

        function onCurrentCommittedChanged(): void {
            const path = Wallpapers.currentCommitted;
            const previous = root.lastPath;
            root.lastPath = path;

            // The first value is the state loaded at startup, not a change
            if (previous && path && path !== previous)
                root.runHook(path);
        }
    }

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia/config.json`
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: config

            property JsonObject wallpaper: JsonObject {
                property string postHook
            }
        }
    }
}
