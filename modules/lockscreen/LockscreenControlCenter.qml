import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../services" as Services

Rectangle {
    id: root

    width: 356
    implicitHeight: mainCol.implicitHeight + 32
    radius: 20
    color: glassBg
    border.color: glassBorder
    border.width: 1
    clip: true

    // Glass tokens matching ControlCenter / Battery / Sysmon / Calendar
    readonly property bool glassDark: Services.Theme.isDark
    readonly property color glassBg: glassDark ? Qt.rgba(0.14, 0.14, 0.15, 0.70) : Qt.rgba(1, 1, 1, 0.72)
    readonly property color glassBorder: glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
    readonly property color tileBg: glassDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color tileBgHover: glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color tileBorder: glassDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)

    signal requestClose()

    property bool wifiExpanded: false
    property bool btExpanded: false
    property string wifiPasswordTarget: ""
    property string wifiPasswordInput: ""

    function close() {
        wifiExpanded = false
        btExpanded = false
        wifiPasswordTarget = ""
        wifiPasswordInput = ""
        root.requestClose()
    }

    // Modern Capsule Slider (Height 38px, filled track, icon inside)
    component ControlSlider: Rectangle {
        id: sliderRoot
        property string icon: ""
        property real value: 0
        signal moved(real newValue)

        Layout.fillWidth: true
        implicitHeight: 38
        radius: 12
        color: sliderMouse.containsMouse ? root.tileBgHover : root.tileBg
        border.color: root.tileBorder
        border.width: 1
        clip: true

        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Rectangle {
            id: fillBar
            height: parent.height
            radius: parent.radius
            color: sliderMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.08) : Services.Theme.accent
            width: Math.max(38, Math.min(parent.width, sliderRoot.value * parent.width))
            Behavior on width { NumberAnimation { duration: 80 } }
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        RowLayout {
            id: sliderContentRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            Item {
                id: sliderIconBox
                property string icon: sliderRoot.icon
                property string oldIcon: ""
                property color iconColor: (fillBar.width > (sliderIconBox.x + sliderContentRow.x + sliderIconBox.width / 2)) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                Behavior on iconColor { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                implicitWidth: mainIconText.implicitWidth
                implicitHeight: mainIconText.implicitHeight
                Layout.alignment: Qt.AlignVCenter

                onIconChanged: {
                    if (icon !== mainIconText.text) {
                        oldIcon = mainIconText.text
                        oldIconText.opacity = 1.0
                        mainIconText.text = icon
                        mainIconText.opacity = 0.0
                        sliderCrossFade.restart()
                    }
                }

                Component.onCompleted: mainIconText.text = icon

                Text {
                    id: oldIconText
                    anchors.centerIn: parent
                    text: sliderIconBox.oldIcon
                    font.family: Services.Theme.fontSymbols
                    font.pixelSize: 14
                    color: sliderIconBox.iconColor
                    opacity: 0.0
                    visible: opacity > 0
                }

                Text {
                    id: mainIconText
                    anchors.centerIn: parent
                    font.family: Services.Theme.fontSymbols
                    font.pixelSize: 14
                    color: sliderIconBox.iconColor
                    opacity: 1.0
                }

                ParallelAnimation {
                    id: sliderCrossFade
                    NumberAnimation { target: oldIconText; property: "opacity"; to: 0.0; duration: 220; easing.type: Easing.OutCubic }
                    NumberAnimation { target: mainIconText; property: "opacity"; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                id: percentText
                text: Math.round(sliderRoot.value * 100) + "%"
                font.family: Services.Theme.fontMono
                font.pixelSize: 11
                font.bold: true
                color: (fillBar.width > (percentText.x + sliderContentRow.x + percentText.width / 2)) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: sliderMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => sliderRoot.moved(Math.max(0, Math.min(1, mouse.x / width)))
            onPositionChanged: (mouse) => {
                if (pressed) sliderRoot.moved(Math.max(0, Math.min(1, mouse.x / width)))
            }
        }
    }

    component ControlCard: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        radius: Services.Theme.radiusLg
        color: root.tileBg
        border.color: root.tileBorder
        border.width: 1
        implicitHeight: inner.implicitHeight + 24

        ColumnLayout {
            id: inner
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    ColumnLayout {
        id: mainCol
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        anchors.margins: 16
        spacing: 12

        // ── Header Bar: Title, Battery Badge & Close ────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "Control Center"
                color: Services.Theme.textPrimary
                font.bold: true
                font.pixelSize: 15
                Layout.fillWidth: true
            }

            // Battery Info Badge (matching real ControlCenter)
            Rectangle {
                implicitHeight: 24
                implicitWidth: 58
                radius: 12
                color: root.tileBg
                border.color: Services.Theme.border
                border.width: 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: Services.Icons.powerIcon(Services.Power.charging, Services.Power.percentage * 100)
                        font.family: Services.Theme.fontSymbols
                        font.pixelSize: 12
                        color: Services.Power.charging ? Services.Theme.success : (Services.Power.isLow ? Services.Theme.danger : (Services.Power.isWarning ? Services.Theme.warning : (Services.PowerProfile.saverEnabled ? "#f59e0b" : Services.Theme.textPrimary)))
                    }
                    Text {
                        text: Math.round((Services.Power.percentage || 0) * 100) + "%"
                        font.family: Services.Theme.fontMono
                        font.pixelSize: 10
                        font.bold: true
                        color: Services.Power.isLow ? Services.Theme.danger : (Services.Power.isWarning ? Services.Theme.warning : (Services.PowerProfile.saverEnabled ? "#f59e0b" : Services.Theme.textSecondary))
                    }
                }
            }

            // Close Button
            Rectangle {
                width: 26; height: 26; radius: 13
                color: closeMouse.containsMouse ? root.tileBgHover : "transparent"
                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: Services.Icons.close
                    font.family: Services.Theme.fontSymbols
                    font.pixelSize: 11
                    color: closeMouse.containsMouse ? Services.Theme.textPrimary : Services.Theme.textTertiary
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }
            }
        }

        // ── Morphing Control Tiles Row (matching ControlCenter.qml) ─────────
        Item {
            id: morphingTilesRow
            Layout.fillWidth: true
            Layout.preferredHeight: (root.wifiExpanded || root.btExpanded) ? 260 : 72
            Layout.minimumHeight: 72
            Layout.maximumHeight: 260
            implicitHeight: 72
            clip: false
            Behavior on Layout.preferredHeight { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

            // ── Wi-Fi Tile ──────────────────────────────────────────────────
            Rectangle {
                id: wifiTile
                x: 0
                y: 0
                width: root.btExpanded ? 0 : (root.wifiExpanded ? parent.width : (parent.width - 10) / 2)
                height: parent.height
                enabled: !root.btExpanded
                radius: Services.Theme.radiusLg
                readonly property bool active: Services.Wifi.enabled
                color: active ? Qt.alpha(Services.Theme.accent, 0.2) : root.tileBg
                border.color: active ? Qt.alpha(Services.Theme.accent, 0.4) : root.tileBorder
                border.width: 1
                clip: true

                opacity: root.btExpanded ? 0 : 1

                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    // Header Bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Left Icon Circle
                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: wifiTile.active
                                ? (wifiIconMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.1) : Services.Theme.accent)
                                : (wifiIconMouse.containsMouse ? root.tileBgHover : Qt.alpha(Services.Theme.textPrimary, 0.08))
                            scale: wifiIconMouse.pressed ? 0.88 : (wifiIconMouse.containsMouse ? 1.06 : 1.0)
                            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            Services.WifiSignal {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                signalStrength: Services.Wifi.signalStrength
                                connected: Services.Wifi.connected
                                wifiEnabled: Services.Wifi.enabled
                                activeColor: Services.Wifi.enabled ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                            }

                            MouseArea {
                                id: wifiIconMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Services.Wifi.toggle()
                            }
                        }

                        // Expander Click Area
                        MouseArea {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.wifiExpanded = !root.wifiExpanded
                                if (root.wifiExpanded) {
                                    Services.Wifi.scan()
                                    root.btExpanded = false
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 4

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: root.wifiExpanded
                                            ? "Wi-Fi Networks"
                                            : (Services.Wifi.enabled ? (Services.Wifi.connected ? Services.Wifi.ssid : "Wi-Fi") : "Wi-Fi")
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        color: Services.Theme.textPrimary
                                    }
                                    Text {
                                        text: root.wifiExpanded
                                            ? (Services.Wifi.scanning ? "Scanning networks..." : (Services.Wifi.networks.length + " networks"))
                                            : (Services.Wifi.enabled ? (Services.Wifi.connected ? ("Connected • " + Services.Wifi.signalStrength + "%") : "On") : "Off")
                                        font.pixelSize: 10
                                        color: wifiTile.active ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }

                                // Refresh Button (when expanded)
                                Rectangle {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    radius: 13
                                    visible: opacity > 0.01
                                    opacity: root.wifiExpanded ? 1 : 0
                                    color: refreshWifiMouse.containsMouse ? root.tileBgHover : "transparent"
                                    Behavior on opacity { NumberAnimation { duration: 160 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: Services.Icons.refreshOrSpinIcon(Services.Wifi.scanning)
                                        font.family: Services.Theme.fontSymbols
                                        font.pixelSize: 11
                                        color: Services.Theme.textSecondary
                                    }
                                    MouseArea {
                                        id: refreshWifiMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.Wifi.scan()
                                    }
                                }

                                Text {
                                    text: Services.Icons.chevDown
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 9
                                    Layout.alignment: Qt.AlignVCenter
                                    color: wifiTile.active ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                    rotation: root.wifiExpanded ? 180 : 0
                                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: opacity > 0.01
                        opacity: root.wifiExpanded ? 0.5 : 0
                        Layout.fillWidth: true
                        height: 1
                        color: Services.Theme.border
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }

                    // Expanded Wi-Fi Network List
                    Flickable {
                        visible: opacity > 0.01
                        opacity: root.wifiExpanded ? 1 : 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: wifiCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                        ColumnLayout {
                            id: wifiCol
                            width: parent.width
                            spacing: 4

                            Text {
                                visible: !Services.Wifi.enabled
                                text: "Wi-Fi is turned off"
                                font.pixelSize: 11
                                color: Services.Theme.textDisabled
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Text {
                                visible: Services.Wifi.enabled && Services.Wifi.networks.length === 0 && !Services.Wifi.scanning
                                text: "No networks found"
                                font.pixelSize: 11
                                color: Services.Theme.textSecondary
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Repeater {
                                model: Services.Wifi.enabled ? Services.Wifi.networks : []
                                delegate: Rectangle {
                                    id: netRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: netRowCol.implicitHeight + 10
                                    radius: Services.Theme.radiusSm
                                    color: netMouse.containsMouse
                                        ? root.tileBgHover
                                        : (netRow.modelData.connected ? Qt.alpha(Services.Theme.accent, 0.2) : "transparent")

                                    property bool isPwOpen: root.wifiPasswordTarget !== "" && root.wifiPasswordTarget === (netRow.modelData ? netRow.modelData.ssid : "")

                                    ColumnLayout {
                                        id: netRowCol
                                        anchors { left: parent.left; right: parent.right; top: parent.top }
                                        anchors.margins: 5
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Services.WifiSignal {
                                                width: 18
                                                height: 18
                                                signalStrength: netRow.modelData.signal || 0
                                                connected: true
                                                wifiEnabled: true
                                                activeColor: netRow.modelData.connected ? Services.Theme.accent : Services.Theme.textPrimary
                                            }

                                            Text {
                                                text: netRow.modelData.ssid || "Hidden Network"
                                                font.pixelSize: 11
                                                font.bold: Boolean(netRow.modelData && netRow.modelData.connected)
                                                color: netRow.modelData.connected ? Services.Theme.accent : Services.Theme.textPrimary
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: Boolean(netRow.modelData && netRow.modelData.security && netRow.modelData.security.length > 0 && netRow.modelData.security !== "--")
                                                text: "󰌾"
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 10
                                                color: Services.Theme.textTertiary
                                            }

                                            Rectangle {
                                                visible: Boolean(netRow.modelData && netRow.modelData.connected)
                                                height: 18
                                                implicitWidth: conTxt.implicitWidth + 10
                                                radius: 9
                                                color: Qt.alpha(Services.Theme.accent, 0.22)
                                                Text {
                                                    id: conTxt
                                                    anchors.centerIn: parent
                                                    text: "Active"
                                                    font.pixelSize: 8
                                                    font.bold: true
                                                    color: Services.Theme.accent
                                                }
                                            }
                                        }

                                        // Inline Password Input
                                        ColumnLayout {
                                            visible: netRow.isPwOpen && !netRow.modelData.connected
                                            Layout.fillWidth: true
                                            spacing: 5

                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 28
                                                radius: 8
                                                color: root.tileBg
                                                border.color: pwInputBox.activeFocus ? Services.Theme.accent : root.tileBorder
                                                border.width: 1

                                                TextInput {
                                                    id: pwInputBox
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    text: root.wifiPasswordInput
                                                    echoMode: TextInput.Password
                                                    font.pixelSize: 11
                                                    color: Services.Theme.textPrimary
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    onTextChanged: root.wifiPasswordInput = text
                                                    Keys.onReturnPressed: {
                                                        Services.Wifi.connectNetwork(netRow.modelData.ssid, root.wifiPasswordInput)
                                                        root.wifiPasswordTarget = ""
                                                    }

                                                    Text {
                                                        anchors.fill: parent
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        text: "Enter Wi-Fi password..."
                                                        font.pixelSize: 10
                                                        color: Services.Theme.textDisabled
                                                        visible: pwInputBox.text.length === 0
                                                    }
                                                }
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    height: 24
                                                    radius: 6
                                                    color: root.tileBg
                                                    border.color: root.tileBorder
                                                    border.width: 1
                                                    Text { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: 9; color: Services.Theme.textSecondary; font.bold: true }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.wifiPasswordTarget = "" }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    height: 24
                                                    radius: 6
                                                    color: Services.Theme.accent
                                                    Text { anchors.centerIn: parent; text: "Connect"; font.pixelSize: 9; color: Services.Theme.bgOnAccent; font.bold: true }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            Services.Wifi.connectNetwork(netRow.modelData.ssid, root.wifiPasswordInput)
                                                            root.wifiPasswordTarget = ""
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: netMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        visible: !netRow.isPwOpen
                                        onClicked: {
                                            if (netRow.modelData.connected) return
                                            if (netRow.modelData.security && netRow.modelData.security.length > 0 && netRow.modelData.security !== "--") {
                                                root.wifiPasswordTarget = netRow.modelData.ssid
                                                root.wifiPasswordInput = ""
                                            } else {
                                                Services.Wifi.connectNetwork(netRow.modelData.ssid, "")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Bluetooth Tile ──────────────────────────────────────────────
            Rectangle {
                id: btTile
                x: root.btExpanded ? 0 : (root.wifiExpanded ? parent.width : ((parent.width - 10) / 2 + 10))
                y: 0
                width: root.wifiExpanded ? 0 : (root.btExpanded ? parent.width : (parent.width - 10) / 2)
                height: parent.height
                enabled: !root.wifiExpanded
                radius: Services.Theme.radiusLg
                readonly property bool active: Services.Bluetooth.enabled
                color: active ? Qt.alpha(Services.Theme.accent, 0.2) : root.tileBg
                border.color: active ? Qt.alpha(Services.Theme.accent, 0.4) : root.tileBorder
                border.width: 1
                clip: true

                opacity: root.wifiExpanded ? 0 : 1

                Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    // Header Bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Left Icon Circle
                        Rectangle {
                            width: 32; height: 32; radius: 16
                            color: btTile.active
                                ? (btIconMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.1) : Services.Theme.accent)
                                : (btIconMouse.containsMouse ? root.tileBgHover : Qt.alpha(Services.Theme.textPrimary, 0.08))
                            scale: btIconMouse.pressed ? 0.88 : (btIconMouse.containsMouse ? 1.06 : 1.0)
                            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: (Services.Bluetooth.enabled && Services.Bluetooth.hasConnectedDevice)
                                    ? Services.Icons.btDeviceIcon(Services.Bluetooth.connectedDeviceIcon, Services.Bluetooth.connectedDeviceName)
                                    : Services.Icons.bluetooth
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 16
                                color: btTile.active ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                            }

                            MouseArea {
                                id: btIconMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Services.Bluetooth.toggle()
                            }
                        }

                        // Expander Click Area
                        MouseArea {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.btExpanded = !root.btExpanded
                                if (root.btExpanded) {
                                    Services.Bluetooth.listDevices()
                                    root.wifiExpanded = false
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 4

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: root.btExpanded
                                            ? "Bluetooth Devices"
                                            : (Services.Bluetooth.enabled && Services.Bluetooth.hasConnectedDevice
                                                ? Services.Bluetooth.connectedDeviceName
                                                : "Bluetooth")
                                        font.pixelSize: 12
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        color: Services.Theme.textPrimary
                                    }
                                    Text {
                                        text: root.btExpanded
                                            ? (Services.Bluetooth.refreshing ? "Searching..." : (Services.Bluetooth.devices.length + " paired"))
                                            : (Services.Bluetooth.enabled
                                                ? (Services.Bluetooth.hasConnectedDevice
                                                    ? (Services.Bluetooth.connectedDeviceBattery >= 0
                                                        ? ("Connected • " + Services.Bluetooth.connectedDeviceBattery + "%")
                                                        : "Connected")
                                                    : "On")
                                                : "Off")
                                        font.pixelSize: 10
                                        color: btTile.active ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }

                                // Scan Button (when expanded)
                                Rectangle {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    radius: 13
                                    visible: opacity > 0.01
                                    opacity: root.btExpanded ? 1 : 0
                                    color: scanBtMouse.containsMouse ? root.tileBgHover : "transparent"
                                    Behavior on opacity { NumberAnimation { duration: 160 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: Services.Icons.refreshOrSpinIcon(Services.Bluetooth.scanning)
                                        font.family: Services.Theme.fontSymbols
                                        font.pixelSize: 11
                                        color: Services.Theme.textSecondary
                                    }
                                    MouseArea {
                                        id: scanBtMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.Bluetooth.toggleScan()
                                    }
                                }

                                Text {
                                    text: Services.Icons.chevDown
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 9
                                    Layout.alignment: Qt.AlignVCenter
                                    color: btTile.active ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                    rotation: root.btExpanded ? 180 : 0
                                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: opacity > 0.01
                        opacity: root.btExpanded ? 0.5 : 0
                        Layout.fillWidth: true
                        height: 1
                        color: Services.Theme.border
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }

                    // Expanded Bluetooth Device List
                    Flickable {
                        visible: opacity > 0.01
                        opacity: root.btExpanded ? 1 : 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: btCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                        ColumnLayout {
                            id: btCol
                            width: parent.width
                            spacing: 4

                            Text {
                                visible: !Services.Bluetooth.enabled
                                text: "Bluetooth is turned off"
                                font.pixelSize: 11
                                color: Services.Theme.textDisabled
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Text {
                                visible: Services.Bluetooth.enabled && Services.Bluetooth.devices.length === 0
                                text: "No paired devices"
                                font.pixelSize: 11
                                color: Services.Theme.textSecondary
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Repeater {
                                model: Services.Bluetooth.enabled ? Services.Bluetooth.devices : []
                                delegate: Rectangle {
                                    id: btRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: Services.Theme.radiusSm
                                    color: btRowMouse.containsMouse
                                        ? root.tileBgHover
                                        : (btRow.modelData.connected ? Qt.alpha(Services.Theme.accent, 0.2) : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 8

                                        Text {
                                            text: Services.Icons.btDeviceIcon(btRow.modelData.icon, btRow.modelData.name)
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 13
                                            color: btRow.modelData.connected ? Services.Theme.accent : Services.Theme.textPrimary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: btRow.modelData.name || btRow.modelData.mac
                                                font.pixelSize: 11
                                                font.bold: btRow.modelData.connected
                                                color: btRow.modelData.connected ? Services.Theme.accent : Services.Theme.textPrimary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: btRow.modelData.connected
                                                    ? ((btRow.modelData.battery !== undefined && btRow.modelData.battery >= 0)
                                                        ? ("Connected • " + btRow.modelData.battery + "%")
                                                        : "Connected")
                                                    : "Paired"
                                                font.pixelSize: 8
                                                color: Services.Theme.textSecondary
                                            }
                                        }

                                        Rectangle {
                                            height: 20
                                            implicitWidth: btConBtnTxt.implicitWidth + 12
                                            radius: 10
                                            color: btRow.modelData.connected ? Qt.alpha(Services.Theme.accent, 0.22) : root.tileBg
                                            border.color: btRow.modelData.connected ? "transparent" : root.tileBorder
                                            border.width: 1

                                            Text {
                                                id: btConBtnTxt
                                                anchors.centerIn: parent
                                                text: btRow.modelData.connected ? "Disconnect" : "Connect"
                                                font.pixelSize: 8
                                                font.bold: true
                                                color: btRow.modelData.connected ? Services.Theme.accent : Services.Theme.textSecondary
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: btRowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (btRow.modelData.connected) {
                                                Services.Bluetooth.disconnectDevice(btRow.modelData.mac)
                                            } else {
                                                Services.Bluetooth.connectDevice(btRow.modelData.mac)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Sliders Card: Volume & Brightness ───────────────────────────────
        ControlCard {
            ControlSlider {
                icon: Services.Icons.volumeIcon(Services.Audio.volume || 0, Services.Audio.muted)
                value: Services.Audio.muted ? 0 : (Services.Audio.volume || 0)
                onMoved: (val) => Services.Audio.setVolume(val)
            }

            ControlSlider {
                icon: Services.Icons.brightnessIcon(Services.Brightness.value || 0)
                value: Services.Brightness.value || 0
                onMoved: (val) => Services.Brightness.setValue(val)
            }
        }
    }
}
