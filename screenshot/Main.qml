import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.UI

Item {
    id: root

    property var pluginApi: null

    ScreenshotHelper {
        id: helper
        notify: (kind, key, icon) => root.pluginApi?.showToast?.({
            kind: kind, title: root.pluginApi.tr("notification.title"),
            description: root.pluginApi.tr(key), icon: icon, durationMs: 3000
        })
    }

    IpcHandler {
        target: "plugin:screenshot"

        function takeScreenshot(mode: string): bool {
            return helper.takeScreenshot(mode);
        }
    }
}
