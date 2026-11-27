import QtQuick
import qs

Rectangle {
    id: root

    property string icon: ""
    property bool filled: false
    property int size: 32
    signal clicked

    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    opacity: enabled ? 1 : 0.4
    color: filled ? (mouse.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : mouse.containsMouse ? Theme.surface1 : "transparent"

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.iconFont
        font.pixelSize: Math.round(root.size * 0.55)
        color: root.filled ? Theme.base : Theme.text
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
