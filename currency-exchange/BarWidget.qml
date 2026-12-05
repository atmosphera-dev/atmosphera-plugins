import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Bar orientation
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screen?.name)
  readonly property int capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)

  // Configuration
  property var cfg: pluginApi?.pluginSettings || ({})
  readonly property real visualContentWidth: {
    var iconWidth = root.theme.toOdd(capsuleHeight * 0.4);
    if (displayMode === "icon") {
      return iconWidth + root.theme.marginM * 2;
    }
    var textWidth = rateText.implicitWidth + root.theme.marginM;
    if (displayMode === "compact") {
      return iconWidth + textWidth + root.theme.marginM * 2;
    }
    // full mode
    return iconWidth + textWidth + root.theme.marginM * 2;
  }
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  // Settings
  readonly property string displayMode: cfg.widgetDisplayMode || defaults.widgetDisplayMode || "icon"

  // Display text based on mode
  readonly property string displayText: {
    if (!main)
      return "--";
    if (loading)
      return "...";
    if (!loaded || rate === 0)
      return "--";
    // compact mode
    if (displayMode === "compact") {
      return main.formatNumber(rate);
    }
    // full mode
    return "1 " + fromCurrency + " = " + main.formatNumber(rate) + " " + toCurrency;
  }
  readonly property string fromCurrency: cfg.sourceCurrency || defaults.sourceCurrency || "USD"
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property bool loaded: main?.loaded || false

  // State from Main.qml
  readonly property bool loading: main?.loading || false

  // One Main-owned client for this runtime context, shared across its views.
  readonly property var main: pluginApi?.mainInstance && pluginApi?.settingsContext ? pluginApi.mainInstance.settingsConsumerFor(pluginApi.settingsContext) : null

  // Required properties injected by PluginBarWidgetSlot
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  readonly property real rate: main ? main.getRate(fromCurrency, toCurrency) : 0
  property ShellScreen screen
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0
  readonly property string toCurrency: cfg.targetCurrency || defaults.targetCurrency || "EUR"
  readonly property string tooltipText: {
    if (!main)
      return pluginApi?.tr("widget.error") || "Could not load rates, check your internet connection.";
    if (loading)
      return pluginApi?.tr("widget.loading") || "Loading exchange rates...";
    if (!loaded)
      return pluginApi?.tr("widget.error") || "Could not load rates, check your internet connection.";
    var rateStr = pluginApi?.tr("widget.rate_format", { from: fromCurrency, rate: main.formatNumber(rate), to: toCurrency }) || ("1 " + fromCurrency + " = " + main.formatNumber(rate) + " " + toCurrency);
    var clickStr = pluginApi?.tr("widget.click_to_open") || "Click to open converter";
    return rateStr + "\n" + clickStr;
  }
  property string widgetId: ""

  readonly property real contentWidth: isVertical ? capsuleHeight : visualContentWidth
  readonly property real contentHeight: capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // Fetch rates on load
  Component.onCompleted: {
    if (main) {
      main.fetchRates();
    }
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusM
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    // Horizontal layout
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: root.theme.marginS
      anchors.rightMargin: root.theme.marginS
      spacing: root.theme.marginS
      visible: !isVertical

      // Loading spinner
      AtmoIcon {
        Layout.alignment: Qt.AlignVCenter
        color: root.theme.mOnSurfaceVariant
        icon: "loader"
        visible: loading

        RotationAnimator on rotation {
          duration: 1000
          from: 0
          loops: Animation.Infinite
          to: 360
        }
      }
      AtmoIcon {
        Layout.alignment: Qt.AlignVCenter
        applyUiScale: false
        icon: "currency-dollar"
        visible: !loading
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
      }
      NText {
        id: rateText

        Layout.alignment: Qt.AlignVCenter
        applyUiScale: false
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        font.weight: Font.Medium
        pointSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screen?.name)
        text: displayText
        visible: displayMode !== "icon"
      }
    }

    // Vertical layout - icon only option
    ColumnLayout {
      anchors.fill: parent
      spacing: root.theme.marginS
      visible: isVertical

      // Loading spinner
      AtmoIcon {
        Layout.alignment: Qt.AlignVCenter
        color: root.theme.mOnSurfaceVariant
        icon: "loader"
        visible: loading

        RotationAnimator on rotation {
          duration: 1000
          from: 0
          loops: Animation.Infinite
          to: 360
        }
      }
      AtmoIcon {
        Layout.alignment: Qt.AlignHCenter
        icon: "currency-dollar"
        visible: !loading
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
      }
    }
  }

  // Mouse interaction
  MouseArea {
    id: mouseArea
    acceptedButtons: Qt.LeftButton
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true

    onClicked: {
      if (pluginApi) {
        pluginApi.openPanel(screen, this);
      }
    }
    onEntered: {
      root.pluginApi?.showTooltip?.(root, tooltipText);
    }
    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
  }
}
