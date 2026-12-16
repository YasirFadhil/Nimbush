import QtQuick
import QtQuick.Layouts
import "../../services" as Services

ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 4
    visible: Services.Wifi.adapters.length > 1 || !Services.Wifi.selectedAdapterManaged

    Repeater {
        model: Services.Wifi.adapters
        delegate: Rectangle {
            id: adapterRow
            required property var modelData
            readonly property bool isSelected: Services.Wifi.selectedAdapter === modelData.ifname
            readonly property bool isManaged: modelData.managed
            readonly property bool isConnected: modelData.connected

            Layout.fillWidth: true
            implicitHeight: 28
            radius: Services.Theme.radiusSm
            color: isSelected
                   ? Qt.alpha(Services.Theme.accent, Services.Theme.isDark ? 0.16 : 0.12)
                   : (adapterMouse.containsMouse
                      ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.06))
                      : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03)))
            border.width: isSelected ? 1 : 0
            border.color: isSelected ? Qt.alpha(Services.Theme.accent, 0.45) : "transparent"

            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6

                MouseArea {
                    id: adapterMouse
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Services.Wifi.selectAdapter(adapterRow.modelData.ifname)

                    RowLayout {
                        anchors.fill: parent
                        spacing: 6

                        Text {
                            text: adapterRow.isManaged ? Services.Icons.wifi : Services.Icons.wifiOff
                            font.family: Services.Theme.fontSymbols
                            font.pixelSize: 11
                            color: adapterRow.isConnected
                                   ? Services.Theme.accent
                                   : (adapterRow.isManaged ? Services.Theme.textPrimary : Services.Theme.textDisabled)
                        }

                        Text {
                            text: adapterRow.modelData.label
                            font.pixelSize: 10
                            font.bold: adapterRow.isSelected
                            color: adapterRow.isManaged ? Services.Theme.textPrimary : Services.Theme.textDisabled
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: adapterRow.modelData.isUsb
                            implicitWidth: usbBadgeText.implicitWidth + 6
                            implicitHeight: 13
                            radius: 3
                            color: Qt.alpha(Services.Theme.accent, 0.18)

                            Text {
                                id: usbBadgeText
                                anchors.centerIn: parent
                                text: "USB"
                                font.pixelSize: 8
                                font.bold: true
                                color: Services.Theme.accent
                            }
                        }

                        Text {
                            text: !adapterRow.isManaged
                                  ? "Off"
                                  : (adapterRow.isConnected
                                     ? (adapterRow.modelData.connection || "Connected")
                                     : (adapterRow.modelData.state === "unavailable" ? "N/A" : "Ready"))
                            font.pixelSize: 9
                            color: adapterRow.isConnected ? Services.Theme.accent : Services.Theme.textDisabled
                            elide: Text.ElideRight
                            Layout.maximumWidth: 72
                        }
                    }
                }

                // Adapter Enable / Disable (managed yes/no) switch
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 14
                    radius: 7
                    color: adapterRow.isManaged
                           ? Services.Theme.accent
                           : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12))
                    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    Rectangle {
                        width: 10
                        height: 10
                        radius: 5
                        anchors.verticalCenter: parent.verticalCenter
                        x: adapterRow.isManaged ? parent.width - width - 2 : 2
                        color: adapterRow.isManaged ? Services.Theme.bgDeep : Services.Theme.textDisabled
                        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Services.Wifi.toggleAdapter(adapterRow.modelData.ifname)
                    }
                }
            }
        }
    }
}
