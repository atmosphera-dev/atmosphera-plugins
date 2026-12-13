// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/DesktopWidgets/Widgets/DesktopAppShortcut.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "DesktopWidgetGeometry.js" as Geometry
import qs.Commons
import qs.Services.Compositor
import qs.Services.Theming
import qs.Services.UI
import qs.Widgets

PluginDesktopWidget {
  id: root

  required property var pluginApi
  readonly property PluginThemeSource.Values theme: pluginApi.theme

  readonly property string appId: widgetData?.appId ?? ""
  readonly property string customLabel: widgetData?.customLabel ?? ""
  readonly property bool showLabel: widgetData?.showLabel ?? false
  readonly property bool singleClick: widgetData?.singleClick ?? true
  readonly property real _blendStrength: widgetData?.blendStrength ?? Settings.data.desktopWidgets.iconBlendStrength
  readonly property real _hueAdjustment: widgetData?.hueAdjustment ?? Settings.data.desktopWidgets.iconHueAdjustment
  showBackground: widgetData?.showBackground ?? false

  readonly property var _entry: appId ? ThemeIcons.findAppEntry(appId) : null
  readonly property string _displayLabel: customLabel || (_entry ? _entry.name : appId)

  readonly property string _iconName: {
    var iconType = (widgetData && widgetData.iconType) || "auto";
    var iconSrc = (widgetData && widgetData.iconSource) || "";
    if (iconType === "file" && iconSrc)
      return iconSrc;
    if (iconType === "icons" && iconSrc)
      return iconSrc;
    if (iconType === "theme" && iconSrc)
      return iconSrc;
    if (appId)
      return ThemeIcons.iconNameForAppId(appId);
    return "";
  }

  // Extra params from widget data (e.g. ["-e", "neomutt"] or ["--xwayland"])
  readonly property var _params: (widgetData && widgetData.params) || []

  readonly property var _tile: Geometry.shortcutSize(widgetScale, showLabel, Settings.data.desktopWidgets.gridSnap)
  implicitWidth: _tile.width
  implicitHeight: _tile.height
  width: implicitWidth
  height: implicitHeight

  Item {
    anchors.fill: parent
    scale: pressArea.pressed ? 0.95 : 1.0
    Behavior on scale {
      NumberAnimation {
        duration: 80
        easing.type: Easing.OutQuad
      }
    }

    ColumnLayout {
      anchors.fill: parent
      spacing: 4 * root.widgetScale

      AtmoAppIcon {
        Layout.alignment: Qt.AlignHCenter
        Layout.preferredWidth: 64 * root.widgetScale
        Layout.preferredHeight: 64 * root.widgetScale
        name: root._iconName
        size: 64 * root.widgetScale
        layer.enabled: true
        layer.smooth: true
        layer.effect: AtmoIconColorizeEffect {
          targetColor: root.theme.mPrimary
          blendStrength: root._blendStrength
          hueAdjustment: root._hueAdjustment
        }
      }

      Text {
        textFormat: Text.PlainText
        Layout.alignment: Qt.AlignHCenter
        Layout.fillWidth: true
        visible: root.showLabel
        text: root._displayLabel
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: "white"
        font.pointSize: Math.max(1, root.theme.fontSizeS * root.widgetScale)
      }
    }

    MouseArea {
      id: pressArea
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      enabled: !DesktopWidgetRegistry.editMode && root.appId !== ""
      onClicked: if (root.singleClick)
                   root.launch()
      onDoubleClicked: root.launch()
    }
  }

  function _shellQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'";
  }

  function launch() {
    if (!appId)
      return;

    var envVars = (widgetData && widgetData.environmentVars) || [];
    var params = root._params;
    var baseCmd = (_entry && _entry.command) || [];

    // Build the full command: entry.command + params
    var fullCmd = baseCmd.slice();
    for (var i = 0; i < params.length; i++) {
      fullCmd.push(String(params[i]));
    }

    if (fullCmd.length > 0) {
      if (envVars.length > 0) {
        var envParts = [];
        for (var i = 0; i < envVars.length; i++) {
          var kv = envVars[i];
          if (kv && kv.key && kv.key.trim() !== "") {
            envParts.push(kv.key.trim() + "=" + _shellQuote(kv.value || ""));
          }
        }

        if (envParts.length > 0) {
          var cmdParts = [];
          for (var j = 0; j < fullCmd.length; j++) {
            var c = fullCmd[j];
            cmdParts.push(c.includes(" ") ? _shellQuote(c) : c);
          }
          CompositorService.spawn(["sh", "-c", "env " + envParts.join(" ") + " " + cmdParts.join(" ")]);
        } else {
          CompositorService.spawn(fullCmd);
        }
      } else {
        CompositorService.spawn(fullCmd);
      }
    } else if (_entry && _entry.execute) {
      _entry.execute();
    }
  }
}
