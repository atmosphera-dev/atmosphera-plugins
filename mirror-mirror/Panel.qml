import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var mainInstance: pluginApi?.mainInstance

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 400 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 300 * root.theme.uiScaleRatio

  property string selectedSource: ""
  property string selectedDestination: ""
  readonly property var screenModel: Quickshell.screens.map(screen => ({ key: screen.name, name: screen.name }))
  readonly property bool sameSelection: selectedSource && selectedDestination && selectedSource === selectedDestination
  readonly property bool hasEnoughMonitors: screenModel.length >= 2
  readonly property bool controlsLocked: !hasEnoughMonitors

  anchors.fill: parent

  function hasScreen(name) {
    return screenModel.some(screen => screen.key === name);
  }

  function firstScreenName() {
    return screenModel.length > 0 ? screenModel[0].key : "";
  }

  function firstAlternateScreenName(excludedName) {
    for (let i = 0; i < screenModel.length; i++) {
      const screen = screenModel[i];
      if (screen.key !== excludedName) {
        return screen.key;
      }
    }

    return firstScreenName();
  }

  function syncSelections() {
    if (screenModel.length === 0) {
      selectedSource = "";
      selectedDestination = "";
      return;
    }

    if (!hasScreen(selectedSource)) {
      selectedSource = firstScreenName();
    }

    if (!hasEnoughMonitors) {
      selectedDestination = firstScreenName();
      return;
    }

    if (!hasScreen(selectedDestination) || selectedDestination === selectedSource) {
      selectedDestination = firstAlternateScreenName(selectedSource);
    }
  }

  Component.onCompleted: {
    syncSelections();
  }

  onVisibleChanged: {
    if (visible) {
      syncSelections();
    }
  }
  onScreenModelChanged: syncSelections()

  function startMirror() {
    if (!selectedSource || !selectedDestination || selectedSource === selectedDestination) {
      return;
    }
    mainInstance?.startMirror(selectedSource, selectedDestination);
  }

  function stopMirror() {
    mainInstance?.stopMirror();
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginL
      }
      spacing: root.theme.marginM


      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("panel.title")
        pointSize: root.theme.fontSizeL
        font.weight: Font.DemiBold
        color: root.theme.mOnSurface
      }

      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("panel.subtitle")
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }


      NComboBox {
        Layout.fillWidth: true
        label: pluginApi?.tr("panel.source.label")
        description: pluginApi?.tr("panel.source.description")
        model: root.screenModel
        currentKey: root.selectedSource
        enabled: !(mainInstance?.mirroringActive ?? false) && !root.controlsLocked
        onSelected: key => selectedSource = key
      }

      NComboBox {
        Layout.fillWidth: true
        label: pluginApi?.tr("panel.destination.label")
        description: pluginApi?.tr("panel.destination.description")
        model: root.screenModel
        currentKey: root.selectedDestination
        enabled: !(mainInstance?.mirroringActive ?? false) && !root.controlsLocked
        onSelected: key => selectedDestination = key
      }

      NText {
        Layout.fillWidth: true
        visible: root.sameSelection
        text: pluginApi?.tr("panel.validation.sameSelection")
        pointSize: root.theme.fontSizeS
        color: root.theme.mError
      }

      NText {
        Layout.fillWidth: true
        visible: !root.hasEnoughMonitors
        text: pluginApi?.tr("panel.validation.needTwoMonitors")
        pointSize: root.theme.fontSizeS
        color: root.theme.mError
      }

      // No discoveryError needed with Quickshell.screens

      NText {
        Layout.fillWidth: true
        visible: (mainInstance?.lastError ?? "") !== ""
        text: mainInstance?.lastError ?? ""
        pointSize: root.theme.fontSizeS
        color: root.theme.mError
        wrapMode: Text.WordWrap
      }


      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginS

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.actions.start")
          icon: "media-play"
          backgroundColor: root.theme.mPrimary
          textColor: root.theme.mOnPrimary
          enabled: !(mainInstance?.mirroringActive ?? false)
              && !root.controlsLocked
              && root.selectedSource !== ""
              && root.selectedDestination !== ""
              && !root.sameSelection
          onClicked: root.startMirror()
        }
      }

      NButton {
        Layout.fillWidth: true
        visible: mainInstance?.mirroringActive ?? false
        text: pluginApi?.tr("panel.actions.stop")
        icon: "stop"
        backgroundColor: root.theme.mError
        textColor: root.theme.mOnError
        enabled: true
        onClicked: root.stopMirror()
      }
    }
  }
}
