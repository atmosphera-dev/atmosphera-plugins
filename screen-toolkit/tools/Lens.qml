import QtQuick
import Quickshell
import Quickshell.Io
import "../utils"

Item {
    id: root
    property var    pluginApi:  null
    property var actionPolicy: null
    property string scriptsDir: ""

    signal done()
    signal failed()

    function run(grimX, grimY, grimW, grimH, policy) {
        if (!policy?.context.current() || lensProc.running) return false
        actionPolicy = policy
        pluginApi?.showToast?.({ kind: "notice", title: pluginApi?.tr("messages.lens-uploading") })
        lensProc.exec({ command: [
            root.scriptsDir + "lens-upload.sh",
            String(grimX), String(grimY), String(grimW), String(grimH)
        ]})
    }

    ToolProcess {
        id: lensProc
        onExited: (code) => {
            if (!root.actionPolicy?.context.current()) { root.done(); return }
            if (code !== 0) { root.failed(); return }
            root.done()
        }
    }
}
