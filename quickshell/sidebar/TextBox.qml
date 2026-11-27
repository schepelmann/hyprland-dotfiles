// Themed, scrollable multi-line text field.
// Enter emits submitted(); Shift+Enter inserts a newline.
import QtQuick
import QtQuick.Controls
import qs

Rectangle {
    id: root

    property alias text: area.text
    property alias area: area
    property alias placeholder: area.placeholderText
    property alias readOnly: area.readOnly
    property bool submitOnEnter: true
    signal submitted

    function focusInput() {
        area.forceActiveFocus();
    }

    color: Theme.surface0
    radius: Theme.smallRadius
    border.width: area.activeFocus && !readOnly ? 1 : 0
    border.color: Theme.alpha(Theme.accent, 0.6)

    ScrollView {
        anchors.fill: parent
        anchors.margins: 4
        contentWidth: availableWidth

        TextArea {
            id: area
            wrapMode: TextArea.Wrap
            background: null
            color: Theme.text
            placeholderTextColor: Theme.overlay
            selectionColor: Theme.accent
            selectedTextColor: Theme.base
            selectByMouse: true
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize
            Keys.onPressed: event => {
                if (root.submitOnEnter && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                    root.submitted();
                    event.accepted = true;
                }
            }
        }
    }
}
