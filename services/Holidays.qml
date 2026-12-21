pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.utils

// Public holidays for the calendar, from date.nager.at (free, no key). The country
// is worked out from the system timezone each time the shell starts (Europe/Dublin -> IE),
// which is more reliable than the language setting, since lots of people run en_US anywhere.
// The locale's region is the fallback.
//
// Cache: only last year, this year and next year are kept in the state file; other
// years you scroll to are fetched and shown but not saved. Each saved year is
// fetched again once it's older than refreshDays, so late changes (a one-off bank
// holiday, a correction upstream) still show up.
Singleton {
    id: root

    // Set a two-letter code here (or with the installer's --country) to skip detection,
    // or "NONE" to turn holidays off.
    readonly property string countryOverride: ""
    readonly property bool disabled: countryOverride === "NONE"

    // How old a cached year can get before it's fetched again. The installer's
    // --refresh-days sets this.
    readonly property int refreshDays: 30
    readonly property real dayMs: 86400000

    property string country: disabled ? "" : countryOverride
    // "yyyy-MM-dd" -> holiday name, for every year loaded this session
    property var byDate: ({})
    // year -> { fetched: ms, days: [{ date, name }] }
    property var years: ({})
    property bool loaded

    function nameFor(d: date): string {
        return byDate[Qt.formatDate(d, "yyyy-MM-dd")] ?? "";
    }

    // The next holiday from today, or null.
    function next(): var {
        const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
        const keys = Object.keys(byDate).filter(k => k >= today).sort();
        return keys.length > 0 ? {
            date: new Date(keys[0] + "T00:00:00"),
            name: byDate[keys[0]]
        } : null;
    }

    // Last year to next year is what gets saved; anything else is session-only.
    function keepYear(year: int): bool {
        const now = new Date().getFullYear();
        return year >= now - 1 && year <= now + 1;
    }

    function isFresh(year: int): bool {
        const entry = years[year];
        return !!entry && Date.now() - entry.fetched < refreshDays * dayMs;
    }

    function ensureYear(year: int): void {
        if (!loaded || !country || isFresh(year) || pending.includes(year))
            return;
        pending.push(year);

        Requests.get(`https://date.nager.at/api/v3/PublicHolidays/${year}/${country}`, text => {
            pending.splice(pending.indexOf(year), 1);
            let list;
            try {
                list = JSON.parse(text);
            } catch (e) {}

            const y = Object.assign({}, root.years);
            if (!Array.isArray(list)) {
                // Offline, or a country Nager.Date doesn't cover. Keep whatever we had and
                // try again in a day rather than on every hover.
                y[year] = {
                    fetched: Date.now() - Math.max(0, root.refreshDays - 1) * root.dayMs,
                    days: root.years[year]?.days ?? []
                };
            } else {
                const english = Qt.locale().name.startsWith("en");
                // Nationwide ones only; regional holidays would be wrong for most of the country.
                y[year] = {
                    fetched: Date.now(),
                    days: list.filter(h => h.global !== false).map(h => ({
                                date: h.date,
                                name: english ? h.name : (h.localName || h.name)
                            }))
                };
            }
            root.years = y;
            root.rebuild();
            root.save();
        });
    }

    property var pending: []

    function rebuild(): void {
        const map = {};
        for (const y in years)
            for (const h of years[y].days)
                map[h.date] = h.name;
        byDate = map;
    }

    function save(): void {
        const kept = {};
        for (const y in years)
            if (keepYear(Number(y)))
                kept[y] = years[y];
        storage.setText(JSON.stringify({
            country: country,
            years: kept
        }));
    }

    function setCountry(code: string): void {
        code = (code || "").toUpperCase();
        if (!/^[A-Z]{2}$/.test(code)) {
            // Fall back to the locale's region, e.g. en_IE -> IE.
            code = (Qt.locale().name.split("_")[1] || "").toUpperCase();
        }
        if (!/^[A-Z]{2}$/.test(code))
            return;
        if (code !== country) {
            // Moved country (or changed timezone): the cache is for the wrong place.
            years = {};
            byDate = {};
        }
        country = code;
        const now = new Date().getFullYear();
        ensureYear(now);
        ensureYear(now + 1);
    }

    Process {
        id: detect

        // Timezone -> country via the tzdata table that ships with every distro.
        command: ["sh", "-c", "tz=$(timedatectl show -p Timezone --value 2>/dev/null); [ -n \"$tz\" ] || tz=$(readlink -f /etc/localtime | sed 's|.*/zoneinfo/||'); for f in /usr/share/zoneinfo/zone.tab /usr/share/zoneinfo/zone1970.tab; do [ -f \"$f\" ] && awk -F'\\t' -v tz=\"$tz\" '$3==tz { split($1, c, \",\"); print c[1]; exit }' \"$f\" && break; done"]
        stdout: StdioCollector {
            onStreamFinished: root.setCountry(text.trim().split("\n")[0])
        }
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.state}/holidays.json`
        onLoaded: {
            if (root.disabled) {
                root.loaded = true;
                return;
            }
            try {
                const d = JSON.parse(text());
                root.country = root.countryOverride || d.country || "";
                // Older installs stored a bare list per year; treat those as stale.
                const loadedYears = {};
                for (const y in d.years ?? {}) {
                    const v = d.years[y];
                    if (root.keepYear(Number(y)))
                        loadedYears[y] = Array.isArray(v) ? {
                            fetched: 0,
                            days: v
                        } : v;
                }
                root.years = loadedYears;
                root.rebuild();
            } catch (e) {}
            root.loaded = true;
            root.start();
        }
        onLoadFailed: {
            root.loaded = true;
            root.start();
        }
    }

    // A shell can stay up for weeks, so check for stale years now and then too, not
    // just at startup. Saving also drops years that fell out of the window at New Year.
    Timer {
        running: root.loaded && root.country !== ""
        repeat: true
        interval: 6 * 3600 * 1000
        onTriggered: {
            const now = new Date().getFullYear();
            root.ensureYear(now);
            root.ensureYear(now + 1);
            root.save();
        }
    }

    function start(): void {
        if (disabled)
            return;
        if (countryOverride)
            setCountry(countryOverride);
        else
            detect.running = true;
    }
}
