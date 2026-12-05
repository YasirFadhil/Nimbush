pragma Singleton
import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "." as Services

Singleton {
    id: root

    readonly property string homeDir: (Quickshell.env("HOME") || "/home/" + (Quickshell.env("USER") || "user"))
    readonly property string assetsDir: {
        var u = Qt.resolvedUrl("../assets/wallpapers").toString()
        var p = u.startsWith("file://") ? u.substring(7) : u
        return p.length > 0 ? p : (homeDir + "/.config/quickshell/assets/wallpapers")
    }

    readonly property string darkWallbler: assetsDir + "/wallbler.jpg"
    readonly property string lightWallbler: assetsDir + "/wallbler-light.jpg"

    readonly property bool isWallblerActive: currentWallpaper === darkWallbler || currentWallpaper === lightWallbler

    property string currentWallpaper: (Services.Config && Services.Config.themeMode === "light") ? lightWallbler : darkWallbler

    property var defaultWallpapers: [
        { 
            name: "Wallbler (Dynamic)", 
            path: (Services.Config && Services.Config.themeMode === "light") ? lightWallbler : darkWallbler,
            darkPath: darkWallbler,
            lightPath: lightWallbler,
            isDynamic: true,
            isCustom: false 
        }
    ]
    property var customWallpapers: []
    property var allWallpapers: []
    property bool isPicking: false

    property bool hasSwww: true
    property bool daemonReady: false
    property string pendingWallpaper: ""
    property string lastAppliedWallpaper: ""

    readonly property string configPath: homeDir + "/.cache/quickshell/wallpaper_config.json"
    readonly property string declConfigPath: homeDir + "/.config/quickshell/wallpaper_config.json"
    readonly property string pickerScript: {
        var u = Qt.resolvedUrl("../scripts/xdg-file-picker.py").toString()
        var p = u.startsWith("file://") ? u.substring(7) : u
        return p.length > 0 ? p : (homeDir + "/.config/quickshell/scripts/xdg-file-picker.py")
    }

    onCurrentWallpaperChanged: {
        applyToSwww(currentWallpaper)
    }

    Component.onCompleted: {
        swwwDaemonProc.running = true
        updateAllList()
        loadConfigProc.running = true
    }

    Connections {
        target: Services.Config
        function onThemeModeChanged() { root.handleThemeChange() }
    }

    function handleThemeChange() {
        if (isWallblerActive) {
            var isLight = Services.Config && Services.Config.themeMode === "light"
            var target = isLight ? lightWallbler : darkWallbler
            if (currentWallpaper !== target) {
                currentWallpaper = target
                saveConfig()
                if (Services.Config && Services.Config.useMatugen) {
                    Services.Config.generateMatugen(target)
                }
            }
        }
        updateAllList()
    }

    function applyToSwww(filePath) {
        if (!filePath) return

        if (!daemonReady) {
            pendingWallpaper = filePath
            return
        }

        if (swwwProc.running) {
            pendingWallpaper = filePath
            return
        }

        if (lastAppliedWallpaper === filePath && pendingWallpaper === "") {
            return
        }

        lastAppliedWallpaper = filePath
        swwwProc.targetFile = filePath
        swwwProc.running = true
    }

    function updateAllList() {
        var isLight = Services.Config && Services.Config.themeMode === "light"
        var list = [
            { 
                name: "Wallbler (Dynamic)", 
                path: isLight ? lightWallbler : darkWallbler,
                darkPath: darkWallbler,
                lightPath: lightWallbler,
                isDynamic: true,
                isCustom: false 
            }
        ]
        for (var j = 0; j < customWallpapers.length; j++) {
            list.push(customWallpapers[j])
        }
        allWallpapers = list
    }

    function setWallpaper(filePath) {
        if (!filePath) return
        
        // If Wallbler is selected (either dark or light variant or dynamic preset)
        if (filePath === darkWallbler || filePath === lightWallbler || filePath.indexOf("wallbler") !== -1) {
            var isLight = Services.Config && Services.Config.themeMode === "light"
            currentWallpaper = isLight ? lightWallbler : darkWallbler
        } else {
            currentWallpaper = filePath
        }

        saveConfig()
        if (Services.Config && (Services.Config.useMatugen || Services.Config.iconColorSource === "matugen" || Services.Config.iconColorSource === "secondary")) {
            Services.Config.generateMatugen(currentWallpaper)
        }
    }

    property bool isPickingLockscreen: false

    Process {
        id: swwwDaemonProc
        command: [
            "sh", "-c",
            "if command -v awww-daemon >/dev/null 2>&1; then " +
            "  if ! pgrep -x awww-daemon >/dev/null 2>&1; then nohup awww-daemon </dev/null >/dev/null 2>&1 & fi; " +
            "  for i in $(seq 1 30); do if awww query >/dev/null 2>&1; then echo 'ready'; exit 0; fi; sleep 0.05; done; " +
            "  echo 'ready'; exit 0; " +
            "elif command -v swww-daemon >/dev/null 2>&1; then " +
            "  if ! pgrep -x swww-daemon >/dev/null 2>&1; then nohup swww-daemon </dev/null >/dev/null 2>&1 & fi; " +
            "  for i in $(seq 1 30); do if swww query >/dev/null 2>&1; then echo 'ready'; exit 0; fi; sleep 0.05; done; " +
            "  echo 'ready'; exit 0; " +
            "else echo 'none'; exit 1; fi"
        ]
        stdout: SplitParser {
            onRead: data => {
                var str = data.trim()
                if (str.indexOf("ready") !== -1) {
                    root.hasSwww = true
                    root.daemonReady = true
                } else if (str.indexOf("none") !== -1) {
                    root.hasSwww = false
                    root.daemonReady = false
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.hasSwww = true
                root.daemonReady = true
                var target = (root.pendingWallpaper.length > 0) ? root.pendingWallpaper : root.currentWallpaper
                root.pendingWallpaper = ""
                if (target && target.length > 0) {
                    root.applyToSwww(target)
                }
            } else {
                root.hasSwww = false
                root.daemonReady = false
            }
        }
    }

    Process {
        id: swwwProc
        property string targetFile: ""
        command: [
            "sh", "-c",
            "if command -v awww >/dev/null 2>&1; then " +
            "  awww img \"$1\" --transition-type grow --transition-pos center --transition-duration 0.7 --transition-fps 60 --transition-bezier .25,1,.5,1; " +
            "elif command -v swww >/dev/null 2>&1; then " +
            "  swww img \"$1\" --transition-type grow --transition-pos center --transition-duration 0.7 --transition-fps 60 --transition-bezier .25,1,.5,1; " +
            "fi",
            "_", targetFile
        ]
        onExited: (exitCode, exitStatus) => {
            if (root.pendingWallpaper.length > 0 && root.pendingWallpaper !== root.lastAppliedWallpaper) {
                var next = root.pendingWallpaper
                root.pendingWallpaper = ""
                root.applyToSwww(next)
            }
        }
    }

    FileDialog {
        id: nativeWallpaperDialog
        title: "Select Wallpaper Image"
        currentFolder: "file://" + root.homeDir + "/Pictures"
        nameFilters: ["Image files (*.jpg *.jpeg *.png *.webp *.gif *.bmp *.svg *.avif)", "All files (*)"]
        onAccepted: {
            var urlStr = nativeWallpaperDialog.selectedFile.toString()
            var pathStr = urlStr.startsWith("file://") ? urlStr.substring(7) : urlStr
            if (pathStr.length > 0) {
                if (root.isPickingLockscreen) {
                    if (Services.Config) {
                        Services.Config.setLockscreenCustomWallpaper(pathStr)
                        Services.Config.setLockscreenWallpaperMode("custom")
                    }
                } else {
                    root.addCustomWallpaper(pathStr)
                }
            }
            root.isPicking = false
            root.isPickingLockscreen = false
        }
        onRejected: {
            root.isPicking = false
            root.isPickingLockscreen = false
        }
    }

    function pickCustomWallpaper() {
        if (pickerProc.running) return
        root.isPicking = true
        root.isPickingLockscreen = false
        pickerProc.running = false
        pickerProc.running = true
    }

    function pickLockscreenWallpaper() {
        if (lockscreenPickerProc.running) return
        root.isPickingLockscreen = true
        root.isPicking = false
        lockscreenPickerProc.running = false
        lockscreenPickerProc.running = true
    }

    function removeCustomWallpaper(filePath) {
        var newCustoms = []
        for (var i = 0; i < customWallpapers.length; i++) {
            if (customWallpapers[i].path !== filePath) {
                newCustoms.push(customWallpapers[i])
            }
        }
        customWallpapers = newCustoms
        updateAllList()
        if (currentWallpaper === filePath) {
            var isLight = Services.Config && Services.Config.themeMode === "light"
            setWallpaper(isLight ? lightWallbler : darkWallbler)
        } else {
            saveConfig()
        }
    }

    function deleteCustomWallpaper(filePath) {
        removeCustomWallpaper(filePath)
    }

    function addCustomWallpaper(filePath) {
        if (!filePath) return
        var filename = filePath.substring(filePath.lastIndexOf("/") + 1)
        
        for (var i = 0; i < customWallpapers.length; i++) {
            if (customWallpapers[i].path === filePath) {
                setWallpaper(filePath)
                return
            }
        }

        var newCustoms = customWallpapers.slice()
        newCustoms.unshift({
            name: filename,
            path: filePath,
            isCustom: true
        })
        customWallpapers = newCustoms
        updateAllList()
        setWallpaper(filePath)
    }

    Timer {
        id: saveDebounceTimer
        interval: 350
        repeat: false
        onTriggered: {
            var data = {
                currentWallpaper: root.currentWallpaper,
                customWallpapers: root.customWallpapers
            }
            var jsonStr = JSON.stringify(data, null, 2)
            saveConfigProc.running = false
            saveConfigProc.command = [
                "sh", "-c",
                "mkdir -p ~/.cache/quickshell && " +
                "printf '%s' \"$1\" > \"" + root.configPath + "\" && " +
                "(printf '%s' \"$1\" > \"" + root.declConfigPath + "\") 2>/dev/null || true",
                "sh", jsonStr
            ]
            saveConfigProc.running = true
        }
    }

    function saveConfig() {
        saveDebounceTimer.restart()
    }

    Process {
        id: killSwaybgProc
        command: ["sh", "-c", "pkill swaybg || true"]
    }

    // Process to run GTK/XDG File Chooser via python script
    Process {
        id: pickerProc
        command: ["python3", root.pickerScript]
        stdout: SplitParser {
            onRead: data => {
                var selected = data.trim()
                if (selected.length > 0) {
                    root.addCustomWallpaper(selected)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.isPicking = false
        }
    }

    // Process to pick dedicated custom wallpaper for lockscreen
    Process {
        id: lockscreenPickerProc
        command: ["python3", root.pickerScript]
        stdout: SplitParser {
            onRead: data => {
                var selected = data.trim()
                if (selected.length > 0 && Services.Config) {
                    Services.Config.setLockscreenCustomWallpaper(selected)
                    Services.Config.setLockscreenWallpaperMode("custom")
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.isPickingLockscreen = false
        }
    }

    // Process to load saved wallpaper config
    Process {
        id: loadConfigProc
        property string rawData: ""
        command: [
            "sh", "-c",
            "if [ -f \"" + configPath + "\" ]; then tr -d '\\r\\n' < \"" + configPath + "\"; " +
            "elif [ -f \"" + declConfigPath + "\" ]; then tr -d '\\r\\n' < \"" + declConfigPath + "\"; " +
            "else echo '{}'; fi"
        ]
        stdout: SplitParser {
            onRead: chunk => {
                loadConfigProc.rawData += chunk
            }
        }
        onExited: (exitCode, exitStatus) => {
            var trimmed = loadConfigProc.rawData.trim()
            if (trimmed.length > 0 && trimmed.startsWith("{")) {
                try {
                    var parsed = JSON.parse(trimmed)
                    if (parsed && parsed.customWallpapers && Array.isArray(parsed.customWallpapers)) {
                        root.customWallpapers = parsed.customWallpapers
                    }
                    if (parsed && parsed.currentWallpaper && parsed.currentWallpaper.length > 0) {
                        root.setWallpaper(parsed.currentWallpaper)
                    } else {
                        var isLight = Services.Config && Services.Config.themeMode === "light"
                        root.setWallpaper(isLight ? root.lightWallbler : root.darkWallbler)
                    }
                } catch (e) {
                    var isLight2 = Services.Config && Services.Config.themeMode === "light"
                    root.setWallpaper(isLight2 ? root.lightWallbler : root.darkWallbler)
                }
            } else {
                var isLight3 = Services.Config && Services.Config.themeMode === "light"
                root.setWallpaper(isLight3 ? root.lightWallbler : root.darkWallbler)
            }
            root.updateAllList()
            if (root.daemonReady && root.lastAppliedWallpaper !== root.currentWallpaper) {
                root.applyToSwww(root.currentWallpaper)
            }
        }
    }

    Process {
        id: saveConfigProc
    }
}
