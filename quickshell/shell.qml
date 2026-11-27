//@ pragma IconTheme Papirus
// Quickshell entry point. Waybar still owns the bar; this hosts
// - the AI / translate / spell-check sidebar (SUPER+I → `qs ipc call sidebar toggle`)
// - the wallpaper/theme picker (SUPER+T → `qs ipc call wallpaper toggle`)
// - the app launcher (SUPER+SPACE → `qs ipc call launcher toggle`)
// - the calendar/media/timer dashboard (click the waybar clock → `qs ipc call calendar toggle`)
// - the countdown timer (`qs ipc call timer toggle|reset`; shown in waybar via custom/timer)
import QtQuick
import Quickshell
import Quickshell.Io
import qs.calendar
import qs.launcher
import qs.sidebar
import qs.wallpaper

ShellRoot {
    Sidebar {
        id: sidebar
    }

    WallpaperPicker {
        id: wallpaperPicker
    }

    Launcher {
        id: launcher
    }

    CalendarPopup {
        id: calendar
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void { calendar.toggle() }
        function open(): void { calendar.open() }
        function close(): void { calendar.close() }
        // Open on the year overview.
        function year(): void { calendar.openYear() }
    }

    IpcHandler {
        target: "timer"

        // Start / pause / resume.
        function toggle(): void { Countdown.toggle() }
        function reset(): void { Countdown.reset() }
        // Set the duration (seconds) and start it.
        function start(seconds: int): void {
            Countdown.reset();
            Countdown.setDuration(seconds);
            Countdown.start();
        }
        function remaining(): string { return Countdown.format(Countdown.remaining) }
    }

    // Instantiate the timer at startup so a run persisted across a qs restart
    // resumes (and rings) even if the dashboard is never opened.
    Component.onCompleted: Countdown.duration

    IpcHandler {
        target: "launcher"

        function toggle(): void { launcher.toggle() }
        function open(): void { launcher.open() }
        function close(): void { launcher.close() }
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void { wallpaperPicker.toggle() }
        function open(): void { wallpaperPicker.open() }
        function close(): void { wallpaperPicker.close() }
    }

    IpcHandler {
        target: "sidebar"

        function toggle(): void { sidebar.toggle() }
        function open(): void { sidebar.open() }
        function close(): void { sidebar.close() }
        // Open on a tab: ai | translate | spell
        function tab(name: string): void { sidebar.openTab(name) }
    }
}
