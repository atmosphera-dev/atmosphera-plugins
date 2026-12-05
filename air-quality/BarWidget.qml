import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Injected properties
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Settings
  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  // Bar layout awareness
  readonly property string screenName: screen?.name ?? ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  // Main instance reference
  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  // Settings
  readonly property bool boldText: cfg.boldText ?? defaults.boldText ?? true

  // Sizing
  readonly property real contentWidth: capsuleRow.implicitWidth + root.theme.marginM * 2
  readonly property real contentHeight: capsuleHeight

  implicitWidth: isBarVertical ? capsuleHeight : contentWidth
  implicitHeight: isBarVertical ? contentHeight : capsuleHeight

  // Context menu
  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      { "label": pluginApi.tr("context.refresh"), "id": "refresh", "icon": "refresh" }
    ], action => {
      if (action === "refresh")
        root.mainInstance?.refresh();
    });
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    RowLayout {
      id: capsuleRow
      anchors.centerIn: parent
      spacing: root.theme.marginS

      // Loading spinner
      AtmoIcon {
        visible: root.mainInstance?.loading ?? false
        icon: "loader"
        color: root.theme.mOnSurface
        applyUiScale: true

        RotationAnimator on rotation {
          from: 0
          to: 360
          duration: 1000
          loops: Animation.Infinite
          running: root.mainInstance?.loading ?? false
        }
      }

      // AQI number colored by level
      NText {
        visible: !(root.mainInstance?.loading ?? false)
        text: root.mainInstance?.hasData ? root.mainInstance.getAqi().toString() : "--"
        color: {
          if (mouseArea.containsMouse)
            return root.theme.mOnHover;
          if (root.mainInstance?.hasData)
            return root.mainInstance.getAqiColor(root.mainInstance.getAqi());
          return root.theme.mOnSurface;
        }
        pointSize: root.barFontSize
        applyUiScale: false
        font.weight: root.boldText ? Font.Bold : Font.Normal
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi)
          pluginApi.togglePanel(root.screen, root);
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      } else if (mouse.button === Qt.MiddleButton) {
        root.mainInstance?.refresh();
      }
    }

    onEntered: {
      if (!root.mainInstance?.hasData) {
        root.pluginApi?.showTooltip?.(root, pluginApi?.tr("widget.tooltip"));
        return;
      }
      var m = root.mainInstance;
      var aqi = m.getAqi();
      var level = pluginApi?.tr(m.getAqiLevel(aqi));
      var city = m.getLocationName();
      var scaleLabel = pluginApi?.tr(m.aqiScale === "eu" ? "scale.eu" : "scale.us");
      var tip = scaleLabel + ": " + aqi + " — " + level;
      if (city)
        tip += "\n" + city;
      tip += "\n───────────────";
      tip += "\n" + pluginApi?.tr("pollutants.pm25Value", {
                                    value: m.pm25
                                  });
      tip += "\n" + pluginApi?.tr("pollutants.pm10Value", {
                                    value: m.pm10
                                  });
      tip += "\n" + pluginApi?.tr("pollutants.ozoneValue", {
                                    value: m.ozone
                                  });
      tip += "\n" + pluginApi?.tr("pollutants.no2Value", {
                                    value: m.no2
                                  });
      tip += "\n" + pluginApi?.tr("pollutants.coValue", {
                                    value: m.co
                                  });
      tip += "\n" + pluginApi?.tr("pollutants.so2Value", {
                                    value: m.so2
                                  });
      if (m.lastUpdate)
        tip += "\n───────────────\n" + pluginApi?.tr("panel.lastUpdate") + ": " + m.lastUpdate;
      root.pluginApi?.showTooltip?.(root, tip);
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
  }
}
