pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Plugins
import Caelestia.Scheme
import Caelestia.State
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.bar.popouts as BarPopouts

StyledRect {
    id: root

    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts

    readonly property var quickToggles: {
        const seenIds = new Set();

        return Config.utilities.quickToggles.values.filter(item => {
            if (!item.enabled || seenIds.has(item.id))
                return false;

            // TODO: hide wallpaper playing toggle if wallpaper is live

            if (item.id === "vpn")
                return GlobalConfig.utilities.vpn.selectedProvider.length > 0;

            seenIds.add(item.id);
            return true;
        });
    }

    implicitHeight: layout.implicitHeight + Tokens.padding.extraLargeIncreased

    radius: Tokens.rounding.large
    color: Colours.tPalette.surfaceContainer

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small

        StyledText {
            Layout.bottomMargin: Tokens.spacing.medium - parent.spacing
            text: Tr.tr("Quick toggles")
            font: Tokens.font.body.medium
        }

        Repeater {
            model: {
                const arr = root.quickToggles;
                const n = arr.length;
                if (n < 3)
                    return [arr];

                const k = Math.ceil(n / 6);
                const baseSize = Math.floor(n / k);
                const remainder = n % k;

                const subsets = [];
                let start = 0;

                for (let i = 0; i < k; i++) {
                    const size = baseSize + (i < remainder ? 1 : 0);
                    subsets.push(arr.slice(start, start + size));
                    start += size;
                }

                return subsets;
            }

            QuickToggleRow {}
        }
    }

    LoggingCategory {
        id: logCat

        name: "caelestia.utilities.toggles"
        defaultLogLevel: LoggingCategory.Info
    }

    component QuickToggleRow: ButtonRow {
        id: toggleRow

        required property var modelData

        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        Repeater {
            id: repeater

            model: toggleRow.modelData

            delegate: DelegateChooser {
                role: "id"

                DelegateChoice {
                    roleValue: "wifi"
                    delegate: Toggle {
                        icon: "wifi"
                        checked: Nmcli.wifiEnabled
                        onClicked: Nmcli.toggleWifi()
                    }
                }
                DelegateChoice {
                    roleValue: "bluetooth"
                    delegate: Toggle {
                        icon: "bluetooth"
                        checked: Bluetooth.defaultAdapter?.enabled ?? false
                        onClicked: {
                            const adapter = Bluetooth.defaultAdapter;
                            if (adapter)
                                adapter.enabled = !adapter.enabled;
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "mic"
                    delegate: Toggle {
                        icon: "mic"
                        checked: !Audio.sourceMuted
                        onClicked: {
                            const audio = Audio.source?.audio;
                            if (audio)
                                audio.muted = !audio.muted;
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "settings"
                    delegate: Toggle {
                        icon: "settings"
                        inactiveOnColour: Colours.palette.onSurfaceVariant
                        isToggle: false
                        onClicked: {
                            root.screenState.utilities = false;
                            WindowFactory.create();
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "gameMode"
                    delegate: Toggle {
                        icon: "gamepad"
                        checked: RuntimeState.gameMode
                        onClicked: RuntimeState.gameMode = !RuntimeState.gameMode
                    }
                }
                DelegateChoice {
                    roleValue: "wallpaperPlaying"
                    delegate: Toggle {
                        icon: "smart_display"
                        checked: PersistentState.wallpaperPlaying
                        onClicked: PersistentState.wallpaperPlaying = !PersistentState.wallpaperPlaying
                    }
                }
                DelegateChoice {
                    roleValue: "wallpaperOnBattery"
                    delegate: Toggle {
                        icon: "animated_images"
                        checked: LiveWallpaper.allowOnBattery
                        onClicked: LiveWallpaper.allowOnBattery = !LiveWallpaper.allowOnBattery
                    }
                }
                DelegateChoice {
                    roleValue: "dnd"
                    delegate: Toggle {
                        icon: "notifications_off"
                        checked: PersistentState.doNotDisturb
                        onClicked: PersistentState.doNotDisturb = !PersistentState.doNotDisturb
                    }
                }
                DelegateChoice {
                    roleValue: "vpn"
                    delegate: Toggle {
                        icon: "vpn_key"
                        checked: VPN.connected && VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        enabled: !VPN.connecting && !VPN.disconnecting
                        isToggle: VPN.status.state !== "needs-auth" && VPN.status.state !== "error"
                        inactiveOnColour: Colours.palette.onSurfaceVariant
                        onClicked: VPN.toggle()
                    }
                }
                DelegateChoice {
                    delegate: EntryPointLoader {
                        id: entryLoader

                        required property var modelData

                        // qmllint disable missing-property
                        readonly property bool fillWidth: item?.fillWidth ?? true
                        readonly property bool shapeMorph: item?.shapeMorph ?? true
                        readonly property real shapeMorphExpansion: item?.shapeMorphExpansion ?? 0
                        // qmllint enable missing-property

                        entryPoint: {
                            const id = modelData.id;
                            const entry = Plugins.entryPoints(EntryPointType.QuickToggle).find(e => e.properties.name === id);
                            if (!entry)
                                console.warn(logCat, "No plugin entry point found for", id);
                            return entry;
                        }
                    }
                }
            }
        }
    }

    component Toggle: IconButton {
        inactiveColour: Colours.layer(Colours.palette.surfaceContainerHighest, 2)
        fillWidth: true
        isToggle: true
        isRound: true
        shapeMorph: true
    }
}
