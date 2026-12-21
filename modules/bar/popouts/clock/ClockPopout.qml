pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    // 0 calendar, 1 timer, 2 stopwatch, 3 world clocks. Opens on whatever is running.
    property int page: Chrono.timerActive || Chrono.timerFinished || Chrono.pomoActive ? 1 : Chrono.swRunning ? 2 : 0
    // Which way the last tab change went, so the indicator and pages move the right way.
    property int direction: 1
    // Tokens only works inside an Item (it needs to know the screen), and Translate isn't
    // an Item, so the value is read here and passed down.
    readonly property real slideDistance: Tokens.padding.extraLarge * 2

    // A fixed width keeps the layouts from fighting over it. The calendar cells are
    // sized to fit inside it, capped so they don't get silly on big fonts.
    readonly property real popoutWidth: 380
    // Calendar row height. The columns stretch to the popout's width on their own.
    readonly property real cellSize: Math.ceil(cellMetrics.height) + Tokens.padding.small * 2 + Tokens.padding.extraSmall
    readonly property list<var> tabs: [
        {
            icon: "calendar_month",
            label: Tr.tr("Calendar")
        },
        {
            icon: "hourglass_top",
            label: Tr.tr("Timer")
        },
        {
            icon: "timer",
            label: Tr.tr("Stopwatch")
        },
        {
            icon: "public",
            label: Tr.tr("World")
        }
    ]

    // The Focus stats page, opened from the Timer tab. It slides over the timer page.
    property bool statsOpen: false

    // Looping animations (today marker, timer face and wave) pause while the popout
    // opens and for a moment after every page switch, so the only thing animating
    // during a transition is the transition itself.
    property bool settled: false

    Timer {
        id: settleTimer

        running: true
        interval: 550
        onTriggered: root.settled = true
    }

    function unsettle(): void {
        settled = false;
        settleTimer.restart();
    }

    onPageChanged: {
        Chrono.popoutPage = page;
        statsOpen = false;
        unsettle();
    }
    onStatsOpenChanged: unsettle()

    // Only the page you open on is built straight away. The others are built in the
    // background (a bit per frame) once the open animation has settled, so opening
    // pays for one page and switching later is still instant.
    property bool warm: false

    Timer {
        running: true
        interval: 400
        onTriggered: root.warm = true
    }

    function select(index: int): void {
        if (index === page)
            return;
        direction = index > page ? 1 : -1;
        page = index;
    }

    // Break the binding so switching tabs sticks while the popout is open. A shortcut
    // can ask for a particular page.
    Component.onCompleted: {
        if (Chrono.requestedPage >= 0) {
            page = Chrono.requestedPage;
            Chrono.requestedPage = -1;
        } else {
            page = page;
        }
        Chrono.popoutPage = page;
    }
    Component.onDestruction: Chrono.popoutPage = -1

    // A shortcut pressed while the popout is already open just switches page.
    Connections {
        function onOpenRequested(page: int): void {
            if (Chrono.requestedPage < 0)
                return;
            root.select(Chrono.requestedPage);
            Chrono.requestedPage = -1;
        }

        target: Chrono
    }

    implicitWidth: popoutWidth
    implicitHeight: layout.implicitHeight

    TextMetrics {
        id: cellMetrics

        font: Tokens.font.body.builders.medium.weight(Font.Bold).build()
        text: "00"
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.large

        // Header: a date badge that turns one full circle a minute, ticking forward every
        // second like a second hand.
        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.extraSmall
            Layout.rightMargin: Tokens.padding.small
            Layout.topMargin: Tokens.padding.extraSmall
            spacing: Tokens.spacing.medium

            Item {
                id: badge

                readonly property real size: dayNum.implicitHeight + Tokens.padding.large * 2
                property real spin

                // Spins in from 12 o'clock on open, then ticks once a second.
                Component.onCompleted: spin = Time.seconds * 6
                implicitWidth: size
                implicitHeight: size

                Connections {
                    // Keep counting up past 360 so the wrap from :59 to :00 doesn't spin backwards.
                    function onSecondsChanged(): void {
                        badge.spin += 6;
                    }

                    target: Time
                }

                // Spin a plain wrapper, not the shape, so the shape isn't rebuilt per frame.
                Item {
                    anchors.fill: parent
                    rotation: badge.spin
                    scale: badgeArea.pressed ? 0.9 : 1

                    Behavior on rotation {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    Behavior on scale {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    MaterialShape {
                        anchors.centerIn: parent
                        implicitSize: badge.size
                        shape: badgeArea.pressed ? MaterialShape.Sunny : badgeArea.containsMouse ? MaterialShape.SoftBurst : MaterialShape.Cookie12Sided
                        color: Colours.palette.primaryContainer
                        animationEasing: Tokens.anim.expressiveDefaultSpatial
                        animationDuration: Tokens.anim.durations.expressiveDefaultSpatial
                    }
                }

                Row {
                    anchors.centerIn: parent
                    // Optical centring: the suffix sits high, so nudge the pair left a touch.
                    anchors.horizontalCenterOffset: suffix.text ? -1 : 0

                    StyledText {
                        id: dayNum

                        animate: true
                        text: Time.format("d")
                        color: Colours.palette.onPrimaryContainer
                        font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                    }

                    StyledText {
                        id: suffix

                        // 1st, 2nd, 3rd, 4th... 11th-13th are the exceptions. English only,
                        // other locales just show the number.
                        readonly property int day: Time.date.getDate()

                        anchors.top: dayNum.top
                        anchors.topMargin: Tokens.padding.extraSmall / 2
                        text: {
                            if (!Qt.locale().name.startsWith("en"))
                                return "";
                            if (day % 100 >= 11 && day % 100 <= 13)
                                return "th";
                            return ["th", "st", "nd", "rd"][day % 10] ?? "th";
                        }
                        color: Colours.palette.onPrimaryContainer
                        font: Tokens.font.label.builders.medium.weight(Font.Bold).build()
                    }
                }

                MouseArea {
                    id: badgeArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.select(0);
                        calendar.goToday();
                    }
                }
            }

            ColumnLayout {
                id: dateCol

                Layout.fillWidth: true
                // Never squeezed: the chip gives way instead.
                Layout.minimumWidth: implicitWidth
                spacing: 0

                // The time, matching the world clocks, with seconds in a small chip that
                // slides out when you double-click it.
                Item {
                    id: headClock

                    property real secs: Chrono.headerSeconds ? 1 : 0
                    readonly property real sf: Math.max(0, Math.min(1, secs))

                    implicitWidth: clockRow.implicitWidth
                    implicitHeight: clockRow.implicitHeight

                    Behavior on secs {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }

                    TapHandler {
                        onDoubleTapped: {
                            Chrono.headerSeconds = !Chrono.headerSeconds;
                            Chrono.save();
                        }
                    }

                    HoverHandler {
                        id: clockHover
                    }

                    // A faint hover highlight (8% of the text colour), the only hint that the
                    // time can be double-clicked. It bleeds past the digits so it doesn't
                    // change the layout.
                    StyledRect {
                        anchors.fill: parent
                        anchors.leftMargin: -Tokens.padding.small
                        anchors.rightMargin: -Tokens.padding.small
                        radius: Tokens.rounding.full
                        color: Qt.alpha(Colours.palette.tertiary, clockHover.hovered ? 0.08 : 0)
                    }

                    Row {
                        id: clockRow

                        spacing: Tokens.spacing.extraSmall / 2

                        // Same look as the world clocks: one bold run of rolling digits,
                        // in tertiary like the bar clock it opens from.
                        Digits {
                            id: hoursDigits

                            animate: true
                            text: Time.format(Units.twelveHourClock ? "h:mm" : "HH:mm")
                            font: Tokens.font.clock.size(34).weight(Font.Bold).build()
                            colour: Colours.palette.tertiary
                        }

                        // Seconds chip: opens sideways on a spring.
                        Item {
                            anchors.verticalCenter: hoursDigits.verticalCenter
                            implicitWidth: (secChip.implicitWidth + Tokens.spacing.small) * headClock.secs
                            implicitHeight: secChip.implicitHeight
                            visible: headClock.secs > 0.01
                            clip: true

                            StyledRect {
                                id: secChip

                                x: Tokens.spacing.small
                                implicitWidth: secDigits.implicitWidth + Tokens.padding.small * 2
                                implicitHeight: secDigits.implicitHeight + Tokens.padding.extraSmall
                                radius: Tokens.rounding.full
                                color: Colours.palette.tertiaryContainer
                                opacity: headClock.sf
                                scale: 0.6 + 0.4 * headClock.sf

                                Digits {
                                    id: secDigits

                                    anchors.centerIn: parent
                                    animate: Chrono.headerSeconds
                                    text: Time.format("ss")
                                    font: Tokens.font.clock.size(16).weight(Font.Bold).build()
                                    colour: Colours.palette.onTertiaryContainer
                                }
                            }
                        }

                        StyledText {
                            anchors.baseline: hoursDigits.baseline
                            leftPadding: Tokens.spacing.extraSmall
                            visible: Units.twelveHourClock
                            text: Time.amPmStr.toLowerCase()
                            color: Colours.palette.onSurfaceVariant
                            font: Tokens.font.label.builders.large.weight(Font.Bold).build()
                        }
                    }
                }

                StyledText {
                    text: Time.format("dddd")
                    color: Colours.palette.primary
                    // Emphasized title: same size, heavier.
                    font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
                }

                StyledText {
                    text: Time.format("MMMM yyyy")
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.medium
                }
            }

            // Week number, or tap it for your next countdown. The faces roll past each
            // other like the digits do, the chip stretches to fit, and it remembers which
            // one you left it on. With no countdowns it just gives a little shrug.
            // A long countdown name wraps onto a second line (the chip grows to fit),
            // and when the header is tight the week shortens to "W50".
            //
            // It's a toggle, so it changes shape with its state: fully round on the week,
            // squarer on the countdown, squarer still while pressed. The days left sit in
            // a nested badge whose corners follow the chip's (inner = outer - inset).
            StyledRect {
                id: chip

                readonly property var next: Countdowns.upcoming[0] ?? null
                readonly property bool showCountdown: Chrono.chipCountdown && next !== null
                readonly property int daysLeft: next ? Countdowns.daysUntil(next.date) : 0
                readonly property bool today: showCountdown && daysLeft === 0
                readonly property real inset: Tokens.padding.extraSmall
                readonly property int week: calendar.isoWeek(Time.date)
                readonly property real weekWidth: weekMetrics.advanceWidth + Tokens.padding.medium * 2
                readonly property real compactWeekWidth: shortWeekMetrics.advanceWidth + Tokens.padding.medium * 2
                readonly property bool compactWeek: width < weekWidth - 0.5
                readonly property real lineHeight: weekLabel.implicitHeight + Tokens.padding.small * 2
                // Everything on the countdown face except the name.
                readonly property real cdFixed: Tokens.padding.medium + Tokens.spacing.small + cdBadge.implicitWidth + inset
                // The chip asks for its natural width but may shrink (the date column
                // can't), so a long countdown name is cut to whatever width it gets
                // instead of pushing the popout wider.
                readonly property real naturalWidth: weekWidth + (cdFixed + nameMetrics.advanceWidth - weekWidth) * f
                readonly property real maxText: Math.max(0, width - cdFixed)
                property real face: showCountdown ? 1 : 0
                readonly property real f: Math.max(0, Math.min(1, face))

                Layout.fillWidth: true
                Layout.preferredWidth: naturalWidth
                Layout.maximumWidth: naturalWidth
                Layout.minimumWidth: compactWeekWidth
                implicitWidth: naturalWidth
                // One line for the week; one or two for a countdown, growing with the face.
                implicitHeight: lineHeight + (Math.max(lineHeight, cdName.implicitHeight + Tokens.padding.small * 2) - lineHeight) * f
                radius: chipArea.pressed ? Tokens.rounding.small : showCountdown ? Tokens.rounding.medium : height / 2
                color: showCountdown ? Colours.palette.primaryContainer : Colours.palette.tertiaryContainer
                clip: true

                Behavior on face {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }

                Behavior on radius {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                SequentialAnimation {
                    id: shrug

                    Anim {
                        target: chip
                        property: "scale"
                        to: 0.9
                        type: Anim.FastSpatial
                    }
                    Anim {
                        target: chip
                        property: "scale"
                        to: 1
                        type: Anim.DefaultSpatial
                    }
                }

                StateLayer {
                    id: chipArea

                    radius: chip.radius
                    color: chip.showCountdown ? Colours.palette.onPrimaryContainer : Colours.palette.onTertiaryContainer
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!chip.next) {
                            shrug.restart();
                            return;
                        }
                        Chrono.chipCountdown = !Chrono.chipCountdown;
                        Chrono.save();
                    }
                }

                TextMetrics {
                    id: weekMetrics

                    font: weekLabel.font
                    text: Tr.tr("Week %1").arg(chip.week)
                }

                TextMetrics {
                    id: shortWeekMetrics

                    font: weekLabel.font
                    text: Tr.tr("W%1").arg(chip.week)
                }

                StyledText {
                    id: weekLabel

                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (parent.height - height) / 2 - chip.face * parent.height
                    opacity: 1 - chip.f
                    text: chip.compactWeek ? shortWeekMetrics.text : weekMetrics.text
                    color: Colours.palette.onTertiaryContainer
                    font: Tokens.font.label.builders.large.weight(Font.Bold).build()
                }

                Item {
                    id: countdownFace

                    width: parent.width
                    height: parent.height
                    y: (1 - chip.face) * parent.height
                    opacity: chip.f

                    StyledText {
                        id: cdName

                        x: Tokens.padding.medium
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(nameMetrics.advanceWidth + 1, chip.maxText)
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: chip.next?.name ?? ""
                        color: Colours.palette.onPrimaryContainer
                        font: Tokens.font.label.large

                        TextMetrics {
                            id: nameMetrics

                            font: Tokens.font.label.large
                            text: chip.next?.name ?? ""
                        }
                    }

                    // Days left: the number that matters, in its own filled badge.
                    // Tertiary on the day itself.
                    StyledRect {
                        id: cdBadge

                        // Sits in the top-right corner at one line's height, so it stays a
                        // compact badge when the name wraps.
                        anchors.right: parent.right
                        anchors.rightMargin: chip.inset
                        anchors.top: parent.top
                        anchors.topMargin: chip.inset
                        implicitWidth: Math.max(implicitHeight, cdDays.implicitWidth + Tokens.padding.small * 2)
                        implicitHeight: chip.lineHeight - chip.inset * 2
                        radius: Math.max(0, chip.radius - chip.inset)
                        color: chip.today ? Colours.palette.tertiary : Colours.palette.primary

                        StyledText {
                            id: cdDays

                            anchors.centerIn: parent
                            text: !chip.next ? "" : chip.daysLeft === 0 ? Tr.tr("Today") : chip.daysLeft === 1 ? Tr.tr("1 day") : Tr.tr("%1d").arg(chip.daysLeft)
                            color: chip.today ? Colours.palette.onTertiary : Colours.palette.onPrimary
                            font: Tokens.font.label.builders.large.weight(Font.Bold).build()
                        }
                    }
                }
            }
        }

        // Icon-only tabs; the picked one opens up to show its name. The indicator chases
        // the picked tab's final edges (not the animating ones), leading edge first.
        StyledRect {
            id: tabBar

            readonly property real pad: Tokens.padding.extraSmall
            readonly property real gap: Tokens.spacing.extraSmall

            function edge(trailing: bool): real {
                void tabRepeater.count;
                let x = pad;
                for (let i = 0; i < root.page; i++)
                    x += (tabRepeater.itemAt(i)?.compactWidth ?? 0) + gap;
                return trailing ? x + (tabRepeater.itemAt(root.page)?.expandedWidth ?? 0) : x;
            }

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: tabRow.implicitWidth + pad * 2
            implicitHeight: tabRow.implicitHeight + pad * 2
            radius: Tokens.rounding.full
            color: Colours.tPalette.surfaceContainerHigh

            StyledRect {
                id: indicator

                property real leadingEdge: tabBar.edge(false)
                property real trailingEdge: tabBar.edge(true)

                x: leadingEdge
                y: tabBar.pad
                width: trailingEdge - leadingEdge
                height: tabRow.height
                radius: Tokens.rounding.full
                color: Colours.palette.secondaryContainer

                Behavior on leadingEdge {
                    Anim {
                        type: root.direction > 0 ? Anim.DefaultSpatial : Anim.FastSpatial
                    }
                }

                Behavior on trailingEdge {
                    Anim {
                        type: root.direction > 0 ? Anim.FastSpatial : Anim.DefaultSpatial
                    }
                }
            }

            RowLayout {
                id: tabRow

                anchors.fill: parent
                anchors.margins: tabBar.pad
                spacing: tabBar.gap

                Repeater {
                    id: tabRepeater

                    model: root.tabs

                    Item {
                        id: tab

                        required property var modelData
                        required property int index
                        readonly property bool selected: root.page === index
                        // A dot on a tab you're not looking at when something is running in it.
                        readonly property bool busy: (index === 1 && (Chrono.timerRunning || Chrono.timerFinished || Chrono.pomoActive)) || (index === 2 && Chrono.swRunning)

                        readonly property real hPad: Tokens.padding.large
                        // Read here and passed down: Tokens only works inside an Item, and
                        // Translate isn't one.
                        readonly property real nudge: Tokens.padding.medium
                        readonly property real compactWidth: tabIcon.implicitWidth + hPad * 2
                        readonly property real expandedWidth: compactWidth + Tokens.spacing.small + labelMetrics.advanceWidth
                        // 0 icon only, 1 icon and name. Springy, so it can overshoot a touch.
                        property real reveal: selected ? 1 : 0

                        implicitWidth: compactWidth + (expandedWidth - compactWidth) * Math.max(0, reveal)
                        implicitHeight: tabIcon.implicitHeight + Tokens.padding.medium * 2
                        clip: true

                        Behavior on reveal {
                            Anim {
                                type: Anim.DefaultSpatial
                            }
                        }

                        onSelectedChanged: {
                            if (selected)
                                iconPop.restart();
                        }

                        TextMetrics {
                            id: labelMetrics

                            font: label.font
                            text: tab.modelData.label
                        }

                        StateLayer {
                            radius: Tokens.rounding.full
                            color: tab.selected ? Colours.palette.onSecondaryContainer : Colours.palette.onSurface
                            onClicked: root.select(tab.index)
                        }

                        MaterialIcon {
                            id: tabIcon

                            x: tab.hPad
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.icon
                            fill: tab.selected ? 1 : 0
                            color: tab.selected ? Colours.palette.onSecondaryContainer : Colours.palette.onSurfaceVariant
                            fontStyle: Tokens.font.icon.small

                            Behavior on fill {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            Anim {
                                id: iconPop

                                target: tabIcon
                                property: "scale"
                                from: 0.6
                                to: 1
                                type: Anim.FastSpatial
                            }

                            StyledRect {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.rightMargin: -2
                                implicitWidth: 6
                                implicitHeight: 6
                                radius: Tokens.rounding.full
                                color: Chrono.timerFinished && tab.index === 1 ? Colours.palette.error : Colours.palette.primary
                                scale: tab.busy && !tab.selected ? 1 : 0
                                opacity: scale > 0 ? 1 : 0

                                Behavior on scale {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }
                            }
                        }

                        StyledText {
                            id: label

                            x: tabIcon.x + tabIcon.implicitWidth + Tokens.spacing.small
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.label
                            color: Colours.palette.onSecondaryContainer
                            font: Tokens.font.label.builders.large.weight(Font.Bold).build()
                            opacity: Math.max(0, Math.min(1, tab.reveal * 1.5 - 0.5))
                            // Slides in from under the icon as the tab opens.
                            transform: Translate {
                                x: -tab.nudge * (1 - Math.max(0, Math.min(1, tab.reveal)))
                            }
                        }
                    }
                }
            }
        }

        // Pages slide in from the side of the tab you picked while the old one slides
        // out the other way. The popout wrapper already springs its height.
        Item {
            id: pages

            readonly property list<Item> items: [calendar, timer, stopwatch, world]

            Layout.fillWidth: true
            implicitHeight: root.statsOpen ? stats.implicitHeight : items[root.page].implicitHeight

            CalendarPage {
                id: calendar

                anchors.left: parent.left
                anchors.right: parent.right
                cellSize: root.cellSize
                settled: root.settled
                opacity: root.page === 0 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 0
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: timer

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 1 || root.warm
                // Finish at once if you switch here before the background build is done.
                asynchronous: root.page !== 1
                opacity: root.page === 1 && !root.statsOpen ? 1 : 0
                visible: opacity > 0
                transform: [
                    PageSlide {
                        index: 1
                    },
                    // Steps aside to the left while the stats page is open.
                    Translate {
                        x: root.statsOpen ? -root.slideDistance : 0

                        Behavior on x {
                            Anim {
                                type: Anim.DefaultSpatial
                            }
                        }
                    }
                ]

                sourceComponent: TimerPage {
                    settled: root.settled
                    onStatsRequested: root.statsOpen = true
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: stats

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.statsOpen || root.warm
                asynchronous: !root.statsOpen
                opacity: root.statsOpen ? 1 : 0
                visible: opacity > 0
                transform: Translate {
                    x: root.statsOpen ? 0 : root.slideDistance

                    Behavior on x {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }
                }

                sourceComponent: StatsPage {
                    active: root.statsOpen
                    onBack: root.statsOpen = false
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: stopwatch

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 2 || root.warm
                asynchronous: root.page !== 2
                opacity: root.page === 2 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 2
                }

                sourceComponent: StopwatchPage {}

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: world

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 3 || root.warm
                asynchronous: root.page !== 3
                opacity: root.page === 3 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 3
                }

                sourceComponent: WorldPage {}

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }

    component PageSlide: Translate {
        required property int index

        x: Math.sign(index - root.page) * root.slideDistance

        Behavior on x {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }
}
