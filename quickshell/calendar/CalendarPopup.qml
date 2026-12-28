// Dashboard under the bar, opened by clicking the waybar clock
// (`qs ipc call calendar toggle`): calendar on the left, now-playing media
// (MediaPanel.qml) and a timer (TimerPanel.qml / Countdown.qml) on the right.
// Translucent; blurred by the `blur-qs-popups` layer rule in hypr/hyprland.lua.
//
// Month view: dots mark days with events from Thunderbird (read by
// thunderbird-events.py from the profile's offline calendar cache, so only
// calendars with "Offline Support" on show up); hover a day for its events,
// click it to open Thunderbird's calendar. Click the month title for the
// year overview, then a month to jump back in.
// Keys: ←/→ month (year in year view) · ↑/↓ year · T / Home today
//       Y toggle year view · Space start/pause timer · Esc close.
//       Scrolling over the calendar flips months too.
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

    // Language of month/day names and labels, independent of the (Korean) bar;
    // e.g. Qt.locale("de_DE") or Qt.locale("ko_KR") to change it.
    readonly property var locale: Qt.locale("en_US")
    readonly property bool korean: locale.name.startsWith("ko")
    readonly property int firstDay: locale.firstDayOfWeek % 7 // Qt: Mon=1 … Sun=7
    readonly property real bgOpacity: 0.80

    property int year: today.getFullYear()
    property int month: today.getMonth()
    property bool yearView: false
    property var events: ({})
    property int eventsYear: -1
    readonly property date today: clock.date

    // Clicking the clock while open: the focus grab closes us on the press,
    // then waybar's on-click would reopen. Swallow toggles right after a close.
    property double closedAt: 0

    function open() {
        const monitor = Hyprland.focusedMonitor;
        const target = Quickshell.screens.find(s => s.name === monitor?.name);
        if (target)
            screen = target;
        goToday();
        yearView = false;
        visible = true;
        loadEvents();
        keys.forceActiveFocus();
    }

    function openYear() {
        open();
        yearView = true;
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

    // Events for the shown year, padded to cover the grid's spill-over days.
    function loadEvents() {
        const pad = n => String(n).padStart(2, "0");
        const iso = d => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
        reader.command = [Quickshell.shellPath("calendar/thunderbird-events.py"), iso(new Date(year, 0, -7)), iso(new Date(year + 1, 0, 15))];
        reader.requestedYear = year;
        reader.running = false;
        reader.running = true;
    }

    function openThunderbird() {
        // Thunderbird has no CLI option for a specific date; this opens
        // (or focuses) its calendar tab.
        Quickshell.execDetached(["thunderbird", "-calendar"]);
        close();
    }

    onYearChanged: if (visible && year !== eventsYear)
        loadEvents()

    function goToday() {
        year = today.getFullYear();
        month = today.getMonth();
    }

    function shiftMonth(n) {
        const d = new Date(year, month + n, 1);
        year = d.getFullYear();
        month = d.getMonth();
    }

    function relative(d) {
        const a = new Date(today.getFullYear(), today.getMonth(), today.getDate());
        const days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - a) / 86400000);
        if (korean)
            return days === 0 ? "오늘" : days === 1 ? "내일" : days === -1 ? "어제" : days > 0 ? `${days}일 후` : `${-days}일 전`;
        return days === 0 ? "today" : days === 1 ? "tomorrow" : days === -1 ? "yesterday" : days > 0 ? `in ${days} days` : `${-days} days ago`;
    }

    visible: false
    anchors.top: true // no left/right: centered horizontally, under the clock
    margins.top: 8
    readonly property int calendarWidth: 420
    readonly property int sideWidth: 300
    implicitWidth: calendarWidth + sideWidth + 16 * 3 + 1
    implicitHeight: Math.max(body.implicitHeight, side.implicitHeight) + 32
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.namespace: "quickshell:calendar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    HyprlandFocusGrab {
        windows: [panel]
        active: panel.visible
        onCleared: panel.close()
    }

    Process {
        id: reader
        property int requestedYear: -1
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    panel.events = JSON.parse(text);
                    panel.eventsYear = reader.requestedYear;
                } catch (e) {
                    console.warn("calendar: could not read Thunderbird events:", e);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim())
                console.warn("calendar: thunderbird-events.py:", text.trim())
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.radius * 2
        color: Theme.alpha(Theme.base, panel.bgOpacity)
        border.width: 1
        border.color: Theme.alpha(Theme.text, 0.12)
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Left:
                panel.yearView ? panel.year-- : panel.shiftMonth(-1);
                break;
            case Qt.Key_Right:
                panel.yearView ? panel.year++ : panel.shiftMonth(1);
                break;
            case Qt.Key_Up:
            case Qt.Key_PageUp:
                panel.year--;
                break;
            case Qt.Key_Down:
            case Qt.Key_PageDown:
                panel.year++;
                break;
            case Qt.Key_T:
            case Qt.Key_Home:
                panel.goToday();
                break;
            case Qt.Key_Y:
                panel.yearView = !panel.yearView;
                break;
            case Qt.Key_Space:
                Countdown.toggle();
                break;
            case Qt.Key_Escape:
                panel.yearView ? panel.yearView = false : panel.close();
                break;
            default:
                return;
            }
            event.accepted = true;
        }
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 16
        width: panel.calendarWidth
        spacing: 10

        WheelHandler {
            target: null
            onWheel: event => {
                const d = event.angleDelta.y || -event.angleDelta.x;
                const step = d < 0 ? 1 : d > 0 ? -1 : 0;
                panel.yearView ? panel.year += step : panel.shiftMonth(step);
            }
        }

        // Big clock + full date (hidden in the year view, which takes its space)
        Column {
            id: header
            visible: !panel.yearView
            Layout.fillWidth: true
            spacing: 0

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4
                Text {
                    id: bigTime
                    text: Qt.formatTime(panel.today, "HH:mm")
                    font.family: Theme.font
                    font.pixelSize: 40
                    font.weight: Font.Light
                    color: Theme.text
                }
                Text {
                    anchors.baseline: bigTime.baseline
                    text: Qt.formatTime(panel.today, "ss")
                    font.family: Theme.font
                    font.pixelSize: 16
                    color: Theme.subtext
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: panel.today.toLocaleDateString(panel.locale, panel.korean ? "yyyy년 M월 d일 dddd" : "dddd, d MMMM yyyy")
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
                color: Theme.subtext
            }
        }

        // Navigation
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            IconButton {
                icon: String.fromCodePoint(0xF0141) // chevron-left
                onClicked: panel.yearView ? panel.year-- : panel.shiftMonth(-1)
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: height / 2
                color: titleHover.hovered ? Theme.alpha(Theme.text, 0.08) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: panel.yearView ? (panel.korean ? `${panel.year}년` : panel.year) : new Date(panel.year, panel.month, 1).toLocaleDateString(panel.locale, panel.korean ? "yyyy년 M월" : "MMMM yyyy")
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 4
                    font.weight: Font.DemiBold
                    color: Theme.text
                }
                HoverHandler {
                    id: titleHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: panel.yearView = !panel.yearView
                }
            }

            Rectangle {
                readonly property bool atToday: panel.year === panel.today.getFullYear() && (panel.yearView || panel.month === panel.today.getMonth())
                implicitWidth: todayLabel.implicitWidth + 24
                implicitHeight: 30
                radius: height / 2
                opacity: atToday ? 0.4 : 1
                color: todayHover.hovered ? Theme.alpha(Theme.accent, 0.3) : Theme.alpha(Theme.accent, 0.15)
                Text {
                    id: todayLabel
                    anchors.centerIn: parent
                    text: panel.korean ? "오늘" : "Today"
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    color: Theme.accent
                }
                HoverHandler {
                    id: todayHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: panel.goToday()
                }
            }

            IconButton {
                icon: String.fromCodePoint(0xF0142) // chevron-right
                onClicked: panel.yearView ? panel.year++ : panel.shiftMonth(1)
            }
        }

        // Month view
        MonthGrid {
            id: monthGrid
            visible: !panel.yearView
            Layout.alignment: Qt.AlignHCenter
            year: panel.year
            month: panel.month
            locale: panel.locale
            firstDay: panel.firstDay
            today: panel.today
            events: panel.events
            cellSize: 40
            onDayClicked: panel.openThunderbird()
        }

        // Year overview
        // Takes exactly the space of clock + month grid + footer, so the
        // window keeps its size when switching views.
        GridLayout {
            visible: panel.yearView
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: header.implicitHeight + monthGrid.implicitHeight + footer.implicitHeight + body.spacing * 2
            columns: 4
            rowSpacing: 4
            columnSpacing: 4

            Repeater {
                model: 12

                Rectangle {
                    id: mini
                    required property int index
                    readonly property bool current: panel.year === panel.today.getFullYear() && index === panel.today.getMonth()
                    implicitWidth: grid.implicitWidth + 4
                    implicitHeight: grid.implicitHeight + label.implicitHeight + 8
                    radius: Theme.radius
                    color: miniHover.hovered ? Theme.alpha(Theme.text, 0.08) : current ? Theme.alpha(Theme.accent, 0.1) : "transparent"

                    Text {
                        id: label
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: panel.locale.standaloneMonthName(mini.index, Locale.LongFormat)
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.weight: Font.DemiBold
                        color: mini.current ? Theme.accent : Theme.text
                    }
                    MonthGrid {
                        id: grid
                        anchors.top: label.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        year: panel.year
                        month: mini.index
                        locale: panel.locale
                        firstDay: panel.firstDay
                        today: panel.today
                        cellSize: 14
                        compact: true
                        showWeekNumbers: false
                    }
                    HoverHandler {
                        id: miniHover
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: {
                            panel.month = mini.index;
                            panel.yearView = false;
                        }
                    }
                }
            }
        }

        // Selected day
        Text {
            id: footer
            Layout.alignment: Qt.AlignHCenter
            visible: !panel.yearView
            readonly property var day: monthGrid.hoveredDate
            text: day ? `${day.toLocaleDateString(panel.locale, panel.korean ? "M월 d일 dddd" : "dddd, d MMMM")} · ${panel.relative(day)}` : (panel.korean ? "날짜를 클릭하면 Thunderbird 캘린더가 열립니다" : "Click a day to open Thunderbird's calendar")
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            color: day ? Theme.text : Theme.overlay
        }
    }
    Rectangle {
        id: divider
        anchors.left: body.right
        anchors.leftMargin: 16
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 20
        anchors.bottomMargin: 20
        width: 1
        color: Theme.alpha(Theme.text, 0.1)
    }

    // Media + timer
    ColumnLayout {
        id: side
        anchors.left: divider.right
        anchors.top: parent.top
        anchors.margins: 16
        width: panel.sideWidth
        height: Math.max(implicitHeight, panel.height - 32)
        spacing: 12

        MediaPanel {
            Layout.fillWidth: true
            korean: panel.korean
        }
        TimerPanel {
            Layout.fillWidth: true
            Layout.fillHeight: true
            korean: panel.korean
        }
    }

    // Events of the hovered day, floating next to its cell.
    Rectangle {
        id: tip
        readonly property Item cell: monthGrid.hoveredItem
        readonly property var dayEvents: cell && !panel.yearView ? (panel.events[monthGrid.key(monthGrid.hoveredDate)] ?? []) : []
        readonly property point at: cell ? cell.mapToItem(card, 0, 0) : Qt.point(0, 0)
        readonly property int maxShown: 6

        visible: dayEvents.length > 0
        width: Math.min(300, tipColumn.implicitWidth + 24)
        height: tipColumn.implicitHeight + 16
        x: Math.max(8, Math.min(card.width - width - 8, at.x + (cell?.width ?? 0) / 2 - width / 2))
        y: at.y + (cell?.height ?? 0) + height + 4 > card.height - 8 ? at.y - height - 4 : at.y + (cell?.height ?? 0) + 4
        radius: Theme.radius
        color: Theme.alpha(Theme.mantle, 0.95)
        border.width: 1
        border.color: Theme.alpha(Theme.text, 0.15)

        Column {
            id: tipColumn
            x: 12
            y: 8
            spacing: 4

            Repeater {
                model: tip.dayEvents.slice(0, tip.maxShown)

                Row {
                    id: evRow
                    required property var modelData
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: evRow.modelData.color
                    }
                    Text {
                        text: evRow.modelData.allDay ? (panel.korean ? "종일" : "all day") : evRow.modelData.time
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        color: Theme.subtext
                    }
                    Text {
                        width: Math.min(implicitWidth, 220)
                        text: evRow.modelData.title
                        elide: Text.ElideRight
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        color: Theme.text
                    }
                }
            }
            Text {
                visible: tip.dayEvents.length > tip.maxShown
                text: `+${tip.dayEvents.length - tip.maxShown}`
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
                color: Theme.subtext
            }
        }
    }
}
