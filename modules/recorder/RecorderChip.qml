import QtQuick

// Pill-shaped toggle/button used by RecorderPanel and RecordingIndicator.
// Tokens are local on purpose; swap them for your Theme/Glass tokens if you like.
Rectangle {
    id: chip

    property string label: ""
    property bool active: false
    property color activeColor: Qt.rgba(1, 1, 1, 0.18)
    property color idleTextColor: Qt.rgba(1, 1, 1, 0.62)
    property color activeTextColor: "#f2f2f7"
    property int pixelSize: 13
    signal clicked()

    implicitWidth: lbl.implicitWidth + 24
    implicitHeight: 30
    radius: height / 2
    color: active ? activeColor : (ma.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")

    Behavior on color { ColorAnimation { duration: 120 } }

    Text {
        id: lbl
        anchors.centerIn: parent
        text: chip.label
        color: chip.active ? chip.activeTextColor : chip.idleTextColor
        font.pixelSize: chip.pixelSize
        font.weight: chip.active ? Font.Medium : Font.Normal
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
