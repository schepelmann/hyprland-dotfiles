pragma Singleton
// Countdown timer shared by the dashboard (TimerPanel.qml), the `timer` IPC
// target and the waybar module.
//
// State is persisted to ~/.local/state/quickshell/by-shell/<id>/timer.json, so
// the last configured duration is remembered and a running timer survives a
// `qs` restart. For waybar, the current state is mirrored to
// $XDG_RUNTIME_DIR/qs-timer as one line ("running <end epoch ms>",
// "paused <seconds left>" or "idle"), which
// waybar/custom-scripts/qs-timer turns into the countdown next to the clock.
// When it runs out, a tone plays and a notification is sent.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string sound: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    readonly property string barPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-timer"

    // Last configured duration in seconds (what "start" counts down from).
    readonly property int duration: adapter.duration
    readonly property bool running: adapter.phase === "running"
    readonly property bool paused: adapter.phase === "paused"
    readonly property bool active: running || paused

    property double now: Date.now()
    // Seconds left; the configured duration while idle.
    readonly property int remaining: running ? Math.max(0, Math.ceil((adapter.endAt - now) / 1000)) : paused ? adapter.remaining : adapter.duration
    readonly property real progress: active && adapter.total > 0 ? remaining / adapter.total : 1

    function format(secs) {
        const h = Math.floor(secs / 3600), m = Math.floor(secs % 3600 / 60), s = secs % 60;
        const pad = n => String(n).padStart(2, "0");
        return h > 0 ? `${h}:${pad(m)}:${pad(s)}` : `${pad(m)}:${pad(s)}`;
    }

    // Spelled out ("2 minutes", "1 hour 30 minutes"), because "02:00" in a
    // notification could also be read as two hours or a time of day.
    function describe(secs) {
        const unit = (n, name) => n > 0 ? [`${n} ${name}${n === 1 ? "" : "s"}`] : [];
        return [...unit(Math.floor(secs / 3600), "hour"), ...unit(Math.floor(secs % 3600 / 60), "minute"), ...unit(secs % 60, "second")].join(" ");
    }

    function setDuration(secs) {
        if (!active)
            adapter.duration = Math.max(1, Math.min(secs, 99 * 3600 + 59 * 60 + 59));
    }

    function start() {
        now = Date.now();
        adapter.total = adapter.duration;
        adapter.endAt = now + adapter.duration * 1000;
        adapter.phase = "running";
    }

    function pause() {
        if (!running)
            return;
        adapter.remaining = remaining;
        adapter.phase = "paused";
    }

    function resume() {
        if (!paused)
            return;
        now = Date.now();
        adapter.endAt = now + adapter.remaining * 1000;
        adapter.phase = "running";
    }

    function toggle() {
        running ? pause() : paused ? resume() : start();
    }

    function reset() {
        adapter.phase = "idle";
    }

    // ±seconds on a running/paused timer.
    function add(secs) {
        if (running) {
            adapter.endAt = Math.max(Date.now() + 1000, adapter.endAt + secs * 1000);
            adapter.total = Math.max(adapter.total + secs, remaining);
        } else if (paused) {
            adapter.remaining = Math.max(1, adapter.remaining + secs);
            adapter.total = Math.max(adapter.total + secs, adapter.remaining);
        }
    }

    function finish(silent) {
        adapter.phase = "idle";
        if (silent)
            return;
        Quickshell.execDetached(["sh", "-c", 'pw-play "$1" || paplay "$1"', "sh", sound]);
        Quickshell.execDetached(["notify-send", "-u", "normal", "-a", "Timer", "-i", "stock_alarm", "Timer finished", `Your timer for ${describe(adapter.total)} is up.`]);
    }

    function writeBar() {
        barFile.setText(running ? `running ${Math.round(adapter.endAt)}\n` : paused ? `paused ${adapter.remaining}\n` : "idle\n");
    }

    Timer {
        id: saveLater
        interval: 0
        onTriggered: {
            store.writeAdapter();
            root.writeBar();
        }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.running
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now();
            if (root.now >= adapter.endAt)
                // A timer that ran out long ago (qs/PC was off) ends quietly.
                root.finish(root.now - adapter.endAt > 5 * 60 * 1000);
        }
    }

    FileView {
        id: barFile
        path: root.barPath
        blockWrites: false
        atomicWrites: true
    }

    FileView {
        path: Quickshell.statePath("timer.json")
        id: store
        // Several properties change per action; writing on each one makes
        // FileView reload mid-update and drop the rest. Save once, after.
        onAdapterUpdated: saveLater.restart()
        onLoaded: root.writeBar()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
            root.writeBar();
        }

        JsonAdapter {
            id: adapter

            property int duration: 300   // last configured, seconds
            property string phase: "idle" // idle | running | paused
            property double endAt: 0      // epoch ms, while running
            property int remaining: 0     // seconds, while paused
            property int total: 0         // length of the current run, for the progress bar
        }
    }
}
