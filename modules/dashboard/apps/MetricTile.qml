import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components

// Total usage with a live graph. Doubles as the button that sorts the list.
ClipRect {
    id: root

    required property string icon
    required property string label
    required property color accent
    required property real value
    required property CircularBuffer history
    required property bool current

    signal clicked

    Layout.fillWidth: true
    Layout.preferredWidth: current ? 125 : 110
    implicitHeight: 96

    radius: current ? Tokens.rounding.extraLarge : Tokens.rounding.large
    color: current ? Qt.alpha(accent, 0.2) : Colours.tPalette.surfaceContainer

    Accessible.role: Accessible.RadioButton
    Accessible.name: label
    Accessible.checked: current

    SparklineItem {
        id: graph

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: parent.height * 0.55
        opacity: root.current ? 1 : 0.45

        line1: root.history
        line1Color: root.accent
        line1FillAlpha: 0.3
        lineWidth: 2
        maxValue: Math.max(0.25, root.history.maximum * 1.15)
        historyLength: Math.max(2, Math.min(30, root.history.count - 1)) // Fill the tile while history builds up

        Connections {
            function onValuesChanged(): void {
                slide.restart();
            }

            target: root.history
        }

        NumberAnimation {
            id: slide

            target: graph
            property: "slideProgress"
            from: 0
            to: 1
            duration: 2000
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.small

        MaterialIcon {
            text: root.icon
            color: root.accent
            fill: root.current ? 1 : 0
            fontStyle: Tokens.font.icon.medium
        }

        StyledText {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: root.current ? Colours.palette.onSurface : Colours.palette.onSurfaceVariant
        }

        StyledText {
            text: isNaN(root.value) ? "–" : `${Math.round(root.value * 100)}%`
            font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
            color: root.accent
        }
    }

    StateLayer {
        anchors.fill: parent
        color: root.accent
        radius: root.radius
        onClicked: root.clicked()
    }

    Behavior on Layout.preferredWidth {
        Anim {}
    }

    Behavior on radius {
        Anim {}
    }

    Behavior on color {
        CAnim {}
    }
}
