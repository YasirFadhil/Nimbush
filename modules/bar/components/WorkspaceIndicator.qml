import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../services" as Services

RowLayout {
    id: wsRoot
    spacing: isMinimal ? 4 : (isMacMenuBar ? 4 : 8)

    property real maxMenuRightEdge: 9999
    readonly property string barStyle: Services.Config ? Services.Config.barStyle : "islands"
    readonly property string workspaceStyle: Services.Config ? Services.Config.workspaceStyle : "pills"
    readonly property bool showAll: Services.Config ? Services.Config.workspaceShowAll : true
    readonly property bool isIslands: barStyle === "islands"
    readonly property bool isMinimal: barStyle === "minimal"
    readonly property bool isFloating: barStyle === "floating"
    readonly property bool isUnified: barStyle === "unified"
    readonly property bool isMacMenuBar: isIslands

    readonly property int pillHeight: isMinimal ? 24 : 28
    readonly property int pillRadius: isMinimal ? 6 : (isIslands ? 14 : 10)

    // Hover background & bare light foreground for macOS-style pills
    readonly property bool glassDark: Services.Theme.isDark
    readonly property color barTextPrimary: isMacMenuBar ? "#f6f6f9" : Services.Theme.textPrimary
    readonly property color barTextSecondary: isMacMenuBar ? "#d8d8e4" : Services.Theme.textSecondary
    function getPillBg(hovered) {
        if (isMacMenuBar)
            return hovered
                ? Qt.rgba(1, 1, 1, glassDark ? 0.14 : 0.22)
                : "transparent"
        if (isMinimal) return hovered ? Services.Theme.bgHover : "transparent"
        if (hovered) return glassDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.65)
        return glassDark ? Qt.rgba(0.11, 0.11, 0.12, 0.55) : Qt.rgba(1, 1, 1, 0.48)
    }

    function getPillBorder(hovered) {
        if (isMacMenuBar) return "transparent"
        if (isMinimal) return hovered ? Services.Theme.borderHighlight : "transparent"
        if (hovered) return glassDark ? Qt.rgba(1, 1, 1, 0.38) : Qt.rgba(1, 1, 1, 0.85)
        return glassDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.65)
    }

    function getAppDisplayName(appId) {
        const raw = String(appId || "").trim()
        if (!raw) return "Desktop"

        const key = raw.toLowerCase()
        const aliases = {
            "org.wezfurlong.wezterm": "WezTerm",
            "org.gnome.terminal": "Terminal",
            "org.gnome.console": "Console",
            "org.gnome.nautilus": "Files",
            "org.kde.dolphin": "Dolphin",
            "org.kde.konsole": "Konsole",
            "org.xfce.thunar": "Thunar",
            "thunar": "Thunar",
            "org.mozilla.firefox": "Firefox",
            "firefox": "Firefox",
            "brave-browser": "Brave Browser",
            "com.brave.browser": "Brave Browser",
            "chromium": "Chromium",
            "chromium-browser": "Chromium",
            "org.chromium.chromium": "Chromium",
            "google-chrome": "Google Chrome",
            "google-chrome-stable": "Google Chrome",
            "code": "Visual Studio Code",
            "code-oss": "Visual Studio Code",
            "com.spotify.client": "Spotify",
            "spotify": "Spotify",
            "org.telegram.desktop": "Telegram",
            "com.discordapp.discord": "Discord",
            "discord": "Discord",
            "org.quickshell": "Nimbush",
            "quickshell": "Nimbush",
            "kitty": "Kitty",
            "foot": "Foot",
            "footclient": "Foot",
            "alacritty": "Alacritty",
            "wezterm": "WezTerm",
            "xterm": "XTerm"
        }
        if (aliases[key]) return aliases[key]

        // Try ActiveApp for a richer name
        if (Services.ActiveApp && Services.ActiveApp.appName && Services.ActiveApp.appName !== "Desktop") {
            if (Services.ActiveApp.windowClass && Services.ActiveApp.windowClass.toLowerCase() === key) {
                return Services.ActiveApp.appName
            }
        }

        let name = raw.split(/[./]/).pop().replace(/[-_]+/g, " ").trim()
        if (!name) return "Desktop"
        return name.replace(/\b[a-z]/g, c => c.toUpperCase())
    }

    // ── Computed active application name ────────────────────────────────────
    readonly property string currentAppName: {
        if (Services.ActiveApp && Services.ActiveApp.hasWindow && Services.ActiveApp.appName) {
            return Services.ActiveApp.appName
        }
        return wsRoot.getAppDisplayName(Services.Workspaces ? Services.Workspaces.activeWindowAppId : "")
    }

    // ── AT-SPI / D-Bus native menu model ─────────────────────────────────────
    readonly property bool hasNativeMenu: Boolean(Services.AppMenu && Services.AppMenu.available && Services.AppMenu.model && Services.AppMenu.model.length > 0)
    readonly property var nativeMenuModel: (Services.AppMenu && Services.AppMenu.model) ? Services.AppMenu.model : []

    // ── App class detection helpers ───────────────────────────────────────────
    readonly property string activeAppClass: (Services.ActiveApp && Services.ActiveApp.windowClass) ? Services.ActiveApp.windowClass.toLowerCase() : ""
    readonly property bool isBrowserApp:    /(firefox|chrome|chromium|helium|brave|vivaldi|zen|librewolf|floorp|thorium|edge|opera|epiphany|midori|falkon|qutebrowser)/.test(activeAppClass)
    readonly property bool isChromiumApp:   /(chrome|chromium|helium|brave|vivaldi|thorium|edge|opera)/.test(activeAppClass)
    readonly property bool isFirefoxApp:    /(firefox|librewolf|zen|floorp)/.test(activeAppClass)
    readonly property bool isTerminalApp:   /(kitty|foot|footclient|alacritty|wezterm|konsole|gnome-terminal|gnome-console|xterm|rio|ghostty|blackbox|terminator|tilix|tabby|hyper)/.test(activeAppClass)
    readonly property bool isZedApp:        /(^|\.)zed(-|$)/.test(activeAppClass)
    readonly property bool isVSCodeApp:     /(code|codium|cursor|windsurf)/.test(activeAppClass)
    readonly property bool isEditorApp:     isZedApp || isVSCodeApp || /(subl|kate|gedit|featherpad|obsidian|mousepad|xed)/.test(activeAppClass)
    readonly property bool isFileManager:   /(nautilus|dolphin|thunar|nemo|pcmanfm|yazi)/.test(activeAppClass)
    readonly property bool isChatApp:       /(discord|vesktop|legcord|telegram|slack|whatsapp|signal|element|teams)/.test(activeAppClass)
    readonly property bool isSpotifyApp:    /spotify/.test(activeAppClass)
    readonly property bool isMediaApp:      !isSpotifyApp && /(vlc|mpv|celluloid|clementine|rhythmbox|lollypop|amberol|elisa|haruna)/.test(activeAppClass)

    // ── Context-Aware Smart Fallback Menu ─────────────────────────────────────
    readonly property bool isDesktopMode: !(Services.ActiveApp && Services.ActiveApp.hasWindow)
    readonly property var standardFallbackMenu: {
        if (isDesktopMode) {
            return [
                {
                    label: "File",
                    children: [
                        { label: "New Terminal",     launchCmd: "kitty" },
                        { label: "New File Manager", launchCmd: "nautilus" },
                        { separator: true },
                        { label: "Open Launcher",    actionType: "launcher" }
                    ]
                },
                {
                    label: "View",
                    children: [
                        { label: "Change Wallpaper...", actionType: "wallpaper" },
                        { label: "Control Center",      actionType: "controlCenter" },
                        { label: "Dashboard",           actionType: "keybinds" }
                    ]
                },
                {
                    label: "Go",
                    children: [
                        { label: "Home",              launchCmd: "nautilus ~" },
                        { label: "Downloads",         launchCmd: "nautilus ~/Downloads" },
                        { label: "Documents",         launchCmd: "nautilus ~/Documents" },
                        { separator: true },
                        { label: "Quickshell Config", launchCmd: "nautilus ~/.config/quickshell" }
                    ]
                },
                {
                    label: "Window",
                    children: [
                        { label: "Next Window", shortcut: "Super+Tab", actionType: "nextWindow" }
                    ]
                },
                {
                    label: "Help",
                    children: [
                        { label: "Settings...", actionType: "settings" },
                        { label: "Keybindings", actionType: "keybinds" }
                    ]
                }
            ]
        }

        var appName = currentAppName
        var fs = Services.ActiveApp && Services.ActiveApp.isFullscreen
        var fl = Services.ActiveApp && Services.ActiveApp.isFloating
        var deskActions = (Services.ActiveApp && Services.ActiveApp.actions) ? Services.ActiveApp.actions : []

        // ── FILE MENU ──────────────────────────────────────────────────────
        var fileItems = []
        if (isBrowserApp) {
            fileItems = [
                { label: "New Window",          shortcut: "Ctrl+N",         keyCombo: { key: "n",   mods: ["ctrl"] } },
                { label: "New Private Window",  shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",   mods: ["ctrl", "shift"] } },
                { label: "New Tab",             shortcut: "Ctrl+T",         keyCombo: { key: "t",   mods: ["ctrl"] } },
                { label: "Reopen Closed Tab",   shortcut: "Ctrl+Shift+T",   keyCombo: { key: "t",   mods: ["ctrl", "shift"] } },
                { label: "Open Location...",    shortcut: "Ctrl+L",         keyCombo: { key: "l",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Save Page As...",     shortcut: "Ctrl+S",         keyCombo: { key: "s",   mods: ["ctrl"] } },
                { label: "Print...",            shortcut: "Ctrl+P",         keyCombo: { key: "p",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Tab",           shortcut: "Ctrl+W",         keyCombo: { key: "w",   mods: ["ctrl"] } },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else if (isZedApp) {
            fileItems = [
                { label: "New File",            shortcut: "Ctrl+N",         keyCombo: { key: "n",     mods: ["ctrl"] } },
                { label: "New Window",          shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",     mods: ["ctrl", "shift"] } },
                { label: "Open...",             shortcut: "Ctrl+O",         keyCombo: { key: "o",     mods: ["ctrl"] } },
                { label: "Open Recent...",      shortcut: "Ctrl+Alt+O",     keyCombo: { key: "o",     mods: ["ctrl", "alt"] } },
                { separator: true },
                { label: "Save",                shortcut: "Ctrl+S",         keyCombo: { key: "s",     mods: ["ctrl"] } },
                { label: "Save As...",          shortcut: "Ctrl+Shift+S",   keyCombo: { key: "s",     mods: ["ctrl", "shift"] } },
                { label: "Save All",            shortcut: "Ctrl+Alt+S",     keyCombo: { key: "s",     mods: ["ctrl", "alt"] } },
                { separator: true },
                { label: "Settings",            shortcut: "Ctrl+,",         keyCombo: { key: "comma", mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Editor",        shortcut: "Ctrl+W",         keyCombo: { key: "w",     mods: ["ctrl"] } },
                { label: "Close Window",        shortcut: "Ctrl+Shift+W",   keyCombo: { key: "w",     mods: ["ctrl", "shift"] } },
                { label: "Quit " + appName,     shortcut: "Ctrl+Q",         keyCombo: { key: "q",     mods: ["ctrl"] } }
            ]
        } else if (isVSCodeApp) {
            fileItems = [
                { label: "New File",            shortcut: "Ctrl+N",         keyCombo: { key: "n",   mods: ["ctrl"] } },
                { label: "New Window",          shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",   mods: ["ctrl", "shift"] } },
                { label: "Open File...",        shortcut: "Ctrl+O",         keyCombo: { key: "o",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Save",                shortcut: "Ctrl+S",         keyCombo: { key: "s",   mods: ["ctrl"] } },
                { label: "Save All",            shortcut: "Ctrl+K S",       keyCombo: { key: "s",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Editor",        shortcut: "Ctrl+W",         keyCombo: { key: "w",   mods: ["ctrl"] } },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else if (isTerminalApp) {
            fileItems = [
                { label: "New Window",          shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",   mods: ["ctrl", "shift"] } },
                { label: "New Tab",             shortcut: "Ctrl+Shift+T",   keyCombo: { key: "t",   mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Close Tab",           shortcut: "Ctrl+Shift+W",   keyCombo: { key: "w",   mods: ["ctrl", "shift"] } },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else if (isFileManager) {
            fileItems = [
                { label: "New Window",          shortcut: "Ctrl+N",         keyCombo: { key: "n",   mods: ["ctrl"] } },
                { label: "New Tab",             shortcut: "Ctrl+T",         keyCombo: { key: "t",   mods: ["ctrl"] } },
                { label: "New Folder",          shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",   mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Close Tab",           shortcut: "Ctrl+W",         keyCombo: { key: "w",   mods: ["ctrl"] } },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" }
            ]
        } else if (isSpotifyApp) {
            fileItems = [
                { label: "New Playlist",        shortcut: "Ctrl+N",         keyCombo: { key: "n",   mods: ["ctrl"] } },
                { label: "New Playlist Folder", shortcut: "Ctrl+Shift+N",   keyCombo: { key: "n",   mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Settings...",         shortcut: "Ctrl+P",         keyCombo: { key: "p",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit Spotify",        shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else if (isChatApp) {
            fileItems = [
                { label: "Quick Switcher...",   shortcut: "Ctrl+K",         keyCombo: { key: "k",     mods: ["ctrl"] } },
                { label: "Settings...",         shortcut: "Ctrl+,",         keyCombo: { key: "comma", mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else if (isMediaApp) {
            fileItems = [
                { label: "Open File...",        shortcut: "Ctrl+O",         keyCombo: { key: "o",   mods: ["ctrl"] } },
                { label: "Open Location...",    shortcut: "Ctrl+L",         keyCombo: { key: "l",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        } else {
            fileItems = [
                { label: "New Window",          shortcut: "Ctrl+Shift+N",   actionType: "newWindow" },
                { separator: true },
                { label: "Close Window",        shortcut: "Super+Q",        actionType: "closeWindow" },
                { label: "Quit " + appName,     shortcut: "Super+Shift+Q",  actionType: "quitApp" }
            ]
        }

        // Inject .desktop entry actions
        if (deskActions.length > 0) {
            fileItems.push({ separator: true })
            for (var di = 0; di < deskActions.length; di++) {
                var da = deskActions[di]
                if (da && da.name) fileItems.push({ label: da.name, desktopActionIndex: di })
            }
        }

        // ── EDIT MENU ──────────────────────────────────────────────────────
        var editItems = []
        if (isTerminalApp) {
            editItems = [
                { label: "Copy",                shortcut: "Ctrl+Shift+C",   keyCombo: { key: "c",   mods: ["ctrl", "shift"] } },
                { label: "Paste",               shortcut: "Ctrl+Shift+V",   keyCombo: { key: "v",   mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Find...",             shortcut: "Ctrl+Shift+H",   keyCombo: { key: "h",   mods: ["ctrl", "shift"] } },
                { label: "Select All",          shortcut: "Ctrl+A",         keyCombo: { key: "a",   mods: ["ctrl"] } }
            ]
        } else if (isZedApp) {
            editItems = [
                { label: "Undo",                shortcut: "Ctrl+Z",         keyCombo: { key: "z",     mods: ["ctrl"] } },
                { label: "Redo",                shortcut: "Ctrl+Shift+Z",   keyCombo: { key: "z",     mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Cut",                 shortcut: "Ctrl+X",         keyCombo: { key: "x",     mods: ["ctrl"] } },
                { label: "Copy",                shortcut: "Ctrl+C",         keyCombo: { key: "c",     mods: ["ctrl"] } },
                { label: "Paste",               shortcut: "Ctrl+Shift+V",   keyCombo: { key: "v",     mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Toggle Line Comment", shortcut: "Ctrl+/",         keyCombo: { key: "slash", mods: ["ctrl"] } },
                { label: "Format Document",     shortcut: "Ctrl+Shift+I",   keyCombo: { key: "i",     mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Find in File...",     shortcut: "Ctrl+F",         keyCombo: { key: "f",     mods: ["ctrl"] } },
                { label: "Find in Project...",  shortcut: "Ctrl+Shift+F",   keyCombo: { key: "f",     mods: ["ctrl", "shift"] } }
            ]
        } else {
            editItems = [
                { label: "Undo",                shortcut: "Ctrl+Z",         keyCombo: { key: "z",   mods: ["ctrl"] } },
                { label: "Redo",                shortcut: "Ctrl+Shift+Z",   keyCombo: { key: "z",   mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Cut",                 shortcut: "Ctrl+X",         actionType: "cut" },
                { label: "Copy",                shortcut: "Ctrl+C",         actionType: "copy" },
                { label: "Paste",               shortcut: "Ctrl+V",         actionType: "paste" },
                { separator: true },
                { label: "Select All",          shortcut: "Ctrl+A",         actionType: "selectAll" },
                { label: "Find...",             shortcut: "Ctrl+F",         keyCombo: { key: "f",   mods: ["ctrl"] } }
            ]
        }

        // ── VIEW MENU ──────────────────────────────────────────────────────
        var viewItems = [
            { label: fs ? "Exit Fullscreen" : "Enter Fullscreen", shortcut: "Super+F", actionType: "fullscreen" },
            { label: fl ? "Tile Window"     : "Float Window",     shortcut: "Super+T", actionType: "float" },
            { label: "Center Window",                              shortcut: "Super+C", actionType: "center" }
        ]
        if (isBrowserApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Reload Page",         shortcut: "Ctrl+R",         keyCombo: { key: "r",       mods: ["ctrl"] } },
                { label: "Hard Reload",         shortcut: "Ctrl+Shift+R",   keyCombo: { key: "r",       mods: ["ctrl", "shift"] } },
                { label: "Zoom In",             shortcut: "Ctrl++",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } },
                { label: "Reset Zoom",          shortcut: "Ctrl+0",         keyCombo: { key: "0",       mods: ["ctrl"] } },
                { separator: true },
                { label: "Developer Tools",     shortcut: "Ctrl+Shift+I",   keyCombo: { key: "i",       mods: ["ctrl", "shift"] } },
                { label: "View Source",         shortcut: "Ctrl+U",         keyCombo: { key: "u",       mods: ["ctrl"] } }
            ])
        } else if (isZedApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Command Palette...",  shortcut: "Ctrl+Shift+P",   keyCombo: { key: "p",       mods: ["ctrl", "shift"] } },
                { label: "Project Panel",       shortcut: "Ctrl+Shift+E",   keyCombo: { key: "e",       mods: ["ctrl", "shift"] } },
                { label: "Git Panel",           shortcut: "Ctrl+Shift+G",   keyCombo: { key: "g",       mods: ["ctrl", "shift"] } },
                { label: "Toggle Left Dock",    shortcut: "Ctrl+Shift+B",   keyCombo: { key: "b",       mods: ["ctrl", "shift"] } },
                { label: "Toggle Bottom Dock",  shortcut: "Ctrl+J",         keyCombo: { key: "j",       mods: ["ctrl"] } },
                { label: "Toggle Terminal",     shortcut: "Ctrl+`",         keyCombo: { key: "grave",   mods: ["ctrl"] } },
                { separator: true },
                { label: "Zoom In",             shortcut: "Ctrl+=",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } },
                { label: "Reset Zoom",          shortcut: "Ctrl+0",         keyCombo: { key: "0",       mods: ["ctrl"] } }
            ])
        } else if (isVSCodeApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Command Palette...",  shortcut: "Ctrl+Shift+P",   keyCombo: { key: "p",       mods: ["ctrl", "shift"] } },
                { label: "Toggle Sidebar",      shortcut: "Ctrl+B",         keyCombo: { key: "b",       mods: ["ctrl"] } },
                { label: "Toggle Terminal",     shortcut: "Ctrl+`",         keyCombo: { key: "grave",   mods: ["ctrl"] } }
            ])
        } else if (isTerminalApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Zoom In",             shortcut: "Ctrl++",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } },
                { label: "Reset Zoom",          shortcut: "Ctrl+0",         keyCombo: { key: "0",       mods: ["ctrl"] } }
            ])
        } else if (isSpotifyApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Search",              shortcut: "Ctrl+L",         keyCombo: { key: "l",       mods: ["ctrl"] } },
                { label: "Filter",              shortcut: "Ctrl+F",         keyCombo: { key: "f",       mods: ["ctrl"] } },
                { separator: true },
                { label: "Zoom In",             shortcut: "Ctrl+=",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } },
                { label: "Reset Zoom",          shortcut: "Ctrl+0",         keyCombo: { key: "0",       mods: ["ctrl"] } }
            ])
        } else if (isFileManager) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Show Hidden Files",   shortcut: "Ctrl+H",         keyCombo: { key: "h",       mods: ["ctrl"] } },
                { label: "Refresh",             shortcut: "F5",             keyCombo: { key: "F5",      mods: [] } },
                { separator: true },
                { label: "Zoom In",             shortcut: "Ctrl+=",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } },
                { label: "Reset Zoom",          shortcut: "Ctrl+0",         keyCombo: { key: "0",       mods: ["ctrl"] } }
            ])
        } else if (isChatApp) {
            viewItems = viewItems.concat([
                { separator: true },
                { label: "Search",              shortcut: "Ctrl+F",         keyCombo: { key: "f",       mods: ["ctrl"] } },
                { label: "Toggle Mute",         shortcut: "Ctrl+Shift+M",   keyCombo: { key: "m",       mods: ["ctrl", "shift"] } },
                { label: "Toggle Deafen",       shortcut: "Ctrl+Shift+D",   keyCombo: { key: "d",       mods: ["ctrl", "shift"] } },
                { separator: true },
                { label: "Zoom In",             shortcut: "Ctrl+=",         keyCombo: { key: "equal",   mods: ["ctrl"] } },
                { label: "Zoom Out",            shortcut: "Ctrl+-",         keyCombo: { key: "minus",   mods: ["ctrl"] } }
            ])
        }

        // ── SELECTION / PLAYBACK / GO / TERMINAL (app-specific) ────────────
        var selectionItems = null
        var playbackItems = null
        var goItems = null
        var terminalItems = null
        if (isBrowserApp) {
            goItems = [
                { label: "Back",                shortcut: "Alt+Left",           keyCombo: { key: "Left",    mods: ["alt"] } },
                { label: "Forward",             shortcut: "Alt+Right",          keyCombo: { key: "Right",   mods: ["alt"] } },
                { separator: true },
                { label: "Home",                shortcut: "Alt+Home",           keyCombo: { key: "Home",    mods: ["alt"] } },
                { separator: true },
                { label: "Next Tab",            shortcut: "Ctrl+Tab",           keyCombo: { key: "Tab",     mods: ["ctrl"] } },
                { label: "Previous Tab",        shortcut: "Ctrl+Shift+Tab",     keyCombo: { key: "Tab",     mods: ["ctrl", "shift"] } }
            ]
        } else if (isZedApp) {
            selectionItems = [
                { label: "Select All",          shortcut: "Ctrl+Shift+A",       keyCombo: { key: "a",       mods: ["ctrl", "shift"] } },
                { label: "Expand Selection",    shortcut: "Alt+Up",             keyCombo: { key: "Up",      mods: ["alt"] } },
                { label: "Shrink Selection",    shortcut: "Alt+Down",           keyCombo: { key: "Down",    mods: ["alt"] } },
                { separator: true },
                { label: "Add Cursor Above",    shortcut: "Ctrl+Alt+Up",        keyCombo: { key: "Up",      mods: ["ctrl", "alt"] } },
                { label: "Add Cursor Below",    shortcut: "Ctrl+Alt+Down",      keyCombo: { key: "Down",    mods: ["ctrl", "alt"] } },
                { label: "Select Next Occurrence", shortcut: "Ctrl+D",          keyCombo: { key: "d",       mods: ["ctrl"] } }
            ]
            goItems = [
                { label: "Go to File...",       shortcut: "Ctrl+P",             keyCombo: { key: "p",       mods: ["ctrl"] } },
                { label: "Go to Symbol...",     shortcut: "Ctrl+Shift+O",       keyCombo: { key: "o",       mods: ["ctrl", "shift"] } },
                { label: "Workspace Symbols...", shortcut: "Ctrl+T",            keyCombo: { key: "t",       mods: ["ctrl"] } },
                { label: "Go to Line...",       shortcut: "Ctrl+G",             keyCombo: { key: "g",       mods: ["ctrl"] } },
                { separator: true },
                { label: "Go to Definition",    shortcut: "F12",                keyCombo: { key: "F12",     mods: [] } },
                { label: "Back",                shortcut: "Alt+Left",           keyCombo: { key: "Left",    mods: ["alt"] } },
                { label: "Forward",             shortcut: "Alt+Right",          keyCombo: { key: "Right",   mods: ["alt"] } }
            ]
            terminalItems = [
                { label: "Toggle Terminal",     shortcut: "Ctrl+`",             keyCombo: { key: "grave",   mods: ["ctrl"] } },
                { label: "Split Right",         shortcut: "Ctrl+Shift+5",       keyCombo: { key: "5",       mods: ["ctrl", "shift"] } }
            ]
        } else if (isSpotifyApp) {
            playbackItems = [
                { label: "Play / Pause",        shortcut: "Space",              keyCombo: { key: "space",   mods: [] } },
                { label: "Next Track",          shortcut: "Ctrl+Right",         keyCombo: { key: "Right",   mods: ["ctrl"] } },
                { label: "Previous Track",      shortcut: "Ctrl+Left",          keyCombo: { key: "Left",    mods: ["ctrl"] } },
                { separator: true },
                { label: "Seek Forward",        shortcut: "Shift+Right",        keyCombo: { key: "Right",   mods: ["shift"] } },
                { label: "Seek Backward",       shortcut: "Shift+Left",         keyCombo: { key: "Left",    mods: ["shift"] } },
                { separator: true },
                { label: "Shuffle",             shortcut: "Ctrl+S",             keyCombo: { key: "s",       mods: ["ctrl"] } },
                { label: "Repeat",              shortcut: "Ctrl+R",             keyCombo: { key: "r",       mods: ["ctrl"] } },
                { separator: true },
                { label: "Volume Up",           shortcut: "Ctrl+Up",            keyCombo: { key: "Up",      mods: ["ctrl"] } },
                { label: "Volume Down",         shortcut: "Ctrl+Down",          keyCombo: { key: "Down",    mods: ["ctrl"] } },
                { label: "Mute",                shortcut: "Ctrl+Shift+Down",    keyCombo: { key: "Down",    mods: ["ctrl", "shift"] } }
            ]
            goItems = [
                { label: "Back",                shortcut: "Alt+Left",           keyCombo: { key: "Left",    mods: ["alt"] } },
                { label: "Forward",             shortcut: "Alt+Right",          keyCombo: { key: "Right",   mods: ["alt"] } },
                { separator: true },
                { label: "Home",                shortcut: "Alt+Shift+H",        keyCombo: { key: "h",       mods: ["alt", "shift"] } },
                { label: "Search",              shortcut: "Ctrl+L",             keyCombo: { key: "l",       mods: ["ctrl"] } },
                { label: "Your Library",        shortcut: "Alt+Shift+L",        keyCombo: { key: "l",       mods: ["alt", "shift"] } },
                { label: "Liked Songs",         shortcut: "Alt+Shift+S",        keyCombo: { key: "s",       mods: ["alt", "shift"] } }
            ]
        } else if (isFileManager) {
            goItems = [
                { label: "Back",                shortcut: "Alt+Left",           keyCombo: { key: "Left",    mods: ["alt"] } },
                { label: "Forward",             shortcut: "Alt+Right",          keyCombo: { key: "Right",   mods: ["alt"] } },
                { label: "Parent Folder",       shortcut: "Alt+Up",             keyCombo: { key: "Up",      mods: ["alt"] } },
                { separator: true },
                { label: "Home",                shortcut: "Alt+Home",           keyCombo: { key: "Home",    mods: ["alt"] } },
                { label: "Enter Location...",   shortcut: "Ctrl+L",             keyCombo: { key: "l",       mods: ["ctrl"] } }
            ]
        } else if (isMediaApp) {
            playbackItems = [
                { label: "Play / Pause",        shortcut: "Space",              keyCombo: { key: "space",   mods: [] } },
                { label: "Next",                shortcut: "N",                  keyCombo: { key: "n",       mods: [] } },
                { label: "Previous",            shortcut: "P",                  keyCombo: { key: "p",       mods: [] } },
                { separator: true },
                { label: "Seek Forward",        shortcut: "Right",              keyCombo: { key: "Right",   mods: [] } },
                { label: "Seek Backward",       shortcut: "Left",               keyCombo: { key: "Left",    mods: [] } },
                { separator: true },
                { label: "Mute",                shortcut: "M",                  keyCombo: { key: "m",       mods: [] } }
            ]
        }

        // ── WINDOW MENU ───────────────────────────────────────────────────
        var windowItems = [
            { label: "Minimize",        shortcut: "Super+H",    actionType: "minimize" },
            { label: "Next Window",     shortcut: "Super+Tab",  actionType: "nextWindow" },
            { label: "Pin on All",      actionType: "pin" }
        ]

        // ── HELP MENU ─────────────────────────────────────────────────────
        var helpItems = [
            { label: appName + " Help", actionType: "aboutApp" },
            { label: "Keybindings",     actionType: "keybinds" }
        ]

        var menu = [
            { label: "File",    children: fileItems },
            { label: "Edit",    children: editItems }
        ]
        if (selectionItems) menu.push({ label: "Selection", children: selectionItems })
        menu.push({ label: "View", children: viewItems })
        if (playbackItems) menu.push({ label: "Playback", children: playbackItems })
        if (goItems) menu.push({ label: "Go", children: goItems })
        if (terminalItems) menu.push({ label: "Terminal", children: terminalItems })
        menu.push({ label: "Window",  children: windowItems })
        menu.push({ label: "Help",    children: helpItems })
        return menu
    }

    readonly property var activeMenuModel: hasNativeMenu ? nativeMenuModel : standardFallbackMenu

    readonly property var displayMenuModel: {
        var list = activeMenuModel || []
        if (!isMacMenuBar || list.length === 0 || maxMenuRightEdge >= 9000) return list

        var used = wsPill.implicitWidth + wsRoot.spacing + appNamePill.implicitWidth + wsRoot.spacing
        var budget = maxMenuRightEdge
        var fit = []
        var overflow = []

        for (var i = 0; i < list.length; i++) {
            var item = list[i]
            if (!item || item.separator || !item.label) continue
            var estW = Math.ceil(item.label.length * 7.5) + 16 + wsRoot.spacing
            var reserveMore = (i < list.length - 1) ? 34 : 0
            if (overflow.length === 0 && (used + estW + reserveMore <= budget || fit.length === 0)) {
                fit.push(item)
                used += estW
            } else {
                overflow.push(item)
            }
        }

        if (overflow.length > 0) {
            fit.push({
                label: "•••",
                role: "menu",
                enabled: true,
                children: overflow
            })
        }
        return fit
    }

    // ── Open / Close Menu Helper ─────────────────────────────────────────────
    function openMenu(menuData, isFb, anchorItem) {
        if (!appMenuPopup) return
        var targetX = 16
        if (anchorItem) {
            var globalPos = anchorItem.mapToItem(null, 0, 0)
            targetX = globalPos.x
        }
        appMenuPopup.openAt(menuData, targetX, isFb)
    }

    function closeMenu() {
        if (appMenuPopup) {
            appMenuPopup.close()
        }
    }

    // ── 1. OS Logo & Workspaces Pill ─────────────────────────────────────────
    Rectangle {
        id: wsPill
        implicitHeight: wsRoot.pillHeight
        implicitWidth: wsPillLayout.implicitWidth + (wsRoot.isMinimal || wsRoot.isMacMenuBar ? 8 : 20)
        radius: wsRoot.pillRadius
        color: wsRoot.getPillBg(wsPillMouse.containsMouse)
        border.color: wsRoot.getPillBorder(wsPillMouse.containsMouse)
        border.width: (wsRoot.isMinimal || wsRoot.isMacMenuBar) ? 0 : 1

        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        MouseArea {
            id: wsPillMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        RowLayout {
            id: wsPillLayout
            anchors.centerIn: parent
            spacing: wsRoot.isMinimal ? 6 : 10

            // OS Logo — click to toggle launcher / dashboard
            Item {
                Layout.preferredWidth: logoText.implicitWidth
                Layout.preferredHeight: logoText.implicitHeight
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: logoText
                    anchors.centerIn: parent
                    text: Services.OsInfo.logoGlyph
                    font.family: Services.Theme.fontSymbols
                    font.pixelSize: wsRoot.isMinimal ? Services.Theme.fontSizeXl : (wsRoot.isMacMenuBar ? Math.round(Services.Theme.fontSizeXl * 1.2) : Services.Theme.fontSize3xl)
                    color: wsRoot.isMacMenuBar
                        ? (logoMouse.containsMouse ? Services.Theme.accent : wsRoot.barTextPrimary)
                        : (logoMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.2) : Services.Theme.accent)
                    scale: logoMouse.containsMouse ? 1.1 : 1.0

                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: logoMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            Services.OverlayManager.dashboardToggleRequested()
                        } else if (mouse.button === Qt.RightButton) {
                            Services.OverlayManager.launcherToggleRequested()
                        }
                    }
                }
            }

            // Divider (hidden in macMenuBar mode for cleaner macOS look)
            Rectangle {
                width: 1
                height: wsRoot.isMinimal ? 10 : 12
                color: Services.Theme.border
                opacity: 0.8
                Layout.alignment: Qt.AlignVCenter
                visible: !wsRoot.isMacMenuBar
            }

            // Workspace Indicators
            RowLayout {
                id: wsRow
                spacing: (wsRoot.workspaceStyle === "numbers" || wsRoot.workspaceStyle === "icons") ? (wsRoot.isMinimal ? 2 : 4) : 6
                Layout.alignment: Qt.AlignVCenter

                property var workspaceList: {
                    const list = wsRoot.showAll ? [1, 2, 3, 4, 5] : []
                    const openList = Services.Workspaces.workspaceIds || []
                    const activeId = Services.Workspaces.activeWorkspaceId || 1
                    if (!list.includes(activeId)) list.push(activeId)
                    for (let i = 0; i < openList.length; i++) {
                        const id = openList[i]
                        if (id > 0 && !list.includes(id)) list.push(id)
                    }
                    return list.sort((a, b) => a - b)
                }

                Repeater {
                    model: wsRow.workspaceList

                    Item {
                        id: wsItem
                        required property int modelData
                        property int wsId: modelData
                        property bool isActive: wsId === Services.Workspaces.activeWorkspaceId
                        property bool isOccupied: (Services.Workspaces.workspaceIds || []).includes(wsId)

                        Layout.alignment: Qt.AlignVCenter

                        Layout.preferredWidth: {
                            if (wsRoot.workspaceStyle === "numbers" || wsRoot.workspaceStyle === "icons") {
                                return wsRoot.isMinimal ? 18 : 22
                            } else if (wsRoot.workspaceStyle === "dots") {
                                return isActive ? (wsRoot.isMinimal ? 8 : 10) : (isOccupied ? 6 : 5)
                            } else {
                                return isActive ? 22 : (isOccupied ? 12 : 7)
                            }
                        }

                        Layout.preferredHeight: {
                            if (wsRoot.workspaceStyle === "numbers" || wsRoot.workspaceStyle === "icons") {
                                return wsRoot.isMinimal ? 18 : 22
                            } else if (wsRoot.workspaceStyle === "dots") {
                                return isActive ? (wsRoot.isMinimal ? 8 : 10) : (isOccupied ? 6 : 5)
                            } else {
                                return 7
                            }
                        }

                        Behavior on Layout.preferredWidth {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }

                        // --- PILLS STYLE ---
                        Rectangle {
                            visible: wsRoot.workspaceStyle === "pills"
                            anchors.fill: parent
                            radius: 3.5
                            color: wsItem.isActive ? Services.Theme.accent
                                 : (wsMouse.containsMouse ? Services.Theme.textPrimary
                                 : (wsItem.isOccupied ? Services.Theme.accentDim : Services.Theme.textDisabled))
                            opacity: wsItem.isActive ? 1.0 : (wsMouse.containsMouse ? 1.0 : (wsItem.isOccupied ? 0.75 : 0.35))

                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        // --- DOTS STYLE ---
                        Rectangle {
                            visible: wsRoot.workspaceStyle === "dots"
                            anchors.fill: parent
                            radius: width / 2
                            color: wsItem.isActive ? Services.Theme.accent
                                 : (wsMouse.containsMouse ? Services.Theme.textPrimary
                                 : (wsItem.isOccupied ? Services.Theme.accentDim : Services.Theme.textDisabled))
                            opacity: wsItem.isActive ? 1.0 : (wsMouse.containsMouse ? 1.0 : (wsItem.isOccupied ? 0.8 : 0.3))

                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        // --- NUMBERS STYLE ---
                        Rectangle {
                            visible: wsRoot.workspaceStyle === "numbers"
                            anchors.fill: parent
                            radius: wsRoot.isMinimal ? 4 : 6
                            color: wsItem.isActive ? Services.Theme.accent 
                                : (wsMouse.containsMouse ? Services.Theme.bgHover 
                                : (wsItem.isOccupied ? Qt.rgba(Services.Theme.accent.r, Services.Theme.accent.g, Services.Theme.accent.b, 0.15) : "transparent"))
                            border.color: wsItem.isActive ? Services.Theme.accent 
                                : (wsItem.isOccupied ? Services.Theme.accentDim : "transparent")
                            border.width: wsItem.isOccupied && !wsItem.isActive ? 1 : 0

                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: wsItem.wsId
                                font.family: Services.Theme.fontMono
                                font.pixelSize: wsRoot.isMinimal ? 9 : 10
                                font.bold: wsItem.isActive || wsItem.isOccupied
                                color: wsItem.isActive ? Services.Theme.bgOnAccent 
                                    : (wsMouse.containsMouse ? Services.Theme.textPrimary 
                                    : (wsItem.isOccupied ? Services.Theme.accent : Services.Theme.textDisabled))
                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            }
                        }

                        // --- ICONS STYLE ---
                        Rectangle {
                            visible: wsRoot.workspaceStyle === "icons"
                            anchors.fill: parent
                            radius: wsRoot.isMinimal ? 4 : 6
                            color: wsItem.isActive ? Services.Theme.accent 
                                : (wsMouse.containsMouse ? Services.Theme.bgHover : "transparent")
                            border.color: (wsItem.isOccupied && !wsItem.isActive) ? Qt.rgba(Services.Theme.accent.r, Services.Theme.accent.g, Services.Theme.accent.b, 0.3) : "transparent"
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            function getWsIcon(id) {
                                switch (id) {
                                    case 1: return "\uf120" // terminal
                                    case 2: return "\uf268" // web
                                    case 3: return "\uf121" // code
                                    case 4: return "\uf001" // music
                                    case 5: return "\uf07c" // files
                                    default: return "\uf108" // display
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: parent.getWsIcon(wsItem.wsId)
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: wsRoot.isMinimal ? 9 : 11
                                color: wsItem.isActive ? Services.Theme.bgOnAccent 
                                    : (wsMouse.containsMouse ? Services.Theme.textPrimary 
                                    : (wsItem.isOccupied ? Services.Theme.accent : Services.Theme.textDisabled))
                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            }
                        }

                        MouseArea {
                            id: wsMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.Workspaces.switchTo(wsItem.wsId)
                        }
                    }
                }
            }
        }
    }

    // ── 2. macOS-style Global Application Menu (islands mode) ─────────────────
    readonly property bool showGlobalMenu: wsRoot.isMacMenuBar
    onShowGlobalMenuChanged: {
        if (!showGlobalMenu) closeMenu()
    }

    Item {
        id: globalMenuContainer
        visible: wsRoot.isMacMenuBar && (opacity > 0.01 || wsRoot.showGlobalMenu)
        clip: true
        opacity: wsRoot.showGlobalMenu ? 1.0 : 0.0
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredHeight: wsRoot.pillHeight
        Layout.preferredWidth: wsRoot.showGlobalMenu ? globalMenuRow.implicitWidth : 0

        Behavior on opacity {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on Layout.preferredWidth {
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }

        RowLayout {
            id: globalMenuRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: wsRoot.spacing

            // 2a. Active App Name Pill (macOS style: bold, click for window controls / fallback menu)
            Rectangle {
                id: appNamePill
                implicitHeight: wsRoot.pillHeight
                implicitWidth: Math.ceil(appNameText.implicitWidth) + 14
                radius: wsRoot.pillRadius

                Behavior on implicitWidth {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                readonly property bool isCurrentOpen: Boolean(appMenuPopup && appMenuPopup.isOpen && appMenuPopup.isFallback)
                color: (isCurrentOpen || appNameMouse.containsMouse) ? wsRoot.getPillBg(true) : "transparent"
                Behavior on color { ColorAnimation { duration: 150 } }

                Text {
                    id: appNameText
                    anchors.centerIn: parent
                    text: wsRoot.currentAppName
                    font.family: Services.Theme.fontFamily
                    font.pixelSize: Services.Theme.fontSizeMd
                    font.weight: Font.Bold
                    color: appNamePill.isCurrentOpen ? Services.Theme.accent : wsRoot.barTextPrimary
                }

                MouseArea {
                    id: appNameMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (appNamePill.isCurrentOpen) {
                            wsRoot.closeMenu()
                        } else {
                            wsRoot.openMenu(null, true, appNamePill)
                        }
                    }
                }
            }

            // 2b. Real AT-SPI or Standard macOS Menu Bar Items
            Repeater {
                id: menuItemRepeater
                model: globalMenuContainer.visible ? wsRoot.displayMenuModel : []

                Rectangle {
                    id: menuPill
                    required property var modelData
                    required property int index

                    visible: !Boolean(modelData.separator) && Boolean(modelData.label && modelData.label.length > 0)
                    implicitHeight: wsRoot.pillHeight
                    implicitWidth: Math.ceil(menuPillText.implicitWidth) + 12
                    radius: wsRoot.pillRadius

                    Behavior on implicitWidth {
                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }

                    readonly property bool isCurrentOpen: Boolean(appMenuPopup && appMenuPopup.isOpen && !appMenuPopup.isFallback && appMenuPopup.activeMenuData && appMenuPopup.activeMenuData.label === modelData.label)
                    color: (isCurrentOpen || menuPillMouse.containsMouse) ? wsRoot.getPillBg(true) : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: menuPillText
                        anchors.centerIn: parent
                        text: menuPill.modelData.label || ""
                        font.family: Services.Theme.fontFamily
                        font.pixelSize: Services.Theme.fontSizeMd
                        font.weight: Font.Medium
                        color: menuPill.isCurrentOpen ? Services.Theme.accent : wsRoot.barTextPrimary
                    }

                    MouseArea {
                        id: menuPillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onEntered: {
                            // macOS scrub: if any menu is already open, hovering another menu switches instantly!
                            if (appMenuPopup && appMenuPopup.isOpen && !appMenuPopup.isFallback && (!appMenuPopup.activeMenuData || appMenuPopup.activeMenuData.label !== menuPill.modelData.label)) {
                                wsRoot.openMenu(menuPill.modelData, false, menuPill)
                            }
                        }

                        onClicked: {
                            if (menuPill.isCurrentOpen) {
                                wsRoot.closeMenu()
                            } else {
                                wsRoot.openMenu(menuPill.modelData, false, menuPill)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── 3. Active Window Title Pill (non-macMenuBar modes) ──────────────────
    Rectangle {
        id: titlePill
        implicitHeight: wsRoot.pillHeight
        implicitWidth: titleText.implicitWidth + (wsRoot.isMinimal || wsRoot.isMacMenuBar ? 8 : 20)
        radius: wsRoot.pillRadius
        color: wsRoot.getPillBg(false)
        border.color: wsRoot.getPillBorder(false)
        border.width: (wsRoot.isMinimal || wsRoot.isMacMenuBar) ? 0 : 1
        visible: !wsRoot.isMacMenuBar && Services.Workspaces.activeWindowTitle.length > 0
        Layout.maximumWidth: wsRoot.isMinimal ? 220 : 280

        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Text {
            id: titleText
            anchors.centerIn: parent
            width: parent.width - (wsRoot.isMinimal || wsRoot.isMacMenuBar ? 8 : 20)
            text: Services.Workspaces.activeWindowTitle
            font.family: wsRoot.isMacMenuBar ? Services.Theme.fontFamily : Services.Theme.fontMono
            font.pixelSize: wsRoot.isMinimal ? Services.Theme.fontSizeMd : Services.Theme.fontSizeLg
            font.weight: wsRoot.isMacMenuBar ? Font.DemiBold : Font.Normal
            color: wsRoot.isMacMenuBar ? Services.Theme.textPrimary : Services.Theme.textSecondary
            elide: Text.ElideRight
        }
    }

    // ── 4. Global Application Menu Popup Window ──────────────────────────────
    AppMenuPopup {
        id: appMenuPopup
    }
}
