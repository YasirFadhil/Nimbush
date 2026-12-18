pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Nimbush screen recorder service (backend: gpu-screen-recorder).
//
// Phases:  idle -> selecting (slurp, only region/window) -> countdown -> recording -> idle
//
// IPC:     qs ipc call recorder panel          open/close the panel (or stop if busy)
//          qs ipc call recorder toggle         quick start with last options / stop
//          qs ipc call recorder start region   start now (screen | window | region)
//          qs ipc call recorder pause          pause / resume
//          qs ipc call recorder stop
//          qs ipc call recorder status
Singleton {
    id: root

    // ───────────────────────── state ─────────────────────────
    property string phase: "idle"                  // idle | selecting | countdown | recording
    readonly property bool busy: phase !== "idle"
    readonly property bool recording: phase === "recording"
    property bool paused: false
    property int elapsed: 0                        // seconds (excludes paused time)
    property int countdown: 0
    property bool panelVisible: false

    // ───────────────────────── options ─────────────────────────
    property string mode: "screen"                 // screen | window | region
    property bool desktopAudio: true
    property bool micAudio: false
    property bool showCursor: true
    property bool showIndicator: true              // hide it if you don't want it in a full-screen recording
    property int fps: 60
    property string quality: "high"                // medium | high | very_high | ultra
    property int countdownSeconds: 3
    property string screenTarget: "screen"         // or a monitor name, e.g. "eDP-1"
    property string outputDir: Quickshell.env("HOME") + "/Videos/Recordings"

    // ───────────────────────── internal ─────────────────────────
    property string outputPath: ""
    property string geometry: ""                   // WxH+X+Y (region/window modes)
    property bool _stopRequested: false
    readonly property string _pickWindowScript:
        Quickshell.env("HOME") + "/.config/quickshell/scripts/recorder-pick-window.sh"

    // ───────────────────────── public API ─────────────────────────
    function togglePanel() {
        if (busy) { stop(); return; }
        panelVisible = !panelVisible;
    }

    function toggle() {
        if (busy) stop(); else begin();
    }

    function begin() {
        if (busy) return;
        panelVisible = false;
        _stopRequested = false;
        geometry = "";
        phase = "selecting";
        settleTimer.restart();                     // let the panel fade out before slurp / recording
    }

    function stop() {
        if (phase === "selecting") {
            settleTimer.stop();
            pickProc.running = false;
            phase = "idle";
        } else if (phase === "countdown") {
            countTimer.stop();
            phase = "idle";
        } else if (phase === "recording") {
            _stopRequested = true;
            _signal("INT");                        // SIGINT lets gsr finalize the mp4 properly
        }
    }

    function togglePause() {
        if (!recording) return;
        _signal("USR2");                           // gpu-screen-recorder: SIGUSR2 = pause/resume
        paused = !paused;
    }

    function fmt(totalSeconds) {
        var h = Math.floor(totalSeconds / 3600);
        var m = Math.floor((totalSeconds % 3600) / 60);
        var s = totalSeconds % 60;
        var mm = (m < 10 ? "0" : "") + m;
        var ss = (s < 10 ? "0" : "") + s;
        return h > 0 ? h + ":" + mm + ":" + ss : mm + ":" + ss;
    }

    // ───────────────────────── command building ─────────────────────────
    function buildCommand() {
        var cmd = ["gpu-screen-recorder"];

        if (mode === "screen") {
            cmd.push("-w", screenTarget);
        } else {
            cmd.push("-w", "region", "-region", geometry);
        }

        cmd.push("-f", String(fps));
        cmd.push("-q", quality);
        cmd.push("-c", "mp4");
        cmd.push("-cursor", showCursor ? "yes" : "no");

        var audio = [];
        if (desktopAudio) audio.push("default_output");
        if (micAudio) audio.push("default_input");
        if (audio.length > 0) cmd.push("-a", audio.join("|"));   // "|" merges sources into one track

        cmd.push("-o", outputPath);
        return cmd;
    }

    // Make WxH even (encoders dislike odd sizes) and reject accidental tiny selections.
    function _normalizeGeometry(g) {
        var m = /^(\d+)x(\d+)\+(-?\d+)\+(-?\d+)$/.exec(g);
        if (!m) return "";
        var w = parseInt(m[1]) & ~1;
        var h = parseInt(m[2]) & ~1;
        if (w < 16 || h < 16) return "";
        return w + "x" + h + "+" + m[3] + "+" + m[4];
    }

    // ───────────────────────── phase machinery ─────────────────────────
    function _afterSettle() {
        if (phase !== "selecting") return;
        if (mode === "screen") {
            _startCountdown();
            return;
        }
        pickProc.command = mode === "region"
            ? ["slurp", "-f", "%wx%h+%x+%y", "-b", "#00000066", "-c", "#ffffffdd", "-w", "2"]
            : ["bash", _pickWindowScript];
        pickProc.running = true;
    }

    function _onPicked(text) {
        if (phase !== "selecting") return;
        var t = text.trim();
        if (t === "") return;                      // cancelled: pickProc.onExited handles it
        var g = _normalizeGeometry(t);
        if (g === "") {
            phase = "idle";
            _notifyError("Selection too small or invalid", "Selection: " + t);
            return;
        }
        geometry = g;
        _startCountdown();
    }

    function _startCountdown() {
        phase = "countdown";
        countdown = countdownSeconds;
        if (countdown <= 0) { _launch(); return; }
        countTimer.restart();
    }

    function _launch() {
        outputPath = outputDir + "/rec_"
            + Qt.formatDateTime(new Date(), "yyyy-MM-dd_hh-mm-ss") + ".mp4";
        mkdirProc.command = ["mkdir", "-p", outputDir];
        mkdirProc.running = true;
    }

    function _spawn() {
        if (phase !== "countdown") return;         // cancelled while mkdir was running
        elapsed = 0;
        paused = false;
        _stopRequested = false;
        rec.command = buildCommand();
        rec.running = true;
        phase = "recording";
    }

    function _onRecorderExited(code) {
        var ok = _stopRequested || code === 0;
        var path = outputPath;
        var dur = elapsed;
        phase = "idle";
        paused = false;
        if (ok) _notifySaved(path, dur);
        else _notifyError("Recording stopped unexpectedly (code " + code + ")",
                          recErr.text.trim().slice(-300));
    }

    function _signal(sig) {
        // Matched by output path, which is unique per recording.
        Quickshell.execDetached(["pkill", "-" + sig, "-f", "gpu-screen-recorder.*" + outputPath]);
    }

    // ───────────────────────── notifications ─────────────────────────
    function _notifySaved(path, dur) {
        notifyComp.createObject(root, { file: path, duration: dur });
    }

    function _notifyError(summary, body) {
        Quickshell.execDetached(["notify-send", "-a", "Nimbush Recorder", "-u", "critical",
                                 "-i", "dialog-error", summary, body]);
    }

    // ───────────────────────── objects ─────────────────────────
    Timer {
        id: settleTimer
        interval: 280
        onTriggered: root._afterSettle()
    }

    Timer {
        id: countTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1;
            if (root.countdown <= 0) {
                countTimer.stop();
                root._launch();
            }
        }
    }

    Timer {
        id: elapsedTimer
        interval: 1000
        repeat: true
        running: root.recording && !root.paused
        onTriggered: root.elapsed += 1
    }

    // Safety net if slurp exits 0 without printing anything.
    Timer {
        id: pickGuard
        interval: 600
        onTriggered: if (root.phase === "selecting") root.phase = "idle"
    }

    Process {
        id: pickProc
        stdout: StdioCollector {
            onStreamFinished: root._onPicked(this.text)
        }
        onExited: (exitCode, exitStatus) => {
            if (root.phase !== "selecting") return;
            if (exitCode !== 0) root.phase = "idle";   // Esc / right click in slurp
            else pickGuard.restart();
        }
    }

    Process {
        id: mkdirProc
        onExited: (exitCode, exitStatus) => root._spawn()
    }

    Process {
        id: rec
        stderr: StdioCollector { id: recErr }
        onExited: (exitCode, exitStatus) => root._onRecorderExited(exitCode)
    }

    // One notify-send per finished recording; --wait returns the clicked action id.
    Component {
        id: notifyComp

        Process {
            id: np
            property string file: ""
            property int duration: 0
            readonly property string dir: file.substring(0, file.lastIndexOf("/"))

            running: true
            command: [
                "notify-send", "-a", "Nimbush Recorder", "-i", "media-record",
                "-A", "play=Play", "-A", "folder=Folder", "-A", "copy=Copy path", "-A", "delete=Delete",
                "--wait",
                "Recording saved (" + root.fmt(duration) + ")",
                file.substring(file.lastIndexOf("/") + 1)
            ]

            stdout: StdioCollector {
                onStreamFinished: {
                    var a = this.text.trim();
                    if (a === "play") Quickshell.execDetached(["xdg-open", np.file]);
                    else if (a === "folder") Quickshell.execDetached(["xdg-open", np.dir]);
                    else if (a === "copy") Quickshell.execDetached(["wl-copy", np.file]);
                    else if (a === "delete") Quickshell.execDetached(["rm", "-f", np.file]);
                }
            }

            onExited: (exitCode, exitStatus) => np.destroy(1500)
        }
    }

    IpcHandler {
        target: "recorder"

        function panel(): void { root.togglePanel(); }
        function toggle(): void { root.toggle(); }
        function start(mode: string): void {
            if (mode === "screen" || mode === "window" || mode === "region") root.mode = mode;
            root.begin();
        }
        function stop(): void { root.stop(); }
        function pause(): void { root.togglePause(); }
        function status(): string {
            return root.phase + (root.paused ? " (paused)" : "") + " " + root.fmt(root.elapsed);
        }
    }
}
