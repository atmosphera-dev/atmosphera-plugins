import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Services.System
import qs.Portals
import qs.Widgets

ColumnLayout {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    spacing: root.theme.marginM

    property var pluginApi: null
    property var widgetSettings: null
    signal settingsChanged(var settings)

    property string widgetImage:          widgetSettings?.data?.image          ?? ""
    property real   widgetOpacity:        widgetSettings?.data?.opacity        ?? 1.0
    property bool   widgetMirror:         widgetSettings?.data?.mirror         ?? false
    property bool   widgetVerticalMirror: widgetSettings?.data?.verticalMirror ?? false
    property bool   showBackground:       widgetSettings?.data?.showBackground ?? widgetSettings?.metadata?.showBackground ?? true
    property bool   roundedCorners:       widgetSettings?.data?.roundedCorners ?? widgetSettings?.metadata?.roundedCorners ?? true

    function saveSettings(fields) {
        if (fields)
            settingsChanged(fields);
    }

    RowLayout {
        spacing: root.theme.marginS

        NLabel {
            label:       root.pluginApi?.tr("desktopWidgetSettings.selection-title")       ?? ""
            description: root.pluginApi?.tr("desktopWidgetSettings.selection-description") ?? ""
        }

        AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "wallpaper-selector"
            tooltipText: root.pluginApi?.tr("desktopWidgetSettings.selection-tooltip") ?? ""
            onClicked: imageSelection.openFilePicker()
        }

        PortalFilePicker {
            id: imageSelection
            title: root.pluginApi?.tr("desktopWidgetSettings.selection-title") ?? ""
            selectionMode: "files"

            onAccepted: paths => {
                if (paths.length > 0) {
                    root.widgetImage = paths[0];
                    root.saveSettings({image: root.widgetImage});
                }
            }
        }
    }

    NValueSlider {
        tooltipApi: root.pluginApi
        property real _value: root.widgetOpacity

        from: 0.0
        to: 1.0
        defaultValue: 1.0
        value: _value
        text: `${_value * 100.0}%`
        label:       root.pluginApi?.tr("desktopWidgetSettings.opacity-label")       ?? ""
        description: root.pluginApi?.tr("desktopWidgetSettings.opacity-description") ?? ""
        onMoved: value => _value = value
        onPressedChanged: (pressed, value) => {
            // When slider is let go
            if (!pressed) {
                root.widgetOpacity = value;
                root.saveSettings({opacity: root.widgetOpacity});
            }
        }
    }

    NToggle {
        label:       root.pluginApi?.tr("desktopWidgetSettings.mirror-label")       ?? ""
        description: root.pluginApi?.tr("desktopWidgetSettings.mirror-description") ?? ""
        checked: root.widgetMirror
        onToggled: checked => {
            root.widgetMirror = checked;
            root.saveSettings({mirror: root.widgetMirror});
        }
        defaultValue: false
    }

    NToggle {
        label:       root.pluginApi?.tr("desktopWidgetSettings.vertical-mirror-label")       ?? ""
        description: root.pluginApi?.tr("desktopWidgetSettings.vertical-mirror-description") ?? ""
        checked: root.widgetVerticalMirror
        onToggled: checked => {
            root.widgetVerticalMirror = checked;
            root.saveSettings({verticalMirror: root.widgetVerticalMirror});
        }
        defaultValue: false
    }

    NToggle {
        label:       root.pluginApi?.tr("desktopWidgetSettings.show-background-label")       ?? ""
        description: root.pluginApi?.tr("desktopWidgetSettings.show-background-description") ?? ""
        checked: root.showBackground
        onToggled: checked => {
            root.showBackground = checked;
            root.saveSettings({showBackground: root.showBackground});
        }
        defaultValue: root.widgetSettings?.metadata?.showBackground ?? true
    }

    NToggle {
        label:       root.pluginApi?.tr("desktopWidgetSettings.rounded-corners-label")       ?? ""
        description: root.pluginApi?.tr("desktopWidgetSettings.rounded-corners-description") ?? ""
        visible: root.showBackground
        checked: root.roundedCorners
        onToggled: checked => {
            root.roundedCorners = checked;
            root.saveSettings({roundedCorners: root.roundedCorners});
        }
        defaultValue: root.widgetSettings?.metadata?.roundedCorners ?? true
    }
}
