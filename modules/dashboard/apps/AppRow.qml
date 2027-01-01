pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.Scheme
import qs.components

// One app. The row itself is the bar: it fills up relative to the heaviest app.
ClipRect {
    id: root

    property var app
    required property int rank
    required property color accent
    required property string value
    required property real fill
    required property var details

    readonly property bool hovered: hover.hovered

    height: 52
    radius: hovered ? Tokens.rounding.extraLarge : Tokens.rounding.medium
    color: Colours.tPalette.surfaceContainer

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
                color: Qt.alpha(root.accent, root.hovered ? 0.42 : 0.3)
            }
        }

        Behavior on width {
            Anim {}
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.small
        anchors.rightMargin: Tokens.padding.large
        spacing: Tokens.spacing.medium

        Item {
            implicitWidth: 42
            implicitHeight: 42

            MaterialShape {
                anchors.centerIn: parent
                implicitSize: 42
                shape: root.hovered ? MaterialShape.SoftBurst : [MaterialShape.Cookie9Sided, MaterialShape.Cookie7Sided, MaterialShape.Cookie6Sided][root.rank] ?? MaterialShape.Circle
                color: Qt.alpha(root.accent, root.rank < 3 || root.hovered ? 0.28 : 0.12)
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
                Layout.preferredWidth: 82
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
    }

    Behavior on radius {
        Anim {
            type: Anim.FastSpatial
        }
    }
}
