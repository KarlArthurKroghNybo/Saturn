pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Plugins

// Saturn: loads plugin entry points of type "custom" (e.g. AI Workspaces)
Scope {
    Variants {
        model: Plugins.entryPoints(EntryPointType.Custom)

        EntryPointLoader {
            required property pluginEntryPoint modelData

            entryPoint: modelData
        }
    }
}
