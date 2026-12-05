import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var mainInstance: pluginApi?.mainInstance ?? null
  readonly property var settingsConsumer: pluginApi?.settingsContext?.current() ? mainInstance?.settingsConsumerFor(pluginApi.settingsContext) : null
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true
  property real contentPreferredWidth: Math.round(Math.max(720, Math.min(1800, Number(cfg.panelWidth ?? defaults.panelWidth ?? 1200))) * root.theme.uiScaleRatio)
  property real contentPreferredHeight: Math.round(Math.max(560, Number(cfg.panelHeight ?? defaults.panelHeight ?? 760)) * root.theme.uiScaleRatio)

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  property string valueHost: cfg.host ?? defaults.host ?? ""
  property int valuePort: cfg.port ?? defaults.port ?? 22
  property string valueUser: cfg.user ?? defaults.user ?? ""
  property string valuePassword: ""
  property int terminalCols: cfg.terminalCols ?? defaults.terminalCols ?? 180
  property int terminalRows: cfg.terminalRows ?? defaults.terminalRows ?? 32
  property int terminalFontSize: cfg.terminalFontSize ?? defaults.terminalFontSize ?? 11

  function doConnect() {
    root.settingsConsumer?.connect(
      root.pluginApi,
      root.valueHost,
      root.valuePort,
      root.valueUser,
      root.valuePassword,
      root.terminalRows,
      root.terminalCols
    );
    root.valuePassword = "";
    passwordInput.text = "";
  }

  onSettingsConsumerChanged: settingsConsumer?.activate(pluginApi)
  Component.onCompleted: settingsConsumer?.activate(pluginApi)

  Connections {
    target: pluginApi ? pluginApi.pluginSettings : null
    function refresh() {
      root.cfg = pluginApi?.pluginSettings || ({});
      root.valueHost = cfg.host ?? defaults.host ?? "";
      root.valuePort = cfg.port ?? defaults.port ?? 22;
      root.valueUser = cfg.user ?? defaults.user ?? "";
      root.terminalCols = cfg.terminalCols ?? defaults.terminalCols ?? 180;
      root.terminalRows = cfg.terminalRows ?? defaults.terminalRows ?? 32;
      root.terminalFontSize = cfg.terminalFontSize ?? defaults.terminalFontSize ?? 11;
    }
    function onHostChanged() {refresh();}
    function onPortChanged() {refresh();}
    function onUserChanged() {refresh();}
    function onTerminalColsChanged() {refresh();}
    function onTerminalRowsChanged() {refresh();}
    function onTerminalFontSizeChanged() {refresh();}
  }

  ColumnLayout {
    id: panelContainer
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginM

    NBox {
      Layout.fillWidth: true
      implicitHeight: headerRow.implicitHeight + root.theme.margin2M

      RowLayout {
        id: headerRow
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginM

        Image {
          property real iconSize: Math.round(root.theme.baseWidgetSize * 0.8)

          Layout.preferredWidth: iconSize
          Layout.preferredHeight: iconSize
          source: Qt.resolvedUrl("assets/hermesagent.svg")
          sourceSize.width: iconSize
          sourceSize.height: iconSize
          fillMode: Image.PreserveAspectFit
          smooth: true
          mipmap: true
          opacity: root.settingsConsumer?.sessionActive ? 1.0 : 0.72
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXXS

          NText {
            Layout.fillWidth: true
            text: pluginApi?.tr("panel.title")
            pointSize: root.theme.fontSizeL
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
          }

          NText {
            Layout.fillWidth: true
            text: root.settingsConsumer?.statusText ?? ""
            pointSize: root.theme.fontSizeS
            color: root.settingsConsumer?.lastError ? root.theme.mError : root.theme.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          visible: root.settingsConsumer?.sessionActive ?? false
          baseSize: root.theme.baseWidgetSize * 0.8
          icon: "power"
          tooltipText: pluginApi?.tr("panel.disconnect")
          colorFg: root.theme.mError
          onClicked: root.settingsConsumer?.disconnect()
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          baseSize: root.theme.baseWidgetSize * 0.8
          icon: "settings"
          tooltipText: pluginApi?.tr("panel.settings")
          onClicked: pluginApi?.openSettings(root)
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          baseSize: root.theme.baseWidgetSize * 0.8
          icon: "close"
          tooltipText: pluginApi?.tr("panel.close")
          onClicked: pluginApi?.closePanel(pluginApi?.panelOpenScreen)
        }
      }
    }

    NBox {
      Layout.fillWidth: true
      visible: !root.settingsConsumer?.sessionActive
      implicitHeight: connectColumn.implicitHeight + root.theme.margin2M

      ColumnLayout {
        id: connectColumn
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginM

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM

          NTextInput {
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.host.label")
            placeholderText: pluginApi?.tr("panel.host.placeholder")
            text: root.valueHost
            enabled: !root.settingsConsumer?.sessionActive
            onTextChanged: root.valueHost = text
            onAccepted: root.doConnect()
          }

          NTextInput {
            tooltipApi: root.pluginApi
            Layout.preferredWidth: Math.round(100 * root.theme.uiScaleRatio)
            label: pluginApi?.tr("panel.port.label")
            placeholderText: pluginApi?.tr("panel.port.placeholder")
            text: String(root.valuePort)
            enabled: !root.settingsConsumer?.sessionActive
            inputMethodHints: Qt.ImhDigitsOnly
            onTextChanged: root.valuePort = Math.max(1, Math.min(65535, Number(text || 22)))
            onAccepted: root.doConnect()
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM

          NTextInput {
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.user.label")
            placeholderText: pluginApi?.tr("panel.user.placeholder")
            text: root.valueUser
            enabled: !root.settingsConsumer?.sessionActive
            onTextChanged: root.valueUser = text
            onAccepted: root.doConnect()
          }

          NTextInput {
            id: passwordInput
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            label: pluginApi?.tr("panel.password.label")
            placeholderText: pluginApi?.tr("panel.password.placeholder")
            enabled: !root.settingsConsumer?.sessionActive
            inputItem.echoMode: TextInput.Password
            onTextChanged: root.valuePassword = text
            onAccepted: root.doConnect()
          }
        }

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.connect")
          icon: "plug-connected"
          enabled: root.valueHost.length > 0 && root.valueUser.length > 0
          onClicked: root.doConnect()
        }
      }
    }

    NBox {
      Layout.fillWidth: true
      Layout.fillHeight: true
      visible: root.settingsConsumer?.sessionActive ?? false

      TerminalView {
        theme: root.theme
        id: terminalView
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        cols: root.terminalCols
        rows: root.terminalRows
        fontSize: root.terminalFontSize
        session: root.settingsConsumer
        rawText: root.settingsConsumer?.terminalBuffer ?? ""
        sessionActive: root.settingsConsumer?.sessionActive ?? false
        onInput: function(text) { root.settingsConsumer?.send(text); }
      }
    }
  }

  onVisibleChanged: {
    if (visible && root.settingsConsumer?.sessionActive)
      Qt.callLater(function() { terminalView.focusTerminal(); });
  }
}
