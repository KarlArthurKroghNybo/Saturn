pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.containers
import qs.modules.dashboard.apps
import qs.services

// Which apps use memory, swap, CPU and GPU. Sampled only while this tab is open.
Item {
    id: root

    property string metric: "mem"
    property var apps: ({})
    property bool ready // CPU and GPU need two samples
    property bool failed
    property var gpuTotal: null // Measured with the apps where the driver allows, so the figures add up
    property string hoveredId
    property string expandedId // Row opened with right-click
    property ScreenState screenState // Closed after jumping to a window
    // Closing these would take the desktop down with them
    readonly property var protectedIds: ["system", "background", "hyprland", "qs", "caelestia-shell", "pipewire", "xwayland", "systemd", "(sd-pam)", "gdm-session-wor"]
    property real swapUsed // KiB, sent with each sample
    property real swapTotal
    readonly property bool hasSwap: swapTotal > 0
    readonly property var metrics: hasSwap ? ["mem", "swap", "cpu", "gpu"] : ["mem", "cpu", "gpu"]
    readonly property var icons: ({
            mem: "memory_alt",
            swap: "swap_horiz",
            cpu: "memory",
            gpu: "view_in_ar"
        })

    readonly property var sortedIds: Object.values(apps).sort((a, b) => b[metric] - a[metric] || b.mem - a.mem).map(a => a.id)
    readonly property string topId: sortedIds[0] ?? ""
    readonly property var spotlight: apps[hoveredId] ?? apps[topId] ?? null
    readonly property color accent: accents[metric]

    // Straight from the wallpaper's scheme, same roles as the Performance tab
    readonly property var accents: ({
            mem: Colours.palette.tertiary,
            swap: Colours.palette.onTertiaryContainer,
            cpu: Colours.palette.primary,
            gpu: Colours.palette.secondary
        })

    function share(app: var, key: string): real {
        const value = app?.[key] ?? 0;
        if (key === "mem")
            return Math.max(0, Math.min(1, value / Math.max(1, Memory.total)));
        if (key === "swap")
            return Math.max(0, Math.min(1, value / Math.max(1, swapTotal)));
        return Math.max(0, Math.min(1, value));
    }

    function format(app: var, key: string): string {
        const value = app?.[key] ?? 0;
        if (key === "mem" || key === "swap")
            return value >= 1024000 ? `${(value / 1048576).toFixed(1)} GB` : `${Math.round(value / 1024)} MB`;
        return ready ? percent(value) : "–";
    }

    function windowsOf(app: var): var {
        const pids = app?.pids ?? [];
        return Hypr.toplevels.values.filter(t => pids.includes(t.lastIpcObject?.pid));
    }

    function placeOf(app: var): string {
        const windows = windowsOf(app);
        if (!windows.length)
            return (app?.roots?.length ?? 0) > 0 ? Tr.tr("Running in the background") : Tr.tr("No windows");
        const spaces = [...new Set(windows.map(t => {
                    const name = t.workspace?.name ?? "?";
                    return name.startsWith("special:") ? name.slice(8) : name;
                }))];
        const where = spaces.length === 1 ? Tr.tr("Workspace %1").arg(spaces[0]) : Tr.tr("Workspaces %1").arg(spaces.join(", "));
        return windows.length === 1 ? where : Tr.tr("%1 windows · %2").arg(windows.length).arg(where);
    }

    function focusApp(app: var): void {
        const windows = windowsOf(app);
        // Prefer a window on the current workspace, else the first one
        const target = windows.find(t => t.workspace === Hypr.focusedWorkspace) ?? windows[0];
        if (!target)
            return;
        const wsName = target.workspace?.name ?? "";
        const openSpecial = Hypr.focusedMonitor?.lastIpcObject?.specialWorkspace?.name ?? "";
        if (openSpecial.startsWith("special:") && !wsName.startsWith("special:"))
            Hypr.toggleSpecial(openSpecial.slice("special:".length));
        if (wsName)
            Hypr.dispatch(`hl.dsp.focus({ workspace = ${Hypr.luaString(wsName)} })`);
        Hypr.dispatch(`hl.dsp.focus({ window = "address:0x${target.address}" })`);
        expandedId = "";
        if (screenState)
            screenState.dashboard = false;
    }

    function closeApp(app: var): void {
        const roots = (app?.roots ?? []).filter(pid => pid > 1);
        if (!roots.length || protectedIds.includes(app.id))
            return;
        // SIGTERM lets the program shut down cleanly, tray apps included
        Quickshell.execDetached(["kill", "-TERM", ...roots.map(String)]);
        expandedId = "";
    }

    function percent(value: real): string {
        const p = value * 100;
        return p >= 0.05 && p < 9.95 ? `${p.toFixed(1)}%` : `${Math.round(p)}%`;
    }

    implicitWidth: 900
    implicitHeight: 500

    ServiceRef {
        service: Memory
    }

    ServiceRef {
        service: Cpu
    }

    ServiceRef {
        service: Gpu
    }

    CircularBuffer {
        id: memHistory

        capacity: 31
    }

    CircularBuffer {
        id: cpuHistory

        capacity: 31
    }

    CircularBuffer {
        id: gpuHistory

        capacity: 31
    }

    Process {
        running: true
        command: ["python3", Qt.resolvedUrl("apps/appusage.py").toString().replace(/^file:\/\//, "")]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const sample = JSON.parse(line);
                    const apps = {};
                    for (const app of sample.apps)
                        apps[app.id] = app;
                    root.ready = sample.ready;
                    root.apps = apps;
                    root.gpuTotal = sample.gpu;
                    root.swapUsed = sample.swapUsed ?? 0;
                    root.swapTotal = sample.swapTotal ?? 0;
                } catch (e) {
                    console.warn("Apps tab: unreadable sample:", e);
                    return;
                }
                memHistory.push(Memory.percentage || 0);
                cpuHistory.push(Cpu.percentage || 0);
                gpuHistory.push(root.gpuTotal ?? (Gpu.percentage || 0));
            }
        }
        onExited: root.failed = true
    }

    RowLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        Spotlight {
            Layout.preferredWidth: 290
            Layout.fillHeight: true

            app: root.spotlight
            accent: root.accent
            heading: {
                if (root.hoveredId && root.hoveredId !== root.topId)
                    return Tr.tr("#%1 in the list").arg(root.sortedIds.indexOf(root.hoveredId) + 1);
                return ({
                        mem: Tr.tr("Most memory"),
                        swap: Tr.tr("Most swap"),
                        cpu: Tr.tr("Most CPU"),
                        gpu: Tr.tr("Most GPU")
                    })[root.metric];
            }
            value: root.format(app, root.metric)
            share: root.share(app, root.metric)
            shareText: ({
                    mem: Tr.tr("%1 of memory"),
                    swap: Tr.tr("%1 of swap"),
                    cpu: Tr.tr("%1 of the CPU"),
                    gpu: Tr.tr("%1 of the GPU")
                })[root.metric].arg(root.percent(share))
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Tokens.spacing.medium

            RowLayout {
                id: tiles

                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                MetricTile {
                    icon: "memory_alt"
                    label: Tr.tr("Memory")
                    accent: root.accents.mem
                    value: Memory.percentage
                    history: memHistory
                    current: root.metric === "mem"
                    onClicked: root.select("mem")
                }

                MetricTile {
                    icon: "memory"
                    label: Tr.tr("CPU")
                    accent: root.accents.cpu
                    value: Cpu.percentage
                    history: cpuHistory
                    current: root.metric === "cpu"
                    onClicked: root.select("cpu")
                }

                MetricTile {
                    icon: "view_in_ar"
                    label: Tr.tr("GPU")
                    accent: root.accents.gpu
                    value: root.gpuTotal ?? Gpu.percentage
                    history: gpuHistory
                    current: root.metric === "gpu"
                    onClicked: root.select("gpu")
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StyledText {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: root.failed ? Tr.tr("Could not read app usage") : Tr.tr("Measuring...")
                    color: Colours.palette.onSurfaceVariant
                }

                StyledListView {
                    id: list

                    anchors.fill: parent

                    clip: true
                    spacing: Tokens.spacing.extraSmall
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        values: root.sortedIds
                    }

                    delegate: AppRow {
                        required property string modelData
                        required property int index

                        // Keep the last values while a closed app's row is being removed
                        app: root.apps[modelData] ?? app
                        width: ListView.view?.width ?? 0
                        rank: index
                        accent: root.accent
                        value: root.format(app, root.metric)
                        fill: root.share(app, root.metric) / Math.max(0.0001, root.share(root.apps[root.topId], root.metric))
                        expanded: root.expandedId === modelData
                        canFocus: root.windowsOf(app).length > 0
                        place: expanded ? root.placeOf(app) : ""
                        canClose: (app?.roots?.length ?? 0) > 0 && !root.protectedIds.includes(modelData)
                        onToggleRequested: root.expandedId = expanded ? "" : modelData
                        onFocusRequested: root.focusApp(app)
                        onCloseRequested: root.closeApp(app)
                        details: root.metrics.filter(k => k !== root.metric).map(k => ({
                                    icon: root.icons[k],
                                    text: root.format(app, k)
                                }))
                        onHoveredChanged: {
                            if (hovered)
                                root.hoveredId = modelData;
                            else if (root.hoveredId === modelData)
                                root.hoveredId = "";
                        }
                    }

                    add: Transition {
                        Anim {
                            property: "opacity"
                            from: 0
                            to: 1
                            type: Anim.DefaultEffects
                        }
                    }

                    move: Transition {
                        Anim {
                            property: "y"
                        }
                        Anim {
                            property: "opacity"
                            to: 1
                            type: Anim.DefaultEffects
                        }
                    }

                    displaced: Transition {
                        Anim {
                            property: "y"
                        }
                        Anim {
                            property: "opacity"
                            to: 1
                            type: Anim.DefaultEffects
                        }
                    }
                }
            }
        }
    }

    function select(key: string): void {
        metric = key;
        list.positionViewAtBeginning();
    }
}
