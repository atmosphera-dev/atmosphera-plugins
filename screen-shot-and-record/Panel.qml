import QtQuick
import QtQuick.Layouts
import qs.Widgets
import Quickshell.Io
import qs.Services.UI

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null

  // SmartPanel properties (required for panel behavior)
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  // Preferred dimensions
  property real contentPreferredWidth: panelContainer.implicitWidth + root.theme.marginM * 2
  property real contentPreferredHeight: panelContainer.implicitHeight + root.theme.marginM * 2

  property var mainInstance: pluginApi?.mainInstance

  anchors.fill: parent

  property bool recording: false

  property string target: ""
  property var admittedPolicy: null

  function requestCapture(target) {
    const policy = mainInstance?.capturePolicy(pluginApi?.settingsContext)
    if (!policy) return
    admittedPolicy = policy
    root.target = target
    pluginApi.closePanel(pluginApi.panelOpenScreen)
  }

  Component.onDestruction: {
    if (target != ""){
      mainInstance?.openAdmitted(target, admittedPolicy)
    }
  }

    Process {
        id: checkRecordingProc
        command: ["pidof", "wf-recorder"]
        running: true
        onExited: (exitCode) => {
            if (exitCode === 0) {
                root.recording = true;
            }
        }
    }

  NBox {
      id: panelContainer

      anchors.centerIn: parent

      implicitWidth: Math.max(titleRow.implicitWidth, buttonColumn.implicitWidth) + root.theme.marginM * 2
      implicitHeight: mainLayout.implicitHeight + root.theme.marginM * 2

      ColumnLayout {
          id: mainLayout
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
              id: titleRow
              Layout.fillWidth: true
              spacing: root.theme.marginS

              AtmoIcon {
                  icon: "screenshot"
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mPrimary
              }

              NText {
                  text: pluginApi?.tr("panel.title")
                  pointSize: root.theme.fontSizeL
                  font.weight: root.theme.fontWeightBold
                  color: root.theme.mOnSurface
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
              }
          }

          ColumnLayout {
              id: buttonColumn
              Layout.fillWidth: true
              spacing: root.theme.marginS

              NButton {
                  icon: "screenshot"
                  text: pluginApi?.tr("panel.target.screenshot")
                  backgroundColor: root.theme.mPrimary
                  textColor: root.theme.mOnPrimary
                  Layout.fillWidth: true
                  onClicked: {
                      root.requestCapture("screenshot")
                  }
              }
              NButton {
                  icon: "text-recognition"
                  text: pluginApi?.tr("panel.target.ocr")
                  backgroundColor: root.theme.mPrimary
                  textColor: root.theme.mOnPrimary
                  Layout.fillWidth: true
                  onClicked: {
                      root.requestCapture("ocr")
                  }
              }
              NButton {
                  icon: "photo-search"
                  text: pluginApi?.tr("panel.target.search")
                  backgroundColor: root.theme.mPrimary
                  textColor: root.theme.mOnPrimary
                  Layout.fillWidth: true
                  onClicked: {
                      root.requestCapture("search")
                  }
              }
              NButton {
                  icon: "camera"
                  text: pluginApi?.tr("panel.target.record")
                  backgroundColor: root.theme.mPrimary
                  textColor: root.theme.mOnPrimary
                  Layout.fillWidth: true
                  visible: !root.recording
                  onClicked: {
                      root.requestCapture("record")
                  }
              }
              NButton {
                  icon: "camera-spark"
                  text: pluginApi?.tr("panel.target.recordsound")
                  backgroundColor: root.theme.mPrimary
                  textColor: root.theme.mOnPrimary
                  Layout.fillWidth: true
                  visible: !root.recording
                  onClicked: {
                      root.requestCapture("recordsound")
                  }
              }
              NButton {
                  icon: "close"
                  text: pluginApi?.tr("panel.target.stop")
                  backgroundColor: root.theme.mError
                  textColor: root.theme.mOnError
                  Layout.fillWidth: true
                  visible: root.recording
                  onClicked: {
                      mainInstance?.stopRecording(pluginApi.settingsContext)
                      pluginApi.closePanel(pluginApi.panelOpenScreen)
                  }
              }
          }
      }
  }
}
