// One month as a 6×7 day grid (always 6 rows so the popup never changes size),
// optionally with ISO week numbers. Used full-size in the month view and as
// the mini months of the year view.
import QtQuick
import qs

Column {
    id: root

    required property int year
    required property int month // 0-based
    required property var locale
    property int firstDay: 1 // 0 = Sunday … 6 = Saturday
    property int cellSize: 44
    property bool showWeekNumbers: true
    property bool showWeekdays: true
    property bool compact: false // mini month: no hover, smaller text
    property date today: new Date()
    property var events: ({}) // "YYYY-MM-DD" → [{ title, time, allDay, color }]
    // Day under the mouse (and its cell, for positioning a tooltip).
    property var hoveredDate: null
    property Item hoveredItem: null

    signal dayClicked(date d)

    function key(d) {
        if (!d)
            return "";
        const pad = n => String(n).padStart(2, "0");
        return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
    }

    readonly property int fontSize: compact ? Theme.fontSize - 4 : Theme.fontSize + 1
    readonly property var cells: {
        const first = new Date(year, month, 1);
        const offset = (first.getDay() - firstDay + 7) % 7;
        const out = [];
        for (let i = 0; i < 42; i++)
            out.push(new Date(year, month, 1 - offset + i));
        return out;
    }

    function sameDay(a, b) {
        return !!a && !!b && a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }

    function isoWeek(d) {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        t.setDate(t.getDate() + 3 - (t.getDay() + 6) % 7); // Thursday of this ISO week
        const jan4 = new Date(t.getFullYear(), 0, 4);
        return 1 + Math.round(((t - jan4) / 86400000 - 3 + (jan4.getDay() + 6) % 7) / 7);
    }

    // Sunday red, Saturday blue, as on Korean calendars.
    function weekdayColor(dow, dim) {
        const c = dow === 0 ? Theme.red : dow === 6 ? Theme.accent : Theme.text;
        return dim ? Theme.alpha(c, 0.35) : c;
    }

    spacing: 0

    // Weekday header
    Row {
        visible: root.showWeekdays
        Item {
            visible: root.showWeekNumbers
            width: root.cellSize * 0.8
            height: 1
        }
        Repeater {
            model: 7
            Text {
                required property int index
                readonly property int dow: (root.firstDay + index) % 7
                width: root.cellSize
                height: root.compact ? root.cellSize : root.cellSize * 0.7
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                // 2001-01-07 was a Sunday.
                text: new Date(2001, 0, 7 + dow).toLocaleDateString(root.locale, "ddd").slice(0, root.compact ? 1 : 3)
                font.family: Theme.font
                font.pixelSize: root.fontSize - 1
                font.weight: Font.DemiBold
                color: Theme.alpha(root.weekdayColor(dow, false), 0.75)
            }
        }
    }

    Repeater {
        model: 6

        Row {
            id: week
            required property int index
            readonly property var days: root.cells.slice(index * 7, index * 7 + 7)

            Text {
                visible: root.showWeekNumbers
                width: root.cellSize * 0.8
                height: root.cellSize
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.isoWeek(week.days[0].getDay() === 1 ? week.days[0] : week.days[1])
                font.family: Theme.font
                font.pixelSize: root.fontSize - 3
                color: Theme.overlay
            }

            Repeater {
                model: week.days

                Item {
                    id: cell
                    required property var modelData
                    readonly property bool inMonth: modelData.getMonth() === root.month
                    readonly property bool isToday: root.sameDay(modelData, root.today)
                    readonly property var dayEvents: root.events[root.key(modelData)] ?? []

                    width: root.cellSize
                    height: root.cellSize

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - (root.compact ? 2 : 6)
                        height: width
                        radius: width / 2
                        visible: cell.inMonth || !root.compact
                        color: cell.isToday && cell.inMonth ? Theme.accent : hover.hovered && !root.compact ? Theme.alpha(Theme.text, 0.1) : "transparent"
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: cell.inMonth || !root.compact
                        text: cell.modelData.getDate()
                        font.family: Theme.font
                        font.pixelSize: root.fontSize
                        font.weight: cell.isToday ? Font.Bold : Font.Normal
                        color: cell.isToday && cell.inMonth ? Theme.base : root.weekdayColor(cell.modelData.getDay(), !cell.inMonth)
                    }

                    // One dot per event (max 3), in the calendar's color.
                    Row {
                        visible: !root.compact && cell.inMonth
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        spacing: 3
                        Repeater {
                            model: cell.dayEvents.slice(0, 3)
                            Rectangle {
                                required property var modelData
                                width: 5
                                height: 5
                                radius: 2.5
                                color: cell.isToday ? Theme.base : modelData.color
                            }
                        }
                    }

                    HoverHandler {
                        id: hover
                        enabled: !root.compact
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: {
                            if (hovered) {
                                root.hoveredItem = cell;
                                root.hoveredDate = cell.modelData;
                            } else if (root.hoveredItem === cell) {
                                root.hoveredItem = null;
                                root.hoveredDate = null;
                            }
                        }
                    }
                    TapHandler {
                        enabled: !root.compact
                        onTapped: root.dayClicked(cell.modelData)
                    }
                }
            }
        }
    }
}
