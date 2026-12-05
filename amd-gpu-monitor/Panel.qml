pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: panelContainer.implicitHeight

  readonly property var settingsClient: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property var mon: settingsClient?.observation ?? emptyReadings
  GpuReadings { id: emptyReadings }
  readonly property var cfg: pluginApi?.pluginSettings ?? pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  readonly property bool dataReady: mon?.available ?? false
  readonly property real headerToMetricsGap: 8

  function cfgBool(key, fallback) {
    return cfg[key] !== undefined ? !!cfg[key] : fallback;
  }

  readonly property string iconColorKey: cfg.iconColor !== undefined ? cfg.iconColor : "primary"
  readonly property color graphColor: root.theme.resolveColorKey(iconColorKey === "none" ? "primary" : iconColorKey)

  // Цвета для разных линий графиков (берем из темы)
  readonly property var lineColors: [
    root.theme.mPrimary,
    root.theme.mSecondary,
    root.theme.mTertiary,
    root.theme.resolveColorKey("error"),
    root.theme.resolveColorKey("warning"),
  ]

  function getLineColor(index) {
    return lineColors[index % lineColors.length];
  }

  // Функция для определения цвета на основе процента (75% warning, 90% critical)
  function getThresholdColor(percentValue) {
    if (percentValue >= 90)
      return root.theme.resolveColorKey("error");
    if (percentValue >= 75)
      return root.theme.mTertiary;
    return graphColor;
  }

  // Цвет для температурных датчиков
  function tempGraphColor(sensorType) {
    if (sensorType === "junction")
      return root.theme.mPrimary;
    if (sensorType === "edge")
      return root.theme.mSecondary;
    if (sensorType === "memory")
      return root.theme.mTertiary;
    return graphColor;
  }

  // Цвет для температурных датчиков с учетом предупреждений
  function getTempColor(sensorType) {
    if (!mon)
      return tempGraphColor(sensorType);

    if (sensorType === "junction") {
      if (mon.gpuCritical)
        return root.theme.resolveColorKey("error");
      if (mon.gpuWarning)
        return root.theme.resolveColorKey("warning");
    }

    return tempGraphColor(sensorType);
  }

  function clockMhzLabel(mhz) {
    return mhz > 0 ? `${Math.round(mhz)} MHz` : "—";
  }

  readonly property string displayTempSensor: {
    if (cfgBool("showTempJunction", true))
      return "junction";
    if (cfgBool("showTempEdge", false))
      return "edge";
    if (cfgBool("showTempMemory", false))
      return "memory";
    return "";
  }

  readonly property real displayTemp: {
    if (!mon || displayTempSensor === "")
      return 0;
    if (displayTempSensor === "edge")
      return mon.tempEdge;
    if (displayTempSensor === "memory")
      return mon.tempMemory;
    return mon.tempJunction;
  }

  readonly property string displayClockKey: {
    if (cfgBool("showSclk", true))
      return "sclk";
    if (cfgBool("showMclk", true))
      return "mclk";
    if (cfgBool("showFclk", false))
      return "fclk";
    if (cfgBool("showSocclk", false))
      return "socclk";
    if (cfgBool("showDcefclk", false))
      return "dcefclk";
    return "";
  }

  function clockMhzForKey(key) {
    if (!mon || !key)
      return 0;
    if (key === "mclk")
      return mon.mclkMhz;
    if (key === "fclk")
      return mon.fclkMhz;
    if (key === "socclk")
      return mon.socclkMhz;
    if (key === "dcefclk")
      return mon.dcefclkMhz;
    return mon.sclkMhz;
  }

  readonly property string displayClockValue: mon && displayClockKey !== "" ? clockMhzLabel(clockMhzForKey(displayClockKey)) : "—"

  readonly property string displayVramValue: {
    if (!mon)
      return "—";
    if (cfgBool("showVram", true)) {
      if (mon.vramTotalGb > 0)
        return `${mon.vramUsedGb.toFixed(1)} / ${mon.vramTotalGb.toFixed(1)} GiB`;
      return `${Math.round(mon.vramPercent)}%`;
    }
    if (cfgBool("showVramActivity", false))
      return `${Math.round(mon.vramActivity)}%`;
    return "—";
  }

  property var _registeredClient: null
  property bool _constructed: false
  function syncPoller() {
    if (!_constructed || _registeredClient === settingsClient) return;
    _registeredClient?.unregisterPoller(root);
    _registeredClient = settingsClient;
    _registeredClient?.registerPoller(root);
  }
  onSettingsClientChanged: syncPoller()
  Component.onCompleted: { _constructed = true; syncPoller(); }
  Component.onDestruction: _registeredClient?.unregisterPoller(root)

  NBox {
    id: panelContainer
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: root.theme.marginS
    implicitHeight: mainColumn.implicitHeight + root.theme.marginM * 2
    color: root.theme.mSurface
    border.width: 0
    radius: root.theme.radiusL

    ColumnLayout {
      id: mainColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.theme.marginM
      spacing: headerToMetricsGap

      // Заголовок
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginS

        AtmoIcon {
          icon: "device-desktop-analytics"
          pointSize: 24 * root.theme.uiScaleRatio
          color: root.theme.mOnSurface
        }

        NText {
          text: pluginApi?.tr("panel.title") ?? "AMD GPU Monitor"
          pointSize: root.theme.fontSizeM
          color: root.theme.mOnSurface
        }

        Item { Layout.fillWidth: true }

        NText {
          text: mon ? mon.productName : "—"
          pointSize: root.theme.fontSizeXS
          color: root.theme.mOnSurfaceVariant
        }
      }

      NBox {
        id: errorBox
        visible: !dataReady
        Layout.fillWidth: true
        implicitHeight: errorCol.implicitHeight + root.theme.marginM * 2
        color: root.theme.resolveColorKey("errorContainer")
        border.color: root.theme.resolveColorKey("error")
        border.width: 1
        radius: root.theme.radiusM

        ColumnLayout {
          id: errorCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginS

          NText {
            text: pluginApi?.tr("panel.unavailable") ?? "GPU data unavailable"
            pointSize: root.theme.fontSizeS
            color: root.theme.resolveColorKey("onErrorContainer")
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
          }

          NText {
            text: mon?.lastError || pluginApi?.tr("panel.check_rocm") || ""
            pointSize: root.theme.fontSizeXS
            color: root.theme.resolveColorKey("onErrorContainer")
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
          }
        }
      }

      // Основные метрики
      ColumnLayout {
        visible: dataReady
        Layout.fillWidth: true
        spacing: root.theme.marginM

        // GPU Use
        MetricCard {
          theme: root.theme
          id: gpuUseCard
          cardIcon: "activity"
          cardTitle: pluginApi?.tr("metrics.gpu_use") ?? "GPU Use"
          displayValue: mon ? `${Math.round(mon.gpuUse)}%` : "—"
          displayColor: getThresholdColor(mon?.gpuUse ?? 0)
          graphValues: mon ? mon.gpuUseHistory : []
          graphMin: 0
          graphMax: 100
          pollMs: mon ? mon.pollIntervalMs : 1000

          readonly property bool _isVisible: cfgBool("showGpuUse", true)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // Temperatures (Grouped)
        GroupedMetricCard {
          theme: root.theme
          id: tempCard
          cardIcon: "flame"
          cardTitle: pluginApi?.tr("metrics.temperature") ?? "Temperature"
          displayValue: mon && displayTempSensor !== "" ? `${Math.round(displayTemp)}°C` : "—"
          displayColor: getTempColor(displayTempSensor || "junction")
          graphMin: 0 // Явно задаем минимум для температур
          graphMax: 100 // Фиксированный максимум для температур
          pollMs: mon ? mon.pollIntervalMs : 1000
          lines: [
            {
              visible: cfgBool("showTempJunction", true),
              values: mon ? mon.tempJunctionHistory : [],
              color: tempGraphColor("junction"),
              isPrimary: displayTempSensor === "junction",
              label: pluginApi?.tr("temp.junction") ?? "Junction"
            },
            {
              visible: cfgBool("showTempEdge", false),
              values: mon ? mon.tempEdgeHistory : [],
              color: tempGraphColor("edge"),
              isPrimary: displayTempSensor === "edge",
              label: pluginApi?.tr("temp.edge") ?? "Edge"
            },
            {
              visible: cfgBool("showTempMemory", false),
              values: mon ? mon.tempMemoryHistory : [],
              color: tempGraphColor("memory"),
              isPrimary: displayTempSensor === "memory",
              label: pluginApi?.tr("temp.memory") ?? "Memory"
            }
          ]

          readonly property bool _isVisible: cfgBool("showTempJunction", true) || cfgBool("showTempEdge", false) || cfgBool("showTempMemory", false)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // VRAM (Grouped: VRAM Usage + VRAM Activity)
        GroupedMetricCard {
          theme: root.theme
          id: vramCard
          cardIcon: "database"
          cardTitle: pluginApi?.tr("metrics.vram") ?? "VRAM"
          displayValue: displayVramValue
          displayColor: graphColor
          graphMin: 0
          graphMax: 100
          pollMs: mon ? mon.pollIntervalMs : 1000
          lines: [
            {
              visible: cfgBool("showVram", true),
              values: mon ? mon.vramHistory : [],
              color: graphColor,
              isPrimary: cfgBool("showVram", true),
              label: pluginApi?.tr("vram.usage") ?? "Usage"
            },
            {
              visible: cfgBool("showVramActivity", false),
              values: mon ? mon.vramActivityHistory : [],
              color: getLineColor(1),
              isPrimary: !cfgBool("showVram", true) && cfgBool("showVramActivity", false),
              label: pluginApi?.tr("vram.activity") ?? "Activity"
            }
          ]

          readonly property bool _isVisible: cfgBool("showVram", true) || cfgBool("showVramActivity", false)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // Fan Speed
        MetricCard {
          theme: root.theme
          id: fanSpeedCard
          cardIcon: "car-fan"
          cardTitle: pluginApi?.tr("metrics.fan_speed") ?? "Fan Speed"
          displayValue: mon ? `${Math.round(mon.fanSpeed)}%` : "—"
          displayColor: graphColor
          graphValues: mon ? mon.fanSpeedHistory : []
          graphMin: 0
          graphMax: 100
          pollMs: mon ? mon.pollIntervalMs : 1000

          readonly property bool _isVisible: cfgBool("showFanSpeed", false)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // Power
        MetricCard {
          theme: root.theme
          id: powerCard
          cardIcon: "bolt"
          cardTitle: pluginApi?.tr("metrics.power") ?? "Power"
          displayValue: mon ? `${mon.powerWatts.toFixed(0)} W` : "—"
          displayColor: graphColor
          graphValues: mon ? mon.powerHistory : []
          graphMin: 0
          graphMax: mon ? Math.max(50, mon.powerGraphMax ?? 300) : 300
          pollMs: mon ? mon.pollIntervalMs : 1000

          readonly property bool _isVisible: cfgBool("showPower", true)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // Clocks (Grouped: SCLK, MCLK, FCLK, SOCCLK, DCEFLK)
        GroupedMetricCard {
          theme: root.theme
          id: clocksCard
          cardIcon: "clock"
          cardTitle: pluginApi?.tr("metrics.clock_speeds") ?? "Clock speeds"
          displayValue: displayClockValue
          displayColor: graphColor
          graphMin: 0
          graphMax: mon ? Math.max(
            100,
            cfgBool("showSclk", true) ? mon.historyMax(mon.sclkHistory, 100) : 0,
            cfgBool("showMclk", true) ? mon.historyMax(mon.mclkHistory, 100) : 0,
            cfgBool("showFclk", false) ? mon.historyMax(mon.fclkHistory, 100) : 0,
            cfgBool("showSocclk", false) ? mon.historyMax(mon.socclkHistory, 100) : 0,
            cfgBool("showDcefclk", false) ? mon.historyMax(mon.dcefclkHistory, 100) : 0
          ) : 100
          pollMs: mon ? mon.pollIntervalMs : 1000
          lines: [
            {
              visible: cfgBool("showSclk", true),
              values: mon ? mon.sclkHistory : [],
              color: graphColor,
              isPrimary: displayClockKey === "sclk",
              label: pluginApi?.tr("clocks.sclk") ?? "SCLK"
            },
            {
              visible: cfgBool("showMclk", true),
              values: mon ? mon.mclkHistory : [],
              color: getLineColor(1),
              isPrimary: displayClockKey === "mclk",
              label: pluginApi?.tr("clocks.mclk") ?? "MCLK"
            },
            {
              visible: cfgBool("showFclk", false),
              values: mon ? mon.fclkHistory : [],
              color: getLineColor(2),
              isPrimary: displayClockKey === "fclk",
              label: pluginApi?.tr("clocks.fclk") ?? "FCLK"
            },
            {
              visible: cfgBool("showSocclk", false),
              values: mon ? mon.socclkHistory : [],
              color: getLineColor(3),
              isPrimary: displayClockKey === "socclk",
              label: pluginApi?.tr("clocks.socclk") ?? "SOCCLK"
            },
            {
              visible: cfgBool("showDcefclk", false),
              values: mon ? mon.dcefclkHistory : [],
              color: getLineColor(4),
              isPrimary: displayClockKey === "dcefclk",
              label: pluginApi?.tr("clocks.dcefclk") ?? "DCEFCLK"
            }
          ]

          readonly property bool _isVisible: cfgBool("showSclk", true) || cfgBool("showMclk", true) || cfgBool("showFclk", false) || cfgBool("showSocclk", false) || cfgBool("showDcefclk", false)
          visible: _isVisible
          Layout.fillWidth: true
        }

        // VRAM Activity (Separate Card if needed)
        MetricCard {
          theme: root.theme
          id: vramActivityCard
          cardIcon: "chart-line"
          cardTitle: pluginApi?.tr("metrics.vram_activity") ?? "VRAM Activity"
          displayValue: mon ? `${Math.round(mon.vramActivity)}%` : "—"
          displayColor: getLineColor(1)
          graphValues: mon ? mon.vramActivityHistory : []
          graphMin: 0
          graphMax: 100
          pollMs: mon ? mon.pollIntervalMs : 1000

          readonly property bool _isVisible: cfgBool("showVramActivity", false) && !cfgBool("showVram", true)
          visible: _isVisible
          Layout.fillWidth: true
        }
      }
    }
  }

  // Компонент для одиночных метрик
  component MetricCard: NBox {
    property var theme
    id: card

    property string cardIcon: ""
    property string cardTitle: ""
    property string displayValue: ""
    property color displayColor: card.theme.mPrimary
    property var graphValues: []
    property real graphMin: 0
    property real graphMax: 100
    property int pollMs: 1000

    Layout.preferredHeight: (100 + 8) * card.theme.uiScaleRatio

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: card.theme.marginS
      anchors.bottomMargin: card.theme.radiusM
      spacing: card.theme.marginXS

      RowLayout {
        Layout.fillWidth: true
        spacing: card.theme.marginXS

        AtmoIcon {
          icon: card.cardIcon
          pointSize: card.theme.fontSizeXS
          color: card.displayColor
        }

        NText {
          text: card.cardTitle
          pointSize: card.theme.fontSizeXS
          color: card.theme.mOnSurfaceVariant
        }

        Item {
          Layout.fillWidth: true
        }

        NText {
          text: card.displayValue
          pointSize: card.theme.fontSizeXS
          color: card.displayColor
          font.family: Settings.data.ui.fontFixed
        }
      }

      NGraph {
        id: singleGraph
        Layout.fillWidth: true
        Layout.preferredHeight: 48 * card.theme.uiScaleRatio
        values: card.graphValues
        minValue: card.graphMin
        maxValue: card.graphMax
        color: card.displayColor
        strokeWidth: Math.max(1, card.theme.uiScaleRatio)
        fill: true
        fillOpacity: 0.15
        updateInterval: card.pollMs
        animateScale: true
      }
    }
  }

  // Компонент для группированных метрик с несколькими линиями
  component GroupedMetricCard: NBox {
    property var theme
    id: groupedCard

    property string cardIcon: ""
    property string cardTitle: ""
    property string displayValue: ""
    property color displayColor: groupedCard.theme.mPrimary
    property real graphMin: 0
    property real graphMax: 100
    property int pollMs: 1000
    
    // Массив объектов, описывающих линии графика: { visible, values, color, isPrimary }
    property var lines: []

    Layout.preferredHeight: (138) * groupedCard.theme.uiScaleRatio

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: groupedCard.theme.marginS
      anchors.bottomMargin: groupedCard.theme.radiusM
      spacing: groupedCard.theme.marginXS

      RowLayout {
        Layout.fillWidth: true
        spacing: groupedCard.theme.marginXS

        AtmoIcon {
          icon: groupedCard.cardIcon
          pointSize: groupedCard.theme.fontSizeXS
          color: groupedCard.displayColor
        }

        NText {
          text: groupedCard.cardTitle
          pointSize: groupedCard.theme.fontSizeXS
          color: groupedCard.theme.mOnSurfaceVariant
        }

        Item {
          Layout.fillWidth: true
        }

        NText {
          text: groupedCard.displayValue
          pointSize: groupedCard.theme.fontSizeXS
          color: groupedCard.displayColor
          font.family: Settings.data.ui.fontFixed
        }
      }

      // Подписи линий
      RowLayout {
        Layout.fillWidth: true
        spacing: groupedCard.theme.marginM

        Repeater {
          model: groupedCard.lines.length

          NText {
            required property int index

            visible: groupedCard.lines[index].visible
            text: groupedCard.lines[index].label ?? ""
            pointSize: groupedCard.theme.fontSizeXS
            color: groupedCard.lines[index].color
            font.family: Settings.data.ui.fontFixed
          }
        }
      }

      // Контейнер для наложенных графиков
      Item {
        id: graphContainer
        Layout.fillWidth: true
        Layout.preferredHeight: 48 * groupedCard.theme.uiScaleRatio

        Repeater {
          model: groupedCard.lines.length

          NGraph {
            required property int index

            anchors.fill: parent
            visible: groupedCard.lines[index].visible
            values: groupedCard.lines[index].values
            minValue: groupedCard.graphMin
            maxValue: groupedCard.graphMax
            color: groupedCard.lines[index].color
            strokeWidth: Math.max(1, groupedCard.theme.uiScaleRatio)
            fill: groupedCard.lines[index].isPrimary // Заполняем только основную линию
            fillOpacity: 0.15
            updateInterval: groupedCard.pollMs
            animateScale: true
            z: groupedCard.lines[index].isPrimary ? 1 : 0 // Основная линия сверху
          }
        }
      }
    }
  }
}
