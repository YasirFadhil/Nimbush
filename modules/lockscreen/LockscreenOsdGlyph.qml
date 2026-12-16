import QtQuick
import "../../services" as Services

// Lives inside lockIsland's masterMorphIcon. Provides the OSD "face" of that
// morphing element: the bubble fill and the event icon that blooms out of the
// spot where the lock glyph was.
//
// `progress` is masterMorphIcon.osdProgress (same OutBack spring as faceProgress /
// peekProgress, so it moves in lock-step with the island shell).
Item {
    id: g
    required property var osd
    property real progress: 0.0

    readonly property real clamped: Math.max(0.0, Math.min(1.0, progress))

    // Bubble fill grows in as the bare glyph becomes a bubble
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(Services.Theme.surfaceVariant, g.clamped)
    }

    // Event icon: emerges once the lock glyph is about a third dissolved
    Item {
        id: eventLayer
        anchors.fill: parent
        opacity: Math.max(0.0, Math.min(1.0, (g.progress - 0.20) / 0.60))

        property real punch: 1.0
        scale: (0.55 + 0.45 * g.clamped) * punch

        SequentialAnimation {
            id: punchAnim
            NumberAnimation { target: eventLayer; property: "punch"; to: 1.15; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: eventLayer; property: "punch"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        }

        Text {
            id: slotA
            anchors.centerIn: parent
            text: g.osd.glyph
            font.family: Services.Theme.fontSymbols
            font.pixelSize: 15
            color: g.osd.tint
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
        Text {
            id: slotB
            anchors.centerIn: parent
            text: ""
            font.family: Services.Theme.fontSymbols
            font.pixelSize: 15
            color: g.osd.tint
            opacity: 0.0
            scale: 0.4
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        // Red cross over the keyboard icon when Caps Lock goes off
        Text {
            anchors.centerIn: parent
            text: "✕"
            font.family: Services.Theme.fontSymbols
            font.pixelSize: 12
            font.bold: true
            color: Services.Theme.danger
            readonly property bool crossed: g.osd.kind === "caps" && !g.osd.capsLockOn
            opacity: crossed ? 1.0 : 0.0
            scale: crossed ? 1.0 : 0.1
            rotation: crossed ? 0 : -45
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on rotation { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        }
    }

    // Two-slot crossfade when the glyph changes while the OSD is open
    // (volume -> brightness, or the volume icon changing level)
    property string currentGlyph: osd.glyph
    property color currentColor: osd.tint
    property bool useSlotA: true

    onCurrentGlyphChanged: {
        if (!osd.shown) {
            // not visible: set directly, no animation
            slotA.text = currentGlyph; slotA.opacity = 1; slotA.scale = 1
            slotB.opacity = 0; slotB.scale = 0.4
            useSlotA = true
            return
        }
        punchAnim.restart()
        if (useSlotA) {
            slotB.text = currentGlyph
            slotB.color = currentColor
            slotAOut.restart(); slotBIn.restart()
            useSlotA = false
        } else {
            slotA.text = currentGlyph
            slotA.color = currentColor
            slotBOut.restart(); slotAIn.restart()
            useSlotA = true
        }
    }
    onCurrentColorChanged: (useSlotA ? slotA : slotB).color = currentColor

    ParallelAnimation {
        id: slotAIn
        NumberAnimation { target: slotA; property: "opacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: slotA; property: "scale"; from: 0.4; to: 1.0; duration: 260; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: slotAOut
        NumberAnimation { target: slotA; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InQuad }
        NumberAnimation { target: slotA; property: "scale"; to: 0.4; duration: 160; easing.type: Easing.InQuad }
    }
    ParallelAnimation {
        id: slotBIn
        NumberAnimation { target: slotB; property: "opacity"; from: 0.0; to: 1.0; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: slotB; property: "scale"; from: 0.4; to: 1.0; duration: 260; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: slotBOut
        NumberAnimation { target: slotB; property: "opacity"; to: 0.0; duration: 160; easing.type: Easing.InQuad }
        NumberAnimation { target: slotB; property: "scale"; to: 0.4; duration: 160; easing.type: Easing.InQuad }
    }
}
