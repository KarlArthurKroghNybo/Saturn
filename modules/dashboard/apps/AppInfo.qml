pragma Singleton

import Quickshell
import Caelestia.I18n

// Names and icons for things that have no desktop entry
Singleton {
    readonly property var special: ({
            "qs": [Tr.tr("Caelestia shell"), "dashboard"],
            "caelestia-shell": [Tr.tr("Caelestia shell"), "dashboard"],
            "hyprland": [Tr.tr("Hyprland"), "select_window"],
            "waywallen": [Tr.tr("Live wallpaper"), "wallpaper"],
            "xdg-desktop-portal-hyprland": [Tr.tr("Screen sharing"), "screen_share"],
            "pipewire": [Tr.tr("Sound"), "volume_up"],
            "system": [Tr.tr("System"), "settings"],
            "background": [Tr.tr("Background services"), "layers"]
        })

    function entry(app: var): DesktopEntry {
        return app && !special[app.id] ? DesktopEntries.heuristicLookup(app.name) : null;
    }

    function name(app: var): string {
        return app ? special[app.id]?.[0] ?? entry(app)?.name ?? app.name : "";
    }
}
