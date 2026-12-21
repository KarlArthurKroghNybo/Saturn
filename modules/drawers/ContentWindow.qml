pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Plugins
import Caelestia.Scheme
import Caelestia.State
import qs.components
import qs.components.containers
import qs.components.effects
import qs.services
import qs.modules.bar

StyledWindow {
    id: root

    readonly property alias bar: bar
    readonly property alias interactionWrapper: interactions
    readonly property bool pluginHoverActive: Array.from(borderPlugins.instances).some(panel => panel.cornerHovered || panel.pointerHovered)
    readonly property int pluginHoverTriggerSize: borderPlugins.instances.length > 0 ? 32 : 0
    readonly property real pluginDrawerWidth: Math.max(0, ...Array.from(borderPlugins.instances, panel => panel.visible ? panel.width : 0))
    readonly property real pluginDrawerHeight: Math.max(0, ...Array.from(borderPlugins.instances, panel => panel.visible ? Math.max(0, panel.y + panel.height) : 0))
    readonly property alias panelBlobs: blobs

    readonly property ScreenState screenState: ShellState.forScreen(screen)

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property HyprlandWorkspace specialWs: Hypr.specialWorkspaceFor(monitor)
    readonly property bool hasFullscreenOnNormalWs: Hypr.hasFullscreenWindowOnWs(monitor?.activeWorkspace)
    readonly property bool hasFullscreen: Hypr.hasFullscreenWindow(monitor)

    property real fsTransitionProg: hasFullscreen ? 1 : 0
    readonly property real sdfBorderOffset: 2 * fsTransitionProg // SDFs joins are not exact, so offset by 2px to ensure nothing shows
    readonly property real borderThickness: contentItem.Config.border.thickness * (1 - fsTransitionProg)
    readonly property real roundingScale: (RuntimeState.gameMode && GlobalConfig.utilities.gameMode.options["decoration:rounding"] === 0 ? 0 : 1) * (1 - fsTransitionProg)
    readonly property real shadowOpacity: 0.7 * (1 - fsTransitionProg)
    readonly property real borderLayoutThickness: hasFullscreen ? 0 : contentItem.Config.border.thickness
    readonly property bool panelsAboveToplevels: !hasFullscreen || WlrLayershell.layer === WlrLayer.Overlay

    property color surfaceColour: Colours.tPalette.surface

    readonly property int dragMaskPadding: {
        if (focusGrab.active || panels.popouts.isDetached)
            return 0;

        if (specialWs || monitor?.activeWorkspace?.toplevels.values.length > 0)
            return 0;

        const thresholds = [];
        for (const panel of ["dashboard", "launcher", "session", "sidebar"])
            if (contentItem.Config[panel].enabled)
                thresholds.push(contentItem.Config[panel].dragThreshold);
        return Math.max(...thresholds);
    }

    onHasFullscreenChanged: {
        screenState.launcher = false;
        screenState.session = false;
        screenState.dashboard = false;
        panels.popouts.close();
    }

    name: "drawers"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: (fsTransitionProg > 0 && contentItem.Config.general.showOverFullscreen) || (specialWs && hasFullscreenOnNormalWs) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: screenState.launcher || screenState.session ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: hasFullscreen ? emptyRegion : regions

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    Behavior on fsTransitionProg {
        Anim {}
    }

    Behavior on surfaceColour {
        CAnim {}
    }

    Region {
        id: emptyRegion

        x: panels.notifications.x + bar.implicitWidth
        y: panels.notifications.y + root.borderThickness
        width: panels.notifications.width
        height: panels.notifications.height

        Region {
            x: root.width - width
            y: 0
            width: Math.max(root.pluginDrawerWidth + root.borderThickness, root.pluginHoverTriggerSize)
            height: Math.max(root.pluginDrawerHeight + root.borderThickness, root.pluginHoverTriggerSize)
        }

        Region {
            x: root.width - width
            y: panels.osdWrapper.y + root.borderThickness
            width: panels.osdWrapper.width * (1 - panels.osd.offsetScale) + root.borderThickness
            height: panels.osd.height
        }
    }

    Regions {
        id: regions

        bar: bar
        panels: panels
        win: root
    }

    HyprlandFocusGrab {
        id: focusGrab

        active: {
            const s = root.screenState;
            const conf = root.contentItem.Config;
            if ((s.launcher && conf.launcher.enabled) || (s.session && conf.session.enabled) || (s.sidebar && conf.sidebar.enabled))
                return true;
            if (!conf.dashboard.showOnHover && s.dashboard && conf.dashboard.enabled)
                return true;
            if (panels.popouts.currentName.startsWith("traymenu") && (panels.popouts.current as StackView)?.depth > 1)
                return true;
            return false;
        }
        windows: [root]
        onCleared: {
            root.screenState.launcher = false;
            root.screenState.session = false;
            root.screenState.sidebar = false;
            root.screenState.dashboard = false;
            panels.popouts.hasCurrent = false;
            bar.closeTray();
        }
    }

    StyledRect {
        anchors.fill: parent
        opacity: (root.screenState.session && Config.session.enabled) || panels.popouts.detachedMode !== "" ? 0.5 : 0
        color: "black"

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    Item {
        id: borderSurface
        anchors.fill: parent
        opacity: root.surfaceColour.a
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            blurMax: 15
            shadowColor: Qt.alpha("black", Math.max(0, root.shadowOpacity))
        }

        PanelBlobs {
            id: blobs

            anchors.fill: parent
            panels: panels
            bar: bar
            color: root.surfaceColour
            smoothing: root.contentItem.Config.border.smoothing
            deformScale: Config.appearance.deformScale
            borderThickness: root.borderThickness
            borderRounding: Config.border.rounding * root.roundingScale
            sdfBorderOffset: root.sdfBorderOffset
        }
    }

    Interactions {
        id: interactions

        screen: root.screen
        popouts: panels.popouts
        screenState: root.screenState
        panels: panels
        bar: bar
        borderThickness: root.borderLayoutThickness
        fullscreen: root.hasFullscreen

        Panels {
            id: panels

            screen: root.screen
            screenState: root.screenState
            bar: bar
            borderThickness: root.borderThickness
            fullscreen: root.hasFullscreen

            utilities.horizontalStretch: (blobs.sidebar.rawDeformMatrix.m11 - 1) / 2 + 1
            utilities.deformMatrix: blobs.utilities.rawDeformMatrix

            dashboard.transform: Matrix4x4 {
                matrix: blobs.dashboard.deformMatrix
            }
            launcher.transform: Matrix4x4 {
                matrix: blobs.launcher.deformMatrix
            }
            session.transform: Matrix4x4 {
                matrix: blobs.session.deformMatrix
            }
            sidebar.transform: Matrix4x4 {
                matrix: blobs.sidebar.deformMatrix
            }
            osd.transform: Matrix4x4 {
                matrix: blobs.osd.deformMatrix
            }
            notifications.transform: Matrix4x4 {
                matrix: blobs.notifications.deformMatrix
            }
            utilities.transform: Matrix4x4 {
                matrix: blobs.utilities.deformMatrix
            }
            popouts.transform: Matrix4x4 {
                matrix: blobs.popouts.deformMatrix
            }
        }

        BarWrapper {
            id: bar

            anchors.top: parent.top
            anchors.bottom: parent.bottom

            screen: root.screen
            screenState: root.screenState
            popouts: panels.popouts

            fullscreen: root.hasFullscreen
        }
    }

    InvertedCorners {
        anchors.fill: parent
        radius: Config.border.screenRounding * root.roundingScale
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "rootWindow"
        component: root
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "interactionWrapper"
        component: interactions
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "bar"
        component: bar
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "panels"
        component: panels
    }

    Variants {
        id: borderPlugins
        model: Plugins.entryPoints(EntryPointType.ShellPanel).filter(entry => entry.properties.borderAttached)

        Item {
            id: pluginPanel
            required property pluginEntryPoint modelData
            parent: panels
            readonly property bool cornerHovered: cornerHover.hovered && cornerHover.point.position.x >= root.width - 32 && cornerHover.point.position.y <= 32
            readonly property bool pointerHovered: cornerHover.hovered
                && cornerHover.point.position.x >= bar.implicitWidth + x
                && cornerHover.point.position.x <= bar.implicitWidth + x + width
                && cornerHover.point.position.y >= root.borderThickness + y
                && cornerHover.point.position.y <= root.borderThickness + y + height

            readonly property bool shouldBeActive: pluginLoader.status === EntryPointLoader.Ready && (pluginLoader.item?.panelVisible ?? false)
            property real offsetScale: shouldBeActive ? 0 : 1
            property real retainedWidth: 400
            property real retainedHeight: 180
            implicitWidth: shouldBeActive ? pluginLoader.implicitWidth : retainedWidth
            implicitHeight: shouldBeActive ? pluginLoader.implicitHeight : retainedHeight
            visible: offsetScale < 1
            opacity: Math.max(0, Math.min(1, 1 - offsetScale))
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.rightMargin: (-implicitWidth - 5) * offsetScale
            z: 20

            Behavior on offsetScale { Anim {} }
            Behavior on implicitHeight {
                enabled: pluginPanel.shouldBeActive && pluginPanel.offsetScale === 0
                Anim { type: Anim.FastSpatial }
            }
            FrameAnimation {
                running: pluginPanel.shouldBeActive
                onTriggered: {
                    pluginPanel.retainedWidth = pluginLoader.implicitWidth;
                    pluginPanel.retainedHeight = pluginLoader.implicitHeight;
                }
            }
            transform: Matrix4x4 { matrix: pluginBg.deformMatrix }

            EntryPointLoader {
                id: pluginLoader
                anchors.fill: parent
                entryPoint: pluginPanel.modelData
            }

            HoverHandler { id: pluginHover }
            Binding {
                when: pluginLoader.item !== null && "panelHostHovered" in pluginLoader.item
                target: pluginLoader.item
                property: "panelHostHovered"
                value: pluginPanel.pointerHovered
            }
            Binding {
                when: pluginLoader.item !== null && "panelCornerHovered" in pluginLoader.item
                target: pluginLoader.item
                property: "panelCornerHovered"
                value: pluginPanel.cornerHovered
            }

            PanelBg {
                id: pluginBg
                parent: blobs
                panel: pluginPanel
                deformAmount: pluginPanel.modelData.properties.deformAmount ?? 0.1
                visible: pluginPanel.visible
            }
        }
    }

    HoverHandler {
        id: cornerHover
        parent: root.contentItem
    }

    component PanelBg: BlobRect {
        required property Item panel
        property real deformAmount: 0.15

        group: blobs.group
        x: panel.x + bar.implicitWidth
        y: panel.y + root.borderThickness
        implicitWidth: panel.width
        implicitHeight: panel.height
        radius: Tokens.rounding.extraLarge
        deformScale: (deformAmount * Config.appearance.deformScale) / 10000
    }
}
