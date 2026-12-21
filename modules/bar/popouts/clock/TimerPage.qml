pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    readonly property bool idle: !Chrono.timerActive && !Chrono.timerFinished
    // False while the popout opens or switches pages; the wave and the turning face
    // hold still then so they don't fight the transition for frames.
    property bool settled: true
    readonly property list<int> presets: [1, 5, 10, 25, 60]

    // 0 plain timer, 1 Pomodoro. They share the one countdown, so whichever is in use
    // locks the other sub-tab until it's stopped.
    property int mode: Chrono.pomoActive ? 1 : 0
    readonly property bool focusMode: mode === 1
    readonly property bool plainBusy: !Chrono.pomoActive && !idle

    // Dial colours: primary normally, tertiary during Pomodoro breaks.
    readonly property color accent: Chrono.pomoBreak ? Colours.palette.tertiary : Colours.palette.primary
    readonly property color accentContainer: Chrono.pomoBreak ? Colours.palette.tertiaryContainer : Colours.palette.primaryContainer
    readonly property color textOnAccent: Chrono.pomoBreak ? Colours.palette.onTertiaryContainer : Colours.palette.onPrimaryContainer

    // The stats page lives in the popout, which listens for this.
    signal statsRequested

    Component.onCompleted: {
        mode = Chrono.requestFocus && !plainBusy ? 1 : mode;
        Chrono.requestFocus = false;
        Chrono.popoutMode = mode;
    }
    Component.onDestruction: Chrono.popoutMode = 0
    onModeChanged: Chrono.popoutMode = mode

    // The Focus shortcut while the popout is already open.
    Connections {
        function onOpenRequested(page: int): void {
            if (page === 1 && Chrono.requestFocus && !root.plainBusy)
                root.mode = 1;
            Chrono.requestFocus = false;
        }

        target: Chrono
    }

    spacing: Tokens.spacing.large

    // Timer / Focus. Same connected-group style as the presets.
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Tokens.spacing.extraSmall

        Repeater {
            model: [
                {
                    icon: "hourglass_top",
                    label: Tr.tr("Timer")
                },
                {
                    icon: "spa",
                    label: Tr.tr("Focus")
                }
            ]

            IconTextButton {
                required property var modelData
                required property int index
                readonly property bool picked: root.mode === index

                icon: modelData.icon
                text: modelData.label
                type: IconTextButton.Tonal
                internalChecked: picked
                isRound: true
                activeColour: Colours.palette.secondary
                activeOnColour: Colours.palette.onSecondary
                disabled: index === 0 ? Chrono.pomoActive : root.plainBusy
                onClicked: root.mode = index
            }
        }

        // Opens the stats page. Only in Focus, where the numbers come from. It slides
        // out from behind the Focus button on a spring (with a little spin), and the
        // row widens with it so Timer and Focus glide aside to make room.
        Item {
            id: statsSlot

            property real reveal: root.focusMode ? 1 : 0

            Layout.leftMargin: -parent.spacing * (1 - Math.min(1, reveal))
            implicitWidth: focusTools.implicitWidth * Math.max(0, reveal)
            implicitHeight: focusTools.implicitHeight
            visible: reveal > 0.001
            // Behind the Focus button, so it really comes out from under it.
            z: -1

            Behavior on reveal {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            // Stats and mute, sliding out together.
            Row {
                id: focusTools

                x: -(1 - statsSlot.reveal) * implicitWidth
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacing.extraSmall
                opacity: Math.max(0, Math.min(1, statsSlot.reveal * 2))
                scale: 0.6 + 0.4 * Math.max(0, Math.min(1.1, statsSlot.reveal))

                IconButton {
                    id: statsButton

                    type: IconButton.Tonal
                    isRound: true
                    icon: "insights"
                    padding: Tokens.padding.small
                    rotation: (1 - statsSlot.reveal) * -90
                    onClicked: root.statsRequested()
                }

                // Mutes the phase-change ding. A toggle, so it squares off while muted
                // and the icon fills, like the other M3 Expressive toggles.
                IconButton {
                    type: IconButton.Tonal
                    isRound: true
                    isToggle: true
                    checked: Chrono.pomoMuted
                    icon: Chrono.pomoMuted ? "volume_off" : "volume_up"
                    padding: Tokens.padding.small
                    rotation: (1 - statsSlot.reveal) * -90
                    onClicked: {
                        Chrono.pomoMuted = !Chrono.pomoMuted;
                        Chrono.save();
                    }
                }
            }
        }
    }

    Item {
        id: dial

        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Tokens.padding.small
        implicitWidth: Math.round(root.width * 0.62)
        implicitHeight: implicitWidth

        // Wall clock for the ring, ticked just often enough for its end to move about
        // half a pixel each time (the ring's length over the timer's duration), rather
        // than on every frame.
        property real frameNow: Date.now()
        // Briefly true after +1 min while running, so that jump still sweeps.
        property bool jumping

        Timer {
            running: Chrono.timerRunning && root.visible
            repeat: true
            triggeredOnStart: true
            interval: Math.max(16, Math.min(1000, Chrono.timerDuration / Math.max(1, Math.PI * dial.width * 2)))
            onTriggered: dial.frameNow = Date.now()
        }

        Connections {
            function onTimerEndChanged(): void {
                dial.frameNow = Date.now();
                if (Chrono.timerRunning) {
                    dial.jumping = true;
                    jumpReset.restart();
                }
            }

            target: Chrono
        }

        Timer {
            id: jumpReset

            interval: 400
            onTriggered: dial.jumping = false
        }

        // A breathing pulse while the timer is waiting to be dismissed.
        SequentialAnimation on scale {
            running: Chrono.timerFinished && root.visible
            loops: Animation.Infinite
            alwaysRunToEnd: true

            Anim {
                to: 1.05
                type: Anim.FastSpatial
            }
            Anim {
                to: 1
                type: Anim.SlowSpatial
            }
            PauseAnimation {
                duration: 500
            }
        }

        CircularProgress {
            id: ring

            anchors.fill: parent
            value: {
                if (Chrono.timerFinished)
                    return 1;
                if (Chrono.timerRunning)
                    return Math.max(0, Chrono.timerEnd - dial.frameNow) / Chrono.timerDuration;
                return Chrono.timerActive ? Chrono.timerLeft / Chrono.timerDuration : 1;
            }
            strokeWidth: Tokens.padding.small
            fgColour: Chrono.timerFinished ? Colours.palette.error : Chrono.timerPaused ? Colours.palette.outline : root.accent
            bgColour: Chrono.timerFinished ? Colours.palette.errorContainer : Colours.palette.secondaryContainer
            wavy: Chrono.timerRunning
            wavePaused: !root.visible || !root.settled

            // Sweeps back round on reset and when time is added, instead of snapping.
            // Off while counting, or it restarts every frame and lags behind.
            Behavior on clampedVal {
                enabled: !Chrono.timerRunning || dial.jumping

                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        // The face changes shape with the state: calm circle when set, a slowly
        // turning cookie while counting, a burst when it's done.
        // Spun through a plain wrapper so the shape itself isn't rebuilt every frame.
        Item {
            id: faceSpin

            anchors.centerIn: parent
            width: face.implicitSize
            height: face.implicitSize

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 40000
                loops: Animation.Infinite
                running: Chrono.timerRunning && root.visible
                paused: running && !root.settled
            }

            MaterialShape {
                id: face

                anchors.centerIn: parent
                // Fills the ring's inner edge with a small gap, and grows (up to that edge)
                // if the digits would otherwise poke past the shape's scallops.
                implicitSize: Math.min((ring.arcRadius - ring.thickness / 2) * 2, Math.max((ring.arcRadius - ring.thickness / 2 - Tokens.padding.small) * 2, faceText.implicitWidth + Tokens.padding.large * 2))
                shape: Chrono.timerFinished ? MaterialShape.SoftBurst : Chrono.timerRunning ? MaterialShape.Cookie9Sided : Chrono.timerPaused ? MaterialShape.Cookie4Sided : MaterialShape.Circle
                color: Chrono.timerFinished ? Colours.palette.errorContainer : Chrono.timerRunning ? root.accentContainer : Colours.tPalette.surfaceContainerHigh
                animationEasing: Tokens.anim.expressiveDefaultSpatial
                animationDuration: Tokens.anim.durations.expressiveDefaultSpatial

                Behavior on color {
                    CAnim {}
                }
            }
        }

        ColumnLayout {
            id: faceText

            anchors.centerIn: parent
            spacing: 0

            Digits {
                Layout.alignment: Qt.AlignHCenter
                animate: true
                text: Chrono.formatTimer(Chrono.timerFinished ? 0 : root.focusMode && !Chrono.pomoActive ? Chrono.pomoLength("focus") : Chrono.timerLeft)
                font: Tokens.font.clock.size(Chrono.timerLeft >= 3600000 ? 30 : 38).weight(Font.Bold).build()
                colour: Chrono.timerFinished ? Colours.palette.onErrorContainer : Chrono.timerRunning ? root.textOnAccent : Colours.palette.onSurface
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                animate: true
                text: {
                    if (Chrono.timerFinished)
                        return Tr.tr("Time's up");
                    if (Chrono.pomoActive) {
                        const phase = Chrono.pomoLabel(Chrono.pomoPhase);
                        if (Chrono.timerRunning)
                            return Tr.tr("%1 · %2").arg(phase).arg(Qt.formatDateTime(new Date(Chrono.timerEnd), Units.twelveHourClock ? "h:mm A" : "HH:mm"));
                        return Chrono.timerPaused ? Tr.tr("%1 · paused").arg(phase) : Tr.tr("Up next: %1").arg(phase);
                    }
                    if (root.focusMode)
                        return Tr.tr("Focus session");
                    if (Chrono.timerPaused)
                        return Tr.tr("Paused");
                    if (Chrono.timerRunning)
                        return Tr.tr("Ends at %1").arg(Qt.formatDateTime(new Date(Chrono.timerEnd), Units.twelveHourClock ? "h:mm A" : "HH:mm"));
                    // Explains the split scroll until you've used it once.
                    return Chrono.scrollHintSeen ? Tr.tr("Ready") : Tr.tr("Scroll minutes or seconds");
                }
                color: Chrono.timerFinished ? Colours.palette.onErrorContainer : Chrono.timerRunning ? root.textOnAccent : Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        WheelHandler {
            enabled: root.idle && !root.focusMode
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

            property real acc
            property bool lastLeft

            // Left half of the dial steps minutes, right half steps seconds by 5,
            // matching which side of the colon you're over.
            onWheel: event => {
                const left = event.x < dial.width / 2;
                if (left !== lastLeft) {
                    acc = 0;
                    lastLeft = left;
                }
                acc += event.angleDelta.y;
                if (Math.abs(acc) >= 120) {
                    const step = left ? 60000 : 5000;
                    Chrono.addTimerTime(acc > 0 ? step : -step);
                    Chrono.markHint("scroll");
                    acc = 0;
                }
            }
        }
    }

    // Presets as a connected group: the picked one squares off and fills.
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: !root.focusMode
        spacing: Tokens.spacing.extraSmall
        opacity: root.idle ? 1 : 0.38
        enabled: root.idle

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Repeater {
            model: root.presets

            TextButton {
                required property int modelData
                readonly property bool picked: Chrono.timerDuration === modelData * 60000

                text: modelData >= 60 ? Tr.tr("%1h").arg(modelData / 60) : Tr.tr("%1m").arg(modelData)
                type: TextButton.Tonal
                internalChecked: picked
                isRound: true
                activeColour: Colours.palette.primary
                activeOnColour: Colours.palette.onPrimary
                font: picked ? Tokens.font.label.builders.large.weight(Font.Bold).build() : Tokens.font.label.large
                horizontalPadding: Tokens.padding.medium
                verticalPadding: Tokens.padding.small
                onClicked: Chrono.setTimerDuration(modelData * 60000)
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: Tokens.padding.small
        visible: !root.focusMode
        spacing: Tokens.spacing.medium

        IconButton {
            type: IconButton.Tonal
            isRound: true
            icon: root.idle ? "remove" : "restart_alt"
            label.animate: true
            disabled: root.idle && Chrono.timerDuration <= 60000
            onClicked: root.idle ? Chrono.addTimerTime(-60000) : Chrono.resetTimer()
        }

        PlayButton {
            running: Chrono.timerRunning
            icon: Chrono.timerRunning ? "pause" : Chrono.timerFinished ? "replay" : "play_arrow"
            onClicked: Chrono.timerRunning ? Chrono.pauseTimer() : Chrono.startTimer()
        }

        IconButton {
            type: IconButton.Tonal
            isRound: true
            icon: Chrono.timerActive ? "more_time" : "add"
            label.animate: true
            onClicked: Chrono.addTimerTime(60000)
        }
    }

    // ---- Focus (Pomodoro) ----

    // Lengths, editable before a session starts. Scroll a chip to change it.
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: root.focusMode && !Chrono.pomoActive
        spacing: Tokens.spacing.extraSmall

        LengthChip {
            phase: "focus"
            minutes: Chrono.pomoFocusMin
            label: Tr.tr("Focus")
        }

        LengthChip {
            phase: "short"
            minutes: Chrono.pomoShortMin
            label: Tr.tr("Break")
        }

        LengthChip {
            phase: "long"
            minutes: Chrono.pomoLongMin
            label: Tr.tr("Long")
        }
    }

    // Rounds in the cycle: done ones fill, the one in progress is tinted.
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: root.focusMode && Chrono.pomoActive
        spacing: Tokens.spacing.extraSmall

        Repeater {
            model: Chrono.pomoRounds

            StyledRect {
                required property int index
                readonly property bool done: index < Chrono.pomoRound
                readonly property bool current: index === Chrono.pomoRound && Chrono.pomoPhase === "focus"

                implicitWidth: current ? Tokens.padding.large * 3 : Tokens.padding.large * 1.5
                implicitHeight: Tokens.padding.small
                radius: Tokens.rounding.full
                color: done ? Colours.palette.primary : current ? Colours.palette.primaryContainer : Colours.tPalette.surfaceContainerHighest

                Behavior on implicitWidth {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }
            }
        }
    }

    // A line of encouragement per phase, or a congratulations after a full cycle.
    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.large
        Layout.rightMargin: Tokens.padding.large
        visible: root.focusMode && Chrono.pomoActive && text.length > 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        animate: true
        text: Chrono.pomoLine
        color: Chrono.pomoBreak ? Colours.palette.tertiary : Colours.palette.onSurfaceVariant
        font: Tokens.font.body.medium
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: root.focusMode && !Chrono.pomoActive
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.tr("Do Not Disturb while focusing")
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
        }

        StyledSwitch {
            checked: Chrono.pomoDnd
            onClicked: {
                Chrono.pomoDnd = checked;
                Chrono.save();
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: root.focusMode && !Chrono.pomoActive
        spacing: Tokens.spacing.small

        StyledText {
            text: Tr.tr("Start the next phase automatically")
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
        }

        StyledSwitch {
            checked: Chrono.pomoAutoStart
            onClicked: {
                Chrono.pomoAutoStart = checked;
                Chrono.save();
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: Tokens.padding.small
        visible: root.focusMode
        spacing: Tokens.spacing.medium

        IconButton {
            type: IconButton.Tonal
            isRound: true
            icon: "stop"
            disabled: !Chrono.pomoActive
            onClicked: Chrono.stopPomodoro()
        }

        PlayButton {
            running: Chrono.timerRunning
            icon: Chrono.timerRunning ? "pause" : "play_arrow"
            onClicked: {
                if (!Chrono.pomoActive)
                    Chrono.startPomodoro();
                else if (Chrono.timerRunning)
                    Chrono.pauseTimer();
                else
                    Chrono.startTimer();
            }
        }

        IconButton {
            type: IconButton.Tonal
            isRound: true
            icon: "skip_next"
            disabled: !Chrono.pomoActive
            onClicked: Chrono.nextPomoPhase(false)
        }
    }

    component LengthChip: StyledRect {
        id: chip

        required property string phase
        required property int minutes
        required property string label

        implicitWidth: Math.max(chipCol.implicitWidth, Tokens.padding.large * 4) + Tokens.padding.medium * 2
        implicitHeight: chipCol.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.large
        color: Colours.palette.secondaryContainer

        ColumnLayout {
            id: chipCol

            anchors.centerIn: parent
            spacing: 0

            Digits {
                Layout.alignment: Qt.AlignHCenter
                animate: true
                text: Tr.tr("%1m").arg(chip.minutes)
                font: Tokens.font.title.builders.small.weight(Font.Bold).build()
                colour: Colours.palette.onSecondaryContainer
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: chip.label
                color: Colours.palette.onSecondaryContainer
                font: Tokens.font.label.small
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

            property real acc

            onWheel: event => {
                acc += event.angleDelta.y;
                if (Math.abs(acc) >= 120) {
                    Chrono.setPomoLength(chip.phase, chip.minutes + (acc > 0 ? 1 : -1));
                    acc = 0;
                }
            }
        }
    }
}
