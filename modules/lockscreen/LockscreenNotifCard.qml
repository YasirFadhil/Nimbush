import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../services" as Services
import "../common" as Common

// Lockscreen notification card: display + dismiss only (no actions, no inline reply).
Rectangle {
    id: card

    property var notifItem
    property bool clickable: false
    property real forcedHeight: -1
    property real contentOpacity: 1.0
    // false = card removes itself directly; true = parent plays its own exit animation on dismissRequested
    property bool externalDismiss: false
    // low-pass smoothing for opacity/color changes; parent turns it off while a morph is running
    property bool smoothContent: true
    property real surfaceOpacity: isDark ? 0.86 : 0.88
    signal activated()
    signal dismissRequested()
    readonly property bool isDark: Services.Theme.isDark
    readonly property bool isCritical: notifItem ? notifItem.urgency === 2 : false

    implicitHeight: cardContent.implicitHeight + 20
    height: forcedHeight > 0 ? forcedHeight : implicitHeight
    radius: 16
    clip: true
    color: isDark ? Qt.rgba(0.14, 0.14, 0.15, surfaceOpacity) : Qt.rgba(1, 1, 1, surfaceOpacity)
    border.color: isCritical ? Services.Theme.danger : (isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12))
    border.width: 1
    Behavior on color { enabled: card.smoothContent; ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

    function resolveSource(p) {
        if (!p) return ""
        if (p.startsWith("file://") || p.startsWith("http://") || p.startsWith("https://") || p.startsWith("image://"))
            return p
        if (p.startsWith("/"))
            return "file://" + p
        if (Services.SystemTheme) {
            const res = Services.SystemTheme.getIcon(p)
            if (res && res.length > 0) return res
        }
        const qp = Quickshell.iconPath(p, true)
        return (qp && qp.startsWith("/")) ? ("file://" + qp) : (qp || "")
    }

    // Tap anywhere on the card (below the dismiss button) -> activated()
    MouseArea {
        anchors.fill: parent
        enabled: card.clickable
        cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: card.activated()
    }

    // Critical accent bar
    Rectangle {
        visible: card.isCritical
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 3.5
        radius: 2
        color: Services.Theme.danger
    }

    ColumnLayout {
        id: cardContent
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 6
        opacity: card.contentOpacity
        Behavior on opacity { enabled: card.smoothContent; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Header: icon, app name, device pill, dismiss
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                Layout.alignment: Qt.AlignVCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: card.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
                    border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
                    border.width: 1
                    visible: cardIcon.status !== Image.Ready

                    Text {
                        anchors.centerIn: parent
                        text: (card.notifItem ? (card.notifItem.appName || "?") : "?").charAt(0).toUpperCase()
                        color: Services.Theme.textPrimary
                        font.bold: true
                        font.pixelSize: 10
                    }
                }

                Common.IconImage {
                    id: cardIcon
                    anchors.fill: parent
                    sourceSize: 32
                    source: card.resolveSource(card.notifItem ? (card.notifItem.appIcon || "") : "")
                }
            }

            Text {
                text: (card.notifItem && card.notifItem.appName) ? card.notifItem.appName : "Notification"
                color: Services.Theme.textDisabled
                font.pixelSize: 10
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            // Origin device pill (phone notifications)
            Rectangle {
                visible: card.notifItem && card.notifItem.isKdeConnect
                implicitWidth: devTxt.implicitWidth + 8
                implicitHeight: 15
                radius: 4
                color: Qt.rgba(1, 1, 1, 0.08)
                border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
                border.width: 1
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: devTxt
                    anchors.centerIn: parent
                    text: (card.notifItem && card.notifItem.originDevice) ? card.notifItem.originDevice : "Phone"
                    color: Services.Theme.textDisabled
                    font.pixelSize: 8
                    font.bold: true
                }
            }

            // Dismiss
            Rectangle {
                width: 18
                height: 18
                radius: 5
                color: closeMouse.containsMouse ? Services.Theme.danger : "transparent"
                scale: closeMouse.pressed ? 0.88 : (closeMouse.containsMouse ? 1.15 : 1.0)
                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                Text {
                    anchors.centerIn: parent
                    text: "\u00d7"
                    font.pixelSize: 14
                    font.bold: true
                    color: closeMouse.containsMouse ? Services.Theme.white : Services.Theme.textDisabled
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.externalDismiss) {
                            card.dismissRequested()
                        } else if (card.notifItem && card.notifItem.notifId !== undefined) {
                            Services.Notifications.dismiss(card.notifItem.notifId)
                        }
                    }
                }
            }
        }

        // Content: thumbnail + summary + body
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Image {
                id: cardThumb
                readonly property string imgPath: card.notifItem ? (card.notifItem.image || "") : ""
                visible: imgPath.length > 0 && status === Image.Ready && source.toString().length > 0
                Layout.preferredWidth: visible ? 30 : 0
                Layout.preferredHeight: visible ? 30 : 0
                Layout.alignment: Qt.AlignTop
                source: card.resolveSource(imgPath)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                sourceSize: Qt.size(60, 60)
                clip: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    visible: card.notifItem && (card.notifItem.summary || "").length > 0
                    text: card.notifItem ? Services.Notifications.cleanNotificationText(card.notifItem.summary || "") : ""
                    color: Services.Theme.textPrimary
                    font.bold: true
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                Text {
                    visible: card.notifItem && (card.notifItem.body || "").length > 0
                    text: card.notifItem ? Services.Notifications.cleanNotificationText(card.notifItem.body || "") : ""
                    color: Services.Theme.textSecondary
                    font.pixelSize: 11
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
