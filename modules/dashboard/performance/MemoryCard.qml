pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.utils

StyledRect {
    id: root

    // Swap in KiB, the Memory service doesn't provide it
    property real swapTotal
    property real swapUsed
    property real swapCompressed // Part of the used swap which zswap still holds in RAM
    readonly property real swapOnDisk: Math.max(0, swapUsed - swapCompressed)

    color: Colours.tPalette.surfaceContainer
    radius: Tokens.rounding.extraLarge

    implicitWidth: layout.implicitWidth + Tokens.padding.large * 2
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    ServiceRef {
        service: Memory
    }

    FileView {
        id: meminfo

        path: "/proc/meminfo"
        onLoaded: {
            const data = text();
            const field = name => Number(data.match(new RegExp(`^${name}:\\s+(\\d+)`, "m"))?.[1] ?? 0);
            root.swapTotal = field("SwapTotal");
            root.swapUsed = root.swapTotal - field("SwapFree");
            root.swapCompressed = Math.min(root.swapUsed, field("Zswapped"));
        }
    }

    Timer {
        running: root.visible
        interval: 2000
        repeat: true
        triggeredOnStart: true
        onTriggered: meminfo.reload()
    }

    ColumnLayout {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.large

            Gauge {
                icon: "memory_alt"
                label: Tr.tr("Memory")
                accent: Colours.palette.tertiary
                value: Memory.percentage
                usage: Units.formatKibUsage(Memory.used, Memory.total)
            }

            Gauge {
                visible: root.swapTotal > 0
                icon: "swap_horiz"
                label: Tr.tr("Swap")
                accent: Colours.palette.primary
                value: root.swapTotal > 0 ? root.swapUsed / root.swapTotal : 0
                usage: Units.formatKibUsage(root.swapUsed, root.swapTotal)
                wavy: true
            }
        }

        // Where the swapped out memory actually is
        RowLayout {
            Layout.fillWidth: true
            visible: root.swapCompressed > 0
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: "compress"
                color: Colours.palette.primary
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                text: Units.formatBytes(root.swapCompressed * 1024)
                font: Tokens.font.body.small
                color: Colours.palette.onSurfaceVariant
            }

            Item {
                id: split

                readonly property real gap: Tokens.spacing.extraSmall
                property real ratio: root.swapUsed > 0 ? root.swapCompressed / root.swapUsed : 0

                Layout.fillWidth: true
                implicitHeight: Tokens.padding.extraSmall

                Behavior on ratio {
                    Anim {}
                }

                StyledRect {
                    anchors.left: parent.left
                    height: parent.height
                    width: Math.max(height, (split.width - split.gap) * split.ratio)
                    radius: Tokens.rounding.full
                    color: Colours.palette.primary
                }

                StyledRect {
                    anchors.right: parent.right
                    height: parent.height
                    width: Math.max(height, (split.width - split.gap) * (1 - split.ratio))
                    radius: Tokens.rounding.full
                    color: Colours.palette.tertiary
                }
            }

            StyledText {
                text: Units.formatBytes(root.swapOnDisk * 1024)
                font: Tokens.font.body.small
                color: Colours.palette.onSurfaceVariant
            }

            MaterialIcon {
                text: "hard_drive"
                color: Colours.palette.tertiary
                fontStyle: Tokens.font.icon.small
            }
        }
    }

    component Gauge: ColumnLayout {
        id: gauge

        required property string icon
        required property string label
        required property color accent
        required property real value
        required property string usage
        property bool wavy

        Layout.alignment: Qt.AlignTop
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: gauge.icon
                fill: 1
                color: gauge.accent
                fontStyle: Tokens.font.icon.builders.medium.weight(Font.DemiBold).build() // DemiBold to fix fill issues
            }

            StyledText {
                text: gauge.label
                font: Tokens.font.title.medium
            }
        }

        CircularProgress {
            Layout.topMargin: Tokens.spacing.small
            Layout.alignment: Qt.AlignHCenter
            implicitSize: usageColumn.implicitHeight + strokeWidth * 2 + Tokens.padding.largeIncreased * 2
            startAngle: -225
            sweepAngle: 270

            fgColour: gauge.accent
            value: gauge.value
            waveAmplitude: gauge.wavy ? 0.25 : 0 // Kept small so both gauges stay the same size
            waveFrequency: 16
            wavePaused: !root.visible

            Behavior on clampedVal {
                Anim {}
            }

            ColumnLayout {
                id: usageColumn

                anchors.centerIn: parent
                anchors.verticalCenterOffset: Tokens.padding.extraSmall
                spacing: 0

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Strings.percentOne(gauge.value)
                    font: Tokens.font.title.builders.large.width(90).build()
                    color: gauge.accent
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Tr.trCtx("Used", "memory used")
                    font: Tokens.font.body.small
                    color: Colours.palette.onSurfaceVariant
                }
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: gauge.usage
            font: Tokens.font.body.medium
        }
    }
}
