import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Location
import qs.Widgets
import "WeatherUtils.js" as Utils

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  readonly property var hostLayout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property bool weatherReady: Settings.data.location.weatherEnabled && !!LocationService.data.weather
  readonly property var s: pluginApi?.pluginSettings || pluginApi?.manifest?.metadata?.defaultSettings || {}
  readonly property string screenName: screen?.name || ""
  readonly property bool isVertical: root.hostLayout?.barIsVertical ?? (["left", "right"].includes(Settings.getBarPositionForScreen(screenName)))

  implicitWidth: isVertical ? (root.hostLayout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)) - root.theme.marginL : layout.implicitWidth + root.theme.marginM * 2
  implicitHeight: isVertical ? layout.implicitHeight + root.theme.marginS * 2 : (root.hostLayout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName))
  visible: weatherReady
  opacity: weatherReady ? 1.0 : 0.0

  Rectangle {
    anchors.centerIn: parent
    width: parent.implicitWidth; height: parent.implicitHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL
    border { color: root.theme.capsuleBorderColor; width: root.theme.capsuleBorderWidth }

    GridLayout {
      id: layout
      anchors.centerIn: parent
      columns: root.isVertical ? 1 : 2
      rowSpacing: root.theme.marginS; columnSpacing: root.theme.marginS

      AtmoIcon {
        visible: !!root.s.showConditionIcon
        Layout.alignment: Qt.AlignCenter
        icon: weatherReady ? LocationService.weatherSymbolFromCode(LocationService.data.weather.current_weather.weathercode, LocationService.data.weather.current_weather.is_day) : "weather-cloud-off"
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.resolveColorKey(root.s.customColor || "none")
      }

      NText {
        visible: !!root.s.showTempValue
        text: weatherReady ? Utils.formatTemp(LocationService.data.weather.current_weather.temperature, Settings.data.location.useFahrenheit, !root.isVertical && !!root.s.showTempUnit, LocationService) : ""
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.resolveColorKey(root.s.customColor || "none")
        pointSize: root.hostLayout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)
        Layout.alignment: Qt.AlignCenter
        features: ({"tnum": 1})
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onEntered: if (root.s.tooltipOption !== "disable") root.pluginApi?.showTooltip?.(root, Utils.getTooltipRows(LocationService.data.weather, root.s.tooltipOption, Settings.data.location.useFahrenheit, Settings.data.location.use12hourFormat, (s) => pluginApi?.tr(s), LocationService, I18n))
    onExited: root.pluginApi?.hideTooltip?.(root)
    onClicked: (mouse) => mouse.button === Qt.LeftButton ? pluginApi?.openPanel(screen, root) : root.openWidgetMenu()
  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      { id: "open", label: root.pluginApi.tr("menu.openPanel"), icon: "calendar" }
    ], action => {
      if (action === "open")
        root.pluginApi.openPanel(root.screen, root);
    });
  }
}
