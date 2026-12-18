//@ pragma UseQApplication
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "services" as Services
import "modules/notifications" as Notif
import "modules/launcher" as Launcher
import "modules/clipboard" as Clipboard
import "modules/osd" as Osd
import "modules/powermenu" as PowerMenu
import "modules/bar" as Bar
import "modules/controlcenter" as ControlCenter
import "modules/calendar" as CalendarModule
import "modules/lockscreen" as LockscreenModule
import "modules/dashboard" as DashboardModule
import "modules/wallpaper" as WallpaperModule
import "modules/settings" as SettingsModule
import "modules/welcome" as WelcomeModule
import "modules/battery" as BatteryModule
import "modules/volume" as VolumeModule
import "modules/emoji" as EmojiModule
import "modules/sysmon" as SysmonModule
import "modules/dock" as DockModule
import "modules/screenshot" as ScreenshotModule
import "modules/recorder"


ShellRoot {
    RecorderPanel {}

    // Native QML wallpaper layer (serves as wallpaper renderer and fallback for swww)
    WallpaperModule.Wallpaper {}

    Osd.Osd {}
    Notif.Center {}
    Notif.Popup {}
    // Osd.PowerOsd {} // Disabled — charging status is now shown in DynamicIsland
    Bar.Bar {}
    DockModule.Dock { id: dockWindow }
    DockModule.DockMenu { id: dockMenuWindow }
    ControlCenter.ControlCenter { id: controlCenter }
    LockscreenModule.Lockscreen { id: lockscreenWindow }

    Loader {
        id: identifyLoader
        active: Services.OverlayManager ? Services.OverlayManager.identifyMonitorsActive : false
        sourceComponent: Variants {
            model: Quickshell.screens
            // PanelWindow is created by Variants at runtime; qmlls incorrectly
            // reports it as uncreatable because it is a proxy-backed type.
            // qmllint disable uncreatable-type
            delegate: PanelWindow {
                id: idWin
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "quickshell:identify"
                exclusiveZone: -1

                Rectangle {
                    anchors.centerIn: parent
                    width: 280
                    height: 180
                    radius: 20
                    color: Qt.rgba(0.08, 0.08, 0.12, 0.94)
                    border.color: Services.Theme.accent
                    border.width: 3

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 19
                        color: "transparent"
                        border.color: Qt.rgba(1, 1, 1, 0.2)
                        border.width: 1
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 52
                            Layout.preferredHeight: 52
                            radius: 26
                            color: Qt.rgba(Services.Theme.accent.r, Services.Theme.accent.g, Services.Theme.accent.b, 0.22)
                            border.color: Services.Theme.accent
                            border.width: 2

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    if (!Quickshell.screens) return "1"
                                    for (let i = 0; i < Quickshell.screens.length; i++) {
                                        if (Quickshell.screens[i].name === idWin.modelData.name) return String(i + 1)
                                    }
                                    return "1"
                                }
                                font.pixelSize: 26
                                font.bold: true
                                color: Services.Theme.accent
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: idWin.modelData.name || "Display"
                            font.pixelSize: 20
                            font.bold: true
                            color: "#ffffff"
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: idWin.modelData.width + " × " + idWin.modelData.height
                            font.pixelSize: 13
                            font.family: Services.Theme.fontMono
                            color: Services.Theme.textSecondary
                        }
                    }
                }
            }
        }
    }

    // ── Lazy-loaded Transient Modules ─────────────────────────────────────────

    // Settings
    Loader {
        id: settingsLoader
        active: false
        sourceComponent: SettingsModule.Settings {
            onVisibleChanged: {
                if (!visible) settingsUnloadTimer.restart()
                else settingsUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: settingsUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!settingsWindow.visible) settingsLoader.active = false
        }
    }
    QtObject {
        id: settingsWindow
        readonly property bool visible: settingsLoader.active && settingsLoader.item && settingsLoader.item.visible

        function show(tabIndex, subTabIndex) {
            settingsUnloadTimer.stop()
            if (!settingsLoader.active) settingsLoader.active = true
            if (settingsLoader.item) settingsLoader.item.show(tabIndex, subTabIndex)
        }
        function hide() {
            if (settingsLoader.item) settingsLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }

    // App Launcher
    Loader {
        id: launcherLoader
        active: false
        sourceComponent: Launcher.Launcher {
            onVisibleChanged: {
                if (!visible) launcherUnloadTimer.restart()
                else launcherUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: launcherUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!launcherWindow.visible) launcherLoader.active = false
        }
    }
    QtObject {
        id: launcherWindow
        readonly property bool visible: launcherLoader.active && launcherLoader.item && launcherLoader.item.visible

        function show() {
            launcherUnloadTimer.stop()
            if (!launcherLoader.active) launcherLoader.active = true
            if (launcherLoader.item) launcherLoader.item.show()
        }
        function hide() {
            if (launcherLoader.item) launcherLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }

    // Emoji Picker
    Loader {
        id: emojiPickerLoader
        active: false
        sourceComponent: EmojiModule.EmojiPicker {
            onVisibleChanged: {
                if (!visible) emojiPickerUnloadTimer.restart()
                else emojiPickerUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: emojiPickerUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!emojiPickerWindow.visible) emojiPickerLoader.active = false
        }
    }
    QtObject {
        id: emojiPickerWindow
        readonly property bool visible: emojiPickerLoader.active && emojiPickerLoader.item && emojiPickerLoader.item.visible

        function show() {
            emojiPickerUnloadTimer.stop()
            if (!emojiPickerLoader.active) emojiPickerLoader.active = true
            if (emojiPickerLoader.item) emojiPickerLoader.item.show()
        }
        function hide() {
            if (emojiPickerLoader.item) emojiPickerLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }

    // Dashboard
    Loader {
        id: dashboardLoader
        active: false
        sourceComponent: DashboardModule.Dashboard {
            onVisibleChanged: {
                if (!visible) dashboardUnloadTimer.restart()
                else dashboardUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: dashboardUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!dashboardWindow.visible) dashboardLoader.active = false
        }
    }
    QtObject {
        id: dashboardWindow
        readonly property bool visible: dashboardLoader.active && dashboardLoader.item && dashboardLoader.item.visible

        function show() {
            dashboardUnloadTimer.stop()
            if (!dashboardLoader.active) dashboardLoader.active = true
            if (dashboardLoader.item) dashboardLoader.item.show()
        }
        function hide() {
            if (dashboardLoader.item) dashboardLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }

    // Clipboard History
    Loader {
        id: clipboardLoader
        active: false
        sourceComponent: Clipboard.ClipboardHistory {
            onVisibleChanged: {
                if (!visible) clipboardUnloadTimer.restart()
                else clipboardUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: clipboardUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!clipboardWindow.visible) clipboardLoader.active = false
        }
    }
    QtObject {
        id: clipboardWindow
        readonly property bool visible: clipboardLoader.active && clipboardLoader.item && clipboardLoader.item.visible

        function show() {
            clipboardUnloadTimer.stop()
            if (!clipboardLoader.active) clipboardLoader.active = true
            if (clipboardLoader.item) clipboardLoader.item.show()
        }
        function hide() {
            if (clipboardLoader.item) clipboardLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }

    // Screenshot UI
    Loader {
        id: screenshotLoader
        active: false
        sourceComponent: ScreenshotModule.ScreenshotOverlay {
            onVisibleChanged: {
                if (!visible && !busy) screenshotUnloadTimer.restart()
                else screenshotUnloadTimer.stop()
            }
            onBusyChanged: {
                if (!visible && !busy) screenshotUnloadTimer.restart()
                else screenshotUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: screenshotUnloadTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (!screenshotWindow.visible && !screenshotWindow.busy) screenshotLoader.active = false
        }
    }
    QtObject {
        id: screenshotWindow
        readonly property bool visible: screenshotLoader.active && screenshotLoader.item && screenshotLoader.item.visible
        readonly property bool busy: screenshotLoader.active && screenshotLoader.item && screenshotLoader.item.busy

        function show() {
            screenshotUnloadTimer.stop()
            if (!screenshotLoader.active) screenshotLoader.active = true
            if (screenshotLoader.item) screenshotLoader.item.show()
        }
        function hide() {
            if (screenshotLoader.item) screenshotLoader.item.hide()
        }
        function toggle() {
            if (visible || busy) hide()
            else show()
        }
    }

    // Power Menu
    Loader {
        id: powerMenuLoader
        active: false
        sourceComponent: PowerMenu.PowerMenu {
            onMenuVisibleChanged: {
                if (!menuVisible) powerMenuUnloadTimer.restart()
                else powerMenuUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: powerMenuUnloadTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!powerMenu.menuVisible) powerMenuLoader.active = false
        }
    }
    QtObject {
        id: powerMenu
        readonly property bool menuVisible: powerMenuLoader.active && powerMenuLoader.item && powerMenuLoader.item.menuVisible

        function open() {
            powerMenuUnloadTimer.stop()
            if (!powerMenuLoader.active) powerMenuLoader.active = true
            if (powerMenuLoader.item) powerMenuLoader.item.open()
        }
        function close() {
            if (powerMenuLoader.item) powerMenuLoader.item.close()
        }
        function toggle() {
            if (menuVisible) close()
            else open()
        }
    }

    // Battery Panel
    Loader {
        id: batteryLoader
        active: false
        sourceComponent: BatteryModule.Battery {
            onVisibleChanged: {
                if (!visible) batteryUnloadTimer.restart()
                else batteryUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: batteryUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!batteryWindow.visible && !Services.OverlayManager.batteryPanelVisible) batteryLoader.active = false
        }
    }
    Connections {
        target: Services.OverlayManager
        function onBatteryPanelVisibleChanged() {
            if (Services.OverlayManager.batteryPanelVisible) {
                batteryUnloadTimer.stop()
                batteryLoader.active = true
            }
        }
    }
    QtObject {
        id: batteryWindow
        readonly property bool visible: batteryLoader.active && batteryLoader.item && batteryLoader.item.visible

        function show() {
            batteryUnloadTimer.stop()
            if (!batteryLoader.active) batteryLoader.active = true
            Services.OverlayManager.batteryPanelVisible = true
            if (batteryLoader.item) batteryLoader.item.show()
        }
        function hide() {
            Services.OverlayManager.batteryPanelVisible = false
            if (batteryLoader.item) batteryLoader.item.hide()
        }
        function toggle() {
            if (Services.OverlayManager.batteryPanelVisible || visible) hide()
            else show()
        }
    }

    // Volume Panel
    Loader {
        id: volumeLoader
        active: false
        sourceComponent: VolumeModule.Volume {
            onVisibleChanged: {
                if (!visible) volumeUnloadTimer.restart()
                else volumeUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: volumeUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!volumeWindow.visible && !Services.OverlayManager.volumePanelVisible) volumeLoader.active = false
        }
    }
    Connections {
        target: Services.OverlayManager
        function onVolumePanelVisibleChanged() {
            if (Services.OverlayManager.volumePanelVisible) {
                volumeUnloadTimer.stop()
                volumeLoader.active = true
            }
        }
    }
    QtObject {
        id: volumeWindow
        readonly property bool visible: volumeLoader.active && volumeLoader.item && volumeLoader.item.visible

        function show() {
            volumeUnloadTimer.stop()
            if (!volumeLoader.active) volumeLoader.active = true
            Services.OverlayManager.volumePanelVisible = true
            if (volumeLoader.item) volumeLoader.item.show()
        }
        function hide() {
            Services.OverlayManager.volumePanelVisible = false
            if (volumeLoader.item) volumeLoader.item.hide()
        }
        function toggle() {
            if (Services.OverlayManager.volumePanelVisible || visible) hide()
            else show()
        }
    }

    // Sysmon Panel
    Loader {
        id: sysmonLoader
        active: false
        sourceComponent: SysmonModule.Sysmon {
            onVisibleChanged: {
                if (!visible) sysmonUnloadTimer.restart()
                else sysmonUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: sysmonUnloadTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!sysmonWindow.visible && !Services.OverlayManager.sysmonPanelVisible) sysmonLoader.active = false
        }
    }
    Connections {
        target: Services.OverlayManager
        function onSysmonPanelVisibleChanged() {
            if (Services.OverlayManager.sysmonPanelVisible) {
                sysmonUnloadTimer.stop()
                sysmonLoader.active = true
            }
        }
    }
    QtObject {
        id: sysmonWindow
        readonly property bool visible: sysmonLoader.active && sysmonLoader.item && sysmonLoader.item.visible

        function show() {
            sysmonUnloadTimer.stop()
            if (!sysmonLoader.active) sysmonLoader.active = true
            Services.OverlayManager.sysmonPanelVisible = true
            if (sysmonLoader.item) sysmonLoader.item.show()
        }
        function hide() {
            Services.OverlayManager.sysmonPanelVisible = false
            if (sysmonLoader.item) sysmonLoader.item.hide()
        }
        function toggle() {
            if (Services.OverlayManager.sysmonPanelVisible || visible) hide()
            else show()
        }
    }

    // Calendar Panel
    Loader {
        id: calendarLoader
        active: false
        sourceComponent: CalendarModule.Calendar {
            onVisibleChanged: {
                if (!visible) calendarUnloadTimer.restart()
                else calendarUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: calendarUnloadTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!Services.OverlayManager.calendarVisible) calendarLoader.active = false
        }
    }
    Connections {
        target: Services.OverlayManager
        function onCalendarVisibleChanged() {
            if (Services.OverlayManager.calendarVisible) {
                calendarUnloadTimer.stop()
                calendarLoader.active = true
            }
        }
    }

    // Welcome Wizard
    Loader {
        id: welcomeLoader
        active: false
        sourceComponent: WelcomeModule.Welcome {
            onVisibleChanged: {
                if (!visible) welcomeUnloadTimer.restart()
                else welcomeUnloadTimer.stop()
            }
        }
    }
    Timer {
        id: welcomeUnloadTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (!welcomeWindow.visible) welcomeLoader.active = false
        }
    }
    QtObject {
        id: welcomeWindow
        readonly property bool visible: welcomeLoader.active && welcomeLoader.item && welcomeLoader.item.visible

        function show() {
            welcomeUnloadTimer.stop()
            if (!welcomeLoader.active) welcomeLoader.active = true
            if (welcomeLoader.item) welcomeLoader.item.show()
        }
        function hide() {
            if (welcomeLoader.item) welcomeLoader.item.hide()
        }
        function toggle() {
            if (visible) hide()
            else show()
        }
    }


    Connections {
        target: Services.OverlayManager
        function onLauncherToggleRequested() { launcherWindow.toggle() }
        function onEmojiToggleRequested() { emojiPickerWindow.toggle() }
        function onEmojiShowRequested() { emojiPickerWindow.show() }
        function onDashboardToggleRequested() { dashboardWindow.toggle() }
        function onSettingsToggleRequested() { settingsWindow.toggle() }
        function onSettingsShowRequested(tabIndex, subTabIndex) { settingsWindow.show(tabIndex, subTabIndex) }
        function onWelcomeToggleRequested() { welcomeWindow.toggle() }
        function onWelcomeShowRequested() { welcomeWindow.show() }
    }

    // ── Notification center (history panel) ──────────────────────────────────
    IpcHandler {
        target: "notifCenter"
        function toggle() { Services.Notifications.centerVisible = !Services.Notifications.centerVisible }
        function clear()  { Services.Notifications.clearHistory() }
        function dnd()    { Services.Notifications.doNotDisturb = !Services.Notifications.doNotDisturb }
    }

    // ── Control Center ───────────────────────────────────────────────────────
    IpcHandler {
        target: "controlCenter"
        function toggle() { controlCenter.toggle() }
        function show()   { controlCenter.show() }
        function hide()   { controlCenter.hide() }
    }

    // ── Battery Panel ────────────────────────────────────────────────────────
    IpcHandler {
        target: "battery"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) batteryWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) batteryWindow.show() }
        function hide():   void { batteryWindow.hide() }
    }

    // ── Volume Panel ─────────────────────────────────────────────────────────
    IpcHandler {
        target: "volume"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) volumeWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) volumeWindow.show() }
        function hide():   void { volumeWindow.hide() }
    }

    // ── System & Task Manager Panel ──────────────────────────────────────────
    IpcHandler {
        target: "sysmon"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) sysmonWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) sysmonWindow.show() }
        function hide():   void { sysmonWindow.hide() }
    }

    // ── Calendar Panel ───────────────────────────────────────────────────────
    IpcHandler {
        target: "calendar"
        function toggle(): void {
            if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) {
                const newState = !Services.OverlayManager.calendarVisible
                if (newState) Services.OverlayManager.closeAllExcept("calendar")
                Services.OverlayManager.calendarVisible = newState
            }
        }
        function show(): void {
            if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) {
                Services.OverlayManager.closeAllExcept("calendar")
                Services.OverlayManager.calendarVisible = true
            }
        }
        function hide(): void { Services.OverlayManager.calendarVisible = false }
    }

    // ── Dashboard ────────────────────────────────────────────────────────────
    IpcHandler {
        target: "dashboard"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) dashboardWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) dashboardWindow.show() }
        function hide():   void { dashboardWindow.hide() }
    }

    // ── Launcher ─────────────────────────────────────────────────────────────
    IpcHandler {
        target: "launcher"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) launcherWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) launcherWindow.show() }
        function hide():   void { launcherWindow.hide() }
    }

    // ── Wallpaper Selector (Integrated in Dynamic Island) ───────────────────
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) Services.OverlayManager.wallpaperToggleRequested() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) Services.OverlayManager.wallpaperShowRequested() }
        function hide():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) Services.OverlayManager.wallpaperToggleRequested() }
        function set(path: string): void { if (Services.Wallpaper) Services.Wallpaper.setWallpaper(path) }
    }

    // ── Emoji Picker ─────────────────────────────────────────────────────────
    IpcHandler {
        target: "emoji"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) emojiPickerWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) emojiPickerWindow.show() }
        function hide():   void { emojiPickerWindow.hide() }
    }

    IpcHandler {
        target: "emojiPicker"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) emojiPickerWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) emojiPickerWindow.show() }
        function hide():   void { emojiPickerWindow.hide() }
    }

    // ── Clipboard ────────────────────────────────────────────────────────────
    IpcHandler {
        target: "clipboard"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) clipboardWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) clipboardWindow.show() }
        function hide():   void { clipboardWindow.hide() }
    }

    // ── Screenshot ───────────────────────────────────────────────────────────
    IpcHandler {
        target: "screenshot"
        function region(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) screenshotWindow.show() }
        function show():   void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) screenshotWindow.show() }
        function hide():   void { screenshotWindow.hide() }
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) screenshotWindow.toggle() }
    }

    // ── Power menu ───────────────────────────────────────────────────────────
    IpcHandler {
        target: "powermenu"
        function toggle() { (powerMenu.menuVisible ? powerMenu.close() : powerMenu.open()) }
        function open()   { powerMenu.open() }
        function close()  { powerMenu.close() }
    }

    // ── Lockscreen ───────────────────────────────────────────────────────────
    IpcHandler {
        target: "lockscreen"
        function toggle() { lockscreenWindow.toggle() }
        function show()   { lockscreenWindow.show() }
        function hide()   { lockscreenWindow.hide() }
        function lock()   { lockscreenWindow.lock() }
    }

    // ── Settings ─────────────────────────────────────────────────────────────
    IpcHandler {
        target: "settings"
        function toggle(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) settingsWindow.toggle() }
        function show(): void { if (!Services.OverlayManager.isLocked && !Services.OverlayManager.isWizardActive) settingsWindow.show() }
        function hide(): void { settingsWindow.hide() }
    }

    // ── Welcome Setup Wizard ─────────────────────────────────────────────────
    IpcHandler {
        target: "welcome"
        function toggle(): void { if (!Services.OverlayManager.isLocked) welcomeWindow.toggle() }
        function show():   void { if (!Services.OverlayManager.isLocked) welcomeWindow.show() }
        function hide():   void { welcomeWindow.hide() }
    }

    // ── Application Dock ─────────────────────────────────────────────────────
    IpcHandler {
        target: "dock"
        function toggle(): void {
            if (Services.Config) {
                Services.Config.setDockEnabled(!Services.Config.dockEnabled)
            }
        }
        function enable(): void { if (Services.Config) Services.Config.setDockEnabled(true) }
        function disable(): void { if (Services.Config) Services.Config.setDockEnabled(false) }
        function refresh(): void {
            if (Services.DockService) Services.DockService.refreshClients()
        }
    }

    // ── Performance Governor ─────────────────────────────────────────────────
    IpcHandler {
        target: "performance"
        function getProfile(): string { return Services.Performance ? Services.Performance.profile : "normal" }
        function getMode(): string { return Services.Performance ? Services.Performance.userMode : "auto" }
        function setMode(mode: string): void { if (Services.Performance) Services.Performance.setUserMode(mode) }
        function status(): string {
            if (!Services.Performance) return "unavailable"
            return JSON.stringify({
                profile: Services.Performance.profile,
                userMode: Services.Performance.userMode,
                isAutomatic: Services.Performance.isAutomatic,
                cpuUsage: Services.Sysmon ? Services.Sysmon.cpuUsage : 0,
                memAvailPct: Services.Sysmon ? Services.Sysmon.memAvailablePct : 100,
                cpuPsi: Services.Sysmon ? Services.Sysmon.cpuPsi : 0,
                memPsi: Services.Sysmon ? Services.Sysmon.memPsi : 0
            })
        }
    }

    // ── Shell lifecycle / reload ──────────────────────────────────────────────
    Process {
        id: reloadTriggerProc
        command: ["sh", "-c", "touch \"" + (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "user")) + "/.config/quickshell/shell.qml\" || pkill -USR1 qs || pkill -USR1 quickshell"]
    }

    IpcHandler {
        target: "shell"
        function reload(): void {
            reloadTriggerProc.running = false
            reloadTriggerProc.running = true
        }
    }

    // ── Auto-lock on system suspend / sleep ──────────────────────────────────
    Process {
        id: sleepWatcher
        command: [
            "dbus-monitor", "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"
        ]
        running: true
        stdout: SplitParser {
            onRead: data => {
                if (data.includes("boolean true")) {
                    lockscreenWindow.lock()
                }
            }
        }
        onExited: (code, status) => {
            sleepRestartTimer.restart()
        }
    }

    Timer {
        id: sleepRestartTimer
        interval: 2000
        repeat: false
        onTriggered: sleepWatcher.running = true
    }
}

