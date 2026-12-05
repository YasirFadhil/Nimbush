import QtQuick
import QtQuick.Effects
import "../../services" as Services

Item {
    id: root

    property url source
    property int sourceSize: 128
    property bool allowTint: true

    // Expose Image status for fallback handling in Launcher, Dock, etc.
    readonly property alias status: originalIcon.status

    readonly property bool isDark:
        Services.Theme ? Services.Theme.isDark : true

    readonly property bool tintEnabled:
        root.allowTint && (Services.Config ? Services.Config.iconTintEnabled : false)

    readonly property real tintIntensity:
        Services.Config ? Math.max(0, Math.min(1, Services.Config.iconTintIntensity)) : 0.85

    readonly property string colorMode: {
        const m = Services.Config && Services.Config.iconColorMode ? Services.Config.iconColorMode : "duotone"
        if (m === "apple" || m === "badge") return "duotone"
        return m
    }

    readonly property string colorSource:
        Services.Config && Services.Config.iconColorSource
            ? Services.Config.iconColorSource
            : "accent"

    readonly property bool effectActive:
        root.tintEnabled && root.tintIntensity > 0.001

    readonly property color targetPrimaryColor: {
        if (!Services.Config)
            return Services.Theme ? Services.Theme.accent : "#ffffff"

        if (root.colorSource === "matugen") {
            return root.isDark
                ? Services.Config.matugenDarkPrimary
                : Services.Config.matugenLightPrimary
        }
        if (root.colorSource === "secondary") {
            return root.isDark
                ? Services.Config.matugenDarkSecondary
                : Services.Config.matugenLightSecondary
        }
        if (root.colorSource === "custom") {
            const c = Services.Config.iconCustomColor
            if (c && typeof c === "string" && c.startsWith("#"))
                return c
        }
        // "accent" (default): follows Theme.accent (automatically Matugen when useMatugen is enabled)
        return Services.Theme ? Services.Theme.accent : Services.Config.accentColor
    }

    property color primaryColor: targetPrimaryColor

    Behavior on primaryColor {
        ColorAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }

    // Balanced, rich tone so pastel Matugen colors (e.g. high-lightness primary) don't wash out to grey
    readonly property color vividColor: {
        const c = root.primaryColor
        if (c.hslSaturation > 0.04) {
            const s = Math.min(1.0, Math.max(0.55, c.hslSaturation * 1.15))
            const l = root.isDark
                ? Math.min(0.72, Math.max(0.48, c.hslLightness))
                : Math.min(0.48, Math.max(0.28, c.hslLightness))
            return Qt.hsla(c.hslHue, s, l, 1.0)
        }
        return c
    }

    readonly property color shadowColor: {
        if (root.isDark) {
            return Qt.tint("#141418", Qt.rgba(root.vividColor.r, root.vividColor.g, root.vividColor.b, 0.34))
        }
        return Qt.darker(root.vividColor, 1.48)
    }

    readonly property color highlightColor: {
        return root.isDark
            ? Qt.lighter(root.vividColor, 1.16)
            : root.vividColor
    }

    implicitWidth: 48
    implicitHeight: 48

    visible: originalIcon.status === Image.Ready
        && originalIcon.source.toString().length > 0

    // Base icon image: visible directly when coloring is off or partially blended
    Image {
        id: originalIcon

        anchors.fill: parent
        source: root.source

        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true

        sourceSize: Qt.size(
            Math.min(256, Math.max(128, root.sourceSize * 2)),
            Math.min(256, Math.max(128, root.sourceSize * 2))
        )

        visible: !root.effectActive
            || (root.colorMode !== "tinted" && root.tintIntensity < 0.999)
    }

    // Mode 1: Duotone (dimensional 2-tone Matugen coloring with soft depth, strictly follows icon alpha)
    Item {
        anchors.fill: parent
        visible: root.effectActive && root.colorMode === "duotone"
        opacity: root.tintIntensity

        MultiEffect {
            anchors.fill: parent
            source: originalIcon

            saturation: 0.0
            contrast: 0.12
            brightness: -0.10
            colorization: 1.0
            colorizationColor: root.shadowColor

            shadowEnabled: true
            shadowColor: root.isDark ? "#88000000" : "#35000000"
            shadowBlur: 0.18
            shadowVerticalOffset: 1
        }

        MultiEffect {
            anchors.fill: parent
            source: originalIcon

            saturation: 0.0
            contrast: 0.45
            brightness: 0.06
            colorization: 1.0
            colorizationColor: root.highlightColor
            opacity: 0.90
        }
    }

    // Mode 2: Vivid (rich saturated Matugen/theme coloring with subtle depth)
    MultiEffect {
        anchors.fill: parent
        source: originalIcon
        visible: root.effectActive && root.colorMode === "vivid"
        opacity: root.tintIntensity

        saturation: 0.0
        contrast: 0.34
        brightness: root.isDark ? 0.02 : -0.04
        colorization: 1.0
        colorizationColor: root.highlightColor

        shadowEnabled: true
        shadowColor: root.isDark ? "#75000000" : "#30000000"
        shadowBlur: 0.18
        shadowVerticalOffset: 1
    }

    // Mode 3: Crisp Monochrome
    MultiEffect {
        anchors.fill: parent
        source: originalIcon
        visible: root.effectActive && root.colorMode === "monochrome"
        opacity: root.tintIntensity

        saturation: 0.0
        contrast: 0.24
        brightness: root.isDark ? 0.04 : -0.04
        colorization: 1.0
        colorizationColor: root.primaryColor
    }

    // Mode 4: Soft Tint (preserves original icon character while shifting hue)
    MultiEffect {
        anchors.fill: parent
        source: originalIcon
        visible: root.effectActive && root.colorMode === "tinted"

        saturation: 0.0
        contrast: 0.08 * root.tintIntensity
        colorization: 0.68 * root.tintIntensity
        colorizationColor: root.vividColor
    }
}
