// Small pill button, used for model choices, suggestions and commands.
import QtQuick
import qs

Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property bool active: false
    property color tint: Theme.accent
    signal clicked

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 28
    radius: height / 2
    opacity: enabled ? 1 : 0.4
    color: active ? tint : mouse.containsMouse ? Theme.surface1 : Theme.surface0
    Behavior on color {
        ColorAnimation {
            duration: 120
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            font.family: Theme.iconFont
            font.pixelSize: 15
            color: root.active ? Theme.base : Theme.text
        }
        Text {
            visible: root.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: Theme.font
            font.pixelSize: Theme.sidebarFontSize - 1
            color: root.active ? Theme.base : Theme.text
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
