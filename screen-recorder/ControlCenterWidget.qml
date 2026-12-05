
import QtQuick
import Quickshell
import qs.Widgets

AtmoIconButton {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    tooltipApi: pluginApi
    property ShellScreen screen
    property var pluginApi: null
    readonly property var mainInstance: pluginApi?.mainInstance

    enabled: mainInstance?.isAvailable ?? false
    icon: "camera-video"
    tooltipText: mainInstance?.buildTooltip()
    colorFg: mainInstance?.isRecording ? root.theme.mOnPrimary : (mainInstance?.isReplaying ? root.theme.mSecondary : root.theme.mPrimary)
    colorBg: mainInstance?.isRecording ? root.theme.mPrimary : (mainInstance?.isReplaying ? Qt.alpha(root.theme.mSecondary, 0.25) : root.theme.capsuleColor)
    function prepareCapture(onPrepared) {
        return pluginApi?.prepareCapture?.(root, onPrepared) ?? false;
    }

    onClicked: {
        if (pluginApi && pluginApi.mainInstance) {
            pluginApi.mainInstance.toggleRecording(pluginApi.settingsContext, root.prepareCapture);
        }
    }
}
