// Wallpaper / theme picker: a carousel along the bottom edge with search.
// Replaces the rofi picker. Wallpapers come from theme-switcher/list-wallpapers.sh,
// and picking one runs theme-switcher/apply-theme.sh, which derives the theme
// from the wallpaper's <Theme>/<Variant> folder.
//
// Keys: ←/→ browse · ↑/↓ jump to the previous/next theme · Enter apply · Esc close
// Typing filters by file name, theme or variant ("gruv light").
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.sidebar

PanelWindow {
    id: panel

    readonly property string home: Quickshell.env("HOME")
    readonly property string switcherDir: home + "/.config/theme-switcher"
    readonly property int thumbWidth: 280
    readonly property int thumbHeight: 158
    readonly property real focusScale: 1.25

    property var wallpapers: [] // [{ theme, variant, path, thumb, name }]
    property string currentPath: ""
    readonly property var filtered: {
        const words = search.text.toLowerCase().split(/\s+/).filter(w => w);
        return wallpapers.filter(w => words.every(q => `${w.name} ${w.theme} ${w.variant}`.toLowerCase().includes(q)));
    }

    function open() {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        search.text = "";
        currentTheme.reload();
        lister.running = true;
        visible = true;
        search.forceActiveFocus();
    }

    function close() {
        visible = false;
    }

    function toggle() {
        visible ? close() : open();
    }

    function apply(w) {
        if (!w)
            return;
        Quickshell.execDetached([switcherDir + "/apply-theme.sh", w.path]);
        close();
    }

    function selectPath(path) {
        const i = filtered.findIndex(w => w.path === path);
        carousel.currentIndex = Math.max(0, i);
        carousel.positionViewAtIndex(carousel.currentIndex, ListView.Center);
    }

    // Jump to the first wallpaper of the previous/next theme family.
    function jumpTheme(step) {
        const list = filtered;
        const cur = list[carousel.currentIndex];
        if (!cur)
            return;
        const themes = [...new Set(list.map(w => w.theme))];
        const next = themes[(themes.indexOf(cur.theme) + step + themes.length) % themes.length];
        carousel.currentIndex = list.findIndex(w => w.theme === next);
    }

    visible: false
    anchors {
        bottom: true
        left: true
        right: true
    }
    implicitHeight: 370
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.namespace: "quickshell:wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab {
        windows: [panel]
        active: panel.visible
        onCleared: panel.close()
    }

    FileView {
        id: currentTheme
        path: panel.switcherDir + "/current-theme"
        onLoaded: panel.currentPath = text().trim()
    }

    Process {
        id: lister
        command: [panel.switcherDir + "/list-wallpapers.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                panel.wallpapers = text.trim().split("\n").filter(l => l).map(l => {
                    const [theme, variant, path, thumb] = l.split("\t");
                    return {
                        theme,
                        variant,
                        path,
                        thumb,
                        name: path.split("/").pop().replace(/\.[^.]+$/, "")
                    };
                });
                panel.selectPath(panel.currentPath);
            }
        }
    }

    // Panel: rounded top corners, flush with the bottom edge.
    Rectangle {
        id: sheet
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: -Theme.radius * 2
        radius: Theme.radius * 2
        color: Theme.base
        border.width: 1
        border.color: Theme.surface1

        // Slide up on open.
        transform: Translate {
            id: slide
            y: 0
        }
        Connections {
            target: panel
            function onVisibleChanged() {
                if (panel.visible)
                    slideIn.restart();
            }
        }
        NumberAnimation {
            id: slideIn
            target: slide
            property: "y"
            from: 120
            to: 0
            duration: 260
            easing.type: Easing.OutCubic
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        anchors.bottomMargin: 20
        spacing: 16
        transform: Translate {
            y: slide.y
        }

        ListView {
            id: carousel
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            spacing: 30
            model: panel.filtered
            // Clip to the sheet; the margins leave room for the focused card's shadow.
            clip: true
            keyNavigationWraps: true
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - panel.thumbWidth) / 2
            preferredHighlightEnd: (width + panel.thumbWidth) / 2
            highlightMoveDuration: 240
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: card
                required property var modelData
                required property int index
                readonly property bool isCurrent: ListView.isCurrentItem
                readonly property bool isActive: modelData.path === panel.currentPath

                width: panel.thumbWidth
                height: carousel.height
                z: isCurrent ? 10 : 0

                Item {
                    id: frame
                    width: panel.thumbWidth
                    height: panel.thumbHeight
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (card.height - panel.thumbHeight * panel.focusScale) / 2 - 12
                    scale: card.isCurrent ? panel.focusScale : 1
                    transformOrigin: Item.Top
                    Behavior on scale {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }

                    RectangularShadow {
                        anchors.fill: parent
                        radius: Theme.radius
                        blur: 24
                        offset.y: 6
                        color: Theme.alpha("#000000", Theme.dark ? 0.6 : 0.35)
                        opacity: card.isCurrent ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: 200
                            }
                        }
                    }

                    Image {
                        id: thumb
                        anchors.fill: parent
                        source: "file://" + card.modelData.thumb
                        sourceSize.width: 768
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                    }

                    Rectangle {
                        id: mask
                        anchors.fill: parent
                        radius: Theme.radius
                        visible: false
                        layer.enabled: true
                    }

                    // Placeholder while the thumbnail decodes.
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: Theme.surface0
                        visible: thumb.status !== Image.Ready
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: thumb
                        maskEnabled: true
                        maskSource: mask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                        opacity: card.isCurrent ? 1 : 0.85
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: "transparent"
                        border.width: card.isCurrent ? 2 : 0
                        border.color: Theme.alpha(Theme.text, 0.25)
                    }

                    // Badge on the wallpaper that is applied right now.
                    Rectangle {
                        visible: card.isActive
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 8
                        width: 24
                        height: 24
                        radius: 12
                        color: Theme.accent
                        Text {
                            anchors.centerIn: parent
                            text: Theme.icon.check
                            font.family: Theme.iconFont
                            font.pixelSize: 15
                            color: Theme.base
                        }
                    }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: frame.y + panel.thumbHeight * frame.scale + 8
                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(implicitWidth, panel.thumbWidth)
                        elide: Text.ElideRight
                        text: card.modelData.name
                        font.family: Theme.font
                        font.pixelSize: card.isCurrent ? Theme.fontSize + 3 : Theme.fontSize
                        color: card.isCurrent ? Theme.text : Theme.subtext
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: card.isCurrent
                        text: `${card.modelData.theme} · ${card.modelData.variant}`
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                        color: Theme.subtext
                    }
                }

                MouseArea {
                    x: frame.x
                    y: frame.y
                    width: frame.width
                    height: frame.height * frame.scale
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.isCurrent ? panel.apply(card.modelData) : carousel.currentIndex = card.index
                }
            }

            // Mouse wheel / touchpad scroll browses one wallpaper at a time.
            WheelHandler {
                onWheel: event => {
                    const d = event.angleDelta.y || -event.angleDelta.x;
                    if (d < 0)
                        carousel.incrementCurrentIndex();
                    else if (d > 0)
                        carousel.decrementCurrentIndex();
                }
            }

            Text {
                anchors.centerIn: parent
                visible: carousel.count === 0
                text: lister.running ? "Loading wallpapers…" : "No wallpapers match"
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 1
                color: Theme.subtext
            }
        }

        // Search bar
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 48
            radius: height / 2
            color: Theme.surface0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 10
                spacing: 12

                Text {
                    text: String.fromCodePoint(0xF0349) // magnify
                    font.family: Theme.iconFont
                    font.pixelSize: 20
                    color: Theme.subtext
                }

                TextInput {
                    id: search
                    Layout.fillWidth: true
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 2
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.base
                    clip: true
                    onTextChanged: carousel.currentIndex = 0

                    Text {
                        visible: !search.text
                        text: "Search wallpapers or themes…"
                        font: search.font
                        color: Theme.overlay
                    }

                    Keys.onPressed: event => {
                        switch (event.key) {
                        case Qt.Key_Left:
                            carousel.decrementCurrentIndex();
                            break;
                        case Qt.Key_Right:
                            carousel.incrementCurrentIndex();
                            break;
                        case Qt.Key_Up:
                            panel.jumpTheme(-1);
                            break;
                        case Qt.Key_Down:
                            panel.jumpTheme(1);
                            break;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            panel.apply(panel.filtered[carousel.currentIndex]);
                            break;
                        case Qt.Key_Escape:
                            panel.close();
                            break;
                        default:
                            return;
                        }
                        event.accepted = true;
                    }
                }

                Text {
                    text: `${carousel.count ? carousel.currentIndex + 1 : 0} / ${carousel.count}`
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
    }
}
