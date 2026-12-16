pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import "." as Services

Singleton {
    id: root

    property bool enabled: false
    property bool connected: false
    property string ssid: ""
    property int signalStrength: 0

    property var networks: []
    property var savedNetworks: []
    property var adapters: []
    property string selectedAdapter: ""
    readonly property bool selectedAdapterManaged: {
        if (selectedAdapter.length === 0) return true
        for (let i = 0; i < adapters.length; i++) {
            if (adapters[i].ifname === selectedAdapter) return adapters[i].managed
        }
        return true
    }
    property bool scanning: false
    property string lastError: ""
    property string connectingSsid: ""
    property string statusMessage: ""
    signal passwordRequired(string ssid)

    // ── Wi-Fi Hotspot (create_ap via hotspot-helper.sh) ──
    readonly property string hotspotHelper: (Quickshell.env("HOME") || ("/home/" + (Quickshell.env("USER") || "user"))) + "/.config/quickshell/scripts/hotspot-helper.sh"
    property bool hotspotActive: false
    property bool hotspotBusy: false
    property string hotspotSsid: "HotspotKamar"
    property string hotspotPassword: "12345678"
    property string hotspotBand: "5"
    property int hotspotChannel: 149
    property string hotspotApIface: ""
    property string hotspotInetIface: ""
    property string hotspotError: ""

    function refresh() {
        if (!radioProc.running) radioProc.running = true
        refreshAdapters()
        refreshHotspot()
    }

    function refreshHotspot() {
        if (!hotspotStatusProc.running) hotspotStatusProc.running = true
    }

    function autoPickHotspotIfaces() {
        const list = root.adapters || []
        if (list.length === 0) return

        const hasIface = (name) => {
            if (!name) return false
            for (let i = 0; i < list.length; i++) {
                if (list[i].ifname === name) return true
            }
            if (Services.NetworkState && Services.NetworkState.connected && Services.NetworkState.interfaceName === name) return true
            return false
        }

        if (!hasIface(root.hotspotApIface)) {
            let ap = ""
            for (let i = 0; i < list.length; i++) {
                if (!list[i].isUsb) { ap = list[i].ifname; break }
            }
            if (ap === "" && list.length > 0) ap = list[0].ifname
            root.hotspotApIface = ap
        }

        if (!hasIface(root.hotspotInetIface) || (list.length > 1 && root.hotspotInetIface === root.hotspotApIface)) {
            let inet = ""
            for (let i = 0; i < list.length; i++) {
                if (list[i].ifname !== root.hotspotApIface && list[i].connected) {
                    inet = list[i].ifname
                    break
                }
            }
            if (inet === "" && Services.NetworkState && Services.NetworkState.connected && Services.NetworkState.interfaceName.length > 0) {
                inet = Services.NetworkState.interfaceName
            }
            if (inet === "") {
                for (let i = 0; i < list.length; i++) {
                    if (list[i].ifname !== root.hotspotApIface && list[i].managed) {
                        inet = list[i].ifname
                        break
                    }
                }
            }
            if (inet === "") inet = root.hotspotApIface
            root.hotspotInetIface = inet
        }
    }

    function startHotspot() {
        if (root.hotspotBusy) return
        autoPickHotspotIfaces()
        const ap = root.hotspotApIface
        const inet = root.hotspotInetIface || ap
        const ssid = root.hotspotSsid.trim()
        const pw = root.hotspotPassword
        if (ap.length === 0) {
            root.hotspotError = "No Wi-Fi adapter found"
            return
        }
        if (ssid.length === 0) {
            root.hotspotError = "SSID cannot be empty"
            return
        }
        if (pw.length < 8) {
            root.hotspotError = "Password must be at least 8 chars"
            return
        }
        root.hotspotBusy = true
        root.hotspotError = ""
        hotspotActionProc.isStarting = true
        hotspotActionProc.command = [
            "bash", root.hotspotHelper, "start",
            ap, inet, ssid, pw, root.hotspotBand, String(root.hotspotChannel)
        ]
        hotspotActionProc.running = true
    }

    function stopHotspot() {
        if (root.hotspotBusy) return
        root.hotspotBusy = true
        root.hotspotError = ""
        hotspotActionProc.isStarting = false
        hotspotActionProc.command = ["bash", root.hotspotHelper, "stop", root.hotspotApIface]
        hotspotActionProc.running = true
    }

    function toggleHotspot() {
        if (root.hotspotActive) stopHotspot()
        else startHotspot()
    }

    function refreshAdapters() {
        if (!adaptersProc.running) adaptersProc.running = true
    }

    function refreshAll() {
        refresh()
        if (!savedProc.running) savedProc.running = true
        if (root.enabled && root.selectedAdapterManaged) {
            listNetworks()
            scan()
        }
    }

    function selectAdapter(ifname) {
        if (root.selectedAdapter === ifname) return
        root.selectedAdapter = ifname
        root.lastError = ""
        root.statusMessage = ""
        root.networks = []
        root.refresh()
        if (root.enabled && root.selectedAdapterManaged) {
            root.listNetworks()
            root.scan()
        }
    }

    function setAdapterManaged(ifname, managed) {
        if (!ifname || ifname.length === 0 || adapterMgmtProc.running) return
        root.lastError = ""
        root.statusMessage = (managed ? "Enabling " : "Disabling ") + ifname + "..."
        adapterMgmtProc.targetIfname = ifname
        adapterMgmtProc.targetManaged = managed
        adapterMgmtProc.command = ["nmcli", "dev", "set", ifname, "managed", managed ? "yes" : "no"]
        adapterMgmtProc.running = true
    }

    function toggleAdapter(ifname) {
        for (let i = 0; i < root.adapters.length; i++) {
            if (root.adapters[i].ifname === ifname) {
                setAdapterManaged(ifname, !root.adapters[i].managed)
                return
            }
        }
    }

    function listNetworks() {
        if (!root.selectedAdapterManaged) {
            root.networks = []
            root.scanning = false
            return
        }
        if (root.selectedAdapter.length > 0) {
            listProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "dev", "wifi", "list", "--rescan", "no", "ifname", root.selectedAdapter]
        } else {
            listProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "dev", "wifi", "list", "--rescan", "no"]
        }
        if (!listProc.running) listProc.running = true
    }

    function isSaved(targetSsid) {
        return root.savedNetworks.indexOf(targetSsid) !== -1
    }

    function forgetNetwork(targetSsid) {
        forgetProc.command = ["nmcli", "con", "delete", "id", targetSsid]
        forgetProc.running = true
    }

    function toggle() {
        toggleProc.command = ["nmcli", "radio", "wifi", root.enabled ? "off" : "on"]
        toggleProc.running = true
    }

    function scan() {
        if (!root.enabled || !root.selectedAdapterManaged) {
            scanning = false
            return
        }
        if (scanning || rescanProc.running) return
        scanning = true
        lastError = ""
        statusMessage = "Scanning for networks..."
        if (root.selectedAdapter.length > 0) {
            rescanProc.command = ["nmcli", "dev", "wifi", "rescan", "ifname", root.selectedAdapter]
        } else {
            rescanProc.command = ["nmcli", "dev", "wifi", "rescan"]
        }
        rescanProc.running = true
    }

    function connectNetwork(targetSsid, password) {
        lastError = ""
        statusMessage = "Connecting to " + targetSsid + "..."
        connectingSsid = targetSsid
        if ((!password || password.length === 0) && isSaved(targetSsid) && root.selectedAdapter.length > 0) {
            connectProc.command = [
                "sh", "-c",
                "ssid=\"$1\"; iface=\"$2\"; " +
                "bound=$(nmcli -g connection.interface-name con show id \"$ssid\" 2>/dev/null); " +
                "active_dev=$(nmcli -g GENERAL.DEVICES con show --active id \"$ssid\" 2>/dev/null); " +
                "if [ -n \"$bound\" ] && [ \"$bound\" != \"$iface\" ] && [ -z \"$active_dev\" ]; then " +
                "  nmcli con mod id \"$ssid\" connection.interface-name \"\" 2>/dev/null || true; " +
                "fi; " +
                "if [ -z \"$active_dev\" ]; then " +
                "  nmcli con up id \"$ssid\" ifname \"$iface\"; " +
                "else " +
                "  nmcli dev wifi connect \"$ssid\" ifname \"$iface\"; " +
                "fi",
                "sh", targetSsid, root.selectedAdapter
            ]
        } else {
            let cmd = ["nmcli", "dev", "wifi", "connect", targetSsid]
            if (password && password.length > 0) {
                cmd.push("password", password)
            }
            if (root.selectedAdapter.length > 0) {
                cmd.push("ifname", root.selectedAdapter)
            }
            connectProc.command = cmd
        }
        connectProc.running = true
    }

    function disconnectNetwork() {
        if (root.selectedAdapter.length > 0) {
            for (let i = 0; i < root.adapters.length; i++) {
                const ad = root.adapters[i]
                if (ad.ifname === root.selectedAdapter && ad.connected) {
                    statusMessage = "Disconnecting " + ad.ifname + "..."
                    connectingSsid = ad.connection || root.ssid
                    disconnectProc.command = ["nmcli", "dev", "disconnect", ad.ifname]
                    disconnectProc.running = true
                    return
                }
            }
        }
        if (root.ssid.length === 0) return
        statusMessage = "Disconnecting from " + root.ssid + "..."
        connectingSsid = root.ssid
        disconnectProc.command = ["nmcli", "con", "down", "id", root.ssid]
        disconnectProc.running = true
    }

    // Background connection status check (7s interval, passive - no hardware scan)
    Timer {
        interval: 7000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // Periodic active rescan ONLY when the user is actively viewing the WiFi panel in Control Center
    Timer {
        id: autoRescanTimer
        interval: 15000
        running: Services.OverlayManager ? Services.OverlayManager.wifiPanelVisible : false
        repeat: true
        onTriggered: root.scan()
    }

    Timer {
        id: delayedScanTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (Services.OverlayManager && Services.OverlayManager.wifiPanelVisible) {
                root.refreshAll()
            }
        }
    }

    Connections {
        target: Services.OverlayManager
        function onWifiPanelVisibleChanged() {
            if (Services.OverlayManager.wifiPanelVisible) {
                root.refresh()
                root.listNetworks()
                delayedScanTimer.restart()
            } else {
                delayedScanTimer.stop()
            }
        }
    }

    // Radio on/off
    Process {
        id: radioProc
        command: ["nmcli", "-t", "-f", "WIFI", "radio"]
        stdout: SplitParser {
            onRead: data => {
                const state = data.trim()
                root.enabled = (state === "enabled")
                if (root.enabled) {
                    connProc.command = [
                        "sh", "-c",
                        "sel=\"$1\"; " +
                        "if [ -n \"$sel\" ]; then " +
                        "  dev=$(nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev 2>/dev/null | awk -F: -v s=\"$sel\" '$1==s && $2==\"wifi\" && $3==\"connected\"{print $4; exit}'); " +
                        "  if [ -n \"$dev\" ]; then " +
                        "    sig=$(nmcli -t -f in-use,signal dev wifi list --rescan no ifname \"$sel\" 2>/dev/null | awk -F: '$1==\"*\"{print $2; exit}'); " +
                        "    echo \"CONNECTED:$dev:${sig:-0}\"; exit 0; " +
                        "  fi; " +
                        "fi; " +
                        "dev=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | awk -F: '$1==\"wifi\" && $2==\"connected\"{print $3; exit}'); " +
                        "if [ -n \"$dev\" ]; then " +
                        "  sig=$(nmcli -t -f in-use,signal dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\"{print $2; exit}'); " +
                        "  echo \"CONNECTED:$dev:${sig:-0}\"; " +
                        "else echo \"DISCONNECTED\"; fi",
                        "sh", root.selectedAdapter
                    ]
                    if (!connProc.running) connProc.running = true
                } else {
                    root.connected = false
                    root.ssid = ""
                    root.signalStrength = 0
                }
            }
        }
    }

    property bool ready: false

    // Current active connection
    Process {
        id: connProc
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.startsWith("CONNECTED:")) {
                    const parts = line.split(":")
                    root.connected = true
                    root.ssid = parts[1] || ""
                    const sig = parseInt(parts[2])
                    if (!isNaN(sig) && sig > 0) root.signalStrength = sig
                } else if (line === "DISCONNECTED") {
                    root.connected = false
                    root.ssid = ""
                    root.signalStrength = 0
                }
                root.ready = true
            }
        }
    }

    // List all Wi-Fi hardware adapters (built-in & USB dongles)
    Process {
        id: adaptersProc
        command: [
            "sh", "-c",
            "for dev in $(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: '$2==\"wifi\"{print $1}'); do " +
            "  is_usb=0; " +
            "  if readlink -f \"/sys/class/net/$dev/device\" 2>/dev/null | grep -q '/usb'; then is_usb=1; fi; " +
            "  echo \"USB_FLAG:$dev:$is_usb\"; " +
            "done; " +
            "nmcli -t -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,GENERAL.PRODUCT,GENERAL.VENDOR dev show 2>/dev/null"
        ]
        property var usbMap: ({})
        property var listBuffer: []
        property var cur: ({})

        function flushCurrent() {
            if (cur && cur.ifname && cur.type === "wifi") {
                const rawState = cur.state || ""
                const m = rawState.match(/\(([^)]+)\)/)
                const stateText = m ? m[1].toLowerCase() : rawState.toLowerCase()
                const managed = stateText !== "unmanaged"
                const connected = stateText === "connected"
                const label = (cur.product && cur.product.length > 0)
                              ? cur.product
                              : ((cur.vendor && cur.vendor.length > 0) ? cur.vendor : cur.ifname)
                listBuffer.push({
                    ifname: cur.ifname,
                    label: label,
                    vendor: cur.vendor || "",
                    state: stateText,
                    connected: connected,
                    managed: managed,
                    connection: cur.connection || "",
                    isUsb: !!usbMap[cur.ifname]
                })
            }
            cur = ({})
        }

        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.length === 0) {
                    adaptersProc.flushCurrent()
                    return
                }
                if (line.startsWith("USB_FLAG:")) {
                    const p = line.split(":")
                    if (p.length >= 3) adaptersProc.usbMap[p[1]] = (p[2] === "1")
                    return
                }
                const idx = line.indexOf(":")
                if (idx === -1) return
                const key = line.slice(0, idx)
                const val = line.slice(idx + 1)
                if (key === "GENERAL.DEVICE") {
                    adaptersProc.flushCurrent()
                    adaptersProc.cur.ifname = val
                } else if (key === "GENERAL.TYPE") {
                    adaptersProc.cur.type = val
                } else if (key === "GENERAL.STATE") {
                    adaptersProc.cur.state = val
                } else if (key === "GENERAL.CONNECTION") {
                    adaptersProc.cur.connection = val
                } else if (key === "GENERAL.PRODUCT") {
                    adaptersProc.cur.product = val
                } else if (key === "GENERAL.VENDOR") {
                    adaptersProc.cur.vendor = val
                }
            }
        }
        onRunningChanged: {
            if (running) {
                usbMap = ({})
                listBuffer = []
                cur = ({})
            }
        }
        onExited: {
            flushCurrent()
            const sorted = listBuffer.slice().sort((a, b) => {
                if (a.isUsb !== b.isUsb) return a.isUsb ? 1 : -1
                return a.ifname.localeCompare(b.ifname)
            })
            root.adapters = sorted

            let stillExists = false
            for (let i = 0; i < sorted.length; i++) {
                if (sorted[i].ifname === root.selectedAdapter) {
                    stillExists = true
                    break
                }
            }
            if (!stillExists) {
                let pick = ""
                for (let i = 0; i < sorted.length; i++) {
                    if (sorted[i].connected) { pick = sorted[i].ifname; break }
                }
                if (pick === "") {
                    for (let i = 0; i < sorted.length; i++) {
                        if (sorted[i].managed) { pick = sorted[i].ifname; break }
                    }
                }
                if (pick === "" && sorted.length > 0) pick = sorted[0].ifname
                root.selectedAdapter = pick
            }
            root.autoPickHotspotIfaces()
        }
    }

    // Enable / disable (manage / unmanage) a specific Wi-Fi adapter
    Process {
        id: adapterMgmtProc
        property string targetIfname: ""
        property bool targetManaged: true
        stderr: SplitParser {
            onRead: data => { if (data.trim().length > 0) root.lastError = data.trim() }
        }
        onExited: (exitCode) => {
            if (exitCode === 0) {
                root.statusMessage = ""
                root.lastError = ""
            } else if (root.lastError.length === 0) {
                root.lastError = "Failed to update adapter " + targetIfname
                root.statusMessage = ""
            }
            root.refreshAll()
        }
    }

    // Manual rescan (triggered by refresh button)
    Process {
        id: rescanProc
        command: ["nmcli", "dev", "wifi", "rescan"]
        onExited: root.listNetworks()
    }

    // List all visible networks
    Process {
        id: listProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SECURITY,SIGNAL", "dev", "wifi", "list", "--rescan", "no"]
        property var buffer: []
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.length === 0) return
                const parts = line.split(":")
                const inUse = parts[0] === "*"
                const ssid = parts[1] || ""
                const security = parts[2] || ""
                const signal = parseInt(parts[3]) || 0
                if (ssid.length === 0) return
                listProc.buffer.push({ ssid, security, signal, inUse })
            }
        }
        onRunningChanged: { if (running) buffer = [] }
        onExited: {
            const bySsid = {}
            for (const n of listProc.buffer) {
                if (!bySsid[n.ssid] || n.signal > bySsid[n.ssid].signal) bySsid[n.ssid] = n
            }
            root.networks = Object.values(bySsid).sort((a, b) => b.signal - a.signal)
            root.scanning = false
            if (root.statusMessage === "Scanning for networks...") root.statusMessage = ""
        }
    }

    Process {
        id: connectProc
        property bool sawSecretsError: false
        onRunningChanged: { if (running) sawSecretsError = false }
        stderr: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.length === 0) return
                const lower = line.toLowerCase()
                if (lower.indexOf("secrets") !== -1 || lower.indexOf("no agents") !== -1) {
                    connectProc.sawSecretsError = true
                }
                if (!line.startsWith("Hint:")) {
                    root.lastError = line
                }
            }
        }
        onExited: (exitCode) => {
            const failedSsid = root.connectingSsid
            if (failedSsid.length > 0) {
                if (exitCode === 0) {
                    root.statusMessage = "Connected to " + failedSsid
                    root.lastError = ""
                } else {
                    if (connectProc.sawSecretsError) {
                        root.lastError = "Password required for " + failedSsid
                        root.passwordRequired(failedSsid)
                    } else if (root.lastError.length === 0) {
                        root.lastError = "Could not connect to " + failedSsid
                    }
                    root.statusMessage = ""
                }
                root.connectingSsid = ""
            }
            root.refresh()
            if (exitCode === 0) root.scan()
        }
    }

    Process {
        id: disconnectProc
        onExited: {
            if (root.connectingSsid.length > 0) {
                if (exitCode === 0) root.statusMessage = "Disconnected"
                else if (root.lastError.length === 0) root.lastError = "Could not disconnect"
                root.connectingSsid = ""
            }
            root.refresh()
        }
    }
    Process { id: toggleProc; onExited: root.refresh() }

    // Saved WiFi connection profiles (for "Saved" badge + forget connection feature)
    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        property var buffer: []
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.length === 0) return
                const parts = line.split(":")
                if (parts[1] === "802-11-wireless") savedProc.buffer.push(parts[0])
            }
        }
        onRunningChanged: { if (running) buffer = [] }
        onExited: root.savedNetworks = savedProc.buffer
    }

    Process {
        id: forgetProc
        stderr: SplitParser {
            onRead: data => { if (data.trim().length > 0) root.lastError = data.trim() }
        }
        onExited: {
            root.refresh()
            root.scan()
        }
    }

    Process {
        id: hotspotStatusProc
        command: ["bash", root.hotspotHelper, "status"]
        stdout: SplitParser {
            onRead: data => {
                const s = data.trim()
                if (s === "ACTIVE") root.hotspotActive = true
                else if (s === "INACTIVE") root.hotspotActive = false
            }
        }
    }

    Process {
        id: hotspotActionProc
        property bool isStarting: true
        onRunningChanged: { if (running) root.hotspotError = "" }
        stderr: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line.length > 0 && line !== "This incident has been reported.") {
                    root.hotspotError = line
                }
            }
        }
        onExited: (exitCode) => {
            root.hotspotBusy = false
            if (exitCode === 0) {
                root.hotspotActive = hotspotActionProc.isStarting
                root.hotspotError = ""
            } else if (root.hotspotError.length === 0) {
                root.hotspotError = hotspotActionProc.isStarting ? "Failed to start hotspot" : "Failed to stop hotspot"
            }
            root.refreshHotspot()
        }
    }
}
