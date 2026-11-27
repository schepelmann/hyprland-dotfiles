// Timer card of the dashboard (under the media card). The countdown itself
// lives in the Countdown singleton, so it keeps running with the popup
// closed. While idle, set h/m/s with the chevrons or the scroll wheel over a
// field (or a preset); the duration is remembered for next time.
import QtQuick
import QtQuick.Layouts
import qs
import qs.sidebar

Rectangle {
    id: root

    property bool korean: true

    readonly property int secs: Countdown.remaining
    readonly property var presets: [1, 5, 10, 25, 45]

    implicitHeight: content.implicitHeight + 28
    radius: Theme.radius
    color: Theme.alpha(Theme.text, 0.05)
    border.width: 1
    border.color: Theme.alpha(Theme.text, 0.08)

    component Field: ColumnLayout {
        id: field
        property int value
        property int step // seconds per unit
        property int max
        readonly property bool editable: !Countdown.active

        spacing: 0

        function bump(n) {
            const d = Countdown.duration;
            const unitMax = field.max + 1;
            // Wrap within the field so e.g. minutes 59 → 00 doesn't carry into hours.
            const next = ((field.value + n) % unitMax + unitMax) % unitMax;
            Countdown.setDuration(d + (next - field.value) * field.step);
        }

        IconButton {
            Layout.alignment: Qt.AlignHCenter
            size: 22
            opacity: field.editable ? 1 : 0
            enabled: field.editable
            icon: String.fromCodePoint(0xF0143) // chevron-up
            onClicked: field.bump(1)
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: String(field.value).padStart(2, "0")
            font.family: Theme.font
            font.pixelSize: 38
            font.weight: Font.Light
            font.features: ({ tnum: 1 })
            color: Countdown.running ? Theme.yellow : Countdown.paused ? Theme.subtext : Theme.text

            WheelHandler {
                enabled: field.editable
                onWheel: event => field.bump(event.angleDelta.y > 0 ? 1 : event.angleDelta.y < 0 ? -1 : 0)
            }
        }
        IconButton {
            Layout.alignment: Qt.AlignHCenter
            size: 22
            opacity: field.editable ? 1 : 0
            enabled: field.editable
            icon: Theme.icon.chevron // chevron-down
            onClicked: field.bump(-1)
        }
    }

    component Colon: Text {
        Layout.alignment: Qt.AlignVCenter
        text: ":"
        font.family: Theme.font
        font.pixelSize: 34
        font.weight: Font.Light
        color: Theme.overlay
    }

    component Chip: Rectangle {
        id: chip
        property string label
        signal clicked
        implicitWidth: chipText.implicitWidth + 18
        implicitHeight: 26
        radius: height / 2
        color: chipHover.hovered ? Theme.alpha(Theme.yellow, 0.3) : Theme.alpha(Theme.yellow, 0.12)
        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            color: Theme.yellow
        }
        HoverHandler {
            id: chipHover
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            onTapped: chip.clicked()
        }
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: String.fromCodePoint(0xF051B) // timer-outline
                font.family: Theme.iconFont
                font.pixelSize: Theme.fontSize
                color: Theme.yellow
            }
            Text {
                Layout.fillWidth: true
                text: root.korean ? (Countdown.running ? "타이머 · 실행 중" : Countdown.paused ? "타이머 · 일시정지" : "타이머") : (Countdown.running ? "Timer · running" : Countdown.paused ? "Timer · paused" : "Timer")
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 2
                color: Theme.subtext
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 2

            Field {
                value: Math.floor(root.secs / 3600)
                step: 3600
                max: 99
            }
            Colon {}
            Field {
                value: Math.floor(root.secs % 3600 / 60)
                step: 60
                max: 59
            }
            Colon {}
            Field {
                value: root.secs % 60
                step: 1
                max: 59
            }
        }

        // Remaining fraction of the current run
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Theme.alpha(Theme.text, 0.12)
            opacity: Countdown.active ? 1 : 0.4

            Rectangle {
                width: parent.width * Countdown.progress
                height: parent.height
                radius: 2
                color: Theme.yellow
                Behavior on width {
                    NumberAnimation { duration: 250 }
                }
            }
        }

        // Presets while idle; ±1 min while active.
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            spacing: 6
            visible: !Countdown.active

            Repeater {
                model: root.presets
                Chip {
                    required property int modelData
                    label: root.korean ? `${modelData}분` : `${modelData} min`
                    onClicked: Countdown.setDuration(modelData * 60)
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            visible: Countdown.active
            spacing: 6
            Chip {
                label: root.korean ? "−1분" : "−1 min"
                onClicked: Countdown.add(-60)
            }
            Chip {
                label: root.korean ? "+1분" : "+1 min"
                onClicked: Countdown.add(60)
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            spacing: 14

            IconButton {
                size: 36
                enabled: Countdown.active
                icon: String.fromCodePoint(0xF0450) // refresh = reset
                onClicked: Countdown.reset()
            }
            IconButton {
                size: 44
                filled: true
                icon: Countdown.running ? String.fromCodePoint(0xF03E4) : String.fromCodePoint(0xF040A) // pause / play
                onClicked: Countdown.toggle()
            }
            // Spacer twin of the reset button, keeps play centered.
            Item {
                implicitWidth: 36
                implicitHeight: 36
            }
        }
    }
}
