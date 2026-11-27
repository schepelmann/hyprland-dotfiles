// Left sidebar with three tabs: AI chat, translator, spell check.
// Opens on the focused monitor; Escape or clicking outside closes it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

PanelWindow {
    id: panel

    readonly property var tabs: [
        {
            label: "Intelligence",
            icon: Theme.icon.ai
        },
        {
            label: "Translator",
            icon: Theme.icon.translate
        },
        {
            label: "Spelling",
            icon: Theme.icon.spell
        }
    ]

    function open() {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        Backends.refresh();
        visible = true;
        focusTab.restart();
    }

    function close() {
        visible = false;
    }

    function toggle() {
        visible ? close() : open();
    }

    function openTab(name) {
        const i = ["ai", "translate", "spell"].indexOf(name);
        if (i >= 0)
            Settings.s.tab = i;
        open();
    }

    function selectTab(i) {
        Settings.s.tab = (i + tabs.length) % tabs.length;
        focusTab.restart();
    }

    visible: false
    anchors {
        top: true
        bottom: true
        left: true
    }
    implicitWidth: 460
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.namespace: "quickshell:sidebar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab {
        windows: [panel]
        active: panel.visible
        onCleared: panel.close()
    }

    // Give the input focus once the surface is mapped.
    Timer {
        id: focusTab
        interval: 50
        onTriggered: [aiTab, translateTab, spellTab][Settings.s.tab]?.focusInput()
    }

    Shortcut {
        sequence: "Escape"
        onActivated: panel.close()
    }
    Shortcut {
        sequences: ["Ctrl+Tab", "Ctrl+PgDown"]
        onActivated: panel.selectTab(Settings.s.tab + 1)
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]
        onActivated: panel.selectTab(Settings.s.tab - 1)
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 8
        radius: Theme.radius
        color: Theme.base
        border.width: 1
        border.color: Theme.surface1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 12

            // --- tab bar ---
            Item {
                Layout.fillWidth: true
                implicitHeight: 54

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    Repeater {
                        model: panel.tabs

                        Item {
                            id: tabItem
                            required property var modelData
                            required property int index
                            readonly property bool selected: Settings.s.tab === index

                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 2

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: tabItem.modelData.icon
                                    font.family: Theme.iconFont
                                    font.pixelSize: 20
                                    color: tabItem.selected ? Theme.accent : Theme.subtext
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: tabItem.modelData.label
                                    font.family: Theme.font
                                    font.pixelSize: Theme.sidebarFontSize
                                    font.weight: tabItem.selected ? Font.DemiBold : Font.Normal
                                    color: tabItem.selected ? Theme.text : Theme.subtext
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.selectTab(tabItem.index)
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Theme.surface0
                }

                Rectangle {
                    readonly property real slot: parent.width / panel.tabs.length
                    anchors.bottom: parent.bottom
                    width: slot * 0.5
                    x: slot * Settings.s.tab + slot * 0.25
                    height: 3
                    radius: 2
                    color: Theme.accent
                    Behavior on x {
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: Settings.s.tab

                AiTab {
                    id: aiTab
                }
                TranslateTab {
                    id: translateTab
                }
                SpellTab {
                    id: spellTab
                }
            }
        }
    }
}
