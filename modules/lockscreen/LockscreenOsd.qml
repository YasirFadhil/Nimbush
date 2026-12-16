import QtQuick
import "../../services" as Services

// Logic + data for the lockscreen OSD. No visuals of its own.
//
// The OSD is drawn by the lock island itself (Lockscreen.qml, lockIsland): it is
// just a third island state next to Face ID and "Device Locked" peek, using the
// same masterMorphIcon / shell Behaviors, so the lock glyph morphs into the OSD
// icon exactly like it morphs into the Face ID glyph.
//
// Lives INSIDE the lock surface: the normal shell OSD window is not visible
// while the session is locked.
Item {
    id: osd
    visible: false
    width: 0
    height: 0

    // ── Inputs (wired from Lockscreen.qml) ──────────────────────────────────
    property bool lockActive: false      // locked + revealed + not unlocking
    property bool suppressed: false      // island busy (Face ID / peek) or CC open
    property bool capsLockOn: false
    property int holdMs: 2000

    // ── State ───────────────────────────────────────────────────────────────
    property string kind: ""             // volume | brightness | charging | battery | caps
    property bool shown: false
    property bool armed: false           // false during the settle period after lock

    // ── Live data ───────────────────────────────────────────────────────────
    readonly property real vol: Services.Audio ? (Services.Audio.volume || 0) : 0
    readonly property bool muted: Services.Audio ? !!Services.Audio.muted : false
    readonly property real bright: Services.Brightness ? (Services.Brightness.value || 0) : 0
    readonly property real pct: Services.Power ? (Services.Power.percentage || 0) : 0
    readonly property bool charging: Services.Power ? !!Services.Power.charging : false

    readonly property bool hasBar: kind === "volume" || kind === "brightness"

    readonly property real barValue: {
        if (kind === "volume") return muted ? 0 : vol
        if (kind === "brightness") return bright
        return 0
    }

    readonly property color tint: {
        if (kind === "volume") return muted ? Services.Theme.danger : Services.Theme.accent
        if (kind === "battery") return Services.Theme.danger
        if (kind === "charging") return charging ? Services.Theme.success : Services.Theme.accent
        if (kind === "caps") return capsLockOn ? Services.Theme.warning : Services.Theme.textSecondary
        return Services.Theme.accent
    }

    readonly property string glyph: {
        if (kind === "volume")
            return Services.Icons.volumeIcon(vol, muted, !!(Services.Audio && Services.Audio.isHeadphone), !!(Services.Audio && Services.Audio.isTws))
        if (kind === "brightness") return Services.Icons.brightnessIcon(bright)
        if (kind === "charging" || kind === "battery") return Services.Icons.powerIcon(charging, Math.round(pct * 100))
        if (kind === "caps") return Services.Icons.keyboard
        return ""
    }

    readonly property string title: {
        if (kind === "volume") return muted ? "Audio Muted" : "Volume"
        if (kind === "brightness") return "Brightness"
        if (kind === "charging") return charging ? "Charging" : "Unplugged"
        if (kind === "battery") return "Low Battery"
        if (kind === "caps") return capsLockOn ? "Caps Lock On" : "Caps Lock Off"
        return ""
    }

    // Second line for the non-bar kinds (bar kinds show the bar instead)
    readonly property string detail: {
        if (kind === "charging") return Math.round(pct * 100) + "%"
        if (kind === "battery") return Math.round(pct * 100) + "% remaining"
        return ""
    }

    readonly property string valueText: {
        if (kind === "volume") return muted ? "Muted" : Math.round(vol * 100) + "%"
        if (kind === "brightness") return Math.round(bright * 100) + "%"
        return ""
    }

    // ── Island target size for this state ───────────────────────────────────
    readonly property real openHeight: 54

    TextMetrics { id: tmTitle; text: osd.title; font.pixelSize: 12; font.bold: true }
    TextMetrics { id: tmDetail; text: osd.detail; font.pixelSize: 10 }

    // Same sizing rule as the desktop island's sysHud: 62 + text + 8, clamped 180..320
    readonly property real adaptiveWidth: Math.min(320, Math.max(180, Math.ceil(62 + Math.max(tmTitle.advanceWidth, tmDetail.advanceWidth) + 8)))
    readonly property real openWidth: hasBar ? 244 : adaptiveWidth

    // ── Logic ───────────────────────────────────────────────────────────────
    function trigger(k) {
        if (!armed || suppressed) return
        kind = k
        shown = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: osd.holdMs
        repeat: false
        onTriggered: osd.shown = false
    }

    // Services emit change signals while the lock surface is still being built
    // (and Brightness/Audio can re-sync on lock). Ignore everything until the
    // lockscreen has settled.
    Timer {
        id: armTimer
        interval: 900
        repeat: false
        onTriggered: osd.armed = true
    }

    onLockActiveChanged: {
        if (lockActive) {
            armTimer.restart()
        } else {
            armTimer.stop()
            hideTimer.stop()
            armed = false
            shown = false
        }
    }

    onSuppressedChanged: {
        if (suppressed) {
            hideTimer.stop()
            shown = false
        }
    }

    onCapsLockOnChanged: trigger("caps")

    Connections {
        target: Services.Audio
        ignoreUnknownSignals: true
        function onVolumeChanged() { osd.trigger("volume") }
        function onMutedChanged() { osd.trigger("volume") }
    }

    Connections {
        target: Services.Brightness
        ignoreUnknownSignals: true
        function onValueChanged() { osd.trigger("brightness") }
    }

    Connections {
        target: Services.Power
        ignoreUnknownSignals: true
        function onChargingChanged() { osd.trigger("charging") }
        function onIsLowChanged() { if (Services.Power.isLow) osd.trigger("battery") }
    }
}
