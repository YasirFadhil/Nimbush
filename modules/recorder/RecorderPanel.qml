import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services as Services   // adjust if your other modules import services differently

// macOS-style capture toolbar: floats near the bottom center.
//   Esc = close   Enter = record   1/2/3 = Screen/Window/Region
PanelWindow {
    id: win

    // Tokens (neutral glass, same material idea as the dock menu).
    readonly property color fill: Qt.rgba(28 / 255, 28 / 255, 31 / 255, 0.58)
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.14)
    readonly property color recRed: "#ff453a"

    visible: Services.Recorder.panelVisible || card.opacity > 0.01
    color: "transparent"
    anchors.bottom: true
    margins.bottom: 110                      // clear the dock; tweak to taste
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: card.width
    implicitHeight: card.height

    WlrLayershell.namespace: "nimbush-recorder"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Services.Recorder.panelVisible
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    Connections {
        target: Services.Recorder
        function onPanelVisibleChanged() {
            if (Services.Recorder.panelVisible) scope.forceActiveFocus();
        }
    }

    FocusScope {
        id: scope
        anchors.fill: parent
        focus: true

        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) {
                Services.Recorder.panelVisible = false;
                e.accepted = true;
            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                Services.Recorder.begin();
                e.accepted = true;
            } else if (e.key === Qt.Key_1) {
                Services.Recorder.mode = "screen";
                e.accepted = true;
            } else if (e.key === Qt.Key_2) {
                Services.Recorder.mode = "window";
                e.accepted = true;
            } else if (e.key === Qt.Key_3) {
                Services.Recorder.mode = "region";
                e.accepted = true;
            }
        }

        Rectangle {
            id: card
            width: row.implicitWidth + 24
            height: 52
            radius: 26
            color: win.fill
            border.width: 1
            border.color: win.hairline
            opacity: Services.Recorder.panelVisible ? 1 : 0

            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            // 1px top specular highlight
            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - parent.radius * 1.2
                height: 1
                color: Qt.rgba(1, 1, 1, 0.16)
            }

            RowLayout {
                id: row
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: [
                        { key: "screen", title: "Screen" },
                        { key: "window", title: "Window" },
                        { key: "region", title: "Region" }
                    ]
                    delegate: RecorderChip {
                        required property var modelData
                        label: modelData.title
                        active: Services.Recorder.mode === modelData.key
                        onClicked: Services.Recorder.mode = modelData.key
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 20
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    color: win.hairline
                }

                RecorderChip {
                    label: "System Audio"
                    active: Services.Recorder.desktopAudio
                    onClicked: Services.Recorder.desktopAudio = !Services.Recorder.desktopAudio
                }
                RecorderChip {
                    label: "Mic"
                    active: Services.Recorder.micAudio
                    onClicked: Services.Recorder.micAudio = !Services.Recorder.micAudio
                }
                RecorderChip {
                    label: "Cursor"
                    active: Services.Recorder.showCursor
                    onClicked: Services.Recorder.showCursor = !Services.Recorder.showCursor
                }
                RecorderChip {
                    label: "Indicator"
                    active: Services.Recorder.showIndicator
                    onClicked: Services.Recorder.showIndicator = !Services.Recorder.showIndicator
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 20
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    color: win.hairline
                }

                RecorderChip {
                    label: "●  Record"
                    active: true
                    activeColor: win.recRed
                    activeTextColor: "white"
                    onClicked: Services.Recorder.begin()
                }
                RecorderChip {
                    label: "Close"
                    onClicked: Services.Recorder.panelVisible = false
                }
            }
        }
    }
}
