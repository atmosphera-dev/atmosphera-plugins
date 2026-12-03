import QtQuick
import QtQuick.Layouts

import Quickshell

import qs.Commons
import qs.Widgets
import "MonitorCommands.js" as Commands

RowLayout {
    id: root
    Layout.fillWidth: true

    
    /********************************
    * PROPERTIES
    ********************************/
    // Required properties
    required property var pluginApi

    required property string screenName

    // Optional properties
    // Use the inherited Item.enabled control input, not a shadow property.
    property var monitorSpecific: undefined
    property var settings: pluginApi?.pluginSettings || ({})
    // The caller owns field staging or runtime publication, never this row.
    required property var settingWriter
    required property var randomAction
    required property var clearAction

    // Monitor specific properties
    readonly property bool isPlaying: Commands.value(settings.monitors, screenName, "isPlaying", pluginApi?.manifest?.metadata?.defaultSettings)
    readonly property bool isMuted: Commands.value(settings.monitors, screenName, "isMuted", pluginApi?.manifest?.metadata?.defaultSettings)

    // Global properties
    readonly property bool globalMonitorSpecific: settings.monitorSpecific || false

    // Local properties
    readonly property bool _monitorSpecific: monitorSpecific === undefined ? globalMonitorSpecific : (typeof monitorSpecific === "boolean" ? monitorSpecific : false);


    /********************************
    * FUNCTIONS
    ********************************/
    function random() {
        randomAction();
    }

    function clear() {
        clearAction();
    }

    function togglePlaying() {
        if (pluginApi == null) return;

        saveSetting("isPlaying", !isPlaying);
    }

    function toggleMute() {
        if(pluginApi == null) return;

        saveSetting("isMuted", !isMuted);
    }

    function saveSetting(key: string, value: var) {
        settingWriter(key, value);
    }


    /********************************
    * COMPONENTS
    ********************************/
    NButton {
        tooltipApi: root.pluginApi
        icon: "dice"
        enabled:     root.enabled
        text:        root.pluginApi?.tr("common.tool_row.random.text")
        tooltipText: root.pluginApi?.tr("common.tool_row.random.tooltip")
        onClicked:   root.random()
    }

    NButton {
        tooltipApi: root.pluginApi
        icon: "clear-all"
        enabled:     root.enabled
        text:        root.pluginApi?.tr("common.tool_row.clear.text")
        tooltipText: root.pluginApi?.tr("common.tool_row.clear.tooltip")
        onClicked:   root.clear()
    }

    NButton {
        tooltipApi: root.pluginApi
        enabled:     root.enabled
        icon:        root.isPlaying ? "media-pause" : "media-play"
        text:        root.isPlaying ? root.pluginApi?.tr("common.tool_row.pause.text")    : root.pluginApi?.tr("common.tool_row.play.text")
        tooltipText: root.isPlaying ? root.pluginApi?.tr("common.tool_row.pause.tooltip") : root.pluginApi?.tr("common.tool_row.play.tooltip")
        onClicked:   root.togglePlaying();
    }

    NButton {
        tooltipApi: root.pluginApi
        enabled:     root.enabled
        icon:        root.isMuted ? "volume-high" : "volume-mute"
        text:        root.isMuted ? root.pluginApi?.tr("common.tool_row.unmute.text")    : root.pluginApi?.tr("common.tool_row.mute.text")
        tooltipText: root.isMuted ? root.pluginApi?.tr("common.tool_row.unmute.tooltip") : root.pluginApi?.tr("common.tool_row.mute.tooltip")
        onClicked:   root.toggleMute()
    }
}
