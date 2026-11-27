// Application launcher. Replaces `rofi -show drun` (SUPER+SPACE →
// `qs ipc call launcher toggle`). Apps come from Quickshell's DesktopEntries
// (the same .desktop files rofi read); results are ranked by match quality,
// then by how often you launched them (launcher.json in the state dir).
//
// The card is translucent; the blur behind it comes from the
// `quickshell:launcher` layer rule in hypr/hyprland.lua.
//
// Keys: type to filter · ↑/↓ (or Ctrl+K/J, Tab) move · PgUp/PgDn jump
//       Enter launch · Esc close
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.sidebar

PanelWindow {
    id: panel

    // Background opacity of the card; lower = more of the (blurred) desktop shows through.
    readonly property real bgOpacity: 0.80
    readonly property string terminal: "kitty"
    readonly property int rowHeight: 58
    readonly property int visibleRows: 8

    readonly property var apps: DesktopEntries.applications.values.filter(e => !e.noDisplay).sort((a, b) => a.name.localeCompare(b.name))

    readonly property var results: {
        const words = search.text.toLowerCase().split(/\s+/).filter(w => w);
        const counts = history.counts;
        const ranked = [];
        for (const e of apps) {
            let s = 0;
            for (const w of words) {
                const m = matchScore(e, w);
                if (m < 0) {
                    s = -1;
                    break;
                }
                s += m;
            }
            if (s < 0)
                continue;
            // Frequency only breaks ties within a match tier, never overrides it.
            ranked.push({
                entry: e,
                score: s + Math.min(counts[e.id] ?? 0, 100)
            });
        }
        ranked.sort((a, b) => b.score - a.score || a.entry.name.localeCompare(b.entry.name));
        return ranked.map(r => r.entry);
    }

    function matchScore(e, q) {
        const name = e.name.toLowerCase();
        if (name === q)
            return 1000;
        if (name.startsWith(q))
            return 800;
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q)))
            return 600;
        const i = name.indexOf(q);
        if (i >= 0)
            return 400 - i;
        const extra = [e.genericName, e.comment, e.id, ...e.keywords, ...e.categories].join(" ").toLowerCase();
        if (extra.includes(q))
            return 200;
        // Loose subsequence match on the name ("ffx" → Firefox).
        let j = 0;
        for (const c of name)
            if (c === q[j] && ++j === q.length)
                return 100;
        return -1;
    }

    function open() {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        search.text = "";
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        visible = true;
        search.forceActiveFocus();
    }

    function close() {
        if (visible)
            closedAt = Date.now();
        visible = false;
    }

    function toggle() {
        if (visible)
            close();
        else if (Date.now() - closedAt > 300)
            open();
    }

    // Clicking the bar's launcher icon while open: the focus grab closes us on
    // the press, then waybar's on-click would reopen. Swallow that toggle.
    property double closedAt: 0

    function launch(e) {
        if (!e)
            return;
        history.counts = Object.assign({}, history.counts, {
            [e.id]: (history.counts[e.id] ?? 0) + 1
        });
        if (e.runInTerminal)
            Quickshell.execDetached({
                command: [terminal, "-e", ...e.command],
                workingDirectory: e.workingDirectory || Quickshell.env("HOME")
            });
        else
            e.execute();
        close();
    }

    function move(step) {
        if (list.count)
            list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + step));
    }

    visible: false
    // No anchors: the compositor centers the surface on the screen.
    implicitWidth: 680
    implicitHeight: 14 * 2 + 52 + 10 + rowHeight * visibleRows
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.namespace: "quickshell:launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab {
        windows: [panel]
        active: panel.visible
        onCleared: panel.close()
    }

    // Launch counts, keyed by desktop entry id.
    FileView {
        path: Quickshell.statePath("launcher.json")
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: history
            property var counts: ({})
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.radius * 2
        color: Theme.alpha(Theme.base, panel.bgOpacity)
        border.width: 1
        border.color: Theme.alpha(Theme.text, 0.12)

        // Subtle pop-in on open (Hyprland's layer animation handles the fade).
        scale: panel.visible ? 1 : 0.96
        Behavior on scale {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        scale: card.scale

        // Search bar
        Rectangle {
            id: searchBar
            Layout.fillWidth: true
            implicitHeight: 52
            radius: height / 2
            color: Theme.alpha(Theme.surface0, 0.7)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 10
                spacing: 12

                Text {
                    text: String.fromCodePoint(0xF0349) // magnify
                    font.family: Theme.iconFont
                    font.pixelSize: 21
                    color: Theme.accent
                }

                TextInput {
                    id: search
                    Layout.fillWidth: true
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 4
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.base
                    clip: true
                    onTextChanged: list.currentIndex = 0

                    Text {
                        visible: !search.text
                        text: "Search applications…"
                        font: search.font
                        color: Theme.overlay
                    }

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        switch (event.key) {
                        case Qt.Key_Up:
                            panel.move(-1);
                            break;
                        case Qt.Key_Down:
                        case Qt.Key_Tab:
                            panel.move(1);
                            break;
                        case Qt.Key_Backtab:
                            panel.move(-1);
                            break;
                        case Qt.Key_K:
                            if (!ctrl)
                                return;
                            panel.move(-1);
                            break;
                        case Qt.Key_J:
                            if (!ctrl)
                                return;
                            panel.move(1);
                            break;
                        case Qt.Key_PageUp:
                            panel.move(-panel.visibleRows);
                            break;
                        case Qt.Key_PageDown:
                            panel.move(panel.visibleRows);
                            break;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            panel.launch(panel.results[list.currentIndex]);
                            break;
                        case Qt.Key_Escape:
                            if (search.text)
                                search.text = "";
                            else
                                panel.close();
                            break;
                        default:
                            return;
                        }
                        event.accepted = true;
                    }
                }

                Text {
                    text: list.count
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    color: Theme.subtext
                }

                IconButton {
                    icon: Theme.icon.close
                    onClicked: search.text ? search.text = "" : panel.close()
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: panel.results
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 120
            highlightResizeDuration: 0

            highlight: Rectangle {
                radius: Theme.radius
                color: Theme.alpha(Theme.accent, 0.22)
                border.width: 1
                border.color: Theme.alpha(Theme.accent, 0.45)
            }

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool isCurrent: ListView.isCurrentItem

                width: list.width
                height: panel.rowHeight

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 14

                    Image {
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        sourceSize.width: 76
                        sourceSize.height: 76
                        source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                        asynchronous: true
                        smooth: true
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize + 2
                            font.weight: row.isCurrent ? Font.DemiBold : Font.Normal
                            color: Theme.text
                        }
                        Text {
                            Layout.fillWidth: true
                            readonly property string desc: row.modelData.comment || row.modelData.genericName
                            visible: desc !== ""
                            text: desc
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 1
                            color: Theme.subtext
                        }
                    }

                    Text {
                        visible: row.modelData.runInTerminal
                        text: String.fromCodePoint(0xF018D) // console
                        font.family: Theme.iconFont
                        font.pixelSize: 16
                        color: Theme.subtext
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Only follow the mouse when it actually moves, so keyboard
                    // navigation isn't hijacked by a cursor resting on the list.
                    onPositionChanged: list.currentIndex = row.index
                    onClicked: panel.launch(row.modelData)
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "No applications match"
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 1
                color: Theme.subtext
            }
        }
    }
}
