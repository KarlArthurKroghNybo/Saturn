import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import qs.components

Item {
    id: root

    required property var app
    required property color accent
    property real size: 28

    readonly property DesktopEntry entry: AppInfo.entry(app)

    implicitWidth: size
    implicitHeight: size

    IconImage {
        anchors.fill: parent
        visible: root.entry !== null
        asynchronous: true
        source: root.entry ? Quickshell.iconPath(root.entry.icon, "application-x-executable") : ""
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: root.entry === null
        text: AppInfo.special[root.app?.id]?.[1] ?? "terminal"
        color: root.accent
        fill: 1
        fontStyle: Tokens.font.icon.builders.medium.scale(root.size / 28).build()
    }
}
