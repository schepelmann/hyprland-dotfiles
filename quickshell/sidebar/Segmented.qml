// Segmented toggle. options: [{ key, label, enabled?, hint? }]
import QtQuick
import qs

Rectangle {
    id: root

    property var options: []
    property string current: ""
    signal picked(string key)

    implicitWidth: row.implicitWidth + 6
    implicitHeight: 30
    radius: height / 2
    color: Theme.surface0

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: root.options

            Rectangle {
                id: seg
                required property var modelData
                readonly property bool selected: modelData.key === root.current
                readonly property bool usable: modelData.enabled ?? true

                implicitWidth: label.implicitWidth + 22
                implicitHeight: 24
                radius: height / 2
                color: selected ? Theme.accent : segMouse.containsMouse && usable ? Theme.surface1 : "transparent"
                Behavior on color {
                    ColorAnimation {
                        duration: 120
                    }
                }

                Text {
                    id: label
                    anchors.centerIn: parent
                    text: seg.modelData.label
                    font.family: Theme.font
                    font.pixelSize: Theme.sidebarFontSize - 1
                    font.weight: seg.selected ? Font.DemiBold : Font.Normal
                    color: seg.selected ? Theme.base : Theme.text
                    opacity: seg.usable ? 1 : 0.4
                }

                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: seg.usable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (seg.usable)
                        root.picked(seg.modelData.key)
                }
            }
        }
    }
}
