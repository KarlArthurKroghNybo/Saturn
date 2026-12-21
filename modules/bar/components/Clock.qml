pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.I18n
import qs.components
import qs.services
import "../popouts/clock"

StyledRect {
    id: root

    // While a timer is going the clock becomes one pill: the countdown in a draining
    // compartment on top, and the real time below it on the track.
    // The timer (and Focus) wins over the stopwatch if both are going.
    readonly property bool timerMode: Chrono.timerActive || Chrono.timerFinished
    readonly property bool swMode: !timerMode && Chrono.swStarted
    readonly property bool swPaused: swMode && !Chrono.swRunning
    readonly property bool countdown: timerMode || swMode

    // Wall clock for the draining fill. It ticks just often enough for the fill to move
    // half a pixel at a time: a 25 min timer on a ~60px glass ticks every second at
    // most, a 10 s timer about every 80 ms. That looks the same as updating every
    // frame (rectangles land on whole pixels anyway) without keeping the whole shell
    // redrawing at the display's refresh rate, which was dragging everything to 30fps.
    property real frameNow: Date.now()

    Timer {
        running: root.timerMode && Chrono.timerRunning
        repeat: true
        triggeredOnStart: true
        interval: Math.max(16, Math.min(1000, Chrono.timerDuration / Math.max(1, glass.height * 2)))
        onTriggered: root.frameNow = Date.now()
    }

    // Stopwatch seconds for the bar. The poll is cheap; the value (and so the bar)
    // only changes once a second, so nothing redraws in between.
    property int swSec: Math.floor(Chrono.swElapsed() / 1000)

    function refreshSw(): void {
        swSec = Math.floor(Chrono.swElapsed() / 1000);
    }

    Timer {
        running: root.swMode && Chrono.swRunning
        repeat: true
        interval: 250
        triggeredOnStart: true
        onTriggered: root.refreshSw()
    }

    Connections {
        function onSwStartChanged(): void {
            root.refreshSw();
        }

        function onSwAccumChanged(): void {
            root.refreshSw();
        }

        // A lap flashes the empty part of the pill and gives it a little bump.
        function onLapsChanged(): void {
            if (root.swMode && Chrono.laps.length > 0) {
                lapFlash.restart();
                bump.restart();
            }
        }

        target: Chrono
    }

    // Middle-click pauses or resumes whatever's running, or dismisses a finished timer.
    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: Chrono.togglePause()
    }

    // A quick spring on laps and on every full stopwatch minute.
    SequentialAnimation {
        id: bump

        Anim {
            target: root
            property: "scale"
            to: 1.08
            type: Anim.FastSpatial
        }
        Anim {
            target: root
            property: "scale"
            to: 1
            type: Anim.DefaultSpatial
        }
    }

    // 0 is the stock clock, 1 the countdown layout. Geometry rides a spatial spring
    // (so it can overshoot past 1 for the bounce), colour and opacity an effects one.
    property real morph: countdown ? 1 : 0
    property real tint: countdown ? 1 : 0
    readonly property real m: Math.max(0, morph)
    readonly property real mc: Math.min(1, m)
    readonly property real open: Math.max(0, Math.min(1, 1 - morph))

    // Countdown geometry. The fill's floor is rounded concentric with the pill:
    // outer radius minus the inset between it and the pill edge.
    readonly property real inset: Tokens.padding.small
    readonly property real chipPadding: Tokens.padding.small
    readonly property real chipRadius: width / 2 - inset
    readonly property real compartmentH: countText.implicitHeight + Tokens.padding.large * 2

    // In the countdown the real time sits straight on the track, below the fill.
    readonly property color colour: countdown ? glass.trackTextColour : Colours.palette.tertiary
    readonly property int padding: Config.bar.clock.background ? Tokens.padding.medium : Tokens.padding.extraSmall
    readonly property var baseFont: Tokens.font.body.builders.small.scale(1.1)
    readonly property var font: Tokens.font.body.builders.small.scale(1.1 - 0.25 * mc)

    function fontFor(text: string, metricWidth: int): font {
        // We don't count seconds for the max width because it changes too often
        const scale = text === "11" ? 1.15 : Math.min(1.05, Math.max(hourMetrics.width, minMetrics.width) / metricWidth);
        return root.font.width(scale * 100).letterSpacing(scale).build();
    }

    function mix(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    implicitWidth: Tokens.sizes.bar.innerWidth
    // At morph 0 this is exactly stock: padding + layout + padding.
    implicitHeight: mix(padding, compartmentH + inset + chipPadding, m) + layout.implicitHeight + mix(padding, inset + chipPadding, mc)

    // The pill itself becomes the track.
    color: countdown ? glass.trackColour : Qt.alpha(Colours.tPalette.surfaceContainer, Config.bar.clock.background ? Colours.tPalette.surfaceContainer.a : 0)
    radius: Tokens.rounding.full

    Behavior on morph {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Behavior on tint {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    Item {
        id: glass

        // How full the compartment is, 1 at the start of the timer down to 0.
        // For the stopwatch it's the other way round: it fills up over each minute.
        readonly property real level: {
            if (root.swMode)
                return (root.swSec % 60) / 60;
            if (!root.countdown || Chrono.timerFinished)
                return 1;
            if (Chrono.timerDuration <= 0)
                return 0;
            const left = Chrono.timerRunning ? Chrono.timerEnd - root.frameNow : Chrono.timerLeft;
            return Math.max(0, Math.min(1, left / Chrono.timerDuration));
        }
        // What's drawn. Tracks the level directly while it drains; when it rises
        // (+1 min, finishing, reset) it sweeps there on a spring instead.
        property real shownLevel: 1

        // Pomodoro breaks swap primary for tertiary, so the phase reads from the bar alone.
        // The stopwatch uses secondary, so it never gets mistaken for a timer.
        readonly property color fillColour: Chrono.timerFinished ? Colours.palette.error : Chrono.timerPaused || root.swPaused ? Colours.palette.outline : Chrono.pomoBreak ? Colours.palette.tertiary : root.swMode ? Colours.palette.secondary : Colours.palette.primary
        readonly property color fillTextColour: Chrono.timerFinished ? Colours.palette.onError : Chrono.timerPaused || root.swPaused ? Colours.palette.surface : Chrono.pomoBreak ? Colours.palette.onTertiary : root.swMode ? Colours.palette.onSecondary : Colours.palette.onPrimary
        readonly property color trackColour: Chrono.timerFinished ? Colours.palette.errorContainer : Chrono.pomoBreak ? Colours.palette.tertiaryContainer : Colours.palette.secondaryContainer
        readonly property color trackTextColour: Chrono.timerFinished ? Colours.palette.onErrorContainer : Chrono.pomoBreak ? Colours.palette.onTertiaryContainer : Colours.palette.onSecondaryContainer

        // Over an hour shows "1h" over minutes, otherwise minutes over seconds.
        readonly property list<string> parts: {
            const total = root.swMode ? root.swSec : Chrono.timerFinished ? 0 : Math.ceil(Chrono.timerLeft / 1000);
            const pad = n => n.toString().padStart(2, "0");
            if (total >= 3600)
                return [`${Math.floor(total / 3600)}h`, pad(Math.floor(total / 60) % 60)];
            return [pad(Math.floor(total / 60)), pad(total % 60)];
        }

        // Stopwatch: each second ticks the fill up a notch on a quick spring, like a
        // mechanical hand. At the minute it pours back down with a bounce.
        property bool sweepFast

        onLevelChanged: {
            if (root.swMode) {
                const wrapped = level < shownLevel;
                sweepFast = !wrapped;
                sweep.to = level;
                sweep.restart();
                if (wrapped && root.swSec > 0)
                    bump.restart();
                return;
            }
            sweepFast = false;
            if (level > shownLevel) {
                sweep.to = level;
                sweep.restart();
            } else if (!sweep.running) {
                shownLevel = level;
            }
        }

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.compartmentH * root.m
        opacity: root.tint
        visible: opacity > 0

        Anim {
            id: sweep

            target: glass
            property: "shownLevel"
            type: glass.sweepFast ? Anim.FastSpatial : Anim.DefaultSpatial
            onFinished: glass.shownLevel = glass.level
        }

        // Lap flash: the empty part of the glass briefly floods with the fill colour.
        StyledRect {
            id: flash

            anchors.fill: parent
            topLeftRadius: Tokens.rounding.full
            topRightRadius: Tokens.rounding.full
            bottomLeftRadius: root.chipRadius
            bottomRightRadius: root.chipRadius
            color: glass.fillColour
            opacity: 0

            SequentialAnimation {
                id: lapFlash

                Anim {
                    target: flash
                    property: "opacity"
                    to: 0.55
                    type: Anim.FastEffects
                }
                Anim {
                    target: flash
                    property: "opacity"
                    to: 0
                    type: Anim.SlowEffects
                }
            }
        }

        // The text is drawn twice: once in the track colour, and once more inside the
        // fill, clipped to it, so the digits flip colour exactly where the level crosses them.
        Item {
            anchors.fill: parent
            clip: true

            CountdownText {
                id: countText

                colour: glass.trackTextColour
            }
        }

        Item {
            id: fill

            y: glass.height * (1 - glass.shownLevel)
            width: glass.width
            height: Math.max(0, glass.height - y)
            clip: true

            // Shaped like the compartment: the pill's cap on top, and a rounded floor
            // above the real time.
            StyledRect {
                y: -fill.y
                width: glass.width
                height: glass.height
                topLeftRadius: Tokens.rounding.full
                topRightRadius: Tokens.rounding.full
                bottomLeftRadius: root.chipRadius
                bottomRightRadius: root.chipRadius
                color: glass.fillColour

                // Breathes while a finished timer waits to be dismissed.
                SequentialAnimation on opacity {
                    running: Chrono.timerFinished
                    loops: Animation.Infinite
                    alwaysRunToEnd: true

                    Anim {
                        to: 0.55
                        type: Anim.SlowEffects
                    }
                    Anim {
                        to: 1
                        type: Anim.SlowEffects
                    }
                }
            }

            CountdownText {
                offset: -fill.y
                colour: glass.fillTextColour
            }
        }
    }

    ColumnLayout {
        id: layout

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.mix(root.padding, root.inset + root.chipPadding, root.mc)
        spacing: Tokens.spacing.extraSmall

        Fold {
            id: iconFold

            Layout.bottomMargin: -layout.spacing * (1 - iconFold.open)
            active: Config.bar.clock.showIcon

            sourceComponent: MaterialIcon {
                text: "calendar_month"
                color: root.colour
            }
        }

        Fold {
            id: dateFold

            Layout.bottomMargin: -layout.spacing * (1 - dateFold.open)
            active: Config.bar.clock.showDate

            sourceComponent: ColumnLayout {
                spacing: layout.spacing - 4

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Time.format("ddd")
                    font: Tokens.font.body.builders.small.scale(0.9).build()
                    color: root.colour
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Time.format("d")
                    font: root.baseFont.scale(1.1).build()
                    color: root.colour
                }

                StyledRect {
                    Layout.fillWidth: true
                    Layout.leftMargin: -Tokens.padding.extraSmall
                    Layout.rightMargin: -Tokens.padding.extraSmall
                    Layout.topMargin: 4
                    Layout.bottomMargin: Tokens.padding.extraSmall / 2
                    implicitHeight: 1
                    color: Colours.palette.outlineVariant
                }
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Time.hourStr
            font: root.fontFor(text, hourMetrics.width)
            color: root.colour

            TextMetrics {
                id: hourMetrics

                font: root.font.build()
                text: Time.hourStr
            }
        }

        StyledText {
            Layout.topMargin: -parent.spacing - 4
            Layout.alignment: Qt.AlignHCenter
            text: Time.minuteStr
            font: root.fontFor(text, minMetrics.width)
            color: root.colour

            TextMetrics {
                id: minMetrics

                font: root.font.build()
                text: Time.minuteStr
            }
        }

        // Pomodoro rounds: a short stack of connected segments under the time,
        // done ones filled. Only there while a session is on.
        Column {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Tokens.spacing.extraSmall
            visible: Chrono.pomoActive && root.countdown
            spacing: 2

            Repeater {
                model: Chrono.pomoRounds

                StyledRect {
                    required property int index
                    readonly property bool first: index === 0
                    readonly property bool last: index === Chrono.pomoRounds - 1

                    implicitWidth: root.width - (root.inset + root.chipPadding) * 2
                    implicitHeight: Tokens.padding.extraSmall + 1
                    topLeftRadius: first ? height / 2 : 1
                    topRightRadius: first ? height / 2 : 1
                    bottomLeftRadius: last ? height / 2 : 1
                    bottomRightRadius: last ? height / 2 : 1
                    color: index < Chrono.pomoRound ? glass.fillColour : Qt.alpha(glass.trackTextColour, 0.2)
                }
            }
        }

        Fold {
            id: secFold

            // Lands on exactly -spacing when shut, so the folded row leaves no gap.
            Layout.topMargin: -layout.spacing - 4 * secFold.open
            active: Config.bar.clock.showSeconds

            sourceComponent: StyledText {
                text: Time.format("ss")
                font: root.fontFor(text, secMetrics.width)
                color: root.colour

                TextMetrics {
                    id: secMetrics

                    font: root.font.build()
                    text: Time.format("ss")
                }
            }
        }

        Loader {
            Layout.topMargin: -parent.spacing - 4
            Layout.alignment: Qt.AlignHCenter
            asynchronous: true
            active: Units.twelveHourClock
            visible: active

            sourceComponent: StyledText {
                text: Time.amPmStr.toLowerCase()
                font: Tokens.font.body.builders.small.scale(0.9).build()
                color: root.colour
            }
        }
    }

    // A clock row that folds away (height, scale and fade) as the countdown forms,
    // instead of popping out of the layout. Fully open it is the stock row.
    component Fold: Item {
        id: fold

        property alias active: loader.active
        property alias sourceComponent: loader.sourceComponent
        readonly property real open: root.open

        Layout.alignment: Qt.AlignHCenter
        implicitWidth: loader.implicitWidth
        implicitHeight: loader.implicitHeight * open
        visible: active && open > 0
        opacity: 1 - root.tint
        // Only while folding: the date's divider deliberately overhangs its column.
        clip: open < 1

        Loader {
            id: loader

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            asynchronous: true
            scale: root.mix(0.6, 1, fold.open)
        }
    }

    // Two fixed rows rather than a Repeater: the parts list is new every second, and a
    // Repeater would rebuild the Digits each tick, so they'd never get to roll.
    component CountdownText: Column {
        id: count

        property color colour
        property real offset

        x: Math.round((glass.width - width) / 2)
        y: Math.round((glass.height - height) / 2) + offset
        spacing: -Tokens.padding.extraSmall

        Digits {
            anchors.horizontalCenter: parent.horizontalCenter
            text: glass.parts[0] ?? ""
            animate: true
            font: root.baseFont.weight(Font.Bold).build()
            colour: count.colour
        }

        Digits {
            anchors.horizontalCenter: parent.horizontalCenter
            text: glass.parts[1] ?? ""
            animate: true
            font: root.baseFont.weight(Font.Bold).build()
            colour: count.colour
        }
    }
}
