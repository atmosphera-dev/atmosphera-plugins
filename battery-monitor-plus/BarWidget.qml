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
  readonly property var theme: pluginApi?.theme ?? null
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
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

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
      spacing: root.theme.marginS

      NBattery {
        id: nBattery
        baseSize: ((root.layout?.barHeight ?? root.theme.getBarHeightForScreen(root.screenName)) / root.capsuleHeight) * root.theme.fontSizeXXS
        showPercentageText: root.displayMode !== "graphic-clean"
        percentage: root.percent
        ready: root.isReady
        charging: root.isCharging
        charged: root.isCharged
        pluggedIn: root.isPluggedIn
        low: root.isLowBattery
        critical: root.isCriticalBattery
        baseColor: graphicMouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        textColor: graphicMouseArea.containsMouse ? root.theme.mHover : root.theme.mSurface
      }

      NText {
        visible: root.barExtraText.length > 0
        text: `· ${root.barExtraText}`
        pointSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(root.screenName)
        font.weight: root.theme.fontWeightMedium
        color: graphicMouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
      }
    }

    ColumnLayout {
      id: graphicColumn
      visible: root.isBarVertical
      anchors.centerIn: parent
      spacing: root.theme.marginXS

      NBattery {
        Layout.alignment: Qt.AlignHCenter
        baseSize: ((root.layout?.barHeight ?? root.theme.getBarHeightForScreen(root.screenName)) / root.capsuleHeight) * root.theme.fontSizeXXS
        showPercentageText: root.displayMode !== "graphic-clean"
        vertical: true
        percentage: root.percent
        ready: root.isReady
        charging: root.isCharging
        charged: root.isCharged
        pluggedIn: root.isPluggedIn
        low: root.isLowBattery
        critical: root.isCriticalBattery
        baseColor: graphicMouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        textColor: graphicMouseArea.containsMouse ? root.theme.mHover : root.theme.mSurface
      }

      NText {
        id: verticalExtraText
        visible: root.verticalBarExtraText.length > 0
        Layout.alignment: Qt.AlignHCenter
        text: root.verticalBarExtraText
        pointSize: Math.max(root.theme.fontSizeXXS, (root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(root.screenName)) * 0.75)
        font.weight: root.theme.fontWeightMedium
        color: graphicMouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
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
    width: root.isBarVertical ? root.capsuleHeight : graphicContent.implicitWidth + root.theme.margin2S
    height: root.isBarVertical ? graphicContent.implicitHeight + root.theme.margin2S : root.capsuleHeight
    radius: Math.min(root.theme.radiusL, width / 2)
    color: graphicMouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Behavior on color {
      enabled: !root.theme.isTransitioning
      ColorAnimation {
        duration: root.theme.animationFast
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
        root.pluginApi?.showTooltip?.(root, root.tooltipContent);
        tooltipRefreshTimer.start();
      }
    }
    onExited: {
      tooltipRefreshTimer.stop();
      root.pluginApi?.hideTooltip?.(root);
    }
    onClicked: mouse => {
      root.pluginApi?.hideTooltip?.(root);
      if (mouse.button === Qt.RightButton) {
        root.pluginApi?.showContextMenu(graphicContent, []);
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
        root.pluginApi?.updateTooltip?.(root, root.tooltipContent);
      }
    }
  }

  // ==================== ICON MODE ====================

  BarPill {
    id: pill
    tooltipApi: root.pluginApi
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
    customBackgroundColor: root.isCharging ? root.theme.mPrimary : ((root.isLowBattery || root.isCriticalBattery) ? root.theme.mError : "transparent")
    customTextIconColor: root.isCharging ? root.theme.mOnPrimary : ((root.isLowBattery || root.isCriticalBattery) ? root.theme.mOnError : "transparent")
    tooltipText: root.tooltipContent
    onClicked: toggleBatteryPanel()
    onRightClicked: root.pluginApi?.showContextMenu(pill, [])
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
