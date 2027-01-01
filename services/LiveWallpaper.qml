pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Caelestia.State

// Saturn: pauses live wallpapers on battery, unless the "live wallpaper on battery"
// quick toggle is on. `playing` drives the shell's own animated wallpapers. External
// engines (Waywallen) follow through ~/.local/bin/live-wallpaper-power play|pause,
// if that script exists.
Singleton {
    id: root

    property alias allowOnBattery: store.allowOnBattery
    readonly property bool playing: PersistentState.wallpaperPlaying && (!UPower.onBattery || store.allowOnBattery)

    function runHook(): void {
        Quickshell.execDetached(["sh", "-c", `h="$HOME/.local/bin/live-wallpaper-power"; [ ! -x "$h" ] || exec "$h" "$1"`, "sh", playing ? "play" : "pause"]);
    }

    // Waits for the values to settle, so a brief change does not restart the engine
    onPlayingChanged: hookTimer.restart()

    Timer {
        id: hookTimer

        interval: 1500
        running: true
        onTriggered: root.runHook()
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/caelestia/live-wallpaper.json`
        blockLoading: true
        printErrors: false
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: store

            property bool allowOnBattery: false
        }
    }
}
