import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls

// The big play/pause button. Round while stopped; while running it stretches into a
// wider squircle, so you can tell the state from its shape alone.
IconButton {
    id: root

    property bool running

    type: IconButton.Filled
    font: Tokens.font.icon.large
    padding: Tokens.padding.large
    isRound: !running
    defaultRadius: Tokens.rounding.large
    implicitWidth: implicitHeight * (running ? 1.4 : 1)
    label.animate: true

    Behavior on implicitWidth {
        Anim {
            type: Anim.FastSpatial
        }
    }
}
