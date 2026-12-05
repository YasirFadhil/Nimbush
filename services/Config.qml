pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Services

Singleton {
    id: root

    // ── Appearance Properties ────────────────────────────────────────────────
    property string themeMode: "dark"             // "dark" | "light" | "auto"
    property string accentColor: "#d4d4d4"        // Hex string
    property string accentName: "Graphite"        // Human readable name
    property int cornerRadius: 16                 // 8 | 12 | 16 | 20 | 24
    property real uiScale: 1.0                    // 0.9 (compact) | 1.0 (normal) | 1.15 (large)
    property bool useMatugen: false
    property bool iconTintEnabled: false
    property real iconTintIntensity: 0.85
    property string iconColorMode: "duotone"      // "duotone" | "vivid" | "monochrome" | "tinted"
    property string iconColorSource: "accent"     // "accent" | "matugen" | "secondary" | "custom"
    property string iconCustomColor: "#89b4fa"    // Hex string when iconColorSource === "custom"
    property string fontFamily: "Liga SFMono Nerd Font, monospace"
    property string fontMono: "Liga SFMono Nerd Font, monospace"
    property string fontDisplay: "SF Pro Display, Inter, Sans-Serif"
    property real glassOpacity: 0.85              // 0.70 | 0.85 | 0.98
    property string performanceMode: "auto"       // "auto" | "normal" | "balanced" | "critical"

    // ── Matugen Extracted Colors ─────────────────────────────────────────────
    property string matugenDarkPrimary: "#ffb599"
    property string matugenLightPrimary: "#8e4c32"
    property string matugenDarkSecondary: "#e7beaf"
    property string matugenLightSecondary: "#77574b"
    property string matugenDarkSurface: "#1a110e"
    property string matugenLightSurface: "#fff8f6"
    property string matugenDarkOnPrimary: "#552009"
    property string matugenLightOnPrimary: "#ffffff"
    property bool matugenGenerating: false

    // ── Bar & Widgets Customization ──────────────────────────────────────────
    property string barPosition: "top"            // "top" | "bottom"
    property string barStyle: "islands"           // "islands" | "floating" | "unified" | "minimal"
    property bool barFloating: false
    property bool showWorkspaces: true
    property bool showSysTray: true
    property bool showSysmonTray: true
    property bool showVolumeTray: true
    property bool showBatteryTray: true
    property bool showControlCenterTray: true
    property bool showClockTray: true
    property bool clock24h: true
    property bool clockShowSeconds: false
    property bool clockShowDate: true
    property string clockDateFormat: "short"      // "short" | "full"
    property string islandStyle: "expanded"       // "expanded" | "compact" | "minimal" | "hidden"
    property bool islandCavaWave: true            // Live CAVA audio spectrum visualizer
    property bool islandSysHud: true              // System HUD alerts (volume, mute, charging, camera)
    property bool islandNotifs: true              // Notification popups in the island
    property bool islandDropSend: true            // Drag-and-drop file sharing onto the island
    property bool islandAllowOnLockscreen: true   // Keep island active on lockscreen
    property string workspaceStyle: "pills"       // "pills" | "numbers" | "dots" | "icons"
    property bool workspaceShowAll: true
    property string barMonitorMode: "all"         // "all" | "primary" | "custom"
    property var barMonitorsList: []              // string[] of monitor names e.g. ["eDP-1", "DP-1"]

    property var barScreens: Quickshell.screens || []

    function updateBarScreens() {
        if (!Quickshell.screens || Quickshell.screens.length === 0) {
            if (barScreens && barScreens.length > 0) barScreens = []
            return
        }
        var next = Quickshell.screens
        if (barMonitorMode === "all") {
            next = Quickshell.screens
        } else if (barMonitorMode === "primary") {
            var prim = ""
            if (Services.Compositor && Services.Compositor.monitorsList && Services.Compositor.monitorsList.length > 0) {
                var f = Services.Compositor.monitorsList.find(m => m.focused)
                prim = f ? f.name : Services.Compositor.monitorsList[0].name
            }
            var target = null
            for (var j = 0; j < Quickshell.screens.length; j++) {
                if (Quickshell.screens[j] && Quickshell.screens[j].name === prim) {
                    target = Quickshell.screens[j]
                    break
                }
            }
            if (!target && Quickshell.screens[0]) target = Quickshell.screens[0]
            next = target ? [target] : []
        } else if (barMonitorMode === "custom") {
            var list = barMonitorsList || []
            var res = []
            for (var k = 0; k < Quickshell.screens.length; k++) {
                var sc = Quickshell.screens[k]
                if (sc && list.indexOf(sc.name) !== -1) {
                    res.push(sc)
                }
            }
            next = res.length > 0 ? res : (Quickshell.screens[0] ? [Quickshell.screens[0]] : [])
        }

        // Only update if screens array actually changed to avoid triggering Variants rebuild
        if (!barScreens || barScreens.length !== next.length) {
            barScreens = next
            return
        }
        for (var i = 0; i < next.length; i++) {
            if (barScreens[i] !== next[i]) {
                barScreens = next
                return
            }
        }
    }

    onBarMonitorModeChanged: updateBarScreens()
    onBarMonitorsListChanged: updateBarScreens()

    Connections {
        target: Services.Compositor
        function onMonitorsListChanged() {
            if (root.barMonitorMode === "primary") {
                root.updateBarScreens()
            }
        }
    }

    // ── Dashboard & Weather ──────────────────────────────────────────────────
    property string dashboardWidget: "weather"    // "weather" | "wallpaper" | "both"
    property string weatherLocationMode: "auto"   // "auto" | "custom"
    property string weatherCustomCity: ""
    property string weatherUnit: "celsius"        // "celsius" | "fahrenheit"
    property bool weatherAutoRefresh: true
    property bool dashboardShowMetrics: true
    property bool dashboardShowSpecs: true
    property bool dashboardShowActions: true
    property string dashboardMetricsStyle: "cards" // "cards" | "minimal"

    // ── Sound & Feedback ─────────────────────────────────────────────────────
    property bool soundFeedback: true
    property bool soundVolumeFeedback: true
    property bool soundWorkspaceFeedback: true
    property bool soundNotifFeedback: true
    property bool soundUiFeedback: true

    // ── Notifications ────────────────────────────────────────────────────────
    property int notificationTimeout: 5           // in seconds
    property int notificationRetentionDays: 7     // 1 to 7 days
    property bool dndEnabled: false
    property string notificationPosition: "top_right" // "top_right" | "top_center" | "top_left" | "bottom_right"
    property bool notificationShowInFullscreen: false
    property bool notificationSplitKdeApps: true

    // ── Application Dock ─────────────────────────────────────────────────────
    property bool dockEnabled: true
    property string dockPosition: "bottom"        // "bottom" | "left" | "right"
    property bool dockAutoHide: false
    property int dockIconSize: 48                 // 36 | 44 | 48 | 56 | 64
    property bool dockMagnification: true
    property real dockMagnificationScale: 1.35    // 1.1 to 1.8
    property bool dockShowIndicators: true
    property string dockIndicatorStyle: "dot"     // "dot" | "line" | "pill" | "glow"
    property bool dockShowTooltips: true
    property bool dockShowWindowCount: true
    property bool dockBounceOnClick: true
    property bool dockShowSeparator: true
    property int dockFloatingDistance: 6          // 0 | 6 | 12 | 18
    property string dockMonitorMode: "all"        // "all" | "primary"
    property var dockPinnedApps: []
    property bool _dockPinnedAppsLoadedFromUser: false

    // ── Lockscreen & System ──────────────────────────────────────────────────
    property string lockscreenClockStyle: "hero"  // "hero" | "modern" | "compact" | "minimal" | "vertical" | "typographic" | "radial" | "cyber"
    property string lockscreenAuthStyle: "pill"   // "pill" | "card"
    property string lockscreenLayout: "default"   // "default" | "compact" | "minimal"
    property string lockscreenAvatarShape: "squircle" // "circle" | "squircle" | "rounded"
    property bool lockscreenAvatarRing: false
    property string lockscreenInputStyle: "pill"  // "pill" | "underline" | "box" | "dots"
    property bool lockscreenShowAvatar: true
    property bool lockscreenShowGreeting: false
    property bool lockscreenShowMedia: true
    property bool lockscreenShowNotifs: false
    property string lockscreenMediaStyle: "card"  // "pill" | "card"
    property bool lockscreenShowWeather: true
    property bool lockscreenShowUptime: true
    property bool lockscreenWallpaperZoom: true
    property real lockscreenDim: 0.45
    property bool lockscreen24h: false
    property bool lockscreenBlur: false
    property real lockscreenBlurRadius: 0.40
    property string lockscreenWallpaperMode: "sync" // "sync" | "custom"
    property string lockscreenCustomWallpaper: ""
    property bool lockscreenShowQuickPower: true
    property bool lockscreenShowStatusPill: true
    property bool lockscreenGenieUnlock: true
    property bool lockscreenDisablePassword: false
    property bool faceIdEnabled: false
    property string faceIdCameraDevice: "/dev/video0"
    property real faceIdConfidence: 98.0
    property bool faceIdAutoUnlock: true
    property bool batteryShowWarnings: true
    property int batteryLowThreshold: 20
    property bool batteryChargeLimitEnabled: false
    property int batteryChargeLimitValue: 80
    property string customAvatar: ""
    property int clipboardLimit: 50
    property int launcherMaxResults: 8
    property bool firstRunCompleted: false
    property int customSettingsVersion: 2

    // ── Settings State Persistence ───────────────────────────────────────────
    property int lastSettingsTab: 0
    property int lastSettingsCompSubTab: 0

    // ── Status & Feedback ────────────────────────────────────────────────────
    property string lastBackupTime: ""
    property bool isLoaded: false

    signal configChanged()
    signal initialLoadFinished(bool isFirstRun)
    signal matugenUpdated()

    // ── Curated Accent Presets ───────────────────────────────────────────────
    readonly property var accentPresets: [
        { name: "Matugen (Wallpaper)", darkHex: root.matugenDarkPrimary, lightHex: root.matugenLightPrimary, preview: (root.themeMode === "light" ? root.matugenLightPrimary : root.matugenDarkPrimary), isMatugen: true },
        { name: "Graphite",     darkHex: "#d4d4d4", lightHex: "#2c2c2e", preview: "#8e8e93", isMatugen: false },
        { name: "Ocean Blue",   darkHex: "#38bdf8", lightHex: "#0071e3", preview: "#0071e3", isMatugen: false },
        { name: "Purple Iris",  darkHex: "#a78bfa", lightHex: "#7c3aed", preview: "#8b5cf6", isMatugen: false },
        { name: "Emerald Mint", darkHex: "#34d399", lightHex: "#059669", preview: "#10b981", isMatugen: false },
        { name: "Sunset Rose",  darkHex: "#fb7185", lightHex: "#e11d48", preview: "#f43f5e", isMatugen: false },
        { name: "Warm Amber",   darkHex: "#fbbf24", lightHex: "#d97706", preview: "#f59e0b", isMatugen: false },
        { name: "Cyan Breeze",  darkHex: "#22d3ee", lightHex: "#0891b2", preview: "#06b6d4", isMatugen: false },
        { name: "Neon Pink",    darkHex: "#f472b6", lightHex: "#db2777", preview: "#ec4899", isMatugen: false }
    ]

    // Paths
    readonly property string configDir: (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "user")) + "/.config/quickshell"
    readonly property string cacheDir: (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "user")) + "/.cache/quickshell"
    readonly property string declConfigPath: configDir + "/user_settings.json"
    readonly property string cacheConfigPath: cacheDir + "/user_settings.json"
    readonly property string defaultsConfigPath: configDir + "/defaults/settings_default.json"
    readonly property string backupConfigPath: configDir + "/backup_settings.json"

    FileView {
        id: configFileView
        path: root.declConfigPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                var raw = configFileView.text()
                if (raw && raw.trim().startsWith("{")) {
                    var parsed = JSON.parse(raw.trim())
                    root.applyData(parsed)
                    root.isLoaded = true
                    root._ensureDefaultDockApps()
                    var wasFirstRun = (parsed.firstRunCompleted !== true)
                    root.initialLoadFinished(wasFirstRun)
                }
            } catch (e) {
                loadConfigProc.running = true
            }
        }
        onLoadFailed: {
            loadConfigProc.running = true
        }
    }

    Component.onCompleted: {
        if (!root.isLoaded) {
            loadConfigProc.running = true
        }
        root.updateBarScreens()
    }

    function applyData(data) {
        if (!data || typeof data !== "object") return
        if (data.themeMode !== undefined) themeMode = data.themeMode
        if (data.useMatugen !== undefined)
            useMatugen = Boolean(data.useMatugen)
        if (data.iconTintEnabled !== undefined)
            iconTintEnabled = Boolean(data.iconTintEnabled)

        if (data.iconTintIntensity !== undefined)
            iconTintIntensity = Math.max(
                0,
                Math.min(1, Number(data.iconTintIntensity))
            )
        if (data.iconColorMode !== undefined) {
            if (data.iconColorMode === "apple" || data.iconColorMode === "badge") iconColorMode = "duotone"
            else if (["duotone", "vivid", "monochrome", "tinted"].indexOf(data.iconColorMode) !== -1)
                iconColorMode = data.iconColorMode
        }
        if (data.iconColorSource !== undefined && ["accent", "matugen", "secondary", "custom"].indexOf(data.iconColorSource) !== -1)
            iconColorSource = data.iconColorSource
        if (data.iconCustomColor !== undefined && typeof data.iconCustomColor === "string" && data.iconCustomColor.startsWith("#"))
            iconCustomColor = data.iconCustomColor
        if (data.matugenDarkPrimary !== undefined && typeof data.matugenDarkPrimary === "string" && data.matugenDarkPrimary.startsWith("#"))
            matugenDarkPrimary = data.matugenDarkPrimary
        if (data.matugenLightPrimary !== undefined && typeof data.matugenLightPrimary === "string" && data.matugenLightPrimary.startsWith("#"))
            matugenLightPrimary = data.matugenLightPrimary
        if (data.matugenDarkSecondary !== undefined && typeof data.matugenDarkSecondary === "string" && data.matugenDarkSecondary.startsWith("#"))
            matugenDarkSecondary = data.matugenDarkSecondary
        if (data.matugenLightSecondary !== undefined && typeof data.matugenLightSecondary === "string" && data.matugenLightSecondary.startsWith("#"))
            matugenLightSecondary = data.matugenLightSecondary
        if (data.matugenDarkSurface !== undefined && typeof data.matugenDarkSurface === "string" && data.matugenDarkSurface.startsWith("#"))
            matugenDarkSurface = data.matugenDarkSurface
        if (data.matugenLightSurface !== undefined && typeof data.matugenLightSurface === "string" && data.matugenLightSurface.startsWith("#"))
            matugenLightSurface = data.matugenLightSurface
        if (data.matugenDarkOnPrimary !== undefined && typeof data.matugenDarkOnPrimary === "string" && data.matugenDarkOnPrimary.startsWith("#"))
            matugenDarkOnPrimary = data.matugenDarkOnPrimary
        if (data.matugenLightOnPrimary !== undefined && typeof data.matugenLightOnPrimary === "string" && data.matugenLightOnPrimary.startsWith("#"))
            matugenLightOnPrimary = data.matugenLightOnPrimary
        if (data.accentName !== undefined) accentName = data.accentName
        if (data.accentColor !== undefined) {
            if (typeof data.accentColor === "string" && data.accentColor.startsWith("#")) {
                accentColor = data.accentColor
            } else {
                if (accentName === "Matugen (Wallpaper)" || data.accentColor === "Matugen (Wallpaper)" || useMatugen) {
                    accentName = "Matugen (Wallpaper)"
                    useMatugen = true
                    accentColor = (themeMode === "light") ? matugenLightPrimary : matugenDarkPrimary
                } else {
                    var presetFound = false
                    for (var p = 0; p < accentPresets.length; p++) {
                        if (accentPresets[p].name === data.accentColor || accentPresets[p].name === accentName) {
                            accentName = accentPresets[p].name
                            accentColor = (themeMode === "light") ? accentPresets[p].lightHex : accentPresets[p].darkHex
                            presetFound = true
                            break
                        }
                    }
                    if (!presetFound) {
                        accentName = "Graphite"
                        accentColor = (themeMode === "light") ? "#2c2c2e" : "#d4d4d4"
                    }
                }
            }
        }
        if (data.cornerRadius !== undefined) cornerRadius = Number(data.cornerRadius)
        if (data.uiScale !== undefined) uiScale = Number(data.uiScale)
        if (data.fontFamily !== undefined) fontFamily = data.fontFamily
        if (data.fontMono !== undefined) fontMono = data.fontMono
        if (data.fontDisplay !== undefined) fontDisplay = data.fontDisplay
        if (data.glassOpacity !== undefined) glassOpacity = Number(data.glassOpacity)
        if (data.performanceMode !== undefined) performanceMode = String(data.performanceMode)

        if (data.barPosition !== undefined) barPosition = data.barPosition
        if (data.barStyle !== undefined) barStyle = data.barStyle
        if (data.barFloating !== undefined) barFloating = Boolean(data.barFloating)
        if (data.showWorkspaces !== undefined) showWorkspaces = Boolean(data.showWorkspaces)
        if (data.showSysTray !== undefined) showSysTray = Boolean(data.showSysTray)
        if (data.showSysmonTray !== undefined) showSysmonTray = Boolean(data.showSysmonTray)
        if (data.showVolumeTray !== undefined) showVolumeTray = Boolean(data.showVolumeTray)
        if (data.showBatteryTray !== undefined) showBatteryTray = Boolean(data.showBatteryTray)
        if (data.showControlCenterTray !== undefined) showControlCenterTray = Boolean(data.showControlCenterTray)
        if (data.showClockTray !== undefined) showClockTray = Boolean(data.showClockTray)
        if (data.clock24h !== undefined) clock24h = Boolean(data.clock24h)
        if (data.clockShowSeconds !== undefined) clockShowSeconds = Boolean(data.clockShowSeconds)
        if (data.clockShowDate !== undefined) clockShowDate = Boolean(data.clockShowDate)
        if (data.clockDateFormat !== undefined) clockDateFormat = data.clockDateFormat
        if (data.islandStyle !== undefined) islandStyle = data.islandStyle
        if (data.islandCavaWave !== undefined) islandCavaWave = Boolean(data.islandCavaWave)
        if (data.islandSysHud !== undefined) islandSysHud = Boolean(data.islandSysHud)
        if (data.islandNotifs !== undefined) islandNotifs = Boolean(data.islandNotifs)
        if (data.islandDropSend !== undefined) islandDropSend = Boolean(data.islandDropSend)
        if (data.islandAllowOnLockscreen !== undefined) islandAllowOnLockscreen = Boolean(data.islandAllowOnLockscreen)
        if (data.workspaceStyle !== undefined) workspaceStyle = data.workspaceStyle
        if (data.workspaceShowAll !== undefined) workspaceShowAll = Boolean(data.workspaceShowAll)
        if (data.barMonitorMode !== undefined) barMonitorMode = data.barMonitorMode
        if (data.barMonitorsList !== undefined && Array.isArray(data.barMonitorsList)) barMonitorsList = data.barMonitorsList

        if (data.soundFeedback !== undefined) soundFeedback = Boolean(data.soundFeedback)
        if (data.soundVolumeFeedback !== undefined) soundVolumeFeedback = Boolean(data.soundVolumeFeedback)
        if (data.soundWorkspaceFeedback !== undefined) soundWorkspaceFeedback = Boolean(data.soundWorkspaceFeedback)
        if (data.soundNotifFeedback !== undefined) soundNotifFeedback = Boolean(data.soundNotifFeedback)
        if (data.soundUiFeedback !== undefined) soundUiFeedback = Boolean(data.soundUiFeedback)

        if (data.notificationTimeout !== undefined) notificationTimeout = Number(data.notificationTimeout)
        if (data.notificationRetentionDays !== undefined) notificationRetentionDays = Math.max(1, Math.min(7, Number(data.notificationRetentionDays)))
        if (data.dndEnabled !== undefined) dndEnabled = Boolean(data.dndEnabled)
        if (data.notificationPosition !== undefined) notificationPosition = data.notificationPosition
        if (data.notificationShowInFullscreen !== undefined) notificationShowInFullscreen = Boolean(data.notificationShowInFullscreen)
        if (data.notificationSplitKdeApps !== undefined) notificationSplitKdeApps = Boolean(data.notificationSplitKdeApps)

        if (data.lockscreenClockStyle !== undefined) lockscreenClockStyle = data.lockscreenClockStyle
        if (data.lockscreenAuthStyle !== undefined) lockscreenAuthStyle = data.lockscreenAuthStyle
        if (data.lockscreenLayout !== undefined) {
            if (data.lockscreenLayout === "compact" || data.lockscreenLayout === "minimal" || data.lockscreenLayout === "default") {
                lockscreenLayout = data.lockscreenLayout
            } else {
                lockscreenLayout = "default"
            }
        }
        if (data.lockscreenAvatarShape !== undefined) lockscreenAvatarShape = data.lockscreenAvatarShape
        if (data.lockscreenAvatarRing !== undefined) lockscreenAvatarRing = Boolean(data.lockscreenAvatarRing)
        if (data.lockscreenInputStyle !== undefined) lockscreenInputStyle = data.lockscreenInputStyle
        if (data.lockscreenShowAvatar !== undefined) lockscreenShowAvatar = Boolean(data.lockscreenShowAvatar)
        if (data.lockscreenShowGreeting !== undefined) lockscreenShowGreeting = Boolean(data.lockscreenShowGreeting)
        if (data.lockscreenShowMedia !== undefined) lockscreenShowMedia = Boolean(data.lockscreenShowMedia)
        if (data.lockscreenShowNotifs !== undefined) lockscreenShowNotifs = Boolean(data.lockscreenShowNotifs)
        if (data.lockscreenMediaStyle !== undefined) lockscreenMediaStyle = data.lockscreenMediaStyle
        if (data.lockscreenShowWeather !== undefined) lockscreenShowWeather = Boolean(data.lockscreenShowWeather)
        if (data.lockscreenShowUptime !== undefined) lockscreenShowUptime = Boolean(data.lockscreenShowUptime)
        if (data.lockscreenWallpaperZoom !== undefined) lockscreenWallpaperZoom = Boolean(data.lockscreenWallpaperZoom)
        if (data.lockscreenDim !== undefined) lockscreenDim = Number(data.lockscreenDim)
        if (data.lockscreen24h !== undefined) lockscreen24h = Boolean(data.lockscreen24h)
        if (data.lockscreenBlur !== undefined) lockscreenBlur = Boolean(data.lockscreenBlur)
        if (data.lockscreenBlurRadius !== undefined) lockscreenBlurRadius = Number(data.lockscreenBlurRadius)
        if (data.lockscreenWallpaperMode !== undefined) lockscreenWallpaperMode = data.lockscreenWallpaperMode
        if (data.lockscreenCustomWallpaper !== undefined) lockscreenCustomWallpaper = String(data.lockscreenCustomWallpaper)
        if (data.lockscreenShowQuickPower !== undefined) lockscreenShowQuickPower = Boolean(data.lockscreenShowQuickPower)
        if (data.lockscreenShowStatusPill !== undefined) lockscreenShowStatusPill = Boolean(data.lockscreenShowStatusPill)
        if (data.lockscreenGenieUnlock !== undefined) lockscreenGenieUnlock = Boolean(data.lockscreenGenieUnlock)
        if (data.lockscreenDisablePassword !== undefined) lockscreenDisablePassword = Boolean(data.lockscreenDisablePassword)
        if (data.faceIdEnabled !== undefined) faceIdEnabled = Boolean(data.faceIdEnabled)
        if (data.faceIdCameraDevice !== undefined) faceIdCameraDevice = String(data.faceIdCameraDevice)
        if (data.faceIdConfidence !== undefined) faceIdConfidence = Number(data.faceIdConfidence)
        if (data.faceIdAutoUnlock !== undefined) faceIdAutoUnlock = Boolean(data.faceIdAutoUnlock)
        if (data.batteryShowWarnings !== undefined) batteryShowWarnings = Boolean(data.batteryShowWarnings)
        if (data.batteryLowThreshold !== undefined) batteryLowThreshold = Number(data.batteryLowThreshold)
        if (data.batteryChargeLimitEnabled !== undefined) batteryChargeLimitEnabled = Boolean(data.batteryChargeLimitEnabled)
        if (data.batteryChargeLimitValue !== undefined) batteryChargeLimitValue = Number(data.batteryChargeLimitValue)
        if (data.customAvatar !== undefined) customAvatar = String(data.customAvatar)
        if (data.clipboardLimit !== undefined) clipboardLimit = Number(data.clipboardLimit)
        if (data.launcherMaxResults !== undefined) launcherMaxResults = Number(data.launcherMaxResults)

        if (data.dockEnabled !== undefined) dockEnabled = Boolean(data.dockEnabled)
        if (data.dockPosition !== undefined) dockPosition = String(data.dockPosition)
        if (data.dockAutoHide !== undefined) dockAutoHide = Boolean(data.dockAutoHide)
        if (data.dockIconSize !== undefined) dockIconSize = Number(data.dockIconSize)
        if (data.dockMagnification !== undefined) dockMagnification = Boolean(data.dockMagnification)
        if (data.dockMagnificationScale !== undefined) dockMagnificationScale = Number(data.dockMagnificationScale)
        if (data.dockShowIndicators !== undefined) dockShowIndicators = Boolean(data.dockShowIndicators)
        if (data.dockIndicatorStyle !== undefined) dockIndicatorStyle = String(data.dockIndicatorStyle)
        if (data.dockShowTooltips !== undefined) dockShowTooltips = Boolean(data.dockShowTooltips)
        if (data.dockShowWindowCount !== undefined) dockShowWindowCount = Boolean(data.dockShowWindowCount)
        if (data.dockBounceOnClick !== undefined) dockBounceOnClick = Boolean(data.dockBounceOnClick)
        if (data.dockShowSeparator !== undefined) dockShowSeparator = Boolean(data.dockShowSeparator)
        if (data.dockFloatingDistance !== undefined) dockFloatingDistance = Number(data.dockFloatingDistance)
        if (data.dockMonitorMode !== undefined) dockMonitorMode = String(data.dockMonitorMode)
        if (data.dockPinnedApps !== undefined && Array.isArray(data.dockPinnedApps)) {
            dockPinnedApps = data.dockPinnedApps
            _dockPinnedAppsLoadedFromUser = true
        }

        if (data.dashboardWidget !== undefined) dashboardWidget = data.dashboardWidget
        if (data.weatherLocationMode !== undefined) weatherLocationMode = data.weatherLocationMode
        if (data.weatherCustomCity !== undefined) weatherCustomCity = String(data.weatherCustomCity)
        if (data.weatherUnit !== undefined) weatherUnit = data.weatherUnit
        if (data.weatherAutoRefresh !== undefined) weatherAutoRefresh = Boolean(data.weatherAutoRefresh)
        if (data.dashboardShowMetrics !== undefined) dashboardShowMetrics = Boolean(data.dashboardShowMetrics)
        if (data.dashboardShowSpecs !== undefined) dashboardShowSpecs = Boolean(data.dashboardShowSpecs)
        if (data.dashboardShowActions !== undefined) dashboardShowActions = Boolean(data.dashboardShowActions)
        if (data.dashboardMetricsStyle !== undefined) dashboardMetricsStyle = data.dashboardMetricsStyle

        if (data.firstRunCompleted !== undefined) firstRunCompleted = Boolean(data.firstRunCompleted)
        if (data.lastSettingsTab !== undefined) lastSettingsTab = Number(data.lastSettingsTab)
        if (data.lastSettingsCompSubTab !== undefined) lastSettingsCompSubTab = Number(data.lastSettingsCompSubTab)
        root.configChanged()
        if (data.matugenDarkPrimary === undefined && (useMatugen || iconColorSource === "matugen" || iconColorSource === "secondary")) {
            Qt.callLater(function() {
                if (Services.Wallpaper && Services.Wallpaper.currentWallpaper) {
                    root.generateMatugen(Services.Wallpaper.currentWallpaper)
                }
            })
        }
    }

    Timer {
        id: saveDebounceTimer
        interval: 350
        repeat: false
        onTriggered: {
            var data = root.serializeData()
            var jsonStr = JSON.stringify(data, null, 2)
            root._enqueueSave(jsonStr)
        }
    }

    function serializeData() {
        return {
            themeMode: themeMode,
            accentColor: accentColor,
            accentName: accentName,
            useMatugen: useMatugen,
            iconTintEnabled: iconTintEnabled,
            iconTintIntensity: iconTintIntensity,
            iconColorMode: iconColorMode,
            iconColorSource: iconColorSource,
            iconCustomColor: iconCustomColor,
            matugenDarkPrimary: matugenDarkPrimary,
            matugenLightPrimary: matugenLightPrimary,
            matugenDarkSecondary: matugenDarkSecondary,
            matugenLightSecondary: matugenLightSecondary,
            matugenDarkSurface: matugenDarkSurface,
            matugenLightSurface: matugenLightSurface,
            matugenDarkOnPrimary: matugenDarkOnPrimary,
            matugenLightOnPrimary: matugenLightOnPrimary,
            cornerRadius: cornerRadius,
            uiScale: uiScale,
            fontFamily: fontFamily,
            fontMono: fontMono,
            fontDisplay: fontDisplay,
            glassOpacity: glassOpacity,
            performanceMode: performanceMode,

            lastSettingsTab: lastSettingsTab,
            lastSettingsCompSubTab: lastSettingsCompSubTab,

            barPosition: barPosition,
            barStyle: barStyle,
            barFloating: barFloating,
            showWorkspaces: showWorkspaces,
            showSysTray: showSysTray,
            showSysmonTray: showSysmonTray,
            showVolumeTray: showVolumeTray,
            showBatteryTray: showBatteryTray,
            showControlCenterTray: showControlCenterTray,
            showClockTray: showClockTray,
            clock24h: clock24h,
            clockShowSeconds: clockShowSeconds,
            clockShowDate: clockShowDate,
            clockDateFormat: clockDateFormat,
            islandStyle: islandStyle,
            islandCavaWave: islandCavaWave,
            islandSysHud: islandSysHud,
            islandNotifs: islandNotifs,
            islandDropSend: islandDropSend,
            islandAllowOnLockscreen: islandAllowOnLockscreen,
            workspaceStyle: workspaceStyle,
            workspaceShowAll: workspaceShowAll,
            barMonitorMode: barMonitorMode,
            barMonitorsList: barMonitorsList,

            soundFeedback: soundFeedback,
            soundVolumeFeedback: soundVolumeFeedback,
            soundWorkspaceFeedback: soundWorkspaceFeedback,
            soundNotifFeedback: soundNotifFeedback,
            soundUiFeedback: soundUiFeedback,

            notificationTimeout: notificationTimeout,
            notificationRetentionDays: notificationRetentionDays,
            dndEnabled: dndEnabled,
            notificationPosition: notificationPosition,
            notificationShowInFullscreen: notificationShowInFullscreen,
            notificationSplitKdeApps: notificationSplitKdeApps,

            lockscreenClockStyle: lockscreenClockStyle,
            lockscreenAuthStyle: lockscreenAuthStyle,
            lockscreenLayout: lockscreenLayout,
            lockscreenAvatarShape: lockscreenAvatarShape,
            lockscreenAvatarRing: lockscreenAvatarRing,
            lockscreenInputStyle: lockscreenInputStyle,
            lockscreenShowAvatar: lockscreenShowAvatar,
            lockscreenShowGreeting: lockscreenShowGreeting,
            lockscreenShowMedia: lockscreenShowMedia,
            lockscreenShowNotifs: lockscreenShowNotifs,
            lockscreenMediaStyle: lockscreenMediaStyle,
            lockscreenShowWeather: lockscreenShowWeather,
            lockscreenShowUptime: lockscreenShowUptime,
            lockscreenWallpaperZoom: lockscreenWallpaperZoom,
            lockscreenDim: lockscreenDim,
            lockscreen24h: lockscreen24h,
            lockscreenBlur: lockscreenBlur,
            lockscreenBlurRadius: lockscreenBlurRadius,
            lockscreenWallpaperMode: lockscreenWallpaperMode,
            lockscreenCustomWallpaper: lockscreenCustomWallpaper,
            lockscreenShowQuickPower: lockscreenShowQuickPower,
            lockscreenShowStatusPill: lockscreenShowStatusPill,
            lockscreenGenieUnlock: lockscreenGenieUnlock,
            lockscreenDisablePassword: lockscreenDisablePassword,
            faceIdEnabled: faceIdEnabled,
            faceIdCameraDevice: faceIdCameraDevice,
            faceIdConfidence: faceIdConfidence,
            faceIdAutoUnlock: faceIdAutoUnlock,
            batteryShowWarnings: batteryShowWarnings,
            batteryLowThreshold: batteryLowThreshold,
            batteryChargeLimitEnabled: batteryChargeLimitEnabled,
            batteryChargeLimitValue: batteryChargeLimitValue,
            customAvatar: customAvatar,
            clipboardLimit: clipboardLimit,
            launcherMaxResults: launcherMaxResults,

            dashboardWidget: dashboardWidget,
            weatherLocationMode: weatherLocationMode,
            weatherCustomCity: weatherCustomCity,
            weatherUnit: weatherUnit,
            weatherAutoRefresh: weatherAutoRefresh,
            dashboardShowMetrics: dashboardShowMetrics,
            dashboardShowSpecs: dashboardShowSpecs,
            dashboardShowActions: dashboardShowActions,
            dashboardMetricsStyle: dashboardMetricsStyle,

            dockEnabled: dockEnabled,
            dockPosition: dockPosition,
            dockAutoHide: dockAutoHide,
            dockIconSize: dockIconSize,
            dockMagnification: dockMagnification,
            dockMagnificationScale: dockMagnificationScale,
            dockShowIndicators: dockShowIndicators,
            dockIndicatorStyle: dockIndicatorStyle,
            dockShowTooltips: dockShowTooltips,
            dockShowWindowCount: dockShowWindowCount,
            dockBounceOnClick: dockBounceOnClick,
            dockShowSeparator: dockShowSeparator,
            dockFloatingDistance: dockFloatingDistance,
            dockMonitorMode: dockMonitorMode,
            dockPinnedApps: dockPinnedApps,

            firstRunCompleted: firstRunCompleted,
            customSettingsVersion: customSettingsVersion
        }
    }


    function saveConfig() {
        saveDebounceTimer.restart()
        root.configChanged()
    }

    function saveConfigImmediately() {
        saveDebounceTimer.stop()
        var data = root.serializeData()
        var jsonStr = JSON.stringify(data, null, 2)
        root._enqueueSave(jsonStr)
        root.configChanged()
    }

    function _enqueueSave(jsonStr) {
        if (saveConfigProc.running) {
            saveConfigProc.pendingPayload = jsonStr
            saveConfigProc.hasPendingSave = true
            return
        }
        saveConfigProc.payload = jsonStr
        saveConfigProc.running = true
    }

    function resetToDefaults() {
        themeMode = "light"
        accentColor = "#2c2c2e"
        accentName = "Graphite"
        useMatugen = false
        cornerRadius = 16
        uiScale = 1.0
        fontFamily = "Liga SFMono Nerd Font, monospace"
        fontMono = "Liga SFMono Nerd Font, monospace"
        fontDisplay = "SF Pro Display, Inter, Sans-Serif"
        glassOpacity = 0.85

        iconTintEnabled = false
        iconTintIntensity = 0.85
        iconColorMode = "duotone"
        iconColorSource = "accent"
        iconCustomColor = "#89b4fa"

        barPosition = "top"
        barStyle = "islands"
        barFloating = false
        showWorkspaces = true
        showSysTray = true
        showSysmonTray = true
        showVolumeTray = true
        showBatteryTray = true
        showControlCenterTray = true
        showClockTray = true
        clock24h = true
        clockShowSeconds = false
        clockShowDate = true
        clockDateFormat = "short"
        islandStyle = "expanded"
        islandCavaWave = true
        islandSysHud = true
        islandNotifs = true
        islandDropSend = true
        islandAllowOnLockscreen = true
        workspaceStyle = "pills"
        workspaceShowAll = true

        soundFeedback = true
        soundVolumeFeedback = true
        soundWorkspaceFeedback = true
        soundNotifFeedback = true
        soundUiFeedback = true

        notificationTimeout = 5
        notificationRetentionDays = 7
        dndEnabled = false
        notificationPosition = "top_right"
        notificationShowInFullscreen = false
        notificationSplitKdeApps = true

        lockscreenClockStyle = "hero"
        lockscreenAuthStyle = "pill"
        lockscreenLayout = "default"
        lockscreenAvatarShape = "squircle"
        lockscreenAvatarRing = false
        lockscreenInputStyle = "pill"
        lockscreenShowAvatar = true
        lockscreenShowGreeting = false
        lockscreenShowMedia = true
        lockscreenShowNotifs = false
        lockscreenMediaStyle = "card"
        lockscreenShowWeather = true
        lockscreenShowUptime = true
        lockscreenWallpaperZoom = true
        lockscreenDim = 0.45
        lockscreen24h = false
        lockscreenBlur = false
        lockscreenBlurRadius = 0.40
        lockscreenWallpaperMode = "sync"
        lockscreenCustomWallpaper = ""
        lockscreenShowQuickPower = true
        lockscreenShowStatusPill = true
        lockscreenGenieUnlock = true
        lockscreenDisablePassword = false
        batteryShowWarnings = true
        batteryLowThreshold = 20
        batteryChargeLimitEnabled = false
        batteryChargeLimitValue = 80
        customAvatar = ""
        clipboardLimit = 50
        launcherMaxResults = 8

        dashboardWidget = "weather"
        weatherLocationMode = "auto"
        weatherCustomCity = ""
        weatherUnit = "celsius"
        weatherAutoRefresh = true
        dashboardShowMetrics = true
        dashboardShowSpecs = true
        dashboardShowActions = true
        dashboardMetricsStyle = "cards"

        dockEnabled = true
        dockPosition = "bottom"
        dockAutoHide = false
        dockIconSize = 48
        dockMagnification = true
        dockMagnificationScale = 1.35
        dockShowIndicators = true
        dockIndicatorStyle = "dot"
        dockShowTooltips = true
        dockShowWindowCount = true
        dockBounceOnClick = true
        dockShowSeparator = true
        dockFloatingDistance = 6
        dockMonitorMode = "all"
        dockPinnedApps = resolveDefaultPinnedApps()
        _dockPinnedAppsLoadedFromUser = (dockPinnedApps.length > 0)

        firstRunCompleted = true
        saveConfigImmediately()
    }

    function generateMatugen(wallpaperPath) {
        if (!wallpaperPath) return
        matugenGenerating = true
        matugenProc.rawOutput = ""
        matugenProc.running = false
        matugenProc.command = [
            "matugen", "image", wallpaperPath,
            "-j", "hex",
            "--source-color-index", "0",
            "--dry-run"
        ]
        matugenProc.running = true
    }

    function setUseMatugen(enabled, currentWallpaper) {
        useMatugen = enabled
        if (enabled) {
            accentName = "Matugen (Wallpaper)"
            accentColor = (themeMode === "light") ? matugenLightPrimary : matugenDarkPrimary
            if (currentWallpaper) {
                generateMatugen(currentWallpaper)
            }
        } else {
            if (accentName === "Matugen (Wallpaper)") {
                accentName = "Graphite"
                accentColor = (themeMode === "light") ? "#2c2c2e" : "#d4d4d4"
            }
        }
        saveConfig()
    }

    function setThemeMode(mode) {
        themeMode = mode
        if (useMatugen || accentName === "Matugen (Wallpaper)") {
            accentColor = (mode === "light") ? matugenLightPrimary : matugenDarkPrimary
        } else {
            for (var i = 0; i < accentPresets.length; i++) {
                if (accentPresets[i].name === accentName) {
                    accentColor = (mode === "light") ? accentPresets[i].lightHex : accentPresets[i].darkHex
                    break
                }
            }
        }
        if (Services.SystemTheme) {
            Services.SystemTheme.setColorScheme(mode === "dark" ? "prefer-dark" : "prefer-light")
        }
        saveConfig()
    }

    function setLastSettingsTab(tab) {
        lastSettingsTab = tab
        saveConfig()
    }

    function setLastSettingsCompSubTab(subTab) {
        lastSettingsCompSubTab = subTab
        saveConfig()
    }

    function setAccent(colorHex, name, isMatugen) {
        var chosenHex = colorHex
        var chosenName = name
        var matugenFlag = isMatugen

        // If called with single argument as a preset name (e.g. "Matugen (Wallpaper)" or "Graphite")
        if (!chosenName && typeof colorHex === "string" && !colorHex.startsWith("#")) {
            chosenName = colorHex
            var found = false
            for (var i = 0; i < accentPresets.length; i++) {
                if (accentPresets[i].name === chosenName) {
                    chosenHex = (themeMode === "light") ? accentPresets[i].lightHex : accentPresets[i].darkHex
                    matugenFlag = accentPresets[i].isMatugen
                    found = true
                    break
                }
            }
            if (!found) {
                chosenName = "Custom"
                chosenHex = (themeMode === "light") ? "#2c2c2e" : "#d4d4d4"
            }
        }

        useMatugen = Boolean(matugenFlag || chosenName === "Matugen (Wallpaper)")
        accentName = chosenName || "Custom"

        if (useMatugen) {
            accentName = "Matugen (Wallpaper)"
            accentColor = (themeMode === "light") ? matugenLightPrimary : matugenDarkPrimary
        } else {
            accentColor = chosenHex
        }

        saveConfig()
    }

    function setBarPosition(pos) { barPosition = pos; saveConfig() }
    function setBarStyle(style) { barStyle = style; saveConfig() }
    function setBarFloating(val) { barFloating = val; saveConfig() }
    function setShowWorkspaces(val) { showWorkspaces = val; saveConfig() }
    function setShowSysTray(val) { showSysTray = val; saveConfig() }
    function setShowSysmonTray(val) { showSysmonTray = val; saveConfig() }
    function setShowVolumeTray(val) { showVolumeTray = val; saveConfig() }
    function setShowBatteryTray(val) { showBatteryTray = val; saveConfig() }
    function setShowControlCenterTray(val) { showControlCenterTray = val; saveConfig() }
    function setShowClockTray(val) { showClockTray = val; saveConfig() }
    function setClock24h(val) { clock24h = val; saveConfig() }
    function setClockShowSeconds(val) { clockShowSeconds = val; saveConfig() }
    function setClockShowDate(val) { clockShowDate = val; saveConfig() }
    function setClockDateFormat(fmt) { clockDateFormat = fmt; saveConfig() }
    function setIslandStyle(style) { islandStyle = style; saveConfig() }
    function setIslandCavaWave(val) { islandCavaWave = val; saveConfig() }
    function setIslandSysHud(val) { islandSysHud = val; saveConfig() }
    function setIslandNotifs(val) { islandNotifs = val; saveConfig() }
    function setIslandDropSend(val) { islandDropSend = val; saveConfig() }
    function setIslandAllowOnLockscreen(val) { islandAllowOnLockscreen = val; saveConfig() }
    function setWorkspaceStyle(style) { workspaceStyle = style; saveConfig() }
    function setWorkspaceShowAll(val) { workspaceShowAll = val; saveConfig() }
    function setBarMonitorMode(mode) { barMonitorMode = mode; saveConfig() }
    function toggleBarMonitor(monName) {
        if (!monName) return
        var list = barMonitorsList ? barMonitorsList.slice() : []
        var idx = list.indexOf(monName)
        if (idx !== -1) {
            list.splice(idx, 1)
        } else {
            list.push(monName)
        }
        barMonitorsList = list
        saveConfig()
    }
    function setBarMonitor(monName, enabled) {
        if (!monName) return
        var list = barMonitorsList ? barMonitorsList.slice() : []
        var idx = list.indexOf(monName)
        if (enabled && idx === -1) {
            list.push(monName)
        } else if (!enabled && idx !== -1) {
            list.splice(idx, 1)
        }
        barMonitorsList = list
        saveConfig()
    }
    function isBarMonitorEnabled(monName) {
        if (!monName) return true
        if (barMonitorMode === "all") return true
        if (barMonitorMode === "primary") {
            var prim = (Services.Compositor && Services.Compositor.monitorsList && Services.Compositor.monitorsList.length > 0)
                ? (Services.Compositor.monitorsList.find(m => m.focused)?.name || Services.Compositor.monitorsList[0].name)
                : ""
            return monName === prim
        }
        return (barMonitorsList || []).indexOf(monName) !== -1
    }

    function setSoundFeedback(val) { soundFeedback = val; saveConfig() }
    function setSoundVolumeFeedback(val) { soundVolumeFeedback = val; saveConfig() }
    function setSoundWorkspaceFeedback(val) { soundWorkspaceFeedback = val; saveConfig() }
    function setSoundNotifFeedback(val) { soundNotifFeedback = val; saveConfig() }
    function setSoundUiFeedback(val) { soundUiFeedback = val; saveConfig() }

    function setNotificationTimeout(sec) { notificationTimeout = sec; saveConfig() }
    function setNotificationRetentionDays(days) { notificationRetentionDays = Math.max(1, Math.min(7, days)); saveConfig() }
    function setNotificationPosition(pos) { notificationPosition = pos; saveConfig() }
    function setNotificationShowInFullscreen(val) { notificationShowInFullscreen = Boolean(val); saveConfig() }
    function setNotificationSplitKdeApps(val) { notificationSplitKdeApps = Boolean(val); saveConfig() }
    function setDndEnabled(val) { dndEnabled = val; saveConfig() }

    function setLockscreenClockStyle(style) { lockscreenClockStyle = style; saveConfig() }
    function setLockscreenAuthStyle(style) { lockscreenAuthStyle = style; saveConfig() }
    function setLockscreenLayout(layout) { lockscreenLayout = layout; saveConfig() }
    function setLockscreenAvatarShape(shape) { lockscreenAvatarShape = shape; saveConfig() }
    function setLockscreenAvatarRing(val) { lockscreenAvatarRing = val; saveConfig() }
    function setLockscreenInputStyle(style) { lockscreenInputStyle = style; saveConfig() }
    function setLockscreenShowAvatar(val) { lockscreenShowAvatar = val; saveConfig() }
    function setLockscreenShowGreeting(val) { lockscreenShowGreeting = val; saveConfig() }
    function setLockscreenShowMedia(val) { lockscreenShowMedia = val; saveConfig() }
    function setLockscreenShowNotifs(val) { lockscreenShowNotifs = val; saveConfig() }
    function setLockscreenMediaStyle(style) { lockscreenMediaStyle = style; saveConfig() }
    function setLockscreenShowWeather(val) { lockscreenShowWeather = val; saveConfig() }
    function setLockscreenShowUptime(val) { lockscreenShowUptime = val; saveConfig() }
    function setLockscreenWallpaperZoom(val) { lockscreenWallpaperZoom = val; saveConfig() }
    function setLockscreenDim(val) { lockscreenDim = val; saveConfig() }
    function setLockscreen24h(val) { lockscreen24h = val; saveConfig() }
    function setLockscreenBlur(val) { lockscreenBlur = val; saveConfig() }
    function setLockscreenBlurRadius(val) { lockscreenBlurRadius = val; saveConfig() }
    function setLockscreenWallpaperMode(mode) { lockscreenWallpaperMode = mode; saveConfig() }
    function setLockscreenCustomWallpaper(path) { lockscreenCustomWallpaper = path; saveConfig() }
    function setLockscreenShowQuickPower(val) { lockscreenShowQuickPower = val; saveConfig() }
    function setLockscreenShowStatusPill(val) { lockscreenShowStatusPill = val; saveConfig() }
    function setLockscreenGenieUnlock(val) { lockscreenGenieUnlock = val; saveConfig() }
    function setLockscreenDisablePassword(val) { lockscreenDisablePassword = val; saveConfig() }
    function setFaceIdEnabled(val) { faceIdEnabled = val; saveConfig() }
    function setFaceIdCameraDevice(path) { faceIdCameraDevice = path; saveConfig() }
    function setFaceIdConfidence(val) { faceIdConfidence = val; saveConfig() }
    function setFaceIdAutoUnlock(val) { faceIdAutoUnlock = val; saveConfig() }
    function setBatteryShowWarnings(val) { batteryShowWarnings = val; saveConfig() }
    function setBatteryLowThreshold(val) { batteryLowThreshold = val; saveConfig() }
    function setBatteryChargeLimitEnabled(val) { batteryChargeLimitEnabled = val; saveConfig(); }
    function setBatteryChargeLimitValue(val) { batteryChargeLimitValue = val; saveConfig(); if (Services.Power && Services.Power.updateChargeLimit) Services.Power.updateChargeLimit(); }
    function setCustomAvatar(path) { customAvatar = path; saveConfig() }
    function clearCustomAvatar() { customAvatar = ""; saveConfig() }
    function setClipboardLimit(val) { clipboardLimit = val; saveConfig() }
    function setLauncherMaxResults(val) { launcherMaxResults = val; saveConfig() }

    function setDockEnabled(val) { dockEnabled = val; saveConfig() }
    function setDockPosition(val) { dockPosition = val; saveConfig() }
    function setDockAutoHide(val) { dockAutoHide = val; saveConfig() }
    function setDockIconSize(val) { dockIconSize = val; saveConfig() }
    function setDockMagnification(val) { dockMagnification = val; saveConfig() }
    function setDockMagnificationScale(val) { dockMagnificationScale = val; saveConfig() }
    function setDockShowIndicators(val) { dockShowIndicators = val; saveConfig() }
    function setDockIndicatorStyle(val) { dockIndicatorStyle = val; saveConfig() }
    function setDockShowTooltips(val) { dockShowTooltips = val; saveConfig() }
    function setDockShowWindowCount(val) { dockShowWindowCount = val; saveConfig() }
    function setDockBounceOnClick(val) { dockBounceOnClick = val; saveConfig() }
    function setDockShowSeparator(val) { dockShowSeparator = val; saveConfig() }
    function setDockFloatingDistance(val) { dockFloatingDistance = val; saveConfig() }
    function setDockMonitorMode(val) { dockMonitorMode = val; saveConfig() }
    function setDockPinnedApps(apps) {
        dockPinnedApps = apps
        _dockPinnedAppsLoadedFromUser = true
        saveConfigImmediately()
    }

    Connections {
        target: DesktopEntries.applications || null
        function onValuesChanged() { root._ensureDefaultDockApps() }
        function onRowsInserted() { root._ensureDefaultDockApps() }
    }

    function _ensureDefaultDockApps() {
        if (!root.isLoaded || root._dockPinnedAppsLoadedFromUser) return
        const raw = (DesktopEntries.applications && DesktopEntries.applications.values) ? DesktopEntries.applications.values : []
        if (!raw || raw.length === 0) return

        const resolved = root.resolveDefaultPinnedApps()
        if (resolved.length > 0) {
            root.dockPinnedApps = resolved
            root._dockPinnedAppsLoadedFromUser = true
            root.saveConfigImmediately()
        }
    }

    function resolveDefaultPinnedApps() {
        const raw = (DesktopEntries.applications && DesktopEntries.applications.values) ? DesktopEntries.applications.values : []
        if (!raw || raw.length === 0) return []

        const availableApps = []
        const seenClean = {}
        for (let i = 0; i < raw.length; i++) {
            const app = raw[i]
            if (!app || !app.id) continue
            if (app.noDisplay === true) continue
            const idStr = String(app.id)
            const idClean = idStr.toLowerCase().replace(/\.desktop$/, '')
            if (!idClean || idClean === "quickshell-settings" || idClean === "org.quickshell") continue
            if (seenClean[idClean]) continue
            seenClean[idClean] = true
            availableApps.push({
                app: app,
                desktopId: idStr.endsWith(".desktop") ? idStr : (idStr + ".desktop"),
                idClean: idClean,
                nameLower: String(app.name || "").toLowerCase(),
                descLower: String(app.description || app.comment || "").toLowerCase(),
                cats: (app.categories || []).map(c => String(c).toLowerCase())
            })
        }

        if (availableApps.length === 0) return []

        const pickedIds = []
        const usedClean = {}

        function pickRandomFromCategory(candidates, categories, keywords) {
            const matches = []
            const matchSeen = {}

            function addMatch(entry) {
                if (usedClean[entry.idClean] || matchSeen[entry.idClean]) return
                matchSeen[entry.idClean] = true
                matches.push(entry)
            }

            const candidateSet = {}
            for (let c = 0; c < candidates.length; c++) {
                candidateSet[candidates[c].toLowerCase().replace(/\.desktop$/, '')] = true
            }

            for (let i = 0; i < availableApps.length; i++) {
                const entry = availableApps[i]
                if (candidateSet[entry.idClean]) {
                    addMatch(entry)
                    continue
                }
                if (categories && categories.length > 0) {
                    if (categories.some(cat => entry.cats.includes(cat.toLowerCase()))) {
                        addMatch(entry)
                        continue
                    }
                }
                if (keywords && keywords.length > 0) {
                    const text = entry.idClean + " " + entry.nameLower + " " + entry.descLower
                    if (keywords.some(k => text.includes(k.toLowerCase()))) {
                        addMatch(entry)
                    }
                }
            }

            if (matches.length === 0) return null
            const chosen = matches[Math.floor(Math.random() * matches.length)]
            usedClean[chosen.idClean] = true
            return chosen.desktopId
        }

        const slotSpecs = [
            {
                candidates: [
                    "kitty.desktop", "ghostty.desktop", "com.mitchellh.ghostty.desktop",
                    "foot.desktop", "org.gnome.Console.desktop", "gnome-terminal.desktop",
                    "alacritty.desktop", "wezterm.desktop", "org.wezfurlong.wezterm.desktop",
                    "org.kde.konsole.desktop", "konsole.desktop", "com.system76.CosmicTerm.desktop",
                    "xterm.desktop", "rio.desktop"
                ],
                categories: ["TerminalEmulator"],
                keywords: ["terminal", "console"]
            },
            {
                candidates: [
                    "org.gnome.Nautilus.desktop", "nautilus.desktop", "thunar.desktop",
                    "org.kde.dolphin.desktop", "dolphin.desktop", "com.system76.CosmicFiles.desktop",
                    "nemo.desktop", "pcmanfm.desktop", "pcmanfm-qt.desktop", "caja.desktop"
                ],
                categories: ["FileManager"],
                keywords: ["file manager", "filemanager", "nautilus", "thunar", "dolphin"]
            },
            {
                candidates: [
                    "zen.desktop", "app.zen_browser.zen.desktop", "firefox.desktop",
                    "org.mozilla.firefox.desktop", "librewolf.desktop", "google-chrome.desktop",
                    "chromium.desktop", "brave-browser.desktop", "vivaldi-stable.desktop",
                    "microsoft-edge.desktop", "helium.desktop", "org.gnome.Epiphany.desktop",
                    "floorp.desktop", "qutebrowser.desktop"
                ],
                categories: ["WebBrowser"],
                keywords: ["browser", "firefox", "chrome", "chromium"]
            },
            {
                candidates: [
                    "spotify.desktop", "vlc.desktop", "mpv.desktop", "org.gnome.Totem.desktop",
                    "rhythmbox.desktop", "elisa.desktop", "amberol.desktop", "audacious.desktop",
                    "celluloid.desktop", "io.github.celluloid_player.Celluloid.desktop",
                    "org.kde.gwenview.desktop", "org.gnome.Loupe.desktop"
                ],
                categories: ["AudioVideo", "Audio", "Video", "Player", "Music"],
                keywords: ["media player", "music", "video"]
            },
            {
                candidates: [
                    "code.desktop", "dev.zed.Zed.desktop", "codium.desktop", "neovide.desktop",
                    "org.gnome.TextEditor.desktop", "org.kde.kate.desktop",
                    "org.gnome.DiskUtility.desktop", "org.gnome.Snapshot.desktop",
                    "gnome-system-monitor.desktop", "org.gnome.SystemMonitor.desktop",
                    "org.gnome.Calculator.desktop", "com.obsproject.Studio.desktop"
                ],
                categories: ["TextEditor", "Development", "Utility", "System"],
                keywords: ["editor", "disk", "camera", "calculator", "monitor"]
            }
        ]

        for (let s = 0; s < slotSpecs.length; s++) {
            const spec = slotSpecs[s]
            const picked = pickRandomFromCategory(spec.candidates, spec.categories, spec.keywords)
            if (picked) pickedIds.push(picked)
        }

        // Top up to 5 items with random available apps if any categories had no installed apps
        if (pickedIds.length < 5) {
            const remaining = availableApps.filter(entry => !usedClean[entry.idClean])
            while (pickedIds.length < 5 && remaining.length > 0) {
                const idx = Math.floor(Math.random() * remaining.length)
                const extra = remaining.splice(idx, 1)[0]
                usedClean[extra.idClean] = true
                pickedIds.push(extra.desktopId)
            }
        }

        return pickedIds
    }

    function setDashboardWidget(val) { dashboardWidget = val; saveConfig() }
    function setWeatherLocationMode(val) {
        weatherLocationMode = val
        saveConfig()
        if (Services.Weather) Services.Weather.refresh()
    }
    function setWeatherCustomCity(val) {
        weatherCustomCity = val
        saveConfig()
        if (Services.Weather) Services.Weather.refresh()
    }
    function setWeatherUnit(val) {
        weatherUnit = val
        saveConfig()
        if (Services.Weather) Services.Weather.refresh()
    }
    function setWeatherAutoRefresh(val) { weatherAutoRefresh = val; saveConfig() }
    function setDashboardShowMetrics(val) { dashboardShowMetrics = val; saveConfig() }
    function setDashboardShowSpecs(val) { dashboardShowSpecs = val; saveConfig() }
    function setDashboardShowActions(val) { dashboardShowActions = val; saveConfig() }
    function setDashboardMetricsStyle(val) { dashboardMetricsStyle = val; saveConfig() }

    function setFirstRunCompleted(val) { firstRunCompleted = val; saveConfig() }
    function setCornerRadius(radius) {
        cornerRadius = radius
        if (Services.Compositor) {
            Services.Compositor.setOption("rounding", radius)
        }
        saveConfig()
    }
    function setUiScale(scale) { uiScale = scale; saveConfig() }
    function setFontFamily(family) { fontFamily = family; saveConfig() }
    function setFontMono(family) { fontMono = family; saveConfig() }
    function setFontDisplay(family) { fontDisplay = family; saveConfig() }
    function setGlassOpacity(op) { glassOpacity = op; saveConfig() }
    function setPerformanceMode(mode) { performanceMode = mode; saveConfig() }

    // ── Processes ────────────────────────────────────────────────────────────
    Process {
        id: matugenProc
        property string rawOutput: ""
        stdout: SplitParser {
            onRead: chunk => {
                matugenProc.rawOutput += chunk
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.matugenGenerating = false
            var trimmed = matugenProc.rawOutput.trim()
            if (trimmed.length > 0 && trimmed.startsWith("{")) {
                try {
                    var data = JSON.parse(trimmed)
                    if (data && data.colors) {
                        if (data.colors.primary) {
                            if (data.colors.primary.dark) root.matugenDarkPrimary = data.colors.primary.dark.color
                            if (data.colors.primary.light) root.matugenLightPrimary = data.colors.primary.light.color
                        }
                        if (data.colors.secondary) {
                            if (data.colors.secondary.dark) root.matugenDarkSecondary = data.colors.secondary.dark.color
                            if (data.colors.secondary.light) root.matugenLightSecondary = data.colors.secondary.light.color
                        }
                        if (data.colors.surface) {
                            if (data.colors.surface.dark) root.matugenDarkSurface = data.colors.surface.dark.color
                            if (data.colors.surface.light) root.matugenLightSurface = data.colors.surface.light.color
                        }
                        if (data.colors.on_primary) {
                            if (data.colors.on_primary.dark) root.matugenDarkOnPrimary = data.colors.on_primary.dark.color
                            if (data.colors.on_primary.light) root.matugenLightOnPrimary = data.colors.on_primary.light.color
                        }

                        if (root.useMatugen || root.accentName === "Matugen (Wallpaper)") {
                            root.accentName = "Matugen (Wallpaper)"
                            root.accentColor = (root.themeMode === "light") ? root.matugenLightPrimary : root.matugenDarkPrimary
                        }
                        root.saveConfig()
                        root.matugenUpdated()
                    }
                } catch (e) {
                }
            }
        }
    }

    Process {
        id: loadConfigProc
        property string rawData: ""
        command: [
            "sh", "-c",
            "if [ -f \"" + root.declConfigPath + "\" ]; then tr -d '\\r\\n' < \"" + root.declConfigPath + "\"; " +
            "elif [ -f \"" + root.cacheConfigPath + "\" ]; then tr -d '\\r\\n' < \"" + root.cacheConfigPath + "\"; " +
            "elif [ -f \"" + root.defaultsConfigPath + "\" ]; then tr -d '\\r\\n' < \"" + root.defaultsConfigPath + "\"; " +
            "else echo ''; fi"
        ]
        stdout: SplitParser {
            onRead: chunk => {
                loadConfigProc.rawData += chunk
            }
        }
        onExited: (exitCode, exitStatus) => {
            var wasFirstRun = false
            var trimmed = loadConfigProc.rawData.trim()
            if (trimmed.length > 0 && trimmed.startsWith("{")) {
                try {
                    var parsed = JSON.parse(trimmed)
                    root.applyData(parsed)
                    root.isLoaded = true
                    if (parsed.firstRunCompleted !== true && root.firstRunCompleted !== true) {
                        wasFirstRun = true
                    }
                } catch (e) {
                    root.isLoaded = true
                }
            } else {
                root.isLoaded = true
                wasFirstRun = true
            }
            root._ensureDefaultDockApps()
            root.initialLoadFinished(wasFirstRun)
        }
    }

    Process {
        id: saveConfigProc
        property string payload: ""
        property bool hasPendingSave: false
        property string pendingPayload: ""
        command: ["sh", "-c",
            "mkdir -p \"" + root.cacheDir + "\" \"" + root.configDir + "\" && " +
            "printf '%s' \"$1\" > \"" + root.cacheConfigPath + ".tmp\" && mv -f \"" + root.cacheConfigPath + ".tmp\" \"" + root.cacheConfigPath + "\" && " +
            "printf '%s' \"$1\" > \"" + root.declConfigPath + ".tmp\" && mv -f \"" + root.declConfigPath + ".tmp\" \"" + root.declConfigPath + "\"",
            "sh", payload]
        onExited: (exitCode) => {
            if (saveConfigProc.hasPendingSave) {
                saveConfigProc.hasPendingSave = false
                saveConfigProc.payload = saveConfigProc.pendingPayload
                saveConfigProc.pendingPayload = ""
                saveConfigProc.running = true
            }
        }
    }

    Process {
        id: backupProc
        stdout: SplitParser {
            onRead: data => {
                const t = data.trim()
                if (t.length > 0) root.lastBackupTime = t
            }
        }
    }

    Process {
        id: restoreProc
        stdout: SplitParser {
            onRead: data => {
                try {
                    var parsed = JSON.parse(data.trim())
                    root.applyData(parsed)
                    root.saveConfig()
                } catch (e) {
                }
            }
        }
    }
}
