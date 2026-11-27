pragma Singleton
// Palette + shared styling. Colors come from colors.json, which
// theme-switcher/apply-theme.sh regenerates on every theme switch; the file
// is watched, so the sidebar re-themes live without a reload.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Catppuccin Frappé fallback until colors.json is loaded.
    property bool dark: true
    property color base: "#303446"
    property color mantle: "#292c3c"
    property color crust: "#232634"
    property color text: "#c6d0f5"
    property color subtext: "#a5adce"
    property color surface0: "#414559"
    property color surface1: "#51576d"
    property color surface2: "#626880"
    property color overlay: "#737994"
    property color accent: "#8caaee"
    property color accent2: "#ca9ee6"
    property color green: "#a6d189"
    property color yellow: "#e5c890"
    property color red: "#e78284"

    readonly property string font: "Noto Sans"
    readonly property string iconFont: "NotoSans Nerd Font Propo"
    readonly property int fontSize: 13
    readonly property int sidebarFontSize: 15   // AI/translate/spell sidebar
    readonly property int radius: 14
    readonly property int smallRadius: 9

    // Nerd Font (Material Design) glyphs.
    readonly property var icon: ({
        ai: String.fromCodePoint(0xF09D1),
        translate: String.fromCodePoint(0xF05CA),
        spell: String.fromCodePoint(0xF04C6),
        send: String.fromCodePoint(0xF048A),
        stop: String.fromCodePoint(0xF04DB),
        copy: String.fromCodePoint(0xF018F),
        swap: String.fromCodePoint(0xF04E1),
        close: String.fromCodePoint(0xF0156),
        magic: String.fromCodePoint(0xF0068),
        check: String.fromCodePoint(0xF012C),
        clear: String.fromCodePoint(0xF00E2),
        chevron: String.fromCodePoint(0xF0140),
        replace: String.fromCodePoint(0xF0B5A)
    })

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function apply(colors) {
        for (const key in colors)
            if (key in root)
                root[key] = colors[key];
    }

    FileView {
        path: Quickshell.shellPath("colors.json")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.apply(JSON.parse(text()));
            } catch (e) {
                console.warn("Theme: could not parse colors.json:", e);
            }
        }
    }
}
