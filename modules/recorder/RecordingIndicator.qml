import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services as Services   // adjust if your other modules import services differently

// Small pill under the bar: countdown while preparing, then blinking dot + timer + pause/stop.
// Note: in "Screen" mode this pill is part of the screen and will appear in the video.
// Turn off "Indicator" in the panel (and stop via keybind) if you don't want that.
PanelWindow {
    id: win

    readonly property color fill: Qt.rgba(28 / 255, 28 / 255, 31 / 255, 0.72)
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.14)
    readonly property color recRed: "#ff453a"

    readonly property bool shown:
        Services.Recorder.phase === "countdown"
        || (Services.Recorder.recording && Services.Recorder.showIndicator)

    visible: pill.opacity > 0.01
    color: "transparent"
    anchors.top: true
    margins.top: 46                           // sits just under the bar; adjust to your island
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 340
    implicitHeight: 52
    mask: Region { item: pill }               // only the pill takes input

    WlrLayershell.namespace: "nimbush-recorder-indicator"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        height: 40
        width: row.implicitWidth + 28
        radius: height / 2
        color: win.fill
        border.width: 1
        border.color: win.hairline
        opacity: win.shown ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10

            // ── countdown ──
            Text {
                visible: Services.Recorder.phase === "countdown"
                text: "Starting in"
                color: Qt.rgba(1, 1, 1, 0.7)
                font.pixelSize: 13
            }
            Text {
                visible: Services.Recorder.phase === "countdown"
                text: Services.Recorder.countdown
                color: "white"
                font.pixelSize: 22
                font.weight: Font.DemiBold
                Layout.minimumWidth: 14
                horizontalAlignment: Text.AlignHCenter
            }
            RecorderChip {
                visible: Services.Recorder.phase === "countdown"
                label: "Cancel"
                onClicked: Services.Recorder.stop()
            }

            // ── recording ──
            Rectangle {
                id: dot
                visible: Services.Recorder.recording
                Layout.preferredWidth: 10
                Layout.preferredHeight: 10
                radius: 5
                color: win.recRed
                opacity: Services.Recorder.paused ? 0.4 : (blinkOn ? 1 : 0.25)

                property bool blinkOn: true
                Behavior on opacity { NumberAnimation { duration: 300 } }

                Timer {
                    interval: 700
                    repeat: true
                    running: Services.Recorder.recording && !Services.Recorder.paused
                    onTriggered: dot.blinkOn = !dot.blinkOn
                }
            }
            Text {
                visible: Services.Recorder.recording
                text: Services.Recorder.fmt(Services.Recorder.elapsed)
                color: "white"
                font.pixelSize: 14
                font.weight: Font.Medium
                font.family: "monospace"
            }
            RecorderChip {
                visible: Services.Recorder.recording
                label: Services.Recorder.paused ? "Resume" : "Pause"
                onClicked: Services.Recorder.togglePause()
            }
            RecorderChip {
                visible: Services.Recorder.recording
                label: "Stop"
                active: true
                activeColor: win.recRed
                activeTextColor: "white"
                onClicked: Services.Recorder.stop()
            }
        }
    }
}
