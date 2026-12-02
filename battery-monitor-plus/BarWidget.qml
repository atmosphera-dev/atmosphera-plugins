import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Services.Hardware
import qs.Services.Networking
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen

  // Keep the official Battery widget property surface so Bar.qml can pass its normal context.
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property var settingsClient: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property var monitor: settingsClient?.observation

  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screenName)

  readonly property string displayMode: cfg.displayMode ?? defaults.displayMode ?? "graphic-clean"
  readonly property bool useGraphicMode: displayMode === "graphic" || displayMode === "graphic-clean"

  readonly property bool hideIfNotDetected: cfg.hideIfNotDetected ?? defaults.hideIfNotDetected ?? true
  readonly property bool hideIfIdle: cfg.hideIfIdle ?? defaults.hideIfIdle ?? false
  readonly property bool showPowerProfiles: cfg.showPowerProfiles ?? defaults.showPowerProfiles ?? false
  readonly property bool showNoctaliaPerformance: cfg.showNoctaliaPerformance ?? defaults.showNoctaliaPerformance ?? false
  readonly property bool showPowerInBar: cfg.showPowerInBar ?? defaults.showPowerInBar ?? true
  readonly property bool showTimeInBar: cfg.showTimeInBar ?? defaults.showTimeInBar ?? true
  readonly property int refreshIntervalSeconds: Math.max(1, cfg.refreshIntervalSeconds ?? defaults.refreshIntervalSeconds ?? 5)
  property int refreshNonce: 0

  readonly property string deviceNativePath: cfg.deviceNativePath ?? defaults.deviceNativePath ?? "__default__"
  readonly property var selectedDevice: monitor?.selectedDevice ?? null

  readonly property bool isReady: BatteryService.isDeviceReady(selectedDevice)
  readonly property bool isPresent: BatteryService.isDevicePresent(selectedDevice)
  readonly property real percent: isReady ? BatteryService.getPercentage(selectedDevice) : -1
  readonly property bool isCharging: isReady ? BatteryService.isCharging(selectedDevice) : false
  readonly property bool isCharged: isReady ? BatteryService.isCharged(selectedDevice) : false
  readonly property bool isPluggedIn: isReady ? BatteryService.isPluggedIn(selectedDevice) : false
  readonly property bool isLowBattery: isReady ? BatteryService.isLowBattery(selectedDevice) : false
  readonly property bool isCriticalBattery: isReady ? BatteryService.isCriticalBattery(selectedDevice) : false
  readonly property bool shouldShow: !hideIfNotDetected || (isReady && (hideIfIdle ? !isPluggedIn : true))

  readonly property var barExtraSegments: buildBarExtraSegments()
  readonly property string barExtraText: barExtraSegments.join(" · ")
  readonly property string verticalBarExtraText: barExtraSegments.join("\n")

  readonly property var tooltipContent: {
    const tick = monitor ? monitor.refreshNonce : refreshNonce;
    if (!isReady || !isPresent) {
      return I18n.tr("battery.no-battery-detected");
    }

    let rows = [];
    const isInternal = selectedDevice.isLaptopBattery;
    if (isInternal) {
      rows.push([I18n.tr("battery.battery-level"), `${percent}%`]);

      let timeText = BatteryService.getTimeRemainingText(selectedDevice);
      if (timeText) {
        const colonIdx = timeText.indexOf(":");
        if (colonIdx >= 0) {
          rows.push([timeText.substring(0, colonIdx).trim(), timeText.substring(colonIdx + 1).trim()]);
        } else {
          rows.push([timeText, ""]);
        }
      }

      let rateText = BatteryService.getRateText(selectedDevice);
      if (!isPluggedIn && rateText) {
        const colonIdx = rateText.indexOf(":");
        if (colonIdx >= 0) {
          rows.push([rateText.substring(0, colonIdx).trim(), rateText.substring(colonIdx + 1).trim()]);
        } else {
          rows.push([rateText, ""]);
        }
      }

      const healthDevice = root.monitor?.healthDevice;
      if (healthDevice && healthDevice.healthSupported) {
        rows.push([I18n.tr("battery.battery-health"), `${Math.round(healthDevice.healthPercentage)}%`]);
      }
    } else if (selectedDevice) {
      let name = BatteryService.getDeviceName(selectedDevice);
      rows.push([name, `${percent}%`]);
    }

    if (isInternal) {
      var external = BatteryService.bluetoothBatteries;
      if (external.length > 0) {
        if (rows.length > 0) {
          rows.push(["---", "---"]);
        }
        for (var j = 0; j < external.length; j++) {
          var dev = external[j];
          var dName = BatteryService.getDeviceName(dev);
          var dPct = BatteryService.getPercentage(dev);
          rows.push([dName, `${dPct}%`]);
        }
      }
    }

    return rows;
  }

  visible: shouldShow
  opacity: shouldShow ? 1.0 : 0.0

  implicitWidth: useGraphicMode ? capsule.width : pill.width
  implicitHeight: useGraphicMode ? capsule.height : pill.height

  NPopupContextMenu {
    id: contextMenu

    model: [
      {
        "label": pluginApi?.tr("menu.settings"),
        "action": "settings",
        "icon": "settings"
      },
    ]

    onTriggered: action => {
      contextMenu.close();
      PanelService.closeContextMenu(screen);

      if (action === "settings" && pluginApi) {
        BarService.openPluginSettings(screen, pluginApi.manifest);
      }
    }
  }

  // ==================== GRAPHIC MODE ====================

  Item {
    id: graphicContent
    visible: root.useGraphicMode
    anchors.centerIn: parent
    implicitWidth: root.isBarVertical ? Math.max(graphicColumn.implicitWidth, verticalExtraText.implicitWidth) : graphicRow.implicitWidth
    implicitHeight: root.isBarVertical ? graphicColumn.implicitHeight : graphicRow.implicitHeight
    width: implicitWidth
    height: implicitHeight

    RowLayout {
      id: graphicRow
      visible: !root.isBarVertical
      anchors.centerIn: parent
      spacing: Style.marginS

      NBattery {
        id: nBattery
        baseSize: ((root.layout?.barHeight ?? Style.getBarHeightForScreen(root.screenName)) / root.capsuleHeight) * Style.fontSizeXXS
        showPercentageText: root.displayMode !== "graphic-clean"
        percentage: root.percent
        ready: root.isReady
        charging: root.isCharging
        charged: root.isCharged
        pluggedIn: root.isPluggedIn
        low: root.isLowBattery
        critical: root.isCriticalBattery
        baseColor: graphicMouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
        textColor: graphicMouseArea.containsMouse ? AtmoColor.mHover : AtmoColor.mSurface
      }

      NText {
        visible: root.barExtraText.length > 0
        text: `· ${root.barExtraText}`
        pointSize: root.layout?.barFontSize ?? Style.getBarFontSizeForScreen(root.screenName)
        font.weight: Style.fontWeightMedium
        color: graphicMouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
      }
    }

    ColumnLayout {
      id: graphicColumn
      visible: root.isBarVertical
      anchors.centerIn: parent
      spacing: Style.marginXS

      NBattery {
        Layout.alignment: Qt.AlignHCenter
        baseSize: ((root.layout?.barHeight ?? Style.getBarHeightForScreen(root.screenName)) / root.capsuleHeight) * Style.fontSizeXXS
        showPercentageText: root.displayMode !== "graphic-clean"
        vertical: true
        percentage: root.percent
        ready: root.isReady
        charging: root.isCharging
        charged: root.isCharged
        pluggedIn: root.isPluggedIn
        low: root.isLowBattery
        critical: root.isCriticalBattery
        baseColor: graphicMouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
        textColor: graphicMouseArea.containsMouse ? AtmoColor.mHover : AtmoColor.mSurface
      }

      NText {
        id: verticalExtraText
        visible: root.verticalBarExtraText.length > 0
        Layout.alignment: Qt.AlignHCenter
        text: root.verticalBarExtraText
        pointSize: Math.max(Style.fontSizeXXS, (root.layout?.barFontSize ?? Style.getBarFontSizeForScreen(root.screenName)) * 0.75)
        font.weight: Style.fontWeightMedium
        color: graphicMouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurface
        horizontalAlignment: Text.AlignHCenter
        lineHeight: 0.85
        lineHeightMode: Text.ProportionalHeight
      }
    }
  }

  Rectangle {
    id: capsule
    visible: root.useGraphicMode
    anchors.centerIn: graphicContent
    z: -1
    width: root.isBarVertical ? root.capsuleHeight : graphicContent.implicitWidth + Style.margin2S
    height: root.isBarVertical ? graphicContent.implicitHeight + Style.margin2S : root.capsuleHeight
    radius: Math.min(Style.radiusL, width / 2)
    color: graphicMouseArea.containsMouse ? AtmoColor.mHover : Style.capsuleColor
    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth

    Behavior on color {
      enabled: !AtmoColor.isTransitioning
      ColorAnimation {
        duration: Style.animationFast
        easing.type: Easing.InOutQuad
      }
    }
  }

  MouseArea {
    id: graphicMouseArea
    visible: root.useGraphicMode
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: {
      if (root.tooltipContent) {
        TooltipService.show(root, root.tooltipContent, (root.layout?.tooltipDirection ?? BarService.getTooltipDirection(root.screen?.name)));
        tooltipRefreshTimer.start();
      }
    }
    onExited: {
      tooltipRefreshTimer.stop();
      TooltipService.hide();
    }
    onClicked: mouse => {
      TooltipService.hide();
      if (mouse.button === Qt.RightButton) {
        PanelService.showContextMenu(contextMenu, graphicContent, screen);
      } else {
        toggleBatteryPanel();
      }
    }
  }

  Timer {
    id: tooltipRefreshTimer
    interval: root.refreshIntervalSeconds * 1000
    repeat: true
    onTriggered: {
      if (graphicMouseArea.containsMouse) {
        TooltipService.updateText(root.tooltipContent);
      }
    }
  }

  // ==================== ICON MODE ====================

  BarPill {
    id: pill
    barLayout: root.layout
    visible: !root.useGraphicMode
    screen: root.screen
    oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
    icon: BatteryService.getIcon(root.percent, root.isCharging, root.isPluggedIn, root.isReady)
    text: iconModeText()
    suffix: iconModeSuffix()
    autoHide: false
    forceOpen: root.isReady && root.displayMode === "icon-always"
    forceClose: root.displayMode === "icon-only" || !root.isReady
    customBackgroundColor: root.isCharging ? AtmoColor.mPrimary : ((root.isLowBattery || root.isCriticalBattery) ? AtmoColor.mError : "transparent")
    customTextIconColor: root.isCharging ? AtmoColor.mOnPrimary : ((root.isLowBattery || root.isCriticalBattery) ? AtmoColor.mOnError : "transparent")
    tooltipText: root.tooltipContent
    onClicked: toggleBatteryPanel()
    onRightClicked: PanelService.showContextMenu(contextMenu, pill, screen)
  }

  Timer {
    interval: root.refreshIntervalSeconds * 1000
    repeat: true
    running: true
    onTriggered: root.refreshNonce++
  }

  // ==================== SHARED ====================

  function buildBarExtraSegments() {
    const tick = root.monitor ? root.monitor.refreshNonce : root.refreshNonce;
    const segments = [];
    if (showPowerInBar) {
      const powerText = formatPower(true, false);
      if (powerText) {
        segments.push(powerText);
      }
    }
    if (showTimeInBar) {
      const timeText = formatRemainingTime();
      if (timeText) {
        segments.push(timeText);
      }
    }
    return segments;
  }

  function iconModeText() {
    const tick = root.monitor ? root.monitor.refreshNonce : root.refreshNonce;
    if (!root.isReady) {
      return "-";
    }

    const extras = root.barExtraSegments;
    if (extras.length > 0 && root.displayMode !== "icon-only") {
      return `${root.percent}% · ${extras.join(" · ")}`;
    }

    return root.percent;
  }

  function iconModeSuffix() {
    if (!root.isReady) {
      return "%";
    }

    return root.barExtraSegments.length > 0 && root.displayMode !== "icon-only" ? "" : "%";
  }

  function formatPower(compact, showUnavailable) {
    return root.monitor?.formatPower(compact, showUnavailable) ?? (showUnavailable ? pluginApi?.tr("common.unavailable") : "");
  }

  function formatRemainingTime() {
    return root.monitor?.formatRelevantTime(false) ?? "";
  }

  function toggleBatteryPanel() {
    if (!pluginApi) {
      return;
    }

    pluginApi.togglePanel(root.screen, root);
  }
}
