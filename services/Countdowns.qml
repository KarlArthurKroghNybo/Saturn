pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// Countdowns to dates you pick on the calendar. Kept in the state dir; ones that have
// passed are dropped the day after.
Singleton {
    id: root

    // [{ id, name, date: "yyyy-MM-dd", created: ms }]
    property var items: []
    // True while the countdown add field is open.
    property bool adding
    // True while anything in the clock popout wants typing (adding a countdown or a
    // world clock). The popout wrapper reads this to ask the compositor for keyboard
    // focus, the same way the Wi-Fi password popout does.
    // Also while the popout was opened from a shortcut, so Escape can close it.
    readonly property bool composing: adding || WorldClocks.adding || Chrono.popoutPinned

    readonly property string todayKey: Time.format("yyyy-MM-dd")
    readonly property var upcoming: items.filter(c => c.date >= todayKey).sort((a, b) => a.date.localeCompare(b.date))
    readonly property var byDate: {
        const map = {};
        for (const c of upcoming)
            if (map[c.date] === undefined)
                map[c.date] = c.name;
        return map;
    }

    onTodayKeyChanged: prune()

    function add(name: string, dateKey: string): void {
        name = name.trim();
        if (!name || dateKey < todayKey)
            return;
        Chrono.markHint("day");
        items = [...items, {
                id: Date.now().toString(36),
                name: name,
                date: dateKey,
                created: Date.now()
            }];
        save();
    }

    function remove(id: string): void {
        items = items.filter(c => c.id !== id);
        save();
    }

    function daysUntil(dateKey: string): int {
        const now = new Date();
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        return Math.round((new Date(dateKey + "T00:00:00") - today) / 86400000);
    }

    // How far along from when it was added to the day itself, 0 to 1.
    function progress(c: var): real {
        const end = new Date(c.date + "T00:00:00").getTime();
        const span = end - c.created;
        return span <= 0 ? 1 : Math.max(0, Math.min(1, (Date.now() - c.created) / span));
    }

    function prune(): void {
        const kept = items.filter(c => c.date >= todayKey);
        if (kept.length !== items.length) {
            items = kept;
            save();
        }
    }

    function save(): void {
        storage.setText(JSON.stringify(items));
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.state}/countdowns.json`
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.items = Array.isArray(d) ? d : [];
            } catch (e) {}
            root.prune();
        }
    }
}
