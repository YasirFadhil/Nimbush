import QtQuick
import QtQuick.Layouts
// import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../services" as Services
import "." as Local

PanelWindow {
    id: root
    property string overlayId: "controlCenter"

    readonly property bool isBottom: Services.Config ? (Services.Config.barPosition === "bottom") : false
    readonly property int barTotalHeight: Services.Config ? (Services.Config.barStyle === "minimal" ? 30 : (Services.Config.barStyle === "unified" ? 38 : (Services.Config.barStyle === "floating" ? 46 : 36))) : 36

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: 0
    visible: Services.OverlayManager.controlCenterVisible
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell:controlcenter"
    WlrLayershell.keyboardFocus: Services.OverlayManager.isLocked ? WlrKeyboardFocus.Exclusive : ((root.wifiPasswordTarget !== "" || root.hotspotPanelOpen || Services.OverlayManager.phonePanelVisible) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    mask: Region {
        Region {
            x: 0
            y: root.isBottom ? 0 : root.barTotalHeight
            width: root.width
            height: root.height - root.barTotalHeight
        }
    }

    property string wifiPasswordTarget: ""
    property string wifiPasswordInput: ""
    property bool audioSinkSelectorOpen: false
    property bool hotspotPanelOpen: false

    Connections {
        target: Services.Wifi
        function onPasswordRequired(ssid) {
            root.wifiPasswordTarget = ssid
            root.wifiPasswordInput = ""
        }
    }

    // ── Auto-detect LAN / Ethernet (via shared NetworkState service) ──
    readonly property bool ethConnected: Services.NetworkState ? Services.NetworkState.connected : false
    readonly property string ethIface: Services.NetworkState ? Services.NetworkState.interfaceName : ""
    readonly property string ethIp: Services.NetworkState ? Services.NetworkState.ipv4Address : ""
    readonly property string ethGlyph: Services.NetworkState ? Services.NetworkState.glyph : "\udb80\ude00"

    Process {
        id: pwrProc
        command: ["quickshell", "ipc", "call", "powermenu", "open"]
    }
    Process {
        id: settingsProc
        command: ["quickshell", "ipc", "call", "settings", "show"]
    }
    Process {
        id: screenshotProc
        command: ["sh", "-c", "mkdir -p ~/Pictures/Screenshots && sleep 0.2 && (hyprshot -m region -o ~/Pictures/Screenshots || (GEOM=$(slurp) && [ -n \"$GEOM\" ] && FILE=\"$HOME/Pictures/Screenshots/Screenshot_$(date +'%Y%m%d_%H%M%S').png\" && grim -g \"$GEOM\" \"$FILE\" && wl-copy < \"$FILE\"))"]
    }
    Process {
        id: pavuProc
        command: ["pavucontrol"]
    }

    // ── KDE Connect (Phone panel) ──
    // Parsed from `kdeconnect-cli -l`, polled while Control Center is open.
    property var phoneDevices: []
    property bool phoneLoaded: false
    property bool phoneError: false
    property var phoneBattery: ({})   // id -> { charge, charging }
    property string phoneStatus: ""        // short feedback after an action ("Ping sent", ...)
    property string phonePendingMsg: ""
    property var phoneNet: ({})            // id -> { type, strength } (cellular, when the phone reports it)
    property var phonePlugins: ({})        // id -> { clipboard, sftp } booleans
    property string phoneScriptKind: ""
    readonly property int phoneConnectedCount: root.phoneDevices.filter(d => d.usable).length

    function parsePhoneDevices(out) {
        // Line format: "- <name>: <id> [on <ip> via LAN] (<status>)", e.g.
        //   "- Pixel 7: a1b2c3 (paired and reachable)"
        //   "- vivo 1819: 3af4...d57d on 192.168.100.3 via LAN (paired and reachable)"
        // The optional middle part depends on the KDE Connect version.
        const list = []
        const lines = out.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^- (.+): (\S+)(?: .*?)? \((.+)\)\s*$/)
            if (!m) continue
            const reachable = /\breachable\b/.test(m[3])
            const paired = /\bpaired\b/.test(m[3]) && !/\bnot paired\b/.test(m[3])
            const via = lines[i].match(/ on (\S+) via (\S+)/)
            list.push({ name: m[1], id: m[2], status: m[3], reachable: reachable, paired: paired,
                        usable: reachable && paired, ip: via ? via[1] : "", link: via ? via[2] : "" })
        }
        list.sort((a, b) => (b.usable ? 1 : 0) - (a.usable ? 1 : 0))
        root.phoneDevices = list
        root.phoneError = false
        root.phoneLoaded = true
        root.refreshPhoneBattery()
        if (Services.OverlayManager.phonePanelVisible) root.refreshPhonePlugins()
    }

    // Device ids come from kdeconnect-cli output; only interpolate them into a shell
    // command / argv after validating they are plain [A-Za-z0-9_].
    function isSafePhoneId(id) { return /^[A-Za-z0-9_]+$/.test(id) }

    function refreshPhoneBattery() {
        const ids = root.phoneDevices.filter(d => d.usable && root.isSafePhoneId(d.id)).map(d => d.id)
        if (ids.length === 0 || phoneBatteryProc.running) return
        const base = 'busctl --user get-property org.kde.kdeconnect /modules/kdeconnect/devices/$id/battery org.kde.kdeconnect.device.battery'
        const net = 'busctl --user get-property org.kde.kdeconnect /modules/kdeconnect/devices/$id/connectivity_report org.kde.kdeconnect.device.connectivity_report'
        const script = 'for id in ' + ids.join(' ') + '; do '
                     + 'c=$(' + base + ' charge 2>/dev/null); '
                     + 's=$(' + base + ' isCharging 2>/dev/null); '
                     + 'n=$(' + net + ' cellularNetworkType 2>/dev/null); '
                     + 'g=$(' + net + ' cellularNetworkStrength 2>/dev/null); '
                     + 'echo "$id|$c|$s|$n|$g"; done'
        phoneBatteryProc.command = ["sh", "-c", script]
        phoneBatteryProc.running = true
    }

    function setPhoneStatus(msg) {
        if (!msg) return
        root.phoneStatus = msg
        phoneStatusTimer.restart()
    }

    // `arg` is an optional value (or list of values) appended after the flag. Everything is
    // passed as plain argv elements, never through a shell.
    function phoneAction(id, flag, doneMsg, arg) {
        if (!root.isSafePhoneId(id) || phoneActionProc.running) return
        root.phonePendingMsg = doneMsg || ""
        const cmd = ["kdeconnect-cli", "-d", id, flag]
        if (Array.isArray(arg)) { for (let i = 0; i < arg.length; i++) cmd.push(arg[i]) }
        else if (arg !== undefined) cmd.push(arg)
        phoneActionProc.command = cmd
        phoneActionProc.running = true
    }

    function phoneListNow() { if (!phoneListProc.running) phoneListProc.running = true }

    // Ask KDE Connect to rescan the network, then re-read the device list.
    function phoneRescan() {
        root.setPhoneStatus("Scanning for devices...")
        if (!phoneRefreshProc.running) phoneRefreshProc.running = true
    }

    // Run a small shell script for device `id` (passed as $1, never interpolated).
    function phoneRunScript(kind, script, id) {
        if (!root.isSafePhoneId(id) || phoneScriptProc.running) return
        root.phoneScriptKind = kind
        phoneScriptProc.command = ["sh", "-c", script, "sh", id]
        phoneScriptProc.running = true
    }

    // Pick a file with zenity (or kdialog) and send it with `kdeconnect-cli --share`.
    function phoneShareFile(id) {
        const script = 'if command -v zenity >/dev/null 2>&1; then '
                     + 'f=$(zenity --file-selection --title="Send to phone" 2>/dev/null); '
                     + 'elif command -v kdialog >/dev/null 2>&1; then '
                     + 'f=$(kdialog --getopenfilename "$HOME" 2>/dev/null); '
                     + 'else exit 127; fi; '
                     + '[ -n "$f" ] || exit 2; '
                     + 'kdeconnect-cli -d "$1" --share "$f"'
        phoneRunScript("share", script, id)
    }

    // Mount the phone over SFTP (kdeconnectd uses sshfs) and open it in the file manager.
    function phoneBrowseFiles(id) {
        root.setPhoneStatus("Mounting phone files...")
        const script = 'p="/modules/kdeconnect/devices/$1/sftp"; i=org.kde.kdeconnect.device.sftp; '
                     + 'busctl --user call org.kde.kdeconnect "$p" $i mountAndWait 2>/dev/null | grep -q "b true" || exit 3; '
                     + 'mp=$(busctl --user call org.kde.kdeconnect "$p" $i mountPoint 2>/dev/null | sed -n \'s/^s "\\(.*\\)"$/\\1/p\'); '
                     + '[ -n "$mp" ] || exit 4; '
                     + 'xdg-open "$mp"'
        phoneRunScript("browse", script, id)
    }

    // Ask the phone to take a photo; KDE Connect saves it to the given path.
    function phoneTakePhoto(id) {
        const script = 'd="${XDG_PICTURES_DIR:-$HOME/Pictures}"; mkdir -p "$d" || exit 1; '
                     + 'kdeconnect-cli -d "$1" --photo "$d/phone-$(date +%Y%m%d-%H%M%S).jpg"'
        phoneRunScript("photo", script, id)
    }

    // Plugin switches (DBus: org.kde.kdeconnect.device isPluginEnabled / setPluginEnabled).
    function refreshPhonePlugins() {
        const ids = root.phoneDevices.filter(d => d.usable && root.isSafePhoneId(d.id)).map(d => d.id)
        if (ids.length === 0 || phonePluginProc.running) return
        const script = 'for id in ' + ids.join(' ') + '; do o="$id"; '
                     + 'for pl in clipboard sftp; do '
                     + 'v=$(busctl --user call org.kde.kdeconnect /modules/kdeconnect/devices/$id org.kde.kdeconnect.device isPluginEnabled s kdeconnect_$pl 2>/dev/null); '
                     + 'o="$o|$pl=$v"; done; echo "$o"; done'
        phonePluginProc.command = ["sh", "-c", script]
        phonePluginProc.running = true
    }

    function phoneTogglePlugin(id, key, enable) {
        if (!root.isSafePhoneId(id) || !/^[a-z]+$/.test(key) || phonePluginSetProc.running) return
        phonePluginSetProc.command = ["busctl", "--user", "call", "org.kde.kdeconnect",
                                      "/modules/kdeconnect/devices/" + id, "org.kde.kdeconnect.device",
                                      "setPluginEnabled", "sb", "kdeconnect_" + key, enable ? "true" : "false"]
        phonePluginSetProc.running = true
    }

    Timer {
        id: phoneStatusTimer
        interval: 2500
        repeat: false
        onTriggered: root.phoneStatus = ""
    }
    Timer {
        id: phoneRescanTimer
        interval: 1500
        repeat: false
        onTriggered: root.phoneListNow()
    }
    Process {
        id: phoneActionProc
        onExited: (exitCode, exitStatus) => {
            root.setPhoneStatus(exitCode === 0 ? root.phonePendingMsg : "Action failed")
            root.phoneListNow()
        }
    }
    Process {
        id: phoneRefreshProc
        command: ["kdeconnect-cli", "--refresh"]
        onExited: (exitCode, exitStatus) => phoneRescanTimer.restart()
    }
    Process {
        id: phoneScriptProc
        onExited: (exitCode, exitStatus) => {
            const k = root.phoneScriptKind
            if (exitCode === 0) {
                if (k === "share") root.setPhoneStatus("File sent")
                else if (k === "browse") root.setPhoneStatus("Opened phone files")
                else if (k === "photo") root.setPhoneStatus("Photo requested - saved to Pictures")
            }
            else if (exitCode === 2) { /* picker cancelled */ }
            else if (exitCode === 127) root.setPhoneStatus("Install zenity or kdialog to send files")
            else if (k === "browse") root.setPhoneStatus("Could not open phone files (File access enabled? sshfs installed?)")
            else root.setPhoneStatus("Action failed")
        }
    }
    Process {
        id: phonePluginProc
        stdout: StdioCollector {
            onStreamFinished: {
                // Line format: "<id>|clipboard=b true|notifications=b false|..." (missing value = unknown)
                const res = {}
                const lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|")
                    if (p.length < 2 || p[0] === "") continue
                    const st = {}
                    for (let j = 1; j < p.length; j++) {
                        const kv = p[j].match(/^(\w+)=b (true|false)$/)
                        if (kv) st[kv[1]] = (kv[2] === "true")
                    }
                    res[p[0]] = st
                }
                root.phonePlugins = res
            }
        }
    }
    Process {
        id: phonePluginSetProc
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) root.setPhoneStatus("Could not change plugin")
            root.refreshPhonePlugins()
        }
    }
    Process {
        id: phoneBatteryProc
        stdout: StdioCollector {
            onStreamFinished: {
                // Line format: "<id>|i 85|b true|s "LTE"|i 3" (the last two only when the phone reports connectivity)
                const res = Object.assign({}, root.phoneBattery)
                const net = Object.assign({}, root.phoneNet)
                const lines = text.split("\n")
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|")
                    if (p.length < 3) continue
                    const n = (p[3] || "").match(/^s "(.+)"/)
                    if (n) {
                        const g = (p[4] || "").match(/^i (-?\d+)/)
                        net[p[0]] = { type: n[1], strength: g ? parseInt(g[1]) : -1 }
                    }
                    const c = p[1].match(/^i (\d+)/)
                    if (!c) continue
                    res[p[0]] = { charge: parseInt(c[1]), charging: /true/.test(p[2]) }
                }
                root.phoneBattery = res
                root.phoneNet = net
            }
        }
    }

    Process {
        id: phoneListProc
        command: ["sh", "-c", "kdeconnect-cli -l 2>&1"]
        stdout: StdioCollector {
            onStreamFinished: root.parsePhoneDevices(text)
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.phoneError = true
                root.phoneLoaded = true
            }
        }
    }
    Timer {
        interval: 5000
        repeat: true
        triggeredOnStart: true
        running: root.visible
        onTriggered: if (!phoneListProc.running) phoneListProc.running = true
    }

    function open() {
        Services.OverlayManager.closeAllExcept(root)
        Services.OverlayManager.controlCenterVisible = true
    }
    function close() {
        Services.OverlayManager.controlCenterVisible = false
        Services.OverlayManager.wifiPanelVisible = false
        Services.OverlayManager.btPanelVisible = false
        Services.OverlayManager.audioPanelVisible = false
        Services.OverlayManager.phonePanelVisible = false
        root.hotspotPanelOpen = false
    }
    function hide() { close() }
    function show() { open() }
    function toggle() {
        if (Services.OverlayManager.controlCenterVisible) close()
        else open()
    }

    Component.onCompleted: Services.OverlayManager.register(root)

    Item {
        id: escFocus
        focus: Services.OverlayManager.controlCenterVisible
        Keys.onEscapePressed: root.close()
    }

    component ControlCard: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        radius: Services.Theme.radiusLg
        color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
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
        onClicked: root.close()

        Rectangle {
            id: panel
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: root.isBottom ? (parent.height - height - 12) : 12
            width: 356
            height: Math.min(462, parent.height - 24)
            radius: 20
            // macOS menu material (DockMenu.qml); blur comes from the compositor
            color: Services.Theme.isDark ? Qt.rgba(0.14, 0.14, 0.15, 0.62) : Qt.rgba(1, 1, 1, 0.66)
            border.color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
            border.width: 1
            clip: true

            // Keep the top-right corner anchored while the panel scales in.
            // This panel is right-aligned, so center-origin scaling makes that corner drift.
            transformOrigin: Item.TopRight
            opacity: Services.OverlayManager.controlCenterVisible ? 1.0 : 0.0
            scale: Services.OverlayManager.controlCenterVisible ? 1.0 : 0.96
            transform: Translate {
                y: Services.OverlayManager.controlCenterVisible ? 0 : (root.isBottom ? 20 : -20)
                Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale   { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            MouseArea { anchors.fill: parent; onClicked: {} }

            ColumnLayout {
                id: mainCol
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                anchors.margins: 16
                spacing: 12
                opacity: fullPanelOverlay.isOpen ? 0 : 1
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Header: keep the title and action group geometrically independent
                // from the Wi-Fi/Bluetooth tile layout below.
                Item {
                    id: controlCenterHeader
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    Layout.minimumHeight: 26
                    Layout.maximumHeight: 26
                    implicitHeight: 26

                    Text {
                        text: "Control Center"
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        color: Services.Theme.textPrimary
                        font.bold: true
                        font.pixelSize: 15
                    }

                    // Fixed-size action group positioned against the panel's fixed width,
                    // independent of the header item's layout recalculations during tile morphing.
                    Row {
                        id: headerActions
                        // Fixed geometry: children and their text metrics must not
                        // resize/reposition this group while Wi-Fi/BT layouts morph.
                        // 58 (battery) + 4 * 26 (buttons) + 4 * 8 (spacing) = 194.
                        // Update this if a button is added/removed.
                        width: 194
                        height: 26
                        // Anchor by the panel's fixed geometry, not the layout item's
                        // right edge. The layout width can be recalculated while Wi-Fi/BT
                        // morph, which otherwise makes this entire group jitter sideways.
                        x: panel.width - 32 - width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // Battery Info Badge
                        Rectangle {
                            id: headerBatteryBadge
                            width: 58
                            height: 24
                            radius: 12
                            color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                            border.color: Services.Theme.border
                            border.width: 1

                            RowLayout {
                                id: headerBatLayout
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    id: headerBatIcon
                                    text: Services.Icons.powerIcon(Services.Power.charging, Services.Power.percentage * 100)
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 12
                                    color: Services.Power.charging ? Services.Theme.success : (Services.Power.isLow ? "#ff4444" : (Services.Power.isWarning ? "#e06c75" : (Services.PowerProfile.saverEnabled ? "#ff9800" : Services.Theme.textPrimary)))
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                    SequentialAnimation {
                                        running: root.visible && Services.Power.isLow
                                        loops: Animation.Infinite
                                        onRunningChanged: if (!running) headerBatIcon.opacity = 1.0
                                        NumberAnimation { target: headerBatIcon; property: "opacity"; to: 0.2; duration: 500; easing.type: Easing.InOutQuad }
                                        NumberAnimation { target: headerBatIcon; property: "opacity"; to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
                                    }
                                }
                                Text {
                                    text: Math.round(Services.Power.percentage * 100) + "%"
                                    font.family: Services.Theme.fontMono
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: Services.Power.isLow ? "#ff4444" : (Services.Power.isWarning ? "#e06c75" : (Services.PowerProfile.saverEnabled ? "#ff9800" : Services.Theme.textSecondary))
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }
                            }
                        }

                        // Shell Update Icon Button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: updateBtnMouse.containsMouse
                                   ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                                   : (Services.OverlayManager.updatePanelVisible || Services.ShellUpdate.hasUpdate ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent")
                            border.color: Services.ShellUpdate.hasUpdate
                                          ? Services.Theme.accent
                                          : (Services.OverlayManager.updatePanelVisible ? Services.Theme.border : "transparent")
                            border.width: (Services.ShellUpdate.hasUpdate || Services.OverlayManager.updatePanelVisible) ? 1 : 0
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.updateIcon(Services.ShellUpdate.isPulling, Services.ShellUpdate.isChecking)
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: Services.ShellUpdate.hasUpdate ? Services.Theme.accent : (updateBtnMouse.containsMouse ? Services.Theme.textPrimary : Services.Theme.textSecondary)
                                rotation: Services.OverlayManager.updatePanelVisible ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
                            }

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 2
                                color: Services.Theme.accent
                                visible: Services.ShellUpdate.hasUpdate
                            }

                            MouseArea {
                                id: updateBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Services.OverlayManager.updatePanelVisible = !Services.OverlayManager.updatePanelVisible
                                    if (Services.OverlayManager.updatePanelVisible) {
                                        Services.ShellUpdate.checkUpdates()
                                        Services.OverlayManager.wifiPanelVisible = false
                                        Services.OverlayManager.btPanelVisible = false
                                        Services.OverlayManager.audioPanelVisible = false
                                    }
                                }
                            }
                        }

                        // Phone Icon Button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: phoneBtnMouse.containsMouse
                                   ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                                   : (Services.OverlayManager.phonePanelVisible ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent")
                            border.color: Services.OverlayManager.phonePanelVisible ? Services.Theme.border : "transparent"
                            border.width: Services.OverlayManager.phonePanelVisible ? 1 : 0
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.phone || "\udb80\udd1c"
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: (phoneBtnMouse.containsMouse || Services.OverlayManager.phonePanelVisible) ? Services.Theme.textPrimary : Services.Theme.textSecondary
                            }

                            // Connected indicator
                            Rectangle {
                                visible: root.phoneConnectedCount > 0
                                width: 7; height: 7; radius: 3.5
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: 3
                                anchors.bottomMargin: 3
                                color: Services.Theme.success
                            }

                            MouseArea {
                                id: phoneBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Services.OverlayManager.phonePanelVisible = !Services.OverlayManager.phonePanelVisible
                                    if (Services.OverlayManager.phonePanelVisible) {
                                        Services.OverlayManager.wifiPanelVisible = false
                                        Services.OverlayManager.btPanelVisible = false
                                        Services.OverlayManager.audioPanelVisible = false
                                        Services.OverlayManager.updatePanelVisible = false
                                    }
                                }
                            }
                        }

                        // Settings Icon Button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: settingsHover.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.settings
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: settingsHover.containsMouse ? Services.Theme.accent : Services.Theme.textSecondary
                            }

                            MouseArea {
                                id: settingsHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.close()
                                    Services.OverlayManager.openSettings()
                                }
                            }
                        }

                        // Power Menu Icon Button
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: pwrHover.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.power
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: pwrHover.containsMouse ? Services.Theme.danger : Services.Theme.textSecondary
                            }

                            MouseArea {
                                id: pwrHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.close()
                                    pwrProc.running = true
                                }
                            }
                        }
                    }
                }

                // ── Dynamic Island Morphing Control Tiles Row ──
                // Use an explicit geometry container rather than RowLayout. Animating
                // Layout.preferredWidth on two sibling cards makes Qt Quick Layouts
                // redistribute their geometry during every frame, which can look like
                // the expanded Bluetooth card is pulsing or wobbling.
                Item {
                    id: morphingTilesRow
                    Layout.fillWidth: true
                    Layout.preferredHeight: (Services.OverlayManager.wifiPanelVisible || Services.OverlayManager.btPanelVisible) ? 310 : 72
                    Layout.minimumHeight: 72
                    Layout.maximumHeight: 310
                    implicitHeight: 72
                    clip: false
                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                    // ── Dynamic Island Wi-Fi Card ──
                    Rectangle {
                        id: wifiTile
                        // Explicit geometry keeps the card's right edge and the
                        // sibling card's movement deterministic throughout the morph.
                        x: 0
                        y: 0
                        width: Services.OverlayManager.btPanelVisible ? 0 : (Services.OverlayManager.wifiPanelVisible ? parent.width : (parent.width - 10) / 2)
                        height: parent.height
                        enabled: !Services.OverlayManager.btPanelVisible
                        radius: Services.Theme.radiusLg
                        // Tile "aktif" kalau Wi-Fi nyala ATAU LAN tercolok
                        readonly property bool active: Services.Wifi.enabled || root.ethConnected
                        color: wifiTile.active ? Qt.alpha(Services.Theme.accent, 0.2) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                        border.color: wifiTile.active ? Qt.alpha(Services.Theme.accent, 0.4) : "transparent"
                        border.width: 1
                        clip: true

                        // Do not bind visible to opacity here: Qt Quick Layouts excludes
                        // invisible items and would snap the remaining tile mid-morph.
                        opacity: Services.OverlayManager.btPanelVisible ? 0 : 1

                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            // Dynamic Island Header Bar
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Left Icon Circle (Click icon = Power Toggle On/Off)
                                Rectangle {
                                    id: wifiIconCircle
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: wifiTile.active
                                           ? (wifiIconMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.1) : Services.Theme.accent)
                                           : (wifiIconMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : Qt.alpha(Services.Theme.textPrimary, 0.08))
                                    scale: wifiIconMouse.pressed ? 0.88 : (wifiIconMouse.containsMouse ? 1.06 : 1.0)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Services.WifiSignal {
                                        id: wifiIcon
                                        anchors.centerIn: parent
                                        width: 20
                                        height: 20
                                        signalStrength: Services.Wifi.signalStrength
                                        connected: Services.Wifi.connected
                                        wifiEnabled: Services.Wifi.enabled
                                        activeColor: Services.Wifi.enabled ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                                        visible: !root.ethConnected
                                    }

                                    // Ikon LAN: muncul otomatis (prioritas) selama kabel tercolok
                                    Text {
                                        anchors.centerIn: parent
                                        visible: root.ethConnected
                                        text: root.ethGlyph
                                        font.family: Services.Theme.fontSymbols
                                        font.pixelSize: 16
                                        color: Services.Theme.bgOnAccent
                                    }

                                    MouseArea {
                                        id: wifiIconMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.Wifi.toggle()
                                    }
                                }

                                // Header Text Area (Clicking opens/collapses Dynamic Island)
                                MouseArea {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Services.OverlayManager.btPanelVisible = false
                                        Services.OverlayManager.audioPanelVisible = false
                                        Services.OverlayManager.wifiPanelVisible = !Services.OverlayManager.wifiPanelVisible
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 4

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: Services.OverlayManager.wifiPanelVisible
                                                      ? "Wi-Fi Networks"
                                                      : (root.ethConnected
                                                         ? "Ethernet"
                                                         : (Services.Wifi.enabled ? (Services.Wifi.connected ? Services.Wifi.ssid : "Wi-Fi") : "Wi-Fi"))
                                                font.pixelSize: 12
                                                font.bold: true
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                                color: Services.Theme.textPrimary
                                            }
                                            Text {
                                                text: Services.OverlayManager.wifiPanelVisible
                                                      ? (Services.Wifi.scanning ? "Scanning networks..." : (Services.Wifi.networks.length + " networks found"))
                                                      : (root.ethConnected
                                                         ? (root.ethIp !== "" ? "Connected" : "Connecting...")
                                                         : (Services.Wifi.enabled ? (Services.Wifi.connected ? ("Connected • " + Services.Wifi.signalStrength + "%") : "On") : "Off"))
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
                                            opacity: Services.OverlayManager.wifiPanelVisible ? 1 : 0
                                            color: refreshWifiMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent"
                                            scale: refreshWifiMouse.pressed ? 0.88 : (refreshWifiMouse.containsMouse ? 1.08 : 1.0)
                                            Behavior on opacity { NumberAnimation { duration: 160 } }
                                            Behavior on scale { NumberAnimation { duration: 120 } }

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

                                        // Collapse / Chevron Icon
                                        Text {
                                            text: Services.Icons.chevDown
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 9
                                            Layout.alignment: Qt.AlignVCenter
                                            color: Services.Wifi.enabled ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                            rotation: Services.OverlayManager.wifiPanelVisible ? 180 : 0
                                            Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }

                            // Divider line when expanded
                            Rectangle {
                                visible: opacity > 0.01
                                opacity: Services.OverlayManager.wifiPanelVisible ? 0.5 : 0
                                Layout.fillWidth: true
                                height: 1
                                color: Services.Theme.border
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                            }

                            // Morphing Scrollable Networks List
                            Flickable {
                                visible: opacity > 0.01
                                opacity: Services.OverlayManager.wifiPanelVisible ? 1 : 0
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                contentHeight: wifiCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Services.OverlayManager.wifiPanelVisible ? 180 : 160
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ColumnLayout {
                                    id: wifiCol
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        visible: root.ethConnected
                                        Layout.fillWidth: true
                                        implicitHeight: 40
                                        radius: Services.Theme.radiusSm
                                        color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 8

                                            Text {
                                                text: root.ethGlyph
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 14
                                                color: Services.Theme.accent
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 0
                                                Text {
                                                    text: "Ethernet (" + root.ethIface + ")"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                    color: Services.Theme.accent
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: root.ethIp !== "" ? ("Connected • " + root.ethIp) : "Connecting..."
                                                    font.pixelSize: 10
                                                    color: Services.Theme.textSecondary
                                                }
                                            }
                                        }
                                    }

                                    Local.WifiAdapterList {}

                                    Text {
                                        visible: !Services.Wifi.enabled
                                        text: "Wi-Fi is turned off"
                                        font.pixelSize: 11
                                        color: Services.Theme.textDisabled
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        visible: Services.Wifi.enabled && !Services.Wifi.selectedAdapterManaged
                                        text: "Selected adapter is disabled"
                                        font.pixelSize: 11
                                        color: Services.Theme.textDisabled
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        visible: Services.Wifi.enabled && Services.Wifi.selectedAdapterManaged && Services.Wifi.networks.length === 0 && !Services.Wifi.scanning
                                        text: "No networks found"
                                        font.pixelSize: 11
                                        color: Services.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        visible: Services.Wifi.lastError !== "" || Services.Wifi.statusMessage !== ""
                                        text: Services.Wifi.lastError !== "" ? Services.Wifi.lastError : Services.Wifi.statusMessage
                                        font.pixelSize: 10
                                        color: Services.Wifi.lastError !== "" ? Services.Theme.danger : Services.Theme.textSecondary
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                    }

                                    Repeater {
                                        model: (Services.Wifi.enabled && Services.Wifi.selectedAdapterManaged) ? Services.Wifi.networks : []
                                        delegate: Rectangle {
                                            id: netRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: netCol.implicitHeight + 12
                                            radius: Services.Theme.radiusSm
                                            color: netRowArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (netRow.modelData.inUse ? Qt.alpha(Services.Theme.accent, 0.2) : "transparent")

                                            readonly property bool isSaved: Services.Wifi.isSaved(netRow.modelData.ssid)
                                            readonly property bool isPwOpen: root.wifiPasswordTarget === netRow.modelData.ssid

                                            ColumnLayout {
                                                id: netCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top }
                                                anchors.margins: 6
                                                spacing: 4

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    MouseArea {
                                                        id: netRowArea
                                                        Layout.fillWidth: true
                                                        implicitHeight: 26
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (netRow.modelData.inUse) Services.Wifi.disconnectNetwork()
                                                            else if (netRow.isSaved || netRow.modelData.security.length === 0) Services.Wifi.connectNetwork(netRow.modelData.ssid, "")
                                                            else {
                                                                root.wifiPasswordTarget = netRow.isPwOpen ? "" : netRow.modelData.ssid
                                                                root.wifiPasswordInput = ""
                                                            }
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            spacing: 8

                                                            Text {
                                                                visible: netRow.modelData.security.length > 0
                                                                text: Services.Icons.wifiLock
                                                                font.family: Services.Theme.fontSymbols
                                                                font.pixelSize: 9
                                                                color: Services.Theme.textSecondary
                                                            }

                                                            Services.WifiSignal {
                                                                width: 20
                                                                height: 20
                                                                signalStrength: netRow.modelData.signal || 0
                                                                connected: true
                                                                wifiEnabled: true
                                                                activeColor: netRow.modelData.inUse ? Services.Theme.accent : Services.Theme.textSecondary
                                                            }

                                                            Text {
                                                                text: (netRow.modelData.signal || 0) + "%"
                                                                font.pixelSize: 9
                                                                color: Services.Theme.textSecondary
                                                            }

                                                            ColumnLayout {
                                                                Layout.fillWidth: true
                                                                spacing: 1

                                                                RowLayout {
                                                                    spacing: 4
                                                                    Layout.fillWidth: true

                                                                    Text {
                                                                        text: netRow.modelData.ssid
                                                                        font.pixelSize: 11
                                                                        font.bold: netRow.modelData.inUse
                                                                        color: Services.Theme.textPrimary
                                                                        Layout.fillWidth: true
                                                                        elide: Text.ElideRight
                                                                    }

                                                                }

                                                                Text {
                                                                    visible: netRow.modelData.inUse || netRow.isSaved
                                                                    text: netRow.modelData.inUse ? "Connected" : "Saved"
                                                                    font.pixelSize: 9
                                                                    color: Services.Theme.textSecondary
                                                                }
                                                            }
                                                            }
                                                    }

                                                    // Forget Button
                                                    Item {
                                                        visible: netRow.isSaved
                                                        Layout.preferredWidth: 22; Layout.preferredHeight: 22

                                                        Rectangle {
                                                            anchors.fill: parent
                                                            radius: 6
                                                            color: forgetHover.containsMouse ? "#40ff0000" : "transparent"
                                                        }
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: Services.Icons.trash
                                                            font.family: Services.Theme.fontSymbols
                                                            font.pixelSize: 10
                                                            color: Services.Theme.textSecondary
                                                        }
                                                        MouseArea {
                                                            id: forgetHover
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Services.Wifi.forgetNetwork(netRow.modelData.ssid)
                                                        }
                                                    }
                                                }

                                                // Password Input Box
                                                ColumnLayout {
                                                    visible: netRow.isPwOpen
                                                    Layout.fillWidth: true
                                                    spacing: 4

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        height: 30
                                                        radius: 6
                                                        color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))

                                                        TextInput {
                                                            anchors.fill: parent
                                                            anchors.margins: 6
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

                    // ── Dynamic Island Bluetooth Card ──
                    Rectangle {
                        id: btTile
                        // Anchor the Bluetooth card's right edge to the fixed row edge.
                        // Its x and width animate independently of Qt Quick Layouts.
                        x: Services.OverlayManager.wifiPanelVisible ? parent.width : (Services.OverlayManager.btPanelVisible ? 0 : (parent.width + 10) / 2)
                        y: 0
                        width: Services.OverlayManager.wifiPanelVisible ? 0 : (Services.OverlayManager.btPanelVisible ? parent.width : (parent.width - 10) / 2)
                        height: parent.height
                        enabled: !Services.OverlayManager.wifiPanelVisible
                        radius: Services.Theme.radiusLg
                        color: Services.Bluetooth.enabled ? Qt.alpha(Services.Theme.accent, 0.2) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                        border.color: Services.Bluetooth.enabled ? Qt.alpha(Services.Theme.accent, 0.4) : "transparent"
                        border.width: 1
                        clip: true

                        // Remain in the layout while collapsing; opacity alone hides
                        // the inactive tile visually without triggering a layout snap.
                        opacity: Services.OverlayManager.wifiPanelVisible ? 0 : 1

                        Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            // Dynamic Island Header Bar
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                // Left Icon Circle (Click icon = Power Toggle On/Off)
                                Rectangle {
                                    id: btIconCircle
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: Services.Bluetooth.enabled
                                           ? (btIconMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.1) : Services.Theme.accent)
                                           : (btIconMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : Qt.alpha(Services.Theme.textPrimary, 0.08))
                                    scale: btIconMouse.pressed ? 0.88 : (btIconMouse.containsMouse ? 1.06 : 1.0)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Text {
                                        id: btIcon
                                        anchors.centerIn: parent
                                        text: (Services.Bluetooth.enabled && Services.Bluetooth.hasConnectedDevice)
                                              ? Services.Icons.btDeviceIcon(Services.Bluetooth.connectedDeviceIcon, Services.Bluetooth.connectedDeviceName)
                                              : Services.Icons.bluetooth
                                        font.family: Services.Theme.fontSymbols
                                        font.pixelSize: 16
                                        scale: Services.Bluetooth.enabled ? 1.08 : 1.0
                                        color: Services.Bluetooth.enabled ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    }

                                    MouseArea {
                                        id: btIconMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.Bluetooth.toggle()
                                    }
                                }

                                // Header Text Area (Clicking opens/collapses Dynamic Island)
                                MouseArea {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Services.OverlayManager.wifiPanelVisible = false
                                        Services.OverlayManager.audioPanelVisible = false
                                        Services.OverlayManager.btPanelVisible = !Services.OverlayManager.btPanelVisible
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        spacing: 4

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: Services.OverlayManager.btPanelVisible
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
                                                text: Services.OverlayManager.btPanelVisible
                                                      ? (Services.Bluetooth.refreshing ? "Searching devices..." : (Services.Bluetooth.devices.length + " paired devices"))
                                                      : (Services.Bluetooth.enabled
                                                         ? (Services.Bluetooth.hasConnectedDevice
                                                            ? (Services.Bluetooth.connectedDeviceBattery >= 0
                                                               ? ("Connected • " + Services.Bluetooth.connectedDeviceBattery + "%")
                                                               : "Connected")
                                                            : "On")
                                                         : "Off")
                                                font.pixelSize: 10
                                                color: Services.Bluetooth.enabled ? Services.Theme.textSecondary : Services.Theme.textDisabled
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
                                            opacity: Services.OverlayManager.btPanelVisible ? 1 : 0
                                            color: refreshBtMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent"
                                            scale: refreshBtMouse.pressed ? 0.88 : (refreshBtMouse.containsMouse ? 1.08 : 1.0)
                                            Behavior on opacity { NumberAnimation { duration: 160 } }
                                            Behavior on scale { NumberAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: Services.Icons.refreshOrSpinIcon(Services.Bluetooth.refreshing)
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 11
                                                color: Services.Theme.textSecondary
                                            }
                                            MouseArea {
                                                id: refreshBtMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.Bluetooth.listDevices()
                                            }
                                        }

                                        // Collapse / Chevron Icon
                                        Text {
                                            text: Services.Icons.chevDown
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 9
                                            Layout.alignment: Qt.AlignVCenter
                                            color: Services.Bluetooth.enabled ? Services.Theme.textSecondary : Services.Theme.textDisabled
                                            rotation: Services.OverlayManager.btPanelVisible ? 180 : 0
                                            Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }

                            // Divider line when expanded
                            Rectangle {
                                visible: opacity > 0.01
                                opacity: Services.OverlayManager.btPanelVisible ? 0.5 : 0
                                Layout.fillWidth: true
                                height: 1
                                color: Services.Theme.border
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                            }

                            // Morphing Scrollable Devices List
                            Flickable {
                                visible: opacity > 0.01
                                opacity: Services.OverlayManager.btPanelVisible ? 1 : 0
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                contentHeight: btCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Services.OverlayManager.btPanelVisible ? 180 : 160
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ColumnLayout {
                                    id: btCol
                                    width: parent.width
                                    spacing: 6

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

                                    Text {
                                        visible: Services.Bluetooth.lastError !== "" || Services.Bluetooth.actionMessage !== ""
                                        text: Services.Bluetooth.lastError !== "" ? Services.Bluetooth.lastError : Services.Bluetooth.actionMessage
                                        font.pixelSize: 10
                                        color: Services.Bluetooth.lastError !== "" ? Services.Theme.danger : Services.Theme.textSecondary
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                    }

                                    Repeater {
                                        model: Services.Bluetooth.enabled ? Services.Bluetooth.devices : []
                                        delegate: Rectangle {
                                            id: btItem
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            radius: Services.Theme.radiusSm
                                            color: btItemArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (btItem.modelData.connected ? Qt.alpha(Services.Theme.accent, 0.2) : "transparent")

                                            MouseArea {
                                                id: btItemArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (btItem.modelData.connected) Services.Bluetooth.disconnectDevice(btItem.modelData.mac)
                                                    else Services.Bluetooth.connectDevice(btItem.modelData.mac)
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 6
                                                    spacing: 8

                                                    Text {
                                                        text: Services.Icons.btDeviceIcon(btItem.modelData.icon, btItem.modelData.name)
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 13
                                                        color: Services.Theme.textPrimary
                                                    }

                                                    Text {
                                                        text: btItem.modelData.name || btItem.modelData.mac
                                                        font.pixelSize: 11
                                                        font.bold: btItem.modelData.connected
                                                        color: Services.Theme.textPrimary
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                    }

                                                    // Battery Badge in list item
                                                    Rectangle {
                                                        visible: btItem.modelData.connected && (btItem.modelData.battery !== undefined && btItem.modelData.battery >= 0)
                                                        Layout.preferredHeight: 18
                                                        implicitWidth: devBatRow.implicitWidth + 8
                                                        radius: 9
                                                        color: Qt.alpha(Services.Theme.textPrimary, 0.08)

                                                        RowLayout {
                                                            id: devBatRow
                                                            anchors.centerIn: parent
                                                            spacing: 3

                                                            Text {
                                                                text: Services.Icons.btBatteryIcon(btItem.modelData.battery)
                                                                font.family: Services.Theme.fontSymbols
                                                                font.pixelSize: 9
                                                                color: Services.Theme.textPrimary
                                                            }

                                                            Text {
                                                                text: btItem.modelData.battery + "%"
                                                                font.pixelSize: 9
                                                                font.bold: true
                                                                color: Services.Theme.textPrimary
                                                            }
                                                        }
                                                    }

                                                    Text {
                                                        text: btItem.modelData.connected ? "Disconnect" : "Connect"
                                                        font.pixelSize: 10
                                                        font.bold: btItem.modelData.connected
                                                        color: (btItem.modelData.connected ? Services.Theme.accent : Services.Theme.textSecondary)
                                                    }

                                                    // Unpair / Forget button
                                                    Rectangle {
                                                        width: 20; height: 20; radius: 10
                                                        color: unpairBtMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent"

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "󰆴"
                                                            font.family: Services.Theme.fontSymbols
                                                            font.pixelSize: 10
                                                            color: unpairBtMouse.containsMouse ? Services.Theme.danger : (Services.Theme.textSecondary)
                                                        }

                                                        MouseArea {
                                                            id: unpairBtMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Services.Bluetooth.removeDevice(btItem.modelData.mac)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ── Scan New Devices Button ──
                                    Rectangle {
                                        visible: Services.Bluetooth.enabled
                                        Layout.fillWidth: true
                                        implicitHeight: 28
                                        radius: Services.Theme.radiusSm
                                        color: scanBtnArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : Qt.alpha(Services.Theme.textPrimary, 0.08)
                                        Layout.topMargin: 4

                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 6

                                            Text {
                                                text: Services.Icons.refreshOrSpinIcon(Services.Bluetooth.scanning)
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 11
                                                color: Services.Theme.textSecondary
                                            }

                                            Text {
                                                text: Services.Bluetooth.scanning ? "Scanning for devices..." : "Scan New Devices"
                                                font.pixelSize: 10
                                                font.bold: true
                                                color: Services.Theme.textSecondary
                                            }
                                        }

                                        MouseArea {
                                            id: scanBtnArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Services.Bluetooth.toggleScan()
                                        }
                                    }

                                    // ── Available / Unpaired Devices Section ──
                                    Text {
                                        visible: Services.Bluetooth.enabled && Services.Bluetooth.unpairedDevices.length > 0
                                        text: "Available Devices"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: Services.Theme.textSecondary
                                        Layout.topMargin: 4
                                    }

                                    Repeater {
                                        model: Services.Bluetooth.enabled ? Services.Bluetooth.unpairedDevices : []
                                        delegate: Rectangle {
                                            id: unpItem
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            radius: Services.Theme.radiusSm
                                            color: unpItemArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : "transparent"

                                            MouseArea {
                                                id: unpItemArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.Bluetooth.pairAndConnect(unpItem.modelData.mac)

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 6
                                                    spacing: 8

                                                    Text {
                                                        text: Services.Icons.btDeviceIcon("", unpItem.modelData.name)
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 12
                                                        color: Services.Theme.textPrimary
                                                    }

                                                    Text {
                                                        text: unpItem.modelData.name || unpItem.modelData.mac
                                                        font.pixelSize: 11
                                                        color: Services.Theme.textPrimary
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        text: Services.Bluetooth.pairingMac === unpItem.modelData.mac ? "Pairing..." : "Pair & Connect"
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                        color: (Services.Bluetooth.pairingMac === unpItem.modelData.mac ? Services.Theme.accent : Services.Theme.textSecondary)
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

                // ── Quick Actions & Media Player Container (Seamless height transition with zero layout push) ──
                Item {
                    id: quickActionsAndMediaCol
                    Layout.fillWidth: true
                    Layout.preferredHeight: (Services.OverlayManager.wifiPanelVisible || Services.OverlayManager.btPanelVisible) ? 0 : 306
                    visible: opacity > 0.01
                    opacity: (Services.OverlayManager.wifiPanelVisible || Services.OverlayManager.btPanelVisible) ? 0 : 1
                    clip: true

                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: (Services.OverlayManager.wifiPanelVisible || Services.OverlayManager.btPanelVisible) ? 180 : 200; easing.type: Easing.OutCubic } }

                    // Fixed-size content: the container only reveals/clips it while its
                    // height animates, so fillHeight items (sliders, toggles, media)
                    // are not squeezed during the Wi-Fi/Bluetooth morph.
                    ColumnLayout {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 306
                        spacing: 12

                        // Bento row: vertical sliders | 2x2 quick toggles
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 168
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                radius: Services.Theme.radiusLg
                                color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 10

                                    Local.VSlider {
                                        icon: Services.Icons.brightnessIcon(Services.Brightness.percent)
                                        value: Services.Brightness.percent
                                        onMoved: (v) => Services.Brightness.setPercent(v)
                                    }
                                    Local.VSlider {
                                        icon: Services.Icons.volumeIcon(Services.Audio.volume, Services.Audio.muted, Services.Audio.isHeadphone, Services.Audio.isTws)
                                        value: Services.Audio.volume
                                        isMuted: Services.Audio.muted
                                        onMoved: (v) => Services.Audio.setVolume(v)
                                        onIconClicked: Services.Audio.toggleMute()
                                    }
                                    }

                                    // Output device button (opens the audio device sub-panel)
                                    Rectangle {
                                        id: outputRow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 30
                                        radius: Services.Theme.radiusSm
                                        color: Qt.alpha(Services.Theme.textPrimary, audioSinkMouse.containsMouse ? 0.13 : 0.08)
                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 9
                                            anchors.rightMargin: 9
                                            spacing: 6

                                            Text {
                                                text: Services.Icons.speaker
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 11
                                                color: Services.Theme.textSecondary
                                            }
                                            Text {
                                                text: Services.Audio.sinkDescription
                                                font.pixelSize: 10
                                                color: Services.Theme.textSecondary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: Services.Icons.chevDown
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 8
                                                color: Services.Theme.textDisabled
                                                rotation: Services.OverlayManager.audioPanelVisible ? 180 : -90
                                                Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
                                            }
                                        }

                                        MouseArea {
                                            id: audioSinkMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                Services.OverlayManager.audioPanelVisible = !Services.OverlayManager.audioPanelVisible
                                                if (Services.OverlayManager.audioPanelVisible) {
                                                    Services.Audio.refreshAll()
                                                    Services.OverlayManager.wifiPanelVisible = false
                                                    Services.OverlayManager.btPanelVisible = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Paged Bento Grid (Page 0: DND/Saver/Theme/Hotspot, Page 1: Record + future tiles)
                            ColumnLayout {
                                id: bentoContainer
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                spacing: 6

                                property int bentoPage: 0

                                WheelHandler {
                                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                    onWheel: (event) => {
                                        if (event.angleDelta.y < 0 || event.angleDelta.x < 0) bentoContainer.bentoPage = 1
                                        else if (event.angleDelta.y > 0 || event.angleDelta.x > 0) bentoContainer.bentoPage = 0
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true

                                    GridLayout {
                                        id: bentoPage0
                                        width: parent.width
                                        height: parent.height
                                        x: bentoContainer.bentoPage === 0 ? 0 : -parent.width - 10
                                        opacity: bentoContainer.bentoPage === 0 ? 1 : 0
                                        enabled: bentoContainer.bentoPage === 0
                                        columns: 2
                                        rowSpacing: 8
                                        columnSpacing: 8

                                        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            // 1. Focus (DND)
                            Rectangle {
                                id: dndTile
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Services.Theme.radiusLg
                                readonly property bool isActive: Services.Notifications.doNotDisturb
                                color: isActive
                                    ? Qt.alpha(Services.Theme.accent, 0.26)
                                    : (dndMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)))
                                border.color: isActive ? Services.Theme.accent : (dndMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : "transparent")
                                border.width: 1
                                scale: dndMouse.pressed ? 0.93 : 1.0
                                clip: true

                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                // Active Pulse Wave
                                Rectangle {
                                    id: dndPulse
                                    anchors.centerIn: parent
                                    width: 44; height: 44; radius: 22
                                    color: Services.Theme.accent
                                    opacity: 0
                                    scale: 0.4
                                }

                                ParallelAnimation {
                                    id: dndAnim
                                    NumberAnimation { target: dndPulse; property: "scale"; from: 0.4; to: 2.2; duration: 280; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: dndPulse; property: "opacity"; from: 0.5; to: 0.0; duration: 280 }
                                }

                                SequentialAnimation {
                                    id: bellRingAnim
                                    NumberAnimation { target: dndIcon; property: "rotation"; from: 0; to: -18; duration: 60; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: dndIcon; property: "rotation"; from: -18; to: 18; duration: 100; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: dndIcon; property: "rotation"; from: 18; to: -12; duration: 80; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: dndIcon; property: "rotation"; from: -12; to: 0; duration: 80; easing.type: Easing.OutQuad }
                                }

                                Text {
                                    id: dndIcon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -8
                                    text: dndTile.isActive ? Services.Icons.bellSlash : Services.Icons.bell
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 18
                                    scale: dndTile.isActive ? 1.15 : (dndMouse.containsMouse ? 1.08 : 1.0)
                                    color: dndTile.isActive
                                        ? Services.Theme.accent
                                        : (dndMouse.containsMouse ? Services.Theme.accent : Services.Theme.textPrimary)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    text: "DND"
                                    font.pixelSize: 10
                                    font.bold: dndTile.isActive
                                    color: dndTile.isActive ? Services.Theme.accent : Services.Theme.textSecondary
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }


                                MouseArea {
                                    id: dndMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Services.Notifications.doNotDisturb = !Services.Notifications.doNotDisturb
                                        if (Services.Notifications.doNotDisturb) {
                                            dndAnim.restart()
                                            bellRingAnim.restart()
                                        }
                                    }
                                }
                            }

                            // 2. Saver (Battery Saver)
                            Rectangle {
                                id: saverTile
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Services.Theme.radiusLg
                                readonly property bool isActive: Services.PowerProfile.saverEnabled
                                color: isActive
                                    ? Qt.alpha(Services.Theme.accent, 0.26)
                                    : (saverMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)))
                                border.color: isActive ? Services.Theme.accent : (saverMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : "transparent")
                                border.width: 1
                                scale: saverMouse.pressed ? 0.93 : 1.0
                                clip: true

                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                // Active Pulse Wave
                                Rectangle {
                                    id: saverPulse
                                    anchors.centerIn: parent
                                    width: 44; height: 44; radius: 22
                                    color: Services.Theme.accent
                                    opacity: 0
                                    scale: 0.4
                                }

                                ParallelAnimation {
                                    id: saverAnim
                                    NumberAnimation { target: saverPulse; property: "scale"; from: 0.4; to: 2.2; duration: 280; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: saverPulse; property: "opacity"; from: 0.5; to: 0.0; duration: 280 }
                                }

                                SequentialAnimation {
                                    id: saverPopAnim
                                    NumberAnimation { target: saverIcon; property: "scale"; from: 1.0; to: 1.3; duration: 120; easing.type: Easing.OutBack }
                                    NumberAnimation { target: saverIcon; property: "scale"; from: 1.3; to: 1.15; duration: 140; easing.type: Easing.OutQuad }
                                }

                                Text {
                                    id: saverIcon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -8
                                    text: Services.Icons.tree
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 18
                                    scale: saverTile.isActive ? 1.15 : (saverMouse.containsMouse ? 1.08 : 1.0)
                                    color: saverTile.isActive
                                        ? Services.Theme.accent
                                        : (saverMouse.containsMouse ? Services.Theme.accent : Services.Theme.textPrimary)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    text: "Saver"
                                    font.pixelSize: 10
                                    font.bold: saverTile.isActive
                                    color: saverTile.isActive ? Services.Theme.accent : Services.Theme.textSecondary
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }


                                MouseArea {
                                    id: saverMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Services.PowerProfile.toggleSaver()
                                        saverAnim.restart()
                                        saverPopAnim.restart()
                                    }
                                }
                            }

                            // 3. Dark Theme Toggle Tile (Active/Nyala when Dark Mode)
                            Rectangle {
                                id: themeTile
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Services.Theme.radiusLg
                                readonly property bool isDark: Services.Config ? (Services.Config.themeMode === "dark" || Services.Config.themeMode !== "light") : true
                                color: isDark
                                    ? Qt.alpha(Services.Theme.accent, 0.26)
                                    : (themeMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)))
                                border.color: isDark ? Services.Theme.accent : (themeMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : "transparent")
                                border.width: 1
                                scale: themeMouse.pressed ? 0.93 : 1.0
                                clip: true

                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                // Active Pulse Wave
                                Rectangle {
                                    id: themePulse
                                    anchors.centerIn: parent
                                    width: 44; height: 44; radius: 22
                                    color: Services.Theme.accent
                                    opacity: 0
                                    scale: 0.4
                                }

                                ParallelAnimation {
                                    id: themeAnim
                                    NumberAnimation { target: themePulse; property: "scale"; from: 0.4; to: 2.2; duration: 280; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: themePulse; property: "opacity"; from: 0.5; to: 0.0; duration: 280 }
                                }

                                Text {
                                    id: themeIcon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -8
                                    text: Services.Icons.contrast
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 18
                                    scale: themeTile.isDark ? 1.15 : (themeMouse.containsMouse ? 1.08 : 1.0)
                                    rotation: themeTile.isDark ? 0 : 180
                                    color: themeTile.isDark
                                        ? Services.Theme.accent
                                        : (themeMouse.containsMouse ? Services.Theme.accent : Services.Theme.textPrimary)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                    Behavior on rotation { NumberAnimation { duration: 350; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    text: themeTile.isDark ? "Dark" : "Light"
                                    font.pixelSize: 10
                                    font.bold: themeTile.isDark
                                    color: themeTile.isDark ? Services.Theme.accent : Services.Theme.textSecondary
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }


                                MouseArea {
                                    id: themeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (Services.Config) {
                                            var nextMode = themeTile.isDark ? "light" : "dark"
                                            Services.Config.setThemeMode(nextMode)
                                            themeAnim.restart()
                                        }
                                    }
                                }
                            }

                            // 4. Wi-Fi Hotspot Tile (Left click: toggle, Right click or gear: settings)
                            Rectangle {
                                id: hotspotTile
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Services.Theme.radiusLg
                                readonly property bool isActive: Services.Wifi.hotspotActive
                                color: isActive
                                    ? Qt.alpha(Services.Theme.accent, 0.26)
                                    : (hotspotMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)))
                                border.color: isActive ? Services.Theme.accent : (hotspotMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : "transparent")
                                border.width: 1
                                scale: hotspotMouse.pressed ? 0.93 : 1.0
                                opacity: Services.Wifi.hotspotBusy ? 0.7 : 1.0
                                clip: true

                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                // Active Pulse Wave
                                Rectangle {
                                    id: hotspotPulse
                                    anchors.centerIn: parent
                                    width: 44; height: 44; radius: 22
                                    color: Services.Theme.accent
                                    opacity: 0
                                    scale: 0.4
                                }

                                ParallelAnimation {
                                    id: hotspotAnim
                                    NumberAnimation { target: hotspotPulse; property: "scale"; from: 0.4; to: 2.2; duration: 280; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: hotspotPulse; property: "opacity"; from: 0.5; to: 0.0; duration: 280 }
                                }

                                SequentialAnimation {
                                    id: hotspotPopAnim
                                    NumberAnimation { target: hotspotIcon; property: "scale"; from: 1.0; to: 1.3; duration: 120; easing.type: Easing.OutBack }
                                    NumberAnimation { target: hotspotIcon; property: "scale"; from: 1.3; to: 1.15; duration: 140; easing.type: Easing.OutQuad }
                                }

                                Text {
                                    id: hotspotIcon
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -8
                                    text: Services.Wifi.hotspotBusy ? Services.Icons.refreshOrSpinIcon(true) : Services.Icons.wifi
                                    font.family: Services.Theme.fontSymbols
                                    font.pixelSize: 18
                                    scale: hotspotTile.isActive ? 1.15 : (hotspotMouse.containsMouse ? 1.08 : 1.0)
                                    color: hotspotTile.isActive
                                        ? Services.Theme.accent
                                        : (hotspotMouse.containsMouse ? Services.Theme.accent : Services.Theme.textPrimary)
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                }
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: Services.Wifi.hotspotBusy ? "Starting..." : "Hotspot"
                                    font.pixelSize: 10
                                    font.bold: hotspotTile.isActive
                                    color: hotspotTile.isActive ? Services.Theme.accent : Services.Theme.textSecondary
                                    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    id: hotspotMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            Services.OverlayManager.wifiPanelVisible = false
                                            Services.OverlayManager.btPanelVisible = false
                                            Services.OverlayManager.audioPanelVisible = false
                                            Services.OverlayManager.updatePanelVisible = false
                                            Services.OverlayManager.phonePanelVisible = false
                                            root.hotspotPanelOpen = true
                                        } else if (!Services.Wifi.hotspotBusy) {
                                            Services.Wifi.toggleHotspot()
                                            hotspotAnim.restart()
                                            hotspotPopAnim.restart()
                                        }
                                    }
                                }

                                // Top-right config button to open Hotspot settings
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: hotspotCfgMouse.containsMouse
                                           ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12))
                                           : "transparent"
                                    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: Services.Icons.chevDown
                                        rotation: -90
                                        font.family: Services.Theme.fontSymbols
                                        font.pixelSize: 8
                                        color: hotspotTile.isActive ? Services.Theme.accent : Services.Theme.textDisabled
                                    }

                                    MouseArea {
                                        id: hotspotCfgMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Services.OverlayManager.wifiPanelVisible = false
                                            Services.OverlayManager.btPanelVisible = false
                                            Services.OverlayManager.audioPanelVisible = false
                                            Services.OverlayManager.updatePanelVisible = false
                                            Services.OverlayManager.phonePanelVisible = false
                                            root.hotspotPanelOpen = true
                                        }
                                    }
                                }
                            }

                                    }

                                    // Page 1: Extra Bento Tiles (Screen Record + slots for future tiles)
                                    GridLayout {
                                        id: bentoPage1
                                        width: parent.width
                                        height: parent.height
                                        x: bentoContainer.bentoPage === 1 ? 0 : parent.width + 10
                                        opacity: bentoContainer.bentoPage === 1 ? 1 : 0
                                        enabled: bentoContainer.bentoPage === 1
                                        columns: 2
                                        rowSpacing: 8
                                        columnSpacing: 8

                                        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                        // 1. Screen Record Tile
                                        Rectangle {
                                            id: recordTile
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: Services.Theme.radiusLg
                                            readonly property bool isActive: Services.Recorder.busy
                                            readonly property color recRed: "#ff453a"
                                            color: isActive
                                                ? Qt.alpha(recRed, 0.26)
                                                : (recordMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)))
                                            border.color: isActive ? recRed : (recordMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : "transparent")
                                            border.width: 1
                                            scale: recordMouse.pressed ? 0.93 : 1.0
                                            clip: true

                                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                            Behavior on border.color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                            Rectangle {
                                                id: recordIconDot
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.verticalCenterOffset: -8
                                                width: 14
                                                height: 14
                                                radius: 7
                                                color: recordTile.isActive ? recordTile.recRed : (recordMouse.containsMouse ? recordTile.recRed : Services.Theme.textPrimary)
                                                scale: recordTile.isActive ? 1.15 : (recordMouse.containsMouse ? 1.08 : 1.0)
                                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 8
                                                text: {
                                                    if (Services.Recorder.phase === "countdown") return "In " + Services.Recorder.countdown + "s"
                                                    if (Services.Recorder.recording) return Services.Recorder.fmt(Services.Recorder.elapsed)
                                                    if (Services.Recorder.phase === "selecting") return "Select..."
                                                    return "Record"
                                                }
                                                font.pixelSize: 10
                                                font.bold: recordTile.isActive
                                                color: recordTile.isActive ? recordTile.recRed : Services.Theme.textSecondary
                                                Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                            }

                                            MouseArea {
                                                id: recordMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.close()
                                                    Services.Recorder.togglePanel()
                                                }
                                            }
                                        }

                                        // Reserved 2x2 grid slots for future bento tiles
                                        Item { Layout.fillWidth: true; Layout.fillHeight: true }
                                        Item { Layout.fillWidth: true; Layout.fillHeight: true }
                                        Item { Layout.fillWidth: true; Layout.fillHeight: true }
                                    }
                                }

                                // Bento page indicator dots
                                Row {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 6

                                    Repeater {
                                        model: 2
                                        delegate: Rectangle {
                                            required property int index
                                            width: bentoContainer.bentoPage === index ? 14 : 6
                                            height: 6
                                            radius: 3
                                            color: bentoContainer.bentoPage === index
                                                ? Services.Theme.accent
                                                : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.22))
                                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: bentoContainer.bentoPage = index
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Media Player Card
                        Local.MediaTile {
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            Rectangle {
                id: fullPanelOverlay
                z: 100
                anchors.fill: parent
                color: "transparent"
                radius: 20
                clip: true

                readonly property bool isOpen: Services.OverlayManager.audioPanelVisible || Services.OverlayManager.updatePanelVisible || Services.OverlayManager.phonePanelVisible || root.hotspotPanelOpen

                opacity: isOpen ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                MouseArea { anchors.fill: parent; onClicked: {} }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    // Header Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Back Button (<)
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: backBtnMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.chevLeft
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: Services.Theme.textPrimary
                            }

                            MouseArea {
                                id: backBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Services.OverlayManager.wifiPanelVisible = false
                                    Services.OverlayManager.btPanelVisible = false
                                    Services.OverlayManager.audioPanelVisible = false
                                    Services.OverlayManager.updatePanelVisible = false
                                    Services.OverlayManager.phonePanelVisible = false
                                    root.hotspotPanelOpen = false
                                }
                            }
                        }

                        // Header Title
                        Text {
                            text: root.hotspotPanelOpen
                                  ? "Wi-Fi Hotspot"
                                  : (Services.OverlayManager.wifiPanelVisible
                                     ? "Wi-Fi Networks"
                                     : (Services.OverlayManager.btPanelVisible
                                        ? "Bluetooth Devices"
                                        : (Services.OverlayManager.audioPanelVisible
                                           ? "Sound & Devices"
                                           : (Services.OverlayManager.phonePanelVisible
                                              ? "Phone Hub"
                                              : "Shell Updates & Branches"))))
                            color: Services.Theme.textPrimary
                            font.bold: true
                            font.pixelSize: 14
                            Layout.fillWidth: true
                        }

                        // Refresh Button (for WiFi, BT, Audio)
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            visible: !Services.OverlayManager.updatePanelVisible && !root.hotspotPanelOpen
                            color: refreshBtnMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent"
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Text {
                                anchors.centerIn: parent
                                text: Services.Icons.refreshOrSpinIcon((Services.OverlayManager.wifiPanelVisible && Services.Wifi.scanning) || (Services.OverlayManager.btPanelVisible && Services.Bluetooth.refreshing) || (Services.OverlayManager.phonePanelVisible && phoneRefreshProc.running))
                                font.family: Services.Theme.fontSymbols
                                font.pixelSize: 12
                                color: Services.Theme.textSecondary
                            }

                            MouseArea {
                                id: refreshBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (Services.OverlayManager.wifiPanelVisible) Services.Wifi.scan()
                                    else if (Services.OverlayManager.btPanelVisible) Services.Bluetooth.listDevices()
                                    else if (Services.OverlayManager.audioPanelVisible) Services.Audio.refreshAll()
                                    else if (Services.OverlayManager.phonePanelVisible) root.phoneRescan()
                                }
                            }
                        }

                        Rectangle {
                            width: 38; height: 20; radius: 10
                            visible: Services.OverlayManager.wifiPanelVisible || Services.OverlayManager.btPanelVisible || root.hotspotPanelOpen
                            opacity: (root.hotspotPanelOpen && Services.Wifi.hotspotBusy) ? 0.5 : 1.0
                            color: (root.hotspotPanelOpen
                                    ? Services.Wifi.hotspotActive
                                    : (Services.OverlayManager.wifiPanelVisible ? Services.Wifi.enabled : Services.Bluetooth.enabled))
                                   ? Services.Theme.accent : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                            Rectangle {
                                width: 16; height: 16; radius: 8
                                anchors.verticalCenter: parent.verticalCenter
                                x: (root.hotspotPanelOpen
                                    ? Services.Wifi.hotspotActive
                                    : (Services.OverlayManager.wifiPanelVisible ? Services.Wifi.enabled : Services.Bluetooth.enabled)) ? parent.width - width - 2 : 2
                                color: (root.hotspotPanelOpen
                                        ? Services.Wifi.hotspotActive
                                        : (Services.OverlayManager.wifiPanelVisible ? Services.Wifi.enabled : Services.Bluetooth.enabled)) ? Services.Theme.bgDeep : Services.Theme.textDisabled
                                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.hotspotPanelOpen) Services.Wifi.toggleHotspot()
                                    else if (Services.OverlayManager.wifiPanelVisible) Services.Wifi.toggle()
                                    else if (Services.OverlayManager.btPanelVisible) Services.Bluetooth.toggle()
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Services.Theme.border; opacity: 0.4 }

                    // Scrollable List Body Container
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: overlayContentCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: overlayContentCol
                            width: parent.width
                            spacing: 8

                            // ── Hotspot Section ──
                            ColumnLayout {
                                id: hotspotSectionCol
                                visible: root.hotspotPanelOpen
                                Layout.fillWidth: true
                                spacing: 10

                                property bool showPassword: false

                                // Status Card
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: hsStatusCol.implicitHeight + 16
                                    radius: Services.Theme.radiusSm
                                    color: Services.Wifi.hotspotActive
                                           ? Qt.alpha(Services.Theme.accent, 0.16)
                                           : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05))
                                    border.width: Services.Wifi.hotspotActive ? 1 : 0
                                    border.color: Qt.alpha(Services.Theme.accent, 0.4)

                                    ColumnLayout {
                                        id: hsStatusCol
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                        anchors.margins: 10
                                        spacing: 2

                                        Text {
                                            text: Services.Wifi.hotspotBusy
                                                  ? (Services.Wifi.hotspotActive ? "Stopping hotspot..." : "Starting hotspot...")
                                                  : (Services.Wifi.hotspotActive ? ("Active • " + Services.Wifi.hotspotSsid) : "Hotspot is Off")
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: Services.Wifi.hotspotActive ? Services.Theme.accent : Services.Theme.textPrimary
                                        }

                                        Text {
                                            text: (Services.Wifi.hotspotApIface === Services.Wifi.hotspotInetIface)
                                                  ? ("Auto channel (1-interface) • AP: " + (Services.Wifi.hotspotApIface || "-"))
                                                  : ("Band " + Services.Wifi.hotspotBand + " GHz (Ch " + Services.Wifi.hotspotChannel + ") • AP: " + (Services.Wifi.hotspotApIface || "-"))
                                            font.pixelSize: 10
                                            color: Services.Theme.textSecondary
                                        }
                                    }
                                }

                                Text {
                                    visible: Services.Wifi.hotspotError !== ""
                                    text: Services.Wifi.hotspotError
                                    font.pixelSize: 10
                                    color: Services.Theme.danger
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }

                                // Network Name (SSID)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text { text: "Network Name (SSID)"; font.pixelSize: 10; font.bold: true; color: Services.Theme.textSecondary }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: Services.Theme.radiusSm
                                        color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
                                        border.width: hsSsidInput.activeFocus ? 1 : 0
                                        border.color: Services.Theme.accent

                                        HoverHandler { cursorShape: Qt.IBeamCursor }

                                        TextInput {
                                            id: hsSsidInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            font.pixelSize: 11
                                            color: Services.Theme.textPrimary
                                            selectionColor: Qt.alpha(Services.Theme.accent, 0.4)
                                            selectedTextColor: Services.Theme.textPrimary
                                            selectByMouse: true
                                            clip: true
                                            text: Services.Wifi.hotspotSsid
                                            onTextEdited: Services.Wifi.hotspotSsid = text
                                        }
                                    }
                                }

                                // Password
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text { text: "Password (min 8 chars)"; font.pixelSize: 10; font.bold: true; color: Services.Theme.textSecondary }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: Services.Theme.radiusSm
                                        color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
                                        border.width: hsPwInput.activeFocus ? 1 : 0
                                        border.color: Services.Theme.accent

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 6
                                            spacing: 4

                                            Item {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true

                                                HoverHandler { cursorShape: Qt.IBeamCursor }

                                                TextInput {
                                                    id: hsPwInput
                                                    anchors.fill: parent
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    font.pixelSize: 11
                                                    color: Services.Theme.textPrimary
                                                    selectionColor: Qt.alpha(Services.Theme.accent, 0.4)
                                                    selectedTextColor: Services.Theme.textPrimary
                                                    selectByMouse: true
                                                    echoMode: hotspotSectionCol.showPassword ? TextInput.Normal : TextInput.Password
                                                    clip: true
                                                    text: Services.Wifi.hotspotPassword
                                                    onTextEdited: Services.Wifi.hotspotPassword = text
                                                }
                                            }

                                            Rectangle {
                                                width: 24
                                                height: 22
                                                radius: 5
                                                color: hsEyeMouse.containsMouse
                                                       ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08))
                                                       : "transparent"
                                                Behavior on color { ColorAnimation { duration: 140 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: hotspotSectionCol.showPassword ? "Hide" : "Show"
                                                    font.pixelSize: 9
                                                    font.bold: true
                                                    color: Services.Theme.textSecondary
                                                }

                                                MouseArea {
                                                    id: hsEyeMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: hotspotSectionCol.showPassword = !hotspotSectionCol.showPassword
                                                }
                                            }
                                        }
                                    }
                                }

                                // Frequency Band
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    readonly property bool singleIface: Services.Wifi.hotspotApIface === Services.Wifi.hotspotInetIface
                                    Text {
                                        text: parent.singleIface ? "Frequency Band (only used when Wi-Fi is not connected)" : "Frequency Band"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: Services.Theme.textSecondary
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: [
                                                { label: "5 GHz (Ch 149)", band: "5", ch: 149 },
                                                { label: "2.4 GHz (Ch 1)", band: "2.4", ch: 1 },
                                                { label: "2.4 GHz (Ch 6)", band: "2.4", ch: 6 }
                                            ]
                                            delegate: Rectangle {
                                                id: bandPill
                                                required property var modelData
                                                readonly property bool selected: Services.Wifi.hotspotBand === modelData.band && Services.Wifi.hotspotChannel === modelData.ch
                                                Layout.fillWidth: true
                                                height: 28
                                                radius: Services.Theme.radiusSm
                                                color: selected
                                                       ? Qt.alpha(Services.Theme.accent, 0.22)
                                                       : (bandMouse.containsMouse
                                                          ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.09))
                                                          : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)))
                                                border.width: selected ? 1 : 0
                                                border.color: Services.Theme.accent
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: bandPill.modelData.label
                                                    font.pixelSize: 10
                                                    font.bold: bandPill.selected
                                                    color: bandPill.selected ? Services.Theme.accent : Services.Theme.textSecondary
                                                }
                                                MouseArea {
                                                    id: bandMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        Services.Wifi.hotspotBand = bandPill.modelData.band
                                                        Services.Wifi.hotspotChannel = bandPill.modelData.ch
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Adapter Routing
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: Services.Theme.radiusSm
                                    color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Text {
                                            text: (Services.Wifi.hotspotApIface === Services.Wifi.hotspotInetIface)
                                                  ? ("Shares current Wi-Fi (" + (Services.Wifi.hotspotApIface || "-") + ") • channel follows it")
                                                  : ("AP: " + (Services.Wifi.hotspotApIface || "-") + "  ←  Internet: " + (Services.Wifi.hotspotInetIface || "-"))
                                            font.pixelSize: 10
                                            color: Services.Theme.textSecondary
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        Rectangle {
                                            visible: Services.Wifi.adapters.length > 1
                                            implicitWidth: swapTxt.implicitWidth + 14
                                            height: 22
                                            radius: 6
                                            color: swapMouse.containsMouse ? Qt.alpha(Services.Theme.accent, 0.3) : Qt.alpha(Services.Theme.accent, 0.18)
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                            Text {
                                                id: swapTxt
                                                anchors.centerIn: parent
                                                text: "Swap"
                                                font.pixelSize: 10
                                                font.bold: true
                                                color: Services.Theme.accent
                                            }
                                            MouseArea {
                                                id: swapMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const oldAp = Services.Wifi.hotspotApIface
                                                    Services.Wifi.hotspotApIface = Services.Wifi.hotspotInetIface
                                                    Services.Wifi.hotspotInetIface = oldAp
                                                }
                                            }
                                        }
                                    }
                                }

                                // Primary Apply / Start / Restart Action Button
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 34
                                    radius: Services.Theme.radiusSm
                                    opacity: Services.Wifi.hotspotBusy ? 0.6 : 1.0
                                    color: hsApplyMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.1) : Services.Theme.accent
                                    Behavior on color { ColorAnimation { duration: 140 } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: Services.Wifi.hotspotBusy
                                              ? "Please wait..."
                                              : (Services.Wifi.hotspotActive ? "Apply & Restart Hotspot" : "Start Hotspot")
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: Services.Theme.bgOnAccent
                                    }

                                    MouseArea {
                                        id: hsApplyMouse
                                        anchors.fill: parent
                                        enabled: !Services.Wifi.hotspotBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.Wifi.startHotspot()
                                    }
                                }
                            }

                            // ── Wi-Fi Section ──
                            ColumnLayout {
                                visible: Services.OverlayManager.wifiPanelVisible
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    visible: root.ethConnected
                                    Layout.fillWidth: true
                                    implicitHeight: 40
                                    radius: Services.Theme.radiusSm
                                    color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 8

                                        Text {
                                            text: root.ethGlyph
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 14
                                            color: Services.Theme.accent
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Text {
                                                text: "Ethernet (" + root.ethIface + ")"
                                                font.pixelSize: 11
                                                font.bold: true
                                                color: Services.Theme.accent
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: root.ethIp !== "" ? ("Connected • " + root.ethIp) : "Connecting..."
                                                font.pixelSize: 10
                                                color: Services.Theme.textSecondary
                                            }
                                        }
                                    }
                                }

                                Local.WifiAdapterList {}

                                Text {
                                    visible: !Services.Wifi.enabled
                                    text: "Wi-Fi is turned off"
                                    font.pixelSize: 11
                                    color: Services.Theme.textDisabled
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Text {
                                    visible: Services.Wifi.enabled && !Services.Wifi.selectedAdapterManaged
                                    text: "Selected adapter is disabled"
                                    font.pixelSize: 11
                                    color: Services.Theme.textDisabled
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Text {
                                    visible: Services.Wifi.enabled && Services.Wifi.selectedAdapterManaged && Services.Wifi.networks.length === 0 && !Services.Wifi.scanning
                                    text: "No networks found"
                                    font.pixelSize: 11
                                    color: Services.Theme.textDisabled
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Repeater {
                                    model: (Services.Wifi.enabled && Services.Wifi.selectedAdapterManaged) ? Services.Wifi.networks : []
                                    delegate: Rectangle {
                                        id: wifiPanelNetRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: wifiPanelNetCol.implicitHeight + 14
                                        radius: Services.Theme.radiusSm
                                        color: wifiPanelNetArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (wifiPanelNetRow.modelData.inUse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : "transparent")
                                        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                        readonly property bool isSaved: Services.Wifi.isSaved(wifiPanelNetRow.modelData.ssid)
                                        readonly property bool isPwOpen: root.wifiPasswordTarget === wifiPanelNetRow.modelData.ssid

                                        ColumnLayout {
                                            id: wifiPanelNetCol
                                            anchors { left: parent.left; right: parent.right; top: parent.top }
                                            anchors.margins: 8
                                            spacing: 6

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8

                                                MouseArea {
                                                    id: wifiPanelNetArea
                                                    Layout.fillWidth: true
                                                    implicitHeight: 26
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (wifiPanelNetRow.modelData.inUse) Services.Wifi.disconnectNetwork()
                                                        else if (wifiPanelNetRow.isSaved || wifiPanelNetRow.modelData.security.length === 0) Services.Wifi.connectNetwork(wifiPanelNetRow.modelData.ssid, "")
                                                        else {
                                                            root.wifiPasswordTarget = wifiPanelNetRow.isPwOpen ? "" : wifiPanelNetRow.modelData.ssid
                                                            root.wifiPasswordInput = ""
                                                        }
                                                    }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        spacing: 8

                                                        Text {
                                                            text: Services.Icons.wifiSecurityIcon(wifiPanelNetRow.modelData.security.length > 0)
                                                            font.family: Services.Theme.fontSymbols
                                                            font.pixelSize: 11
                                                            color: wifiPanelNetRow.modelData.inUse ? Services.Theme.accent : Services.Theme.textSecondary
                                                        }

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 1

                                                            Text {
                                                                text: wifiPanelNetRow.modelData.ssid
                                                                font.pixelSize: 11
                                                                font.bold: wifiPanelNetRow.modelData.inUse
                                                                color: wifiPanelNetRow.modelData.inUse ? Services.Theme.accent : Services.Theme.textPrimary
                                                                Layout.fillWidth: true
                                                                elide: Text.ElideRight
                                                            }
                                                            Text {
                                                                visible: wifiPanelNetRow.modelData.inUse || wifiPanelNetRow.isSaved
                                                                text: wifiPanelNetRow.modelData.inUse ? "Connected" : "Saved"
                                                                font.pixelSize: 9
                                                                color: Services.Theme.textDisabled
                                                            }
                                                        }

                                                        Services.WifiSignal {
                                                            width: 20
                                                            height: 20
                                                            signalStrength: wifiPanelNetRow.modelData.signal || 0
                                                            connected: true
                                                            wifiEnabled: true
                                                            activeColor: Services.Theme.bgDeep
                                                        }
                                                    }
                                                }

                                                // Forget Button
                                                Item {
                                                    visible: wifiPanelNetRow.isSaved
                                                    Layout.preferredWidth: 22; Layout.preferredHeight: 22

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 6
                                                        color: wifiForgetHover.containsMouse ? Services.Theme.danger : "transparent"
                                                    }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: Services.Icons.trash
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 10
                                                        color: wifiForgetHover.containsMouse ? Services.Theme.bgDeep : Services.Theme.textDisabled
                                                    }
                                                    MouseArea {
                                                        id: wifiForgetHover
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Services.Wifi.forgetNetwork(wifiPanelNetRow.modelData.ssid)
                                                    }
                                                }
                                            }

                                            // Password Input Box
                                            ColumnLayout {
                                                visible: wifiPanelNetRow.isPwOpen
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    height: 32
                                                    radius: 6
                                                    color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                                                    border.color: pwInput.activeFocus ? Services.Theme.accent : Services.Theme.border
                                                    border.width: 1

                                                    TextInput {
                                                        id: pwInput
                                                        anchors.fill: parent
                                                        anchors.margins: 6
                                                        text: root.wifiPasswordInput
                                                        echoMode: TextInput.Password
                                                        font.pixelSize: 11
                                                        color: Services.Theme.textPrimary
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        onTextChanged: root.wifiPasswordInput = text
                                                        Keys.onReturnPressed: {
                                                            Services.Wifi.connectNetwork(wifiPanelNetRow.modelData.ssid, root.wifiPasswordInput)
                                                            root.wifiPasswordTarget = ""
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Bluetooth Section ──
                            ColumnLayout {
                                visible: Services.OverlayManager.btPanelVisible
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    visible: !Services.Bluetooth.enabled
                                    text: "Bluetooth is turned off"
                                    font.pixelSize: 11
                                    color: Services.Theme.textDisabled
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Text {
                                    visible: Services.Bluetooth.enabled && Services.Bluetooth.devices.length === 0
                                    text: "No paired devices found"
                                    font.pixelSize: 11
                                    color: Services.Theme.textDisabled
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Repeater {
                                    model: Services.Bluetooth.enabled ? Services.Bluetooth.devices : []
                                    delegate: Rectangle {
                                        id: btRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: 44
                                        radius: Services.Theme.radiusMd
                                        color: btArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                                        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                        MouseArea {
                                            id: btArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (btRow.modelData.connected) Services.Bluetooth.disconnectDevice(btRow.modelData.mac)
                                                else Services.Bluetooth.connectDevice(btRow.modelData.mac)
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 10

                                                Text {
                                                    text: Services.Icons.btIcon(btRow.modelData.connected)
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 14
                                                    color: btRow.modelData.connected ? Services.Theme.accent : Services.Theme.textSecondary
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    Text {
                                                        text: btRow.modelData.name
                                                        color: Services.Theme.textPrimary
                                                        font.bold: btRow.modelData.connected
                                                        font.pixelSize: 11
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        text: btRow.modelData.connected ? "Connected" : "Disconnected"
                                                        color: btRow.modelData.connected ? Services.Theme.accent : Services.Theme.textDisabled
                                                        font.pixelSize: 9
                                                    }
                                                }

                                                Rectangle {
                                                    implicitWidth: btBtnText.implicitWidth + 14
                                                    implicitHeight: 22
                                                    radius: 11
                                                    color: btRow.modelData.connected ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : Services.Theme.accent

                                                    Text {
                                                        id: btBtnText
                                                        anchors.centerIn: parent
                                                        text: btRow.modelData.connected ? "Disconnect" : "Connect"
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                        color: btRow.modelData.connected ? Services.Theme.textPrimary : Services.Theme.bgDeep
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Audio Section (Output, Input, Streams & Mixer) ──
                            ColumnLayout {
                                visible: Services.OverlayManager.audioPanelVisible
                                Layout.fillWidth: true
                                spacing: 14

                                // ── 1. Master Output Section ──
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: Services.Icons.speaker
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 12
                                            color: Services.Audio.muted ? Services.Theme.danger : Services.Theme.accent
                                        }

                                        Text {
                                            text: "Output Volume"
                                            font.bold: true
                                            font.pixelSize: 12
                                            color: Services.Theme.textPrimary
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: Services.Audio.muted ? "Muted" : (Math.round(Services.Audio.volume * 100) + "%")
                                            font.family: Services.Theme.fontMono
                                            font.bold: true
                                            font.pixelSize: 11
                                            color: Services.Audio.muted ? Services.Theme.danger : Services.Theme.textSecondary
                                        }
                                    }

                                    // Master Output Slider Bar
                                    Rectangle {
                                        id: outSliderBar
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        radius: Services.Theme.radiusMd
                                        color: outSliderMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05))
                                        border.color: outSliderMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05))
                                        border.width: 1
                                        clip: true

                                        Rectangle {
                                            id: outSliderFill
                                            height: parent.height
                                            radius: parent.radius
                                            color: Services.Audio.muted ? Services.Theme.textDisabled : (outSliderMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.08) : Services.Theme.accent)
                                            width: Math.max(34, Math.min(parent.width, (Services.Audio.muted ? 0 : Services.Audio.volume) * parent.width))
                                            Behavior on width { NumberAnimation { duration: 60 } }
                                            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: Services.Icons.volumeIcon(Services.Audio.volume, Services.Audio.muted, Services.Audio.isHeadphone, Services.Audio.isTws)
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 13
                                                color: (outSliderFill.width > 28) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                                            }

                                            Text {
                                                text: Services.Audio.sinkDescription
                                                font.pixelSize: 10
                                                font.bold: true
                                                elide: Text.ElideRight
                                                color: (outSliderFill.width > 120) ? Services.Theme.bgOnAccent : Services.Theme.textSecondary
                                                Layout.fillWidth: true
                                            }

                                            // Mute Button
                                            Rectangle {
                                                width: 22; height: 22; radius: 11
                                                color: Services.Audio.muted ? Qt.rgba(Services.Theme.danger.r, Services.Theme.danger.g, Services.Theme.danger.b, 0.3) : (outMuteBtnArea.containsMouse ? Qt.rgba(0, 0, 0, 0.2) : "transparent")

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: Services.Audio.muted ? Services.Icons.volMute : Services.Icons.speaker
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 10
                                                    color: Services.Audio.muted ? Services.Theme.danger : ((outSliderFill.width > parent.x) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary)
                                                }

                                                MouseArea {
                                                    id: outMuteBtnArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Services.Audio.toggleMute()
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: outSliderMouse
                                            anchors.fill: parent
                                            anchors.rightMargin: 30
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: (mouse) => Services.Audio.setVolume(Math.max(0, Math.min(1, mouse.x / width)))
                                            onPositionChanged: (mouse) => {
                                                if (pressed) Services.Audio.setVolume(Math.max(0, Math.min(1, mouse.x / width)))
                                            }
                                            onWheel: (wheel) => {
                                                const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                                                Services.Audio.setVolume(Math.max(0, Math.min(1, Services.Audio.volume + step)))
                                            }
                                        }
                                    }

                                    // Output Sinks List
                                    Text {
                                        text: "Output Devices"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: Services.Theme.textDisabled
                                        Layout.topMargin: 4
                                    }

                                    Repeater {
                                        model: Services.Audio.sinks
                                        delegate: Rectangle {
                                            id: audioSinkRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 38
                                            radius: Services.Theme.radiusSm
                                            readonly property bool isCurrent: audioSinkRow.modelData.isCurrent
                                            color: isCurrent ? Qt.rgba(Services.Theme.accent.r, Services.Theme.accent.g, Services.Theme.accent.b, 0.22) : (audioSinkRowArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)))
                                            border.color: isCurrent ? Services.Theme.accent : "transparent"
                                            border.width: 1

                                            MouseArea {
                                                id: audioSinkRowArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.Audio.setSink(audioSinkRow.modelData.name)
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 9
                                                spacing: 8

                                                Text {
                                                    text: Services.Icons.sinkIcon(audioSinkRow.modelData.description)
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 12
                                                    color: audioSinkRow.isCurrent ? Services.Theme.accent : Services.Theme.textSecondary
                                                }

                                                Text {
                                                    text: audioSinkRow.modelData.nick || audioSinkRow.modelData.description
                                                    color: Services.Theme.textPrimary
                                                    font.bold: audioSinkRow.isCurrent
                                                    font.pixelSize: 11
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: audioSinkRow.isCurrent
                                                    text: Services.Icons.check
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 11
                                                    color: Services.Theme.accent
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── 2. Input / Microphone Section ──
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Services.Theme.border; opacity: 0.3 }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: Services.Icons.mic
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 12
                                            color: Services.Audio.sourceMuted ? Services.Theme.danger : Services.Theme.accent
                                        }

                                        Text {
                                            text: "Microphone / Input"
                                            font.bold: true
                                            font.pixelSize: 12
                                            color: Services.Theme.textPrimary
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: Services.Audio.sourceMuted ? "Muted" : (Math.round(Services.Audio.sourceVolume * 100) + "%")
                                            font.family: Services.Theme.fontMono
                                            font.bold: true
                                            font.pixelSize: 11
                                            color: Services.Audio.sourceMuted ? Services.Theme.danger : Services.Theme.textSecondary
                                        }
                                    }

                                    // Input Slider Bar
                                    Rectangle {
                                        id: inSliderBar
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        radius: Services.Theme.radiusMd
                                        color: inSliderMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05))
                                        border.color: inSliderMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05))
                                        border.width: 1
                                        clip: true

                                        Rectangle {
                                            id: inSliderFill
                                            height: parent.height
                                            radius: parent.radius
                                            color: Services.Audio.sourceMuted ? Services.Theme.textDisabled : (inSliderMouse.containsMouse ? Qt.lighter(Services.Theme.accent, 1.08) : Services.Theme.accent)
                                            width: Math.max(34, Math.min(parent.width, (Services.Audio.sourceMuted ? 0 : Services.Audio.sourceVolume) * parent.width))
                                            Behavior on width { NumberAnimation { duration: 60 } }
                                            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Text {
                                                text: Services.Audio.sourceMuted ? Services.Icons.micMute : Services.Icons.mic
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 13
                                                color: (inSliderFill.width > 28) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary
                                            }

                                            Text {
                                                text: Services.Audio.sourceDescription
                                                font.pixelSize: 10
                                                font.bold: true
                                                elide: Text.ElideRight
                                                color: (inSliderFill.width > 120) ? Services.Theme.bgOnAccent : Services.Theme.textSecondary
                                                Layout.fillWidth: true
                                            }

                                            // Mic Mute Button
                                            Rectangle {
                                                width: 22; height: 22; radius: 11
                                                color: Services.Audio.sourceMuted ? Qt.rgba(Services.Theme.danger.r, Services.Theme.danger.g, Services.Theme.danger.b, 0.3) : (inMuteBtnArea.containsMouse ? Qt.rgba(0, 0, 0, 0.2) : "transparent")

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: Services.Audio.sourceMuted ? Services.Icons.micMute : Services.Icons.mic
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 10
                                                    color: Services.Audio.sourceMuted ? Services.Theme.danger : ((inSliderFill.width > parent.x) ? Services.Theme.bgOnAccent : Services.Theme.textPrimary)
                                                }

                                                MouseArea {
                                                    id: inMuteBtnArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Services.Audio.toggleSourceMute()
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: inSliderMouse
                                            anchors.fill: parent
                                            anchors.rightMargin: 30
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: (mouse) => Services.Audio.setSourceVolume(Math.max(0, Math.min(1, mouse.x / width)))
                                            onPositionChanged: (mouse) => {
                                                if (pressed) Services.Audio.setSourceVolume(Math.max(0, Math.min(1, mouse.x / width)))
                                            }
                                            onWheel: (wheel) => {
                                                const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                                                Services.Audio.setSourceVolume(Math.max(0, Math.min(1, Services.Audio.sourceVolume + step)))
                                            }
                                        }
                                    }

                                    // Input Sources List
                                    Text {
                                        text: "Input Devices"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: Services.Theme.textDisabled
                                        Layout.topMargin: 4
                                    }

                                    Repeater {
                                        model: Services.Audio.sources
                                        delegate: Rectangle {
                                            id: audioSourceRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 38
                                            radius: Services.Theme.radiusSm
                                            readonly property bool isCurrent: audioSourceRow.modelData.isCurrent
                                            color: isCurrent ? Qt.rgba(Services.Theme.accent.r, Services.Theme.accent.g, Services.Theme.accent.b, 0.22) : (audioSourceRowArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)))
                                            border.color: isCurrent ? Services.Theme.accent : "transparent"
                                            border.width: 1

                                            MouseArea {
                                                id: audioSourceRowArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.Audio.setSource(audioSourceRow.modelData.name)
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 9
                                                spacing: 8

                                                Text {
                                                    text: Services.Icons.sourceIcon(audioSourceRow.modelData.description)
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 12
                                                    color: audioSourceRow.isCurrent ? Services.Theme.accent : Services.Theme.textSecondary
                                                }

                                                Text {
                                                    text: audioSourceRow.modelData.nick || audioSourceRow.modelData.description
                                                    color: Services.Theme.textPrimary
                                                    font.bold: audioSourceRow.isCurrent
                                                    font.pixelSize: 11
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: audioSourceRow.isCurrent
                                                    text: Services.Icons.check
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 11
                                                    color: Services.Theme.accent
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── 3. App Volumes (Streams) ──
                                ColumnLayout {
                                    visible: (Services.Audio.streams?.length ?? 0) > 0
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Services.Theme.border; opacity: 0.3 }

                                    Text {
                                        text: "Apps (" + (Services.Audio.streams?.length ?? 0) + ")"
                                        font.bold: true
                                        font.pixelSize: 12
                                        color: Services.Theme.textPrimary
                                    }

                                    Repeater {
                                        model: Services.Audio.streams
                                        delegate: Rectangle {
                                            id: streamItem
                                            required property var modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 46
                                            radius: Services.Theme.radiusSm
                                            color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
                                            border.color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
                                            border.width: 1

                                            property real streamSliderDraft: streamItem.modelData.volume
                                            property bool streamSliderDragging: false

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 8

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 4

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 6

                                                        Text {
                                                            text: streamItem.modelData.name || "Application"
                                                            color: Services.Theme.textPrimary
                                                            font.bold: true
                                                            font.pixelSize: 11
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }

                                                        Text {
                                                            text: streamItem.modelData.muted ? "Muted" : (Math.round((streamItem.streamSliderDragging ? streamItem.streamSliderDraft : streamItem.modelData.volume) * 100) + "%")
                                                            font.family: Services.Theme.fontMono
                                                            font.pixelSize: 9
                                                            color: streamItem.modelData.muted ? Services.Theme.danger : Services.Theme.textSecondary
                                                        }
                                                    }

                                                    // Slider
                                                    Rectangle {
                                                        id: appSliderBar
                                                        Layout.fillWidth: true
                                                        implicitHeight: 12
                                                        radius: 6
                                                        color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
                                                        clip: true

                                                        Rectangle {
                                                            height: parent.height
                                                            radius: parent.radius
                                                            width: Math.max(0, Math.min(parent.width, (streamItem.modelData.muted ? 0 : (streamItem.streamSliderDragging ? streamItem.streamSliderDraft : streamItem.modelData.volume)) * parent.width))
                                                            color: streamItem.modelData.muted ? Services.Theme.textDisabled : Services.Theme.accent
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            function calcVol(mx) { return Math.max(0, Math.min(1, mx / width)) }
                                                            onPressed: (mouse) => {
                                                                streamItem.streamSliderDragging = true
                                                                streamItem.streamSliderDraft = calcVol(mouse.x)
                                                                Services.Audio.setStreamVolume(streamItem.modelData.index, streamItem.streamSliderDraft, false)
                                                            }
                                                            onPositionChanged: (mouse) => {
                                                                if (pressed) {
                                                                    streamItem.streamSliderDraft = calcVol(mouse.x)
                                                                    Services.Audio.setStreamVolume(streamItem.modelData.index, streamItem.streamSliderDraft, false)
                                                                }
                                                            }
                                                            onReleased: {
                                                                streamItem.streamSliderDragging = false
                                                                Services.Audio.setStreamVolume(streamItem.modelData.index, streamItem.streamSliderDraft, true)
                                                            }
                                                            onWheel: (wheel) => {
                                                                const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                                                                const nv = Math.max(0, Math.min(1, streamItem.modelData.volume + step))
                                                                Services.Audio.setStreamVolume(streamItem.modelData.index, nv, true)
                                                            }
                                                        }
                                                    }
                                                }

                                                // Mute button
                                                Rectangle {
                                                    width: 24; height: 24; radius: 6
                                                    color: streamItem.modelData.muted ? Qt.rgba(Services.Theme.danger.r, Services.Theme.danger.g, Services.Theme.danger.b, 0.25) : (appMuteArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : "transparent")

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: streamItem.modelData.muted ? Services.Icons.volMute : Services.Icons.speaker
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 11
                                                        color: streamItem.modelData.muted ? Services.Theme.danger : Services.Theme.textSecondary
                                                    }

                                                    MouseArea {
                                                        id: appMuteArea
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Services.Audio.toggleStreamMute(streamItem.modelData.index)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── 4. Open Mixer Button ──
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    radius: Services.Theme.radiusSm
                                    color: pavuBtnArea.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04))
                                    border.color: pavuBtnArea.containsMouse ? Services.Theme.accent : "transparent"
                                    border.width: 1

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            text: Services.Icons.settings
                                            font.family: Services.Theme.fontSymbols
                                            font.pixelSize: 11
                                            color: Services.Theme.accent
                                        }

                                        Text {
                                            text: "Open System Audio Mixer"
                                            font.pixelSize: 11
                                            color: Services.Theme.textPrimary
                                        }
                                    }

                                    MouseArea {
                                        id: pavuBtnArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            pavuProc.running = true
                                            root.close()
                                        }
                                    }
                                }
                            }

                            // ── Shell Update Section ──
                            ColumnLayout {
                                visible: Services.OverlayManager.updatePanelVisible
                                Layout.fillWidth: true
                                spacing: 12

                                // Release Channel Selector
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: "Release Channel"
                                        font.pixelSize: 10
                                        font.bold: true
                                        color: Services.Theme.textDisabled
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        // Stable Pill (main)
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 32
                                            radius: Services.Theme.radiusSm
                                            color: Services.ShellUpdate.currentBranch === "main"
                                                   ? Services.Theme.accent
                                                   : (stableBtnMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)))
                                            border.color: Services.ShellUpdate.currentBranch === "main" ? Services.Theme.accent : Services.Theme.border
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                            RowLayout {
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Text {
                                                    text: Services.Icons.check
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 10
                                                    color: Services.ShellUpdate.currentBranch === "main" ? Services.Theme.bgDeep : Services.Theme.accent
                                                    visible: Services.ShellUpdate.currentBranch === "main"
                                                }

                                                Text {
                                                    text: "Stable (main)"
                                                    font.bold: Services.ShellUpdate.currentBranch === "main"
                                                    font.pixelSize: 11
                                                    color: Services.ShellUpdate.currentBranch === "main" ? Services.Theme.bgDeep : Services.Theme.textPrimary
                                                }
                                            }

                                            MouseArea {
                                                id: stableBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.ShellUpdate.switchBranch("main")
                                            }
                                        }

                                        // Unstable Pill (master)
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 32
                                            radius: Services.Theme.radiusSm
                                            color: Services.ShellUpdate.currentBranch === "master"
                                                   ? Services.Theme.accent
                                                   : (unstableBtnMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)))
                                            border.color: Services.ShellUpdate.currentBranch === "master" ? Services.Theme.accent : Services.Theme.border
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                            RowLayout {
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Text {
                                                    text: Services.Icons.check
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 10
                                                    color: Services.ShellUpdate.currentBranch === "master" ? Services.Theme.bgDeep : Services.Theme.accent
                                                    visible: Services.ShellUpdate.currentBranch === "master"
                                                }

                                                Text {
                                                    text: "Unstable (master)"
                                                    font.bold: Services.ShellUpdate.currentBranch === "master"
                                                    font.pixelSize: 11
                                                    color: Services.ShellUpdate.currentBranch === "master" ? Services.Theme.bgDeep : Services.Theme.textPrimary
                                                }
                                            }

                                            MouseArea {
                                                id: unstableBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Services.ShellUpdate.switchBranch("master")
                                            }
                                        }
                                    }
                                }

                                // Status Card Box
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: statusCol.implicitHeight + 20
                                    radius: Services.Theme.radiusSm
                                    color: (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06))
                                    border.color: Services.Theme.border
                                    border.width: 1

                                    ColumnLayout {
                                        id: statusCol
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.margins: 10
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                text: Services.Icons.refreshOrSpinIcon(Services.ShellUpdate.isChecking || Services.ShellUpdate.isPulling || Services.ShellUpdate.isSwitching)
                                                font.family: Services.Theme.fontSymbols
                                                font.pixelSize: 12
                                                color: Services.Theme.accent
                                            }

                                            Text {
                                                text: Services.ShellUpdate.isSwitching
                                                      ? "Switching release channel..."
                                                      : (Services.ShellUpdate.isPulling
                                                         ? "Downloading and applying updates..."
                                                         : (Services.ShellUpdate.isChecking
                                                            ? "Checking for updates..."
                                                            : (Services.ShellUpdate.hasUpdate
                                                               ? "Update available (" + Services.ShellUpdate.behindCount + " new commit" + (Services.ShellUpdate.behindCount > 1 ? "s" : "") + ")"
                                                               : "Your Quickshell build is up to date.")))
                                                font.bold: true
                                                font.pixelSize: 11
                                                color: Services.Theme.textPrimary
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Text {
                                            text: "Current branch: " + Services.ShellUpdate.currentBranch + " (" + Services.ShellUpdate.channelName + " channel)"
                                                  + (Services.ShellUpdate.lastCheckTime ? " • Last checked " + Services.ShellUpdate.lastCheckTime : "")
                                            font.pixelSize: 10
                                            color: Services.Theme.textSecondary
                                        }

                                        // Commit log preview if updates available
                                        Rectangle {
                                            visible: Services.ShellUpdate.hasUpdate && Services.ShellUpdate.commitLogs !== ""
                                            Layout.fillWidth: true
                                            implicitHeight: commitLogText.implicitHeight + 12
                                            radius: 4
                                            color: Services.Theme.bgDeep
                                            border.color: Services.Theme.border
                                            border.width: 1

                                            Text {
                                                id: commitLogText
                                                anchors.top: parent.top
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.margins: 6
                                                text: Services.ShellUpdate.commitLogs
                                                font.family: "Monospace"
                                                font.pixelSize: 9
                                                color: Services.Theme.textSecondary
                                                wrapMode: Text.WrapAnywhere
                                            }
                                        }

                                        // Last error / pull message if present
                                        Text {
                                            visible: Services.ShellUpdate.lastError !== ""
                                            text: Services.ShellUpdate.lastError
                                            font.pixelSize: 10
                                            color: Services.Theme.danger
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            visible: Services.ShellUpdate.pullMessage !== "" && Services.ShellUpdate.lastError === ""
                                            text: Services.ShellUpdate.pullMessage
                                            font.pixelSize: 10
                                            color: Services.Theme.accent
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                }

                                // Action Buttons Row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    // Check Updates Button
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 32
                                        radius: Services.Theme.radiusSm
                                        color: checkBtnMouse.containsMouse ? (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)) : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10))
                                        border.color: Services.Theme.border
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: Services.ShellUpdate.isChecking ? "Checking..." : "Check for Updates"
                                            font.bold: true
                                            font.pixelSize: 11
                                            color: Services.Theme.textPrimary
                                        }

                                        MouseArea {
                                            id: checkBtnMouse
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Services.ShellUpdate.checkUpdates()
                                        }
                                    }

                                    // Update Now Button (visible if hasUpdate)
                                    Rectangle {
                                        visible: Services.ShellUpdate.hasUpdate
                                        Layout.fillWidth: true
                                        implicitHeight: 32
                                        radius: Services.Theme.radiusSm
                                        color: updateBtnClickMouse.containsMouse ? Services.Theme.accent : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10))
                                        border.color: Services.Theme.accent
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: Services.ShellUpdate.isPulling ? "Updating..." : "Update Now"
                                            font.bold: true
                                            font.pixelSize: 11
                                            color: updateBtnClickMouse.containsMouse ? Services.Theme.bgDeep : Services.Theme.accent
                                        }

                                        MouseArea {
                                            id: updateBtnClickMouse
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Services.ShellUpdate.applyUpdate()
                                        }
                                    }
                                }
                            }

                            // ── Phone Hub Section ──
                            ColumnLayout {
                                visible: Services.OverlayManager.phonePanelVisible
                                Layout.fillWidth: true
                                spacing: 8

                                // ── Empty / Loading / Error State ──
                                Item {
                                    visible: root.phoneDevices.length === 0
                                    Layout.fillWidth: true
                                    implicitHeight: emptyPhoneCol.implicitHeight + 48

                                    ColumnLayout {
                                        id: emptyPhoneCol
                                        anchors.centerIn: parent
                                        width: parent.width - 32
                                        spacing: 14

                                        // Icon with outer ring halo
                                        Item {
                                            Layout.alignment: Qt.AlignHCenter
                                            width: 80; height: 80

                                            // Outermost subtle glow ring
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 80; height: 80; radius: 40
                                                color: "transparent"
                                                border.color: root.phoneError
                                                              ? Qt.alpha(Services.Theme.danger, 0.25)
                                                              : Qt.alpha(Services.Theme.accent, 0.25)
                                                border.width: 1

                                                SequentialAnimation on opacity {
                                                    running: !root.phoneLoaded && !root.phoneError
                                                    loops: Animation.Infinite
                                                    NumberAnimation { to: 0.1; duration: 1000; easing.type: Easing.InOutSine }
                                                    NumberAnimation { to: 1.0; duration: 1000; easing.type: Easing.InOutSine }
                                                }
                                            }

                                            // Middle ring — the main visible halo
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 64; height: 64; radius: 32
                                                color: root.phoneError
                                                       ? Qt.alpha(Services.Theme.danger, 0.07)
                                                       : Qt.alpha(Services.Theme.accent, 0.07)
                                                border.color: root.phoneError
                                                              ? Qt.alpha(Services.Theme.danger, 0.6)
                                                              : Qt.alpha(Services.Theme.accent, 0.6)
                                                border.width: 2

                                                SequentialAnimation on opacity {
                                                    running: !root.phoneLoaded && !root.phoneError
                                                    loops: Animation.Infinite
                                                    NumberAnimation { to: 0.3; duration: 1000; easing.type: Easing.InOutSine }
                                                    NumberAnimation { to: 1.0; duration: 1000; easing.type: Easing.InOutSine }
                                                }
                                            }

                                            // Inner icon box (rounded square)
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 44; height: 44; radius: 13
                                                color: root.phoneError
                                                       ? Qt.alpha(Services.Theme.danger, 0.13)
                                                       : Qt.alpha(Services.Theme.accent, 0.13)
                                                border.color: root.phoneError
                                                              ? Qt.alpha(Services.Theme.danger, 0.4)
                                                              : Qt.alpha(Services.Theme.accent, 0.4)
                                                border.width: 1

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: root.phoneError ? "\uf071" : "\udb80\udd1c"
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 20
                                                    color: root.phoneError
                                                           ? Services.Theme.danger
                                                           : (root.phoneLoaded ? Services.Theme.textSecondary : Services.Theme.accent)
                                                    Behavior on color { ColorAnimation { duration: 300 } }
                                                }
                                            }
                                        }

                                        // Status text
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 5

                                            Text {
                                                Layout.fillWidth: true
                                                horizontalAlignment: Text.AlignHCenter
                                                font.pixelSize: 13
                                                font.bold: true
                                                color: root.phoneError ? Services.Theme.danger : Services.Theme.textPrimary
                                                text: root.phoneError ? "KDE Connect unavailable"
                                                      : (root.phoneLoaded ? "No devices connected" : "Scanning for devices...")
                                                Behavior on color { ColorAnimation { duration: 250 } }
                                            }

                                            Text {
                                                visible: root.phoneLoaded || root.phoneError
                                                Layout.fillWidth: true
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.WordWrap
                                                font.pixelSize: 10
                                                lineHeight: 1.4
                                                color: Services.Theme.textDisabled
                                                text: root.phoneError
                                                      ? "Could not run kdeconnect-cli.\nMake sure KDE Connect is installed and running."
                                                      : "Open KDE Connect on your phone\nand ensure both devices share the same network."
                                            }
                                        }

                                        // Scan pill button — flat, no border when idle
                                        Rectangle {
                                            visible: root.phoneLoaded && !root.phoneError
                                            Layout.alignment: Qt.AlignHCenter
                                            implicitWidth: scanPhoneRow.implicitWidth + 28
                                            implicitHeight: 30
                                            radius: 15
                                            color: scanPhoneMouse.containsMouse
                                                   ? Services.Theme.accent
                                                   : Qt.alpha(Services.Theme.accent, 0.14)
                                            scale: scanPhoneMouse.pressed ? 0.95 : 1.0
                                            Behavior on color { ColorAnimation { duration: 160 } }
                                            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                            RowLayout {
                                                id: scanPhoneRow
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Text {
                                                    text: "\uf021"
                                                    font.family: Services.Theme.fontSymbols
                                                    font.pixelSize: 10
                                                    color: scanPhoneMouse.containsMouse ? Services.Theme.bgOnAccent : Services.Theme.accent
                                                    Behavior on color { ColorAnimation { duration: 160 } }
                                                }
                                                Text {
                                                    text: "Scan devices"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                    color: scanPhoneMouse.containsMouse ? Services.Theme.bgOnAccent : Services.Theme.accent
                                                    Behavior on color { ColorAnimation { duration: 160 } }
                                                }
                                            }

                                            MouseArea {
                                                id: scanPhoneMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.phoneRescan()
                                            }
                                        }
                                    }
                                }

                                // ── Device Rows ──
                                Repeater {
                                    model: root.phoneDevices
                                    delegate: Item {
                                        id: phoneRow
                                        required property var modelData
                                        readonly property var bat: root.phoneBattery[phoneRow.modelData.id]
                                        readonly property var net: root.phoneNet[phoneRow.modelData.id]
                                        readonly property var pst: root.phonePlugins[phoneRow.modelData.id] || ({})
                                        property bool smsMode: false
                                        property bool confirmUnpair: false
                                        Layout.fillWidth: true
                                        implicitHeight: phoneContent.implicitHeight

                                        function sendDraft() {
                                            const t = phoneTextInput.text.trim()
                                            if (t === "") return
                                            const id = phoneRow.modelData.id
                                            if (phoneRow.smsMode) {
                                                const num = phoneNumberInput.text.trim()
                                                if (!/^\+?[0-9 ()\-]{3,20}$/.test(num)) {
                                                    root.setPhoneStatus("Enter a valid phone number")
                                                    return
                                                }
                                                root.phoneAction(id, "--send-sms", "SMS sent", [t, "--destination", num])
                                            } else if (/^https?:\/\/\S+$/i.test(t)) {
                                                root.phoneAction(id, "--share", "Link sent to phone", t)
                                            } else {
                                                root.phoneAction(id, "--share-text", "Sent to phone", t)
                                            }
                                            phoneTextInput.text = ""
                                        }

                                        Timer {
                                            id: unpairTimer
                                            interval: 3000
                                            repeat: false
                                            onTriggered: phoneRow.confirmUnpair = false
                                        }

                                        ColumnLayout {
                                            id: phoneContent
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            spacing: 10

                                            // ── Device Header: dot + name + subtitle + battery inline ──
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8

                                                // Status dot
                                                Rectangle {
                                                    width: 7; height: 7; radius: 3.5
                                                    color: phoneRow.modelData.usable
                                                           ? Services.Theme.success
                                                           : (phoneRow.modelData.reachable
                                                              ? Services.Theme.warning
                                                              : Qt.alpha(Services.Theme.textDisabled, 0.5))
                                                    Behavior on color { ColorAnimation { duration: 300 } }
                                                }

                                                // Name + subtitle
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        text: phoneRow.modelData.name
                                                        font.pixelSize: 14
                                                        font.bold: true
                                                        color: Services.Theme.textPrimary
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                    }

                                                    // Single subtitle line: status · IP · network
                                                    Text {
                                                        Layout.fillWidth: true
                                                        font.pixelSize: 10
                                                        font.family: Services.Theme.fontMono
                                                        color: Services.Theme.textSecondary
                                                        elide: Text.ElideRight
                                                        text: {
                                                            const parts = []
                                                            if (phoneRow.modelData.usable) parts.push("Connected")
                                                            else if (phoneRow.modelData.reachable) parts.push("Not paired")
                                                            else parts.push("Offline")
                                                            if (phoneRow.modelData.usable && phoneRow.modelData.ip !== "")
                                                                parts.push(phoneRow.modelData.ip)
                                                            if (phoneRow.net && phoneRow.net.type !== "")
                                                                parts.push(phoneRow.net.type)
                                                            return parts.join("  ·  ")
                                                        }
                                                    }
                                                }

                                                // Battery inline — icon + % (no pill border)
                                                RowLayout {
                                                    visible: phoneRow.bat !== undefined
                                                    spacing: 3

                                                    Text {
                                                        text: phoneRow.bat ? Services.Icons.powerIcon(phoneRow.bat.charging, phoneRow.bat.charge) : ""
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 11
                                                        color: phoneRow.bat && phoneRow.bat.charging
                                                               ? Services.Theme.success
                                                               : (phoneRow.bat && phoneRow.bat.charge <= 20
                                                                  ? Services.Theme.danger
                                                                  : Services.Theme.textSecondary)
                                                        Behavior on color { ColorAnimation { duration: 250 } }
                                                    }
                                                    Text {
                                                        text: phoneRow.bat ? phoneRow.bat.charge + "%" : ""
                                                        font.family: Services.Theme.fontMono
                                                        font.pixelSize: 11
                                                        font.bold: true
                                                        color: phoneRow.bat && phoneRow.bat.charging
                                                               ? Services.Theme.success
                                                               : (phoneRow.bat && phoneRow.bat.charge <= 20
                                                                  ? Services.Theme.danger
                                                                  : Services.Theme.textSecondary)
                                                        Behavior on color { ColorAnimation { duration: 250 } }
                                                    }
                                                }
                                            }

                                            // ── Battery Progress Bar — ultra thin 2px ──
                                            Rectangle {
                                                visible: phoneRow.bat !== undefined && phoneRow.modelData.usable
                                                Layout.fillWidth: true
                                                implicitHeight: 2
                                                radius: 1
                                                color: Qt.alpha(Services.Theme.textDisabled, 0.12)

                                                Rectangle {
                                                    height: parent.height
                                                    radius: 1
                                                    width: parent.width * (phoneRow.bat ? Math.min(100, phoneRow.bat.charge) / 100 : 0)
                                                    color: {
                                                        if (!phoneRow.bat) return Services.Theme.textDisabled
                                                        if (phoneRow.bat.charging) return Services.Theme.success
                                                        if (phoneRow.bat.charge <= 20) return Services.Theme.danger
                                                        if (phoneRow.bat.charge <= 40) return Services.Theme.warning
                                                        return Services.Theme.success
                                                    }
                                                    Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                                                    Behavior on color { ColorAnimation { duration: 300 } }
                                                }
                                            }

                                            // ── Quick Actions — borderless tonal tiles ──
                                            GridLayout {
                                                visible: phoneRow.modelData.usable
                                                Layout.fillWidth: true
                                                columns: 3
                                                rowSpacing: 5
                                                columnSpacing: 5

                                                Repeater {
                                                    model: [
                                                        { label: "Ping",      icon: "\uf0a1", kind: "flag",   flag: "--ping",           done: "Ping sent" },
                                                        { label: "Ring",      icon: "\uf10b", kind: "flag",   flag: "--ring",           done: "Ringing phone" },
                                                        { label: "File",      icon: "\uf093", kind: "share",  flag: "",                 done: "" },
                                                        { label: "Clipboard", icon: "\uf0ea", kind: "flag",   flag: "--send-clipboard", done: "Clipboard sent" },
                                                        { label: "Browse",    icon: "\uf07c", kind: "browse", flag: "",                 done: "" },
                                                        { label: "Photo",     icon: "\uf030", kind: "photo",  flag: "",                 done: "" }
                                                    ]
                                                    delegate: Rectangle {
                                                        id: phoneActBtn
                                                        required property var modelData
                                                        Layout.fillWidth: true
                                                        Layout.preferredWidth: 1
                                                        implicitHeight: 54
                                                        radius: 12
                                                        // No border — purely tonal
                                                        color: phoneActMouse.containsMouse
                                                               ? Qt.alpha(Services.Theme.accent, 0.15)
                                                               : (Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.04))
                                                        scale: phoneActMouse.pressed ? 0.93 : 1.0
                                                        Behavior on color { ColorAnimation { duration: 150 } }
                                                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                                        ColumnLayout {
                                                            anchors.centerIn: parent
                                                            spacing: 5

                                                            Text {
                                                                Layout.alignment: Qt.AlignHCenter
                                                                text: phoneActBtn.modelData.icon
                                                                font.family: Services.Theme.fontSymbols
                                                                font.pixelSize: 15
                                                                color: phoneActMouse.containsMouse
                                                                       ? Services.Theme.accent
                                                                       : Services.Theme.textSecondary
                                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                            }
                                                            Text {
                                                                Layout.alignment: Qt.AlignHCenter
                                                                text: phoneActBtn.modelData.label
                                                                font.pixelSize: 10
                                                                color: phoneActMouse.containsMouse
                                                                       ? Services.Theme.textPrimary
                                                                       : Services.Theme.textSecondary
                                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: phoneActMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                const id = phoneRow.modelData.id
                                                                const k = phoneActBtn.modelData.kind
                                                                if (k === "share") root.phoneShareFile(id)
                                                                else if (k === "browse") root.phoneBrowseFiles(id)
                                                                else if (k === "photo") root.phoneTakePhoto(id)
                                                                else root.phoneAction(id, phoneActBtn.modelData.flag, phoneActBtn.modelData.done)
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Pair Button ──
                                            Rectangle {
                                                visible: phoneRow.modelData.reachable && !phoneRow.modelData.paired
                                                Layout.fillWidth: true
                                                implicitHeight: 34
                                                radius: 10
                                                color: pairMouse.containsMouse
                                                       ? Services.Theme.accent
                                                       : Qt.alpha(Services.Theme.accent, 0.12)
                                                scale: pairMouse.pressed ? 0.97 : 1.0
                                                Behavior on color { ColorAnimation { duration: 160 } }
                                                Behavior on scale { NumberAnimation { duration: 90 } }

                                                RowLayout {
                                                    anchors.centerIn: parent
                                                    spacing: 6

                                                    Text {
                                                        text: "\uf0c1"
                                                        font.family: Services.Theme.fontSymbols
                                                        font.pixelSize: 11
                                                        color: pairMouse.containsMouse ? Services.Theme.bgOnAccent : Services.Theme.accent
                                                        Behavior on color { ColorAnimation { duration: 160 } }
                                                    }
                                                    Text {
                                                        text: "Pair this device"
                                                        font.pixelSize: 11
                                                        font.bold: true
                                                        color: pairMouse.containsMouse ? Services.Theme.bgOnAccent : Services.Theme.accent
                                                        Behavior on color { ColorAnimation { duration: 160 } }
                                                    }
                                                }

                                                MouseArea {
                                                    id: pairMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.phoneAction(phoneRow.modelData.id, "--pair", "Pairing requested")
                                                }
                                            }

                                            // ── Quick Send / SMS Composer ──
                                            ColumnLayout {
                                                visible: phoneRow.modelData.usable
                                                Layout.fillWidth: true
                                                spacing: 5

                                                // SMS phone number field
                                                Rectangle {
                                                    visible: phoneRow.smsMode
                                                    Layout.fillWidth: true
                                                    implicitHeight: 32
                                                    radius: 9
                                                    color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
                                                    // Accent glow on focus, transparent when idle
                                                    border.color: phoneNumberInput.activeFocus
                                                                  ? Qt.alpha(Services.Theme.accent, 0.5)
                                                                  : "transparent"
                                                    border.width: 1
                                                    Behavior on border.color { ColorAnimation { duration: 180 } }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 6

                                                        Text {
                                                            text: "\uf095"
                                                            font.family: Services.Theme.fontSymbols
                                                            font.pixelSize: 11
                                                            color: Services.Theme.textDisabled
                                                        }

                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true

                                                            TextInput {
                                                                id: phoneNumberInput
                                                                anchors.fill: parent
                                                                verticalAlignment: TextInput.AlignVCenter
                                                                clip: true
                                                                selectByMouse: true
                                                                inputMethodHints: Qt.ImhDialableCharactersOnly
                                                                font.pixelSize: 11
                                                                color: Services.Theme.textPrimary
                                                                Keys.onReturnPressed: phoneTextInput.forceActiveFocus()
                                                                Keys.onEnterPressed: phoneTextInput.forceActiveFocus()
                                                            }
                                                            Text {
                                                                visible: phoneNumberInput.text === ""
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: "Phone number (+62 812...)"
                                                                font.pixelSize: 11
                                                                color: Services.Theme.textDisabled
                                                            }
                                                        }
                                                    }
                                                }

                                                // Message / link input row
                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    implicitHeight: 34
                                                    radius: 9
                                                    color: Services.Theme.isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
                                                    // Accent glow on focus
                                                    border.color: phoneTextInput.activeFocus
                                                                  ? Qt.alpha(Services.Theme.accent, 0.5)
                                                                  : "transparent"
                                                    border.width: 1
                                                    Behavior on border.color { ColorAnimation { duration: 180 } }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 6
                                                        anchors.rightMargin: 5
                                                        spacing: 5

                                                        // SMS chip — no border, tonal only
                                                        Rectangle {
                                                            implicitWidth: smsChipRow.implicitWidth + 12
                                                            implicitHeight: 22
                                                            radius: 7
                                                            color: phoneRow.smsMode
                                                                   ? Qt.alpha(Services.Theme.accent, 0.22)
                                                                   : (smsModeMouse.containsMouse
                                                                      ? Qt.alpha(Services.Theme.textPrimary, 0.07)
                                                                      : "transparent")
                                                            Behavior on color { ColorAnimation { duration: 150 } }

                                                            RowLayout {
                                                                id: smsChipRow
                                                                anchors.centerIn: parent
                                                                spacing: 4

                                                                Text {
                                                                    text: "\uf27a"
                                                                    font.family: Services.Theme.fontSymbols
                                                                    font.pixelSize: 10
                                                                    color: phoneRow.smsMode ? Services.Theme.accent : Services.Theme.textSecondary
                                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                                }
                                                                Text {
                                                                    id: smsChipLabel
                                                                    text: "SMS"
                                                                    font.pixelSize: 10
                                                                    font.bold: phoneRow.smsMode
                                                                    color: phoneRow.smsMode ? Services.Theme.accent : Services.Theme.textSecondary
                                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                                }
                                                            }

                                                            MouseArea {
                                                                id: smsModeMouse
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: phoneRow.smsMode = !phoneRow.smsMode
                                                            }
                                                        }

                                                        // Text input
                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.fillHeight: true

                                                            TextInput {
                                                                id: phoneTextInput
                                                                anchors.fill: parent
                                                                verticalAlignment: TextInput.AlignVCenter
                                                                clip: true
                                                                selectByMouse: true
                                                                font.pixelSize: 11
                                                                color: Services.Theme.textPrimary
                                                                Keys.onReturnPressed: phoneRow.sendDraft()
                                                                Keys.onEnterPressed: phoneRow.sendDraft()
                                                            }
                                                            Text {
                                                                visible: phoneTextInput.text === ""
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: phoneRow.smsMode ? "Type an SMS..." : "Send text or URL..."
                                                                font.pixelSize: 11
                                                                color: Services.Theme.textDisabled
                                                            }
                                                        }

                                                        // Send icon-only button
                                                        Rectangle {
                                                            readonly property bool hasDraft: phoneTextInput.text.trim() !== ""
                                                            width: 24; height: 24; radius: 7
                                                            color: sendMouse.containsMouse
                                                                   ? Services.Theme.accent
                                                                   : (hasDraft ? Qt.alpha(Services.Theme.accent, 0.2) : "transparent")
                                                            scale: sendMouse.pressed ? 0.90 : 1.0
                                                            Behavior on color { ColorAnimation { duration: 150 } }
                                                            Behavior on scale { NumberAnimation { duration: 90 } }

                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: "\uf1d8"
                                                                font.family: Services.Theme.fontSymbols
                                                                font.pixelSize: 10
                                                                color: sendMouse.containsMouse
                                                                       ? Services.Theme.bgOnAccent
                                                                       : (parent.hasDraft ? Services.Theme.accent : Services.Theme.textDisabled)
                                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                            }

                                                            MouseArea {
                                                                id: sendMouse
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: phoneRow.sendDraft()
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Sync Toggles — full-width rows, hover-only fill ──
                                            ColumnLayout {
                                                visible: phoneRow.modelData.usable && (phoneRow.pst["clipboard"] !== undefined || phoneRow.pst["sftp"] !== undefined)
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Repeater {
                                                    model: [
                                                        { key: "clipboard", label: "Clipboard sync", icon: "\uf0ea" },
                                                        { key: "sftp",      label: "File access",    icon: "\uf07c" }
                                                    ]
                                                    delegate: Rectangle {
                                                        id: plugChip
                                                        required property var modelData
                                                        readonly property var st: phoneRow.pst[plugChip.modelData.key]
                                                        visible: plugChip.st !== undefined
                                                        Layout.fillWidth: true
                                                        implicitHeight: 34
                                                        radius: 10
                                                        // Transparent by default, tonal on hover/active
                                                        color: plugChip.st
                                                               ? Qt.alpha(Services.Theme.accent, plugMouse.containsMouse ? 0.18 : 0.10)
                                                               : (plugMouse.containsMouse ? Qt.alpha(Services.Theme.textPrimary, 0.06) : "transparent")
                                                        Behavior on color { ColorAnimation { duration: 150 } }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 10
                                                            anchors.rightMargin: 10
                                                            spacing: 8

                                                            Text {
                                                                text: plugChip.modelData.icon
                                                                font.family: Services.Theme.fontSymbols
                                                                font.pixelSize: 12
                                                                color: plugChip.st ? Services.Theme.accent : Services.Theme.textDisabled
                                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                            }

                                                            Text {
                                                                text: plugChip.modelData.label
                                                                font.pixelSize: 11
                                                                color: plugChip.st ? Services.Theme.textPrimary : Services.Theme.textSecondary
                                                                Layout.fillWidth: true
                                                                elide: Text.ElideRight
                                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                            }

                                                            // Larger 30×16 pill switch
                                                            Rectangle {
                                                                width: 30; height: 16; radius: 8
                                                                color: plugChip.st ? Services.Theme.accent : Qt.alpha(Services.Theme.textDisabled, 0.28)
                                                                Behavior on color { ColorAnimation { duration: 150 } }

                                                                Rectangle {
                                                                    width: 12; height: 12; radius: 6
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    x: plugChip.st ? parent.width - width - 2 : 2
                                                                    color: "white"
                                                                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                                                }
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: plugMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.phoneTogglePlugin(phoneRow.modelData.id, plugChip.modelData.key, !plugChip.st)
                                                        }
                                                    }
                                                }
                                            }

                                            // ── Footer: status dot + unpair ghost button ──
                                            RowLayout {
                                                visible: phoneRow.modelData.paired || root.phoneStatus !== ""
                                                Layout.fillWidth: true
                                                spacing: 6

                                                // Inline status indicator (only when status text present)
                                                Rectangle {
                                                    visible: root.phoneStatus !== ""
                                                    width: 6; height: 6; radius: 3
                                                    color: Services.Theme.accent
                                                }
                                                Text {
                                                    visible: root.phoneStatus !== ""
                                                    text: root.phoneStatus
                                                    font.pixelSize: 10
                                                    color: Services.Theme.textSecondary
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }

                                                Item {
                                                    Layout.fillWidth: true
                                                    visible: root.phoneStatus === ""
                                                }

                                                // Ghost unpair button
                                                Rectangle {
                                                    visible: phoneRow.modelData.paired
                                                    implicitWidth: unpairRowContent.implicitWidth + 14
                                                    implicitHeight: 22
                                                    radius: 11
                                                    color: phoneRow.confirmUnpair
                                                           ? Qt.alpha(Services.Theme.danger, 0.16)
                                                           : (unpairMouse.containsMouse ? Qt.alpha(Services.Theme.danger, 0.08) : "transparent")
                                                    Behavior on color { ColorAnimation { duration: 160 } }

                                                    RowLayout {
                                                        id: unpairRowContent
                                                        anchors.centerIn: parent
                                                        spacing: 5

                                                        Text {
                                                            text: "\uf127"
                                                            font.family: Services.Theme.fontSymbols
                                                            font.pixelSize: 10
                                                            color: phoneRow.confirmUnpair || unpairMouse.containsMouse
                                                                   ? Services.Theme.danger
                                                                   : Services.Theme.textDisabled
                                                            Behavior on color { ColorAnimation { duration: 160 } }
                                                        }
                                                        Text {
                                                            text: phoneRow.confirmUnpair ? "Confirm unpair" : "Unpair"
                                                            font.pixelSize: 10
                                                            font.bold: phoneRow.confirmUnpair
                                                            color: phoneRow.confirmUnpair || unpairMouse.containsMouse
                                                                   ? Services.Theme.danger
                                                                   : Services.Theme.textDisabled
                                                            Behavior on color { ColorAnimation { duration: 160 } }
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: unpairMouse
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (phoneRow.confirmUnpair) {
                                                                phoneRow.confirmUnpair = false
                                                                root.phoneAction(phoneRow.modelData.id, "--unpair", "Unpaired")
                                                            } else {
                                                                phoneRow.confirmUnpair = true
                                                                unpairTimer.restart()
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ── Status Toast (shown when no devices) ──
                                Rectangle {
                                    visible: root.phoneStatus !== "" && root.phoneDevices.length === 0
                                    Layout.fillWidth: true
                                    implicitHeight: statusToastRow.implicitHeight + 12
                                    radius: 10
                                    color: Qt.alpha(Services.Theme.accent, 0.10)

                                    RowLayout {
                                        id: statusToastRow
                                        anchors.centerIn: parent
                                        width: parent.width - 24
                                        spacing: 7

                                        Rectangle {
                                            width: 6; height: 6; radius: 3
                                            color: Services.Theme.accent
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: root.phoneStatus
                                            font.pixelSize: 11
                                            color: Services.Theme.textPrimary
                                            wrapMode: Text.WordWrap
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
}
