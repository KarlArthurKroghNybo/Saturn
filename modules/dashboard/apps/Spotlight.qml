import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls

// The heaviest app, or the one being pointed at
ClipRect {
    id: root

    required property var app
    required property color accent
    required property string heading
    required property string value
    required property real share
    required property string shareText

    readonly property string appId: app?.id ?? ""

    color: Colours.tPalette.surfaceContainer
    radius: Tokens.rounding.extraLarge

    onAppIdChanged: pop.restart()

    Rectangle {
        anchors.fill: parent

        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.alpha(root.accent, 0.3)
            }

            GradientStop {
                position: 0.75
                color: Qt.alpha(root.accent, 0.04)
            }
        }
    }

    // Large faint shape drifting behind everything
    MaterialShape {
        x: parent.width - width * 0.62
        y: -height * 0.3
        implicitSize: 230
        shape: MaterialShape.Cookie12Sided
        color: Qt.alpha(root.accent, 0.1)

        RotationAnimation on rotation {
            running: root.visible
            from: 360
            to: 0
            duration: 60000
            loops: Animation.Infinite
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: 0

        StyledText {
            text: root.heading
            color: root.accent
            font: Tokens.font.title.builders.medium.weight(Font.DemiBold).build()
        }

        Item {
            id: badge

            Layout.fillWidth: true
            Layout.fillHeight: true

            MaterialShape {
                anchors.centerIn: parent
                implicitSize: 156
                shape: {
                    if (root.share >= 0.5)
                        return MaterialShape.SoftBurst;
                    if (root.share >= 0.25)
                        return MaterialShape.VerySunny;
                    if (root.share >= 0.1)
                        return MaterialShape.Cookie9Sided;
                    return MaterialShape.Cookie4Sided;
                }
                color: Qt.alpha(root.accent, 0.3)
                animationEasing: Tokens.anim.expressiveDefaultSpatial
                animationDuration: Tokens.anim.durations.expressiveDefaultSpatial

                RotationAnimation on rotation {
                    running: root.visible
                    from: 0
                    to: 360
                    duration: 24000
                    loops: Animation.Infinite
                }
            }

            AppIcon {
                id: icon

                anchors.centerIn: parent
                app: root.app
                accent: root.accent
                size: 76

                Anim {
                    id: pop

                    target: icon
                    property: "scale"
                    from: 0.6
                    to: 1
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: AppInfo.name(root.app)
            elide: Text.ElideRight
            font: Tokens.font.title.large
        }

        StyledText {
            text: root.value
            color: root.accent
            font: Tokens.font.headline.builders.large.weight(Font.Bold).build()
        }

        StyledProgressBar {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            implicitHeight: Tokens.padding.small
            value: root.share
            fgColour: root.accent
            bgColour: Qt.alpha(root.accent, 0.2)
            wavy: true
            wavePaused: !root.visible
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: root.shareText
                elide: Text.ElideRight
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }

            StyledText {
                // TRANSLATORS: %1 = number of processes belonging to one app
                text: root.app?.procs === 1 ? Tr.tr("1 process") : Tr.tr("%1 processes").arg(root.app?.procs ?? 0)
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
    }
}
