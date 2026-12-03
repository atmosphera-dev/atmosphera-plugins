import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Item {
    id: root

    property var pluginApi: null
    property var devices: []
    property bool loading: false
    property bool _retired: false
    property var selectedContext: null
    readonly property var policyContext: selectedContext || pluginApi?.settingsContext
    property var _debouncePolicy: null

    function capturePolicy(context) {
        context = context || pluginApi?.settingsContext;
        if (_retired || !context?.current()) return null;
        const values = context.settingsView;
        return {context: context, autoMount: values.autoMount ?? false,
            fileBrowser: values.fileBrowser || "yazi", terminalCommand: values.terminalCommand || "kitty",
            showNotifications: values.showNotifications ?? true};
    }

    function activatePolicy(context) {
        if (!context?.current() || _retired) return false;
        selectedContext = context;
        return true;
    }

    function scheduleRefresh(policy) {
        if (_retired) return;
        _debouncePolicy = policy;
        refreshDebounce.restart();
    }

    readonly property int mountedCount: {
        let c = 0
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].isMounted) c++
        }
        return c
    }

    // ===== SETTINGS SHORTCUTS =====

    readonly property bool autoMount:          policyContext?.current() ? (policyContext.settingsView.autoMount ?? false) : false
    readonly property string fileBrowser:      pluginApi?.pluginSettings?.fileBrowser        || "yazi"
    readonly property string terminalCommand:  pluginApi?.pluginSettings?.terminalCommand    || "kitty"
    readonly property bool showNotifications:  pluginApi?.pluginSettings?.showNotifications  ?? true
    readonly property bool hideWhenEmpty:      pluginApi?.pluginSettings?.hideWhenEmpty      ?? false

    // ===== INIT =====

    Component.onCompleted: {
        refreshDevices()
    }

    // ===== IPC =====

    IpcHandler {
        target: "plugin:usb-drive-manager"

        function refresh() {
            root.refreshDevices()
        }

        function unmountAll() {
            root.unmountAll()
        }
    }

    // ===== DEVICE MONITORING =====

    // udevadm monitor watches for block device add/remove events
    Process {
        id: deviceWatcher
        command: ["udevadm", "monitor", "--subsystem-match=block", "--property"]
        running: !root._retired

        stdout: SplitParser {
            onRead: line => {
                // Trigger refresh on USB add/remove events
                if (line.startsWith("ACTION=add") || line.startsWith("ACTION=remove")) {
                    root.scheduleRefresh(root.capturePolicy(root.policyContext))
                }
            }
        }

        onExited: exitCode => {
            // Restart watcher if it dies unexpectedly
            if (!root._retired && exitCode !== 0) {
                restartWatcherTimer.start()
            }
        }
    }

    Timer {
        id: restartWatcherTimer
        interval: 3000
        repeat: false
        onTriggered: { if (!root._retired) deviceWatcher.running = true; }
    }

    // Debounce rapid udev events (e.g. partition table re-read)
    Timer {
        id: refreshDebounce
        interval: 800
        repeat: false
        onTriggered: {
            const policy = root._debouncePolicy;
            root._debouncePolicy = null;
            if (root._retired) return;
            // Physical observation survives the selected automatic policy's
            // retirement. Only the policy-dependent mount action is fenced.
            refreshDevices()
            if (policy?.context?.current() && policy.autoMount) {
                autoMountNewDevices(policy.context, policy)
            }
        }
    }

    // ===== DEVICE ENUMERATION =====

    // lsblk -J gives us structured JSON with all block device info
    Process {
        id: deviceQuery
        command: [
            "lsblk", "-J",
            "-o", "NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT,HOTPLUG,TRAN,MODEL,VENDOR,RM,PATH,PKNAME"
        ]
        running: false

        stdout: StdioCollector { id: deviceQueryOutput }
        stderr: StdioCollector {}

        onExited: exitCode => {
            if (root._retired) return;
            root.loading = false
            if (exitCode === 0) {
                try {
                    const data = JSON.parse(String(deviceQueryOutput.text))
                    root.devices = internal.parseDevices(data.blockdevices || [])
                    root.devicesChanged()
                } catch (e) {
                    console.warn("[usb-drive-manager] Failed to parse lsblk output:", e)
                }
            }
        }
    }

    // ===== DISK USAGE =====

    // df gives us used/free space for mounted devices
    Process {
        id: dfQuery
        command: ["df", "--output=target,pcent,used,avail", "-h"]
        running: false

        stdout: StdioCollector { id: dfOutput }

        onExited: exitCode => {
            if (root._retired) return;
            if (exitCode === 0) {
                internal.parseDfOutput(String(dfOutput.text))
            }
        }
    }

    // ===== ACTION PROCESSES =====

    Process {
        id: mountProc
        property string devicePath: ""
        property string deviceLabel: ""
        property var policy: null
        readonly property bool requestCurrent: !root._retired && (policy?.context?.current() ?? false)
        onRequestCurrentChanged: { if (!requestCurrent) running = false; }
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: mountError }

        onExited: exitCode => {
            const admitted = mountProc.policy;
            if (root._retired || !admitted?.context?.current()) return;
            if (exitCode === 0) {
                if (admitted.showNotifications) {
                    root.pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("notifications.mounted"), description: mountProc.deviceLabel || mountProc.devicePath })
                }
            } else {
                const errMsg = String(mountError.text).trim()
                root.pluginApi?.showToast?.({ kind: "error", title: pluginApi?.tr("notifications.mount-failed"), description: errMsg || mountProc.devicePath })
            }
            root.scheduleRefresh(admitted)
        }
    }

    Process {
        id: unmountProc
        property string devicePath: ""
        property string deviceLabel: ""
        property var policy: null
        readonly property bool requestCurrent: !root._retired && (policy?.context?.current() ?? false)
        onRequestCurrentChanged: { if (!requestCurrent) running = false; }
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: unmountError }

        onExited: exitCode => {
            const admitted = unmountProc.policy;
            if (root._retired || !admitted?.context?.current()) return;
            if (exitCode === 0) {
                if (admitted.showNotifications) {
                    root.pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("notifications.unmounted"), description: unmountProc.deviceLabel || unmountProc.devicePath })
                }
            } else {
                const errMsg = String(unmountError.text).trim()
                root.pluginApi?.showToast?.({ kind: "error", title: pluginApi?.tr("notifications.unmount-failed"), description: errMsg || unmountProc.devicePath })
            }
            root.scheduleRefresh(admitted)
        }
    }

    Process {
        id: ejectProc
        property string devicePath: ""
        property string deviceLabel: ""
        property var policy: null
        readonly property bool requestCurrent: !root._retired && (policy?.context?.current() ?? false)
        onRequestCurrentChanged: { if (!requestCurrent) running = false; }
        running: false
        stdout: StdioCollector {}
        stderr: StdioCollector { id: ejectError }

        onExited: exitCode => {
            const admitted = ejectProc.policy;
            if (root._retired || !admitted?.context?.current()) return;
            if (exitCode === 0) {
                if (admitted.showNotifications) {
                    root.pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("notifications.ejected"), description: ejectProc.deviceLabel || ejectProc.devicePath })
                }
            } else {
                const errMsg = String(ejectError.text).trim()
                root.pluginApi?.showToast?.({ kind: "error", title: pluginApi?.tr("notifications.eject-failed"), description: errMsg || ejectProc.devicePath })
            }
            root.scheduleRefresh(admitted)
        }
    }

    // ===== INTERNAL HELPERS =====

    QtObject {
        id: internal

        // Parse lsblk JSON output and extract USB partitions
        function parseDevices(blockdevices) {
            const result = []

            function processDevice(dev, parentPath, parentIsUsb) {
                const isUsb = parentIsUsb || dev.tran === "usb" || dev.hotplug === true || dev.hotplug === "1"
                const isRemovable = dev.rm === true || dev.rm === "1"

                // Process children (partitions) of USB devices
                if (dev.children && dev.children.length > 0) {
                    for (const child of dev.children) {
                        processDevice(child, dev.path || ("/dev/" + dev.name), isUsb)
                    }
                }

                // Only include partitions (or whole-disk if no partitions) with a filesystem
                const hasFs = dev.fstype && dev.fstype.length > 0
                const isPartition = parentPath !== null

                if ((isUsb || isRemovable) && hasFs) {
                    const mountpoint = dev.mountpoint || ""
                    result.push({
                        name:        dev.name || "",
                        path:        dev.path || ("/dev/" + dev.name),
                        parentPath:  parentPath || dev.path || ("/dev/" + dev.name),
                        label:       dev.label || dev.name || "",
                        size:        dev.size || "",
                        fstype:      dev.fstype || "",
                        mountpoint:  mountpoint,
                        isMounted:   mountpoint.length > 0,
                        model:       dev.model || "",
                        vendor:      dev.vendor ? dev.vendor.trim() : "",
                        usedPercent: 0,
                        usedSize:    "",
                        freeSize:    ""
                    })
                }
            }

            for (const dev of blockdevices) {
                processDevice(dev, null, false)
            }

            return result
        }

        // Parse df output and update device usage stats
        function parseDfOutput(text) {
            const lines = text.split("\n")
            const usageMap = {}

            for (let i = 1; i < lines.length; i++) {
                const parts = lines[i].trim().split(/\s+/)
                if (parts.length >= 4) {
                    const mountpoint = parts[0]
                    const pcent = parseInt(parts[1]) || 0
                    const used = parts[2] || ""
                    const avail = parts[3] || ""
                    usageMap[mountpoint] = { pcent, used, avail }
                }
            }

            // Update devices with usage info
            const updated = root.devices.map(dev => {
                if (dev.isMounted && usageMap[dev.mountpoint]) {
                    const u = usageMap[dev.mountpoint]
                    return Object.assign({}, dev, {
                        usedPercent: u.pcent,
                        usedSize:    u.used,
                        freeSize:    u.avail
                    })
                }
                return dev
            })

            root.devices = updated
            root.devicesChanged()
        }
    }

    // ===== PUBLIC API =====

    function refreshDevices() {
        if (root._retired) return;
        root.loading = true
        deviceQuery.running = false
        deviceQuery.running = true
        // Also refresh disk usage after a short delay
        dfTimer.restart()
    }

    Timer {
        id: dfTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root._retired) return;
            dfQuery.running = false
            dfQuery.running = true
        }
    }

    function mountDevice(devicePath, deviceLabel, context, admittedPolicy) {
        const policy = admittedPolicy || root.capturePolicy(context);
        if (!policy?.context?.current() || root._retired || mountProc.running) return
        mountProc.policy = policy
        mountProc.devicePath = devicePath
        mountProc.deviceLabel = deviceLabel
        mountProc.command = ["udisksctl", "mount", "-b", devicePath]
        mountProc.running = true
    }

    function unmountDevice(devicePath, deviceLabel, context) {
        const policy = root.capturePolicy(context);
        if (!policy || unmountProc.running) return
        unmountProc.policy = policy
        unmountProc.devicePath = devicePath
        unmountProc.deviceLabel = deviceLabel
        unmountProc.command = ["udisksctl", "unmount", "-b", devicePath]
        unmountProc.running = true
    }

    function ejectDevice(devicePath, parentPath, deviceLabel, context) {
        const policy = root.capturePolicy(context);
        if (!policy) return;
        // First unmount the partition, then power off the parent disk
        const target = parentPath || devicePath
        if (ejectProc.running) return
        ejectProc.policy = policy
        ejectProc.devicePath = target
        ejectProc.deviceLabel = deviceLabel
        ejectProc.command = [
            "sh", "-c",
            "udisksctl unmount -b " + devicePath + " 2>/dev/null; udisksctl power-off -b " + target
        ]
        ejectProc.running = true
    }

    function openInFileBrowser(mountpoint, context) {
        const policy = root.capturePolicy(context);
        if (!policy) return;
        const browser = policy.fileBrowser
        if (browser === "yazi" || browser === "ranger" || browser === "lf" || browser === "nnn") {
            // Terminal file managers need a terminal emulator
            const term = policy.terminalCommand
            const termLower = term.toLowerCase()
            // Ptyxis, GNOME Terminal, and WezTerm prefer `--` instead of `-e`
            const flag = (termLower.indexOf("ptyxis") !== -1
                       || termLower.indexOf("gnome-terminal") !== -1
                       || termLower.indexOf("wezterm") !== -1) ? "--" : "-e"
            Quickshell.execDetached([term, flag, browser, mountpoint])
        } else {
            Quickshell.execDetached([browser, mountpoint])
        }
    }

    function unmountAll(context) {
        const policy = root.capturePolicy(context);
        if (!policy) return;
        for (let i = 0; i < devices.length; i++) {
            const dev = devices[i]
            if (dev.isMounted) {
                Quickshell.execDetached(["udisksctl", "unmount", "-b", dev.path])
            }
        }
        if (policy.showNotifications) {
            root.pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("notifications.unmount-all") })
        }
        root.scheduleRefresh(policy)
    }

    function ejectAll(context) {
        const policy = root.capturePolicy(context);
        if (!policy) return;
        const ejected = []
        for (let i = 0; i < devices.length; i++) {
            const dev = devices[i]
            const parent = dev.parentPath || dev.path
            if (!ejected.includes(parent)) {
                ejected.push(parent)
                Quickshell.execDetached([
                    "sh", "-c",
                    "udisksctl unmount -b " + dev.path + " 2>/dev/null; udisksctl power-off -b " + parent
                ])
            }
        }
        if (policy.showNotifications) {
            root.pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("notifications.eject-all") })
        }
        root.scheduleRefresh(policy)
    }

    function autoMountNewDevices(context, admittedPolicy) {
        const policy = admittedPolicy || root.capturePolicy(context);
        if (!policy?.context?.current() || root._retired) return;
        for (let i = 0; i < devices.length; i++) {
            const dev = devices[i]
            if (!dev.isMounted && dev.fstype) {
                mountDevice(dev.path, dev.label, policy.context, policy)
            }
        }
    }

    function buildTooltip() {
        if (mountedCount === 0) {
            return pluginApi?.tr("bar.tooltip-empty")
        }
        return pluginApi?.tr("bar.tooltip-count")?.replace("%1", mountedCount)
    }

    Component.onDestruction: {
        _retired = true;
        restartWatcherTimer.stop(); refreshDebounce.stop(); dfTimer.stop();
        deviceWatcher.running = false; deviceQuery.running = false; dfQuery.running = false;
        mountProc.running = false; unmountProc.running = false; ejectProc.running = false;
    }
}
