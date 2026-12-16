import QtQuick
import QtQuick.Layouts
import "../../services" as Services

// Title / bar / detail of the lockscreen OSD. Instantiated inside lockIsland's
// contentLabelsOverlay with anchors.fill: parent, so `clip` trims it to the
// island while the shell is still growing.
//
// Same idea as peekTextGroup: the block unfurls from behind the bubble
// (slides a few px while fading in), laid out at its FINAL width so nothing
// reflows during the morph.
Item {
    id: t
    required property var osd
    property real progress: 0.0              // masterMorphIcon.osdProgress

    readonly property real clamped: Math.max(0.0, Math.min(1.0, progress))

    clip: true
    opacity: Math.max(0.0, Math.min(1.0, (progress - 0.35) / 0.50))
    visible: opacity > 0.01

    Item {
        id: inner
        // 10 inset + 32 bubble + 10 gap = 52 at rest-open; starts 12px tucked behind the bubble
        x: 40 + 12 * t.clamped
        anchors.verticalCenter: parent.verticalCenter
        width: t.osd.openWidth - 52 - 16
        height: col.implicitHeight
        scale: 0.88 + 0.12 * t.clamped
        transformOrigin: Item.Left

        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: t.osd.hasBar ? 5 : 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: t.osd.title
                    color: Services.Theme.textPrimary
                    font.pixelSize: 12
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    visible: t.osd.hasBar
                    text: t.osd.valueText
                    color: Services.Theme.textSecondary
                    font.family: Services.Theme.fontMono
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            // Progress bar (volume / brightness)
            Rectangle {
                visible: t.osd.hasBar
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                radius: 2
                color: Qt.rgba(Services.Theme.textPrimary.r, Services.Theme.textPrimary.g, Services.Theme.textPrimary.b, 0.16)

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Math.max(0, Math.min(1, t.osd.barValue))
                    color: t.osd.tint
                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
            }

            // Detail line (charging / low battery)
            Text {
                visible: !t.osd.hasBar && t.osd.detail.length > 0
                text: t.osd.detail
                color: Services.Theme.textSecondary
                font.pixelSize: 10
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
