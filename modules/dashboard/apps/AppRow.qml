pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls

// One app. The row itself is the bar: it fills up relative to the heaviest app.
// Clicking it opens actions underneath.
ClipRect {
    id: root

    property var app
    required property int rank
    required property color accent
    required property string value
    required property real fill
    required property var details
    property bool expanded
    property bool canFocus
    property bool canClose
    property string place // Where its windows are, shown next to the actions
    property bool closeArmed // Close needs a second click

    readonly property bool hovered: hover.hovered
    readonly property real rowHeight: 52

    signal toggleRequested
    signal focusRequested
    signal closeRequested

    height: rowHeight + (expanded ? actions.implicitHeight + Tokens.padding.medium : 0)
    radius: hovered || expanded ? Tokens.rounding.extraLarge : Tokens.rounding.medium
    color: expanded ? Colours.tPalette.surfaceContainerHigh : Colours.tPalette.surfaceContainer

    onExpandedChanged: closeArmed = false

    HoverHandler {
        id: hover
    }

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * Math.max(0, Math.min(1, root.fill))
        radius: root.radius

        gradient: Gradient {
            orientation: Gradient.Horizontal

            GradientStop {
                position: 0
                color: Qt.alpha(root.accent, 0.06)
            }

            GradientStop {
                position: 1
                color: Qt.alpha(root.accent, root.expanded ? 0.5 : root.hovered ? 0.42 : 0.3)
            }
        }

        Behavior on width {
            Anim {}
        }
    }

    StateLayer {
        anchors.fill: undefined
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.rowHeight
        color: root.accent
        radius: root.radius
        onClicked: root.toggleRequested()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.rowHeight
        anchors.leftMargin: Tokens.padding.small
        anchors.rightMargin: Tokens.padding.large
        spacing: Tokens.spacing.medium

        Item {
            implicitWidth: 42
            implicitHeight: 42

            MaterialShape {
                anchors.centerIn: parent
                implicitSize: 42
                shape: root.hovered || root.expanded ? MaterialShape.SoftBurst : [MaterialShape.Cookie9Sided, MaterialShape.Cookie7Sided, MaterialShape.Cookie6Sided][root.rank] ?? MaterialShape.Circle
                color: Qt.alpha(root.accent, root.rank < 3 || root.hovered || root.expanded ? 0.28 : 0.12)

                RotationAnimation on rotation {
                    running: root.expanded
                    from: 0
                    to: 360
                    duration: 12000
                    loops: Animation.Infinite
                }
                animationEasing: Tokens.anim.expressiveFastSpatial
                animationDuration: Tokens.anim.durations.expressiveFastSpatial
            }

            AppIcon {
                anchors.centerIn: parent
                app: root.app
                accent: root.accent
                size: 24
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: AppInfo.name(root.app)
            elide: Text.ElideRight
            font: Tokens.font.body.builders.medium.weight(root.rank < 3 ? Font.DemiBold : Font.Normal).build()
        }

        Repeater {
            model: root.details.length

            RowLayout {
                id: detail

                required property int index

                Layout.fillWidth: false
                Layout.preferredWidth: 74
                spacing: Tokens.spacing.extraSmall
                opacity: 0.8

                MaterialIcon {
                    text: root.details[detail.index]?.icon ?? ""
                    color: Colours.palette.onSurfaceVariant
                    fontStyle: Tokens.font.icon.small
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: root.details[detail.index]?.text ?? ""
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.small
                }
            }
        }

        StyledText {
            Layout.preferredWidth: 72
            horizontalAlignment: Text.AlignRight
            text: root.value
            color: root.accent
            font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
        }

        MaterialIcon {
            Layout.leftMargin: -Tokens.spacing.small
            text: "expand_more"
            color: root.accent
            fontStyle: Tokens.font.icon.medium
            rotation: root.expanded ? 180 : 0
            opacity: root.hovered || root.expanded ? 1 : 0

            Behavior on rotation {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    RowLayout {
        id: actions

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.rowHeight + 6 // Centred between the hover highlight and the bottom edge
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.small
        opacity: root.expanded ? 1 : 0
        scale: root.expanded ? 1 : 0.9
        transformOrigin: Item.Top
        visible: opacity > 0

        MaterialIcon {
            text: root.canFocus ? "select_window" : "visibility_off"
            color: root.accent
            fill: 1
            fontStyle: Tokens.font.icon.small
        }

        StyledText {
            Layout.fillWidth: true
            text: root.place
            elide: Text.ElideRight
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
        }

        IconTextButton {
            isRound: true
            disabled: !root.canFocus
            activeColour: root.accent
            inactiveColour: root.accent
            inactiveOnColour: Colours.palette.surface
            horizontalPadding: Tokens.padding.large
            verticalPadding: Tokens.padding.small
            icon: "jump_to_element"
            text: Tr.tr("Go to")
            onClicked: root.focusRequested()
        }

        IconTextButton {
            isRound: true
            disabled: !root.canClose
            inactiveColour: root.closeArmed ? Colours.palette.error : Colours.palette.errorContainer
            inactiveOnColour: root.closeArmed ? Colours.palette.onError : Colours.palette.onErrorContainer
            horizontalPadding: Tokens.padding.large
            verticalPadding: Tokens.padding.small
            icon: root.closeArmed ? "warning" : "close"
            text: root.closeArmed ? Tr.tr("Sure?") : Tr.tr("Close")
            onClicked: {
                if (root.closeArmed) {
                    root.closeArmed = false;
                    root.closeRequested();
                } else {
                    root.closeArmed = true;
                    disarm.restart();
                }
            }

            Behavior on inactiveColour {
                CAnim {}
            }
        }

        Timer {
            id: disarm

            interval: 3000
            onTriggered: root.closeArmed = false
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

    Behavior on color {
        CAnim {}
    }

    Behavior on height {
        Anim {}
    }

    Behavior on radius {
        Anim {
            type: Anim.FastSpatial
        }
    }
}
