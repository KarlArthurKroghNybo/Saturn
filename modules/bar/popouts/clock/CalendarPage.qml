pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    // cellSize is the row height. Columns stretch to fill the card, so the grid
    // uses the popout's width without getting any taller.
    required property real cellSize
    // False while the popout opens or switches pages; looping animations hold still
    // then so they don't fight the transition for frames.
    property bool settled: true
    readonly property real gap: 2
    readonly property real cellWidth: Math.floor((card.width - card.pad * 2 - gap * 6) / 7)
    readonly property real stepX: cellWidth + gap
    readonly property real stepY: cellSize + gap

    property date shown: {
        const now = new Date();
        return new Date(now.getFullYear(), now.getMonth(), 1);
    }
    readonly property int month: shown.getMonth()
    readonly property int year: shown.getFullYear()

    // Re-evaluates every second but only changes at midnight, so the grid doesn't redraw.
    readonly property string todayKey: Time.format("yyyy-MM-dd")
    readonly property bool onCurrentMonth: todayKey.startsWith(Qt.formatDate(shown, "yyyy-MM"))

    readonly property int firstDay: Qt.locale().firstDayOfWeek
    readonly property int offset: (new Date(year, month, 1).getDay() - firstDay + 7) % 7
    // Only as many weeks as the month touches, so no spare row of next month.
    readonly property int rows: Math.ceil((offset + new Date(year, month + 1, 0).getDate()) / 7)
    // A plain JS array rather than list<date>: reading one element of a list<date>
    // converts the whole list, and every cell used to do that several times.
    readonly property var days: {
        const out = [];
        for (let i = 0; i < 42; i++)
            out.push(new Date(year, month, 1 - root.offset + i));
        return out;
    }

    property real slide

    onYearChanged: Holidays.ensureYear(year)
    Component.onCompleted: Holidays.ensureYear(year)

    // The day picked for a new countdown while the add field is open.
    property date composeDate: new Date()

    function beginAdd(d: date): void {
        composeDate = d;
        nameInput.text = "";
        Countdowns.adding = true;
        // Give the compositor a moment to hand the popout keyboard focus first.
        focusDelay.restart();
    }

    function commitAdd(): void {
        Countdowns.add(nameInput.text, Qt.formatDate(composeDate, "yyyy-MM-dd"));
        cancelAdd();
    }

    function cancelAdd(): void {
        Countdowns.adding = false;
        nameInput.text = "";
    }

    function gridIndexOf(key: string): int {
        return cells.findIndex(c => c.key === key);
    }

    Component.onDestruction: Countdowns.adding = false

    Timer {
        id: focusDelay

        interval: 60
        onTriggered: nameInput.forceActiveFocus()
    }

    // "Coming up": your next three countdowns plus one holiday (the hovered one, or else
    // the next), in date order.
    readonly property var upcomingRows: {
        const rows = Countdowns.upcoming.slice(0, 3).map(c => ({
                    kind: "countdown",
                    id: c.id,
                    name: c.name,
                    key: c.date,
                    created: c.created
                }));
        const h = footerHoliday;
        if (h) {
            const key = Qt.formatDate(h.date, "yyyy-MM-dd");
            if (!rows.some(x => x.key === key))
                rows.push({
                    kind: "holiday",
                    name: h.name,
                    key: key,
                    hovered: h.hovered
                });
        }
        return rows.sort((a, b) => a.key.localeCompare(b.key));
    }

    // The holiday under the pointer if there is one, otherwise the next one coming up.
    readonly property var footerHoliday: {
        const hov = hovered >= 0 ? Holidays.nameFor(days[hovered]) : "";
        if (hov)
            return {
                date: days[hovered],
                name: hov,
                hovered: true
            };
        void Holidays.byDate; // reading it makes this re-run once holidays have loaded
        void todayKey;
        return Holidays.next();
    }

    // Grid index of today, or -1 when it isn't on screen.
    // Everything the grid shows, worked out in one pass whenever the month, the day,
    // holidays or countdowns change. Each cell is then just a lookup.
    readonly property var cells: {
        const out = [];
        const hol = Holidays.byDate;
        const cd = Countdowns.byDate;
        for (let i = 0; i < rows * 7; i++) {
            const d = days[i];
            const key = Qt.formatDate(d, "yyyy-MM-dd");
            const dow = d.getDay();
            out.push({
                day: d,
                num: d.getDate(),
                key: key,
                inMonth: d.getMonth() === month,
                today: key === todayKey,
                weekend: dow === 0 || dow === 6,
                holiday: hol[key] !== undefined,
                counted: cd[key] !== undefined,
                addable: key >= todayKey
            });
        }
        return out;
    }

    readonly property int todayIndex: cells.findIndex(c => c.today)

    // Grid cell under a point in the grid's coordinates, or -1.
    function cellAt(p: point): int {
        const col = Math.floor(p.x / stepX);
        const row = Math.floor(p.y / stepY);
        if (col < 0 || col > 6 || row < 0 || row >= rows)
            return -1;
        return row * 7 + col;
    }
    // Grid index of the day under the pointer, or -1.
    property int hovered: -1

    function isoWeek(d: date): int {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        t.setDate(t.getDate() + 3 - (t.getDay() + 6) % 7);
        const jan4 = new Date(t.getFullYear(), 0, 4);
        return 1 + Math.round(((t - jan4) / 86400000 - 3 + (jan4.getDay() + 6) % 7) / 7);
    }

    function go(delta: int): void {
        shown = new Date(year, month + delta, 1);
        slideIn.from = Tokens.padding.extraLarge * 1.5 * Math.sign(delta);
        slideIn.restart();
    }

    function goToday(): void {
        const now = new Date();
        const delta = (now.getFullYear() - year) * 12 + now.getMonth() - month;
        if (delta !== 0)
            go(delta);
    }

    spacing: Tokens.spacing.small

    ParallelAnimation {
        id: slideIn

        property alias from: slideAnim.from

        Anim {
            id: slideAnim

            target: root
            property: "slide"
            to: 0
            type: Anim.DefaultSpatial
        }
        Anim {
            target: grid
            property: "opacity"
            from: 0
            to: 1
            type: Anim.DefaultEffects
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        IconButton {
            isRound: true
            icon: "chevron_left"
            type: IconButton.Text
            font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
            padding: Tokens.padding.small
            onClicked: root.go(-1)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: title.implicitHeight + Tokens.padding.extraSmall * 2

            StateLayer {
                color: Colours.palette.primary
                radius: pressed ? Tokens.rounding.small : height / 2
                disabled: root.onCurrentMonth
                onClicked: root.goToday()

                Behavior on radius {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            StyledText {
                id: title

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.slide * 0.5
                animate: true
                text: `${Qt.locale().standaloneMonthName(root.month)} ${root.year}`
                color: Colours.palette.primary
                font: Tokens.font.title.builders.small.capitalisation(Font.Capitalize).weight(Font.DemiBold).build()
            }
        }

        // Back-to-today button that only takes up room when you've wandered off.
        Item {
            Layout.fillHeight: true
            implicitWidth: root.onCurrentMonth ? 0 : todayButton.implicitWidth
            clip: implicitWidth < todayButton.implicitWidth

            Behavior on implicitWidth {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            IconButton {
                id: todayButton

                anchors.verticalCenter: parent.verticalCenter
                isRound: true
                icon: "today"
                type: IconButton.Tonal
                font: Tokens.font.icon.small
                padding: Tokens.padding.small
                scale: root.onCurrentMonth ? 0.4 : 1
                opacity: root.onCurrentMonth ? 0 : 1
                onClicked: root.goToday()

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.FastEffects
                    }
                }
            }
        }

        IconButton {
            isRound: true
            icon: "chevron_right"
            type: IconButton.Text
            font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
            padding: Tokens.padding.small
            onClicked: root.go(1)
        }
    }

    StyledRect {
        id: card

        readonly property real pad: Tokens.padding.small

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + pad * 2
        radius: Tokens.rounding.large
        color: Colours.tPalette.surfaceContainer

        Column {
            id: body

            anchors.centerIn: parent
            spacing: root.gap

            Row {
                spacing: root.gap

                Repeater {
                    model: 7

                    StyledText {
                        required property int index
                        readonly property int day: (root.firstDay + index) % 7

                        width: root.cellWidth
                        height: root.cellSize * 0.7
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.locale().dayName(day, Locale.NarrowFormat)
                        color: day === 0 || day === 6 ? Colours.palette.tertiary : Colours.palette.onSurface
                        font: Tokens.font.body.builders.small.weight(Font.Bold).build()
                    }
                }
            }

            Item {
                id: grid

                implicitWidth: root.stepX * 7 - root.gap
                implicitHeight: root.stepY * root.rows - root.gap

                // One hover and one tap handler for the whole grid, working out the cell
                // from the pointer, instead of a pair in every cell.
                HoverHandler {
                    id: gridHover

                    cursorShape: root.hovered >= 0 && root.cells[root.hovered]?.addable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPointChanged: {
                        if (hovered)
                            root.hovered = root.cellAt(point.position);
                    }
                    onHoveredChanged: {
                        if (!hovered)
                            root.hovered = -1;
                    }
                }

                TapHandler {
                    onTapped: eventPoint => {
                        const i = root.cellAt(eventPoint.position);
                        if (i >= 0 && root.cells[i]?.addable)
                            root.beginAdd(root.cells[i].day);
                    }
                }

                // One hover blob that glides between days instead of each cell flashing.
                StyledRect {
                    id: hoverBlob

                    readonly property int target: Math.max(0, root.hovered)

                    x: root.stepX * (target % 7) + root.slide
                    y: root.stepY * Math.floor(target / 7)
                    width: root.cellWidth
                    height: root.cellSize
                    radius: Tokens.rounding.full
                    color: Colours.palette.secondaryContainer
                    opacity: root.hovered >= 0 ? 1 : 0
                    scale: root.hovered >= 0 ? 1 : 0.5

                    Behavior on x {
                        enabled: hoverBlob.opacity > 0

                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    Behavior on y {
                        enabled: hoverBlob.opacity > 0

                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    Behavior on opacity {
                        Anim {
                            type: Anim.FastEffects
                        }
                    }

                    Behavior on scale {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }

                // One today marker for the whole grid rather than a hidden shape in every
                // cell. It follows its row's slide so it stays under the number.
                // The rotation goes on a plain wrapper Item rather than the MaterialShape
                // itself: spinning the shape directly made the GUI thread rebuild it every
                // frame. Turning a parent is just a transform, so no layer is needed.
                Item {
                    id: todayShape

                    readonly property int index: Math.max(0, root.todayIndex)
                    readonly property int row: Math.floor(index / 7)

                    x: root.stepX * (index % 7) + (root.cellWidth - root.cellSize) / 2 + root.slide * (1 + row * 0.18)
                    y: root.stepY * row
                    width: root.cellSize
                    height: root.cellSize
                    scale: root.todayIndex >= 0 ? 1 : 0
                    visible: scale > 0

                    Behavior on scale {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }

                    // GUI-thread animation (not RotationAnimator) so it shares a clock with
                    // the page transitions, and paused rather than stopped so it never jumps.
                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 24000
                        loops: Animation.Infinite
                        running: todayShape.visible && root.visible
                        paused: running && !root.settled
                    }

                    MaterialShape {
                        anchors.centerIn: parent
                        implicitSize: root.cellSize
                        shape: root.hovered === root.todayIndex ? MaterialShape.SoftBurst : MaterialShape.Sunny
                        color: Colours.palette.primary
                        animationEasing: Tokens.anim.expressiveFastSpatial
                        animationDuration: Tokens.anim.durations.expressiveFastSpatial
                    }
                }

                Column {
                    spacing: root.gap

                    Repeater {
                        model: root.rows

                        Row {
                            id: week

                            required property int index

                            spacing: root.gap
                            // Lower rows travel a little further, so a month change fans in.
                            transform: Translate {
                                x: root.slide * (1 + week.index * 0.18)
                            }

                            Repeater {
                                model: 7

                                Item {
                                    id: cell

                                    required property int index
                                    readonly property int gridIndex: week.index * 7 + index
                                    readonly property var c: root.cells[gridIndex] ?? ({})
                                    readonly property bool inMonth: c.inMonth ?? false
                                    readonly property bool today: c.today ?? false
                                    readonly property bool weekend: c.weekend ?? false
                                    readonly property bool holiday: c.holiday ?? false
                                    readonly property bool counted: c.counted ?? false

                                    width: root.cellWidth
                                    height: root.cellSize

                                    StyledText {
                                        anchors.centerIn: parent
                                        text: cell.c.num ?? ""
                                        color: cell.today ? Colours.palette.onPrimary : root.hovered === cell.gridIndex ? Colours.palette.onSecondaryContainer : cell.weekend || cell.holiday ? Colours.palette.tertiary : Colours.palette.onSurfaceVariant
                                        opacity: cell.inMonth || cell.today ? 1 : 0.38
                                        font: cell.today || cell.holiday ? Tokens.font.body.builders.medium.weight(Font.Bold).build() : Tokens.font.body.medium
                                    }

                                    // Markers under the number: primary for your countdowns,
                                    // tertiary for holidays.
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: Tokens.padding.extraSmall
                                        spacing: 2
                                        opacity: cell.inMonth || cell.today ? 1 : 0.38

                                        StyledRect {
                                            implicitWidth: 4
                                            implicitHeight: 4
                                            radius: Tokens.rounding.full
                                            visible: cell.counted
                                            color: cell.today ? Colours.palette.onPrimary : Colours.palette.primary
                                        }

                                        StyledRect {
                                            implicitWidth: 4
                                            implicitHeight: 4
                                            radius: Tokens.rounding.full
                                            visible: cell.holiday
                                            color: cell.today ? Colours.palette.onPrimary : Colours.palette.tertiary
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }


    // Coming up: the add field when it's open, then countdowns and the next holiday.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        // The add field. Springs open under the grid when you click a day.
        Item {
            id: composer

            property real reveal: Countdowns.adding ? 1 : 0

            Layout.fillWidth: true
            implicitHeight: composerCard.implicitHeight * Math.max(0, reveal)
            visible: reveal > 0
            clip: true

            Behavior on reveal {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            StyledRect {
                id: composerCard

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitHeight: composerRow.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.large
                color: Colours.palette.primaryContainer
                scale: 0.94 + 0.06 * Math.min(1, composer.reveal)

                RowLayout {
                    id: composerRow

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.small
                    spacing: Tokens.spacing.small

                    DateBadge {
                        dateKey: Qt.formatDate(root.composeDate, "yyyy-MM-dd")
                        fill: Colours.palette.primary
                        ink: Colours.palette.onPrimary
                        showDays: false
                    }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: nameInput.implicitHeight

                        TextInput {
                            id: nameInput

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: Colours.palette.onPrimaryContainer
                            selectionColor: Colours.palette.primary
                            selectedTextColor: Colours.palette.onPrimary
                            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                            maximumLength: 40
                            clip: true
                            onAccepted: root.commitAdd()
                            Keys.onEscapePressed: event => {
                                root.cancelAdd();
                                event.accepted = true;
                            }
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !nameInput.text
                            text: qsTr("What's on %1?").arg(Qt.formatDate(root.composeDate, "ddd d MMM"))
                            color: Qt.alpha(Colours.palette.onPrimaryContainer, 0.6)
                            font: Tokens.font.body.medium
                        }
                    }

                    IconButton {
                        type: IconButton.Text
                        isRound: true
                        icon: "close"
                        padding: Tokens.padding.extraSmall
                        onClicked: root.cancelAdd()
                    }

                    IconButton {
                        type: IconButton.Filled
                        isRound: true
                        icon: "check"
                        padding: Tokens.padding.extraSmall
                        disabled: !nameInput.text.trim()
                        onClicked: root.commitAdd()
                    }
                }
            }
        }

        Repeater {
            model: root.upcomingRows

            UpcomingRow {}
        }

        // Nudge for first-timers: there's no other hint that days are clickable.
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Tokens.padding.extraSmall
            visible: !Chrono.dayHintSeen && Countdowns.upcoming.length === 0 && !Countdowns.adding
            text: qsTr("Tip: click a day to start a countdown")
            color: Colours.palette.outline
            font: Tokens.font.label.medium
        }
    }

    // One "coming up" entry: a date badge with the days left, the name and date, and
    // for your own countdowns a thin bar showing how far along you are since adding it.
    component UpcomingRow: StyledRect {
        id: row

        required property var modelData
        readonly property bool mine: modelData.kind === "countdown"
        readonly property int idx: root.gridIndexOf(modelData.key)

        Layout.fillWidth: true
        implicitHeight: rowContent.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.large
        color: rowHover.hovered || (idx >= 0 && root.hovered === idx) ? Colours.tPalette.surfaceContainerHighest : mine ? Colours.tPalette.surfaceContainerHigh : "transparent"

        // Hovering the row lights up its day in the grid, and the other way round.
        HoverHandler {
            id: rowHover

            onHoveredChanged: {
                if (hovered && row.idx >= 0)
                    root.hovered = row.idx;
                else if (!hovered && root.hovered === row.idx)
                    root.hovered = -1;
            }
        }

        RowLayout {
            id: rowContent

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.small
            spacing: Tokens.spacing.medium

            DateBadge {
                dateKey: row.modelData.key
                fill: row.mine ? Colours.palette.primaryContainer : Colours.palette.tertiaryContainer
                ink: row.mine ? Colours.palette.onPrimaryContainer : Colours.palette.onTertiaryContainer
                showDays: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.modelData.name
                    color: Colours.palette.onSurface
                    font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                }

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                        const d = new Date(row.modelData.key + "T00:00:00");
                        const when = Qt.formatDate(d, "dddd d MMMM");
                        return row.mine ? when : qsTr("%1 · Public holiday").arg(when);
                    }
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.small
                }

                // Progress since it was added, as a short pill.
                StyledRect {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.padding.extraSmall
                    visible: row.mine
                    implicitHeight: 3
                    radius: Tokens.rounding.full
                    color: Qt.alpha(Colours.palette.primary, 0.18)

                    StyledRect {
                        width: parent.width * (row.mine ? Countdowns.progress({
                            date: row.modelData.key,
                            created: row.modelData.created
                        }) : 0)
                        height: parent.height
                        radius: Tokens.rounding.full
                        color: Colours.palette.primary
                    }
                }
            }

            IconButton {
                visible: row.mine
                opacity: rowHover.hovered ? 1 : 0
                type: IconButton.Text
                isRound: true
                icon: "close"
                padding: Tokens.padding.extraSmall
                onClicked: Countdowns.remove(row.modelData.id)

                Behavior on opacity {
                    Anim {
                        type: Anim.FastEffects
                    }
                }
            }
        }
    }

    // Squircle with the days left ("17 days", "Tomorrow", a party icon on the day),
    // or just the date when showDays is off.
    component DateBadge: StyledRect {
        id: badge

        required property string dateKey
        required property color fill
        required property color ink
        required property bool showDays
        readonly property int daysLeft: Countdowns.daysUntil(dateKey)
        readonly property date day: new Date(dateKey + "T00:00:00")

        implicitWidth: Tokens.padding.large * 3.5
        implicitHeight: implicitWidth
        radius: Tokens.rounding.large
        color: fill

        ColumnLayout {
            anchors.centerIn: parent
            spacing: -2
            visible: !(badge.showDays && badge.daysLeft === 0)

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: !badge.showDays ? badge.day.getDate() : badge.daysLeft >= 1000 ? Math.round(badge.daysLeft / 365) : badge.daysLeft
                color: badge.ink
                font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: !badge.showDays ? Qt.formatDate(badge.day, "MMM") : badge.daysLeft >= 1000 ? qsTr("years") : badge.daysLeft === 1 ? qsTr("day") : qsTr("days")
                color: badge.ink
                font: Tokens.font.label.small
            }
        }

        MaterialIcon {
            anchors.centerIn: parent
            visible: badge.showDays && badge.daysLeft === 0
            text: "celebration"
            color: badge.ink
            fill: 1
            fontStyle: Tokens.font.icon.medium
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        // Touchpads send lots of small deltas, so wait for a full notch's worth.
        property real acc
        onWheel: event => {
            acc += event.angleDelta.y;
            if (Math.abs(acc) >= 120) {
                root.go(acc > 0 ? -1 : 1);
                acc = 0;
            }
        }
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: root.goToday()
    }
}
