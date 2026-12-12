// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Brightness/BrightnessPanel.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets

Item {
  id: root

  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight
  readonly property real contentPreferredHeight: mainColumn.implicitHeight + theme.margin2L


  readonly property bool applyToAllMonitors: pluginApi.pluginSettings?.applyToAllMonitors ?? false

  property real globalBrightness: 0
  property bool globalBrightnessChanging: false
  property int globalBrightnessCapableMonitors: 0

  function getIcon(brightness) {
    return brightness <= 0.5 ? "brightness-low" : "brightness-high";
  }

  function getControllableMonitors() {
    var monitors = BrightnessService.monitors || [];
    return monitors.filter(m => m && m.brightnessControlAvailable);
  }

  function updateGlobalBrightness() {
    var monitors = getControllableMonitors();
    root.globalBrightnessCapableMonitors = monitors.length;

    if (root.globalBrightnessChanging)
      return;

    if (monitors.length === 0) {
      root.globalBrightness = 0;
      return;
    }

    var total = 0;
    monitors.forEach(m => {
      var brightnessValue = isNaN(m.brightness) ? 0 : m.brightness;
      total += brightnessValue;
    });
    root.globalBrightness = total / monitors.length;
  }

  function applyGlobalBrightness(value) {
    var monitors = BrightnessService.monitors || [];
    monitors.forEach(m => {
      if (m && m.brightnessControlAvailable) {
        m.setBrightness(value);
      }
    });
  }

  Component.onCompleted: updateGlobalBrightness()

  Connections {
    target: BrightnessService
    function onMonitorBrightnessChanged(monitor, newBrightness) {
      root.updateGlobalBrightness();
    }
    function onMonitorsChanged() {
      root.updateGlobalBrightness();
    }
    function onDdcMonitorsChanged() {
      root.updateGlobalBrightness();
    }
  }

  ColumnLayout {
    id: mainColumn
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginM

    // HEADER
    NBox {
      Layout.fillWidth: true
      implicitHeight: headerRow.implicitHeight + root.theme.margin2M

      RowLayout {
        id: headerRow
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginM

        AtmoIcon {
          icon: Icon.settingsDisplay
          pointSize: root.theme.fontSizeXXL
          color: root.theme.mPrimary
        }

        NText {
          text: I18n.tr("panels.display.title")
          pointSize: root.theme.fontSizeL
          font.weight: root.theme.fontWeightBold
          color: root.theme.mOnSurface
          Layout.fillWidth: true
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.close
          tooltipText: I18n.tr("common.close")
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: {
            root.pluginApi.closePanel(root.screen);
          }
        }
      }
    }

    NScrollView {
      id: brightnessScrollView
      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      contentWidth: availableWidth
      reserveScrollbarSpace: false
      gradientColor: root.theme.mSurface

      // AudioService Devices
      ColumnLayout {
        spacing: root.theme.marginM
        width: brightnessScrollView.availableWidth

        NBox {
          Layout.fillWidth: true
          visible: root.globalBrightnessCapableMonitors > 1 && root.applyToAllMonitors
          implicitHeight: globalBrightnessContent.implicitHeight + (root.theme.marginXL)

          ColumnLayout {
            id: globalBrightnessContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginS

            NLabel {
              label: I18n.tr("panels.display.monitors-global-brightness-label")
              description: I18n.tr("panels.display.monitors-global-brightness-description")
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              AtmoIcon {
                icon: root.getIcon(root.globalBrightness)
                pointSize: root.theme.fontSizeXL
                color: root.theme.mOnSurface
              }

              NValueSlider {
                tooltipApi: root.pluginApi
                id: globalBrightnessSlider
                from: 0
                to: 1
                value: root.globalBrightness
                stepSize: 0.01
                enabled: root.globalBrightnessCapableMonitors > 0
                onMoved: value => {
                  root.globalBrightness = value;
                  root.applyGlobalBrightness(value);
                }
                onPressedChanged: (pressed, value) => {
                  root.globalBrightnessChanging = pressed;
                  root.globalBrightness = value;
                  root.applyGlobalBrightness(value);
                }
                Layout.fillWidth: true
                text: ""
              }

              NText {
                text: root.globalBrightnessCapableMonitors > 0 ? Math.round(root.globalBrightness * 100) + "%" : "N/A"
                Layout.preferredWidth: 55
                horizontalAlignment: Text.AlignRight
                Layout.alignment: Qt.AlignVCenter
              }
            }
          }
        }

        Repeater {
          model: Quickshell.screens || []
          delegate: NBox {
            required property ShellScreen modelData
            Layout.fillWidth: true
            Layout.preferredHeight: outputColumn.implicitHeight + root.theme.margin2M

            property var brightnessMonitor: BrightnessService.getMonitorForScreen(modelData)
            readonly property real compositorScale: {
              const info = CompositorService.displayScales[modelData.name];
              return (info && info.scale) ? info.scale : 1.0;
            }

            ColumnLayout {
              id: outputColumn
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginS

              NLabel {
                label: modelData.name || "Unknown"
                labelColor: root.theme.mPrimary
                description: {
                  I18n.tr("system.monitor-description", {
                            "model": modelData.model,
                            "width": modelData.width * compositorScale,
                            "height": modelData.height * compositorScale,
                            "scale": compositorScale
                          });
                }
              }

              RowLayout {

                Layout.fillWidth: true
                spacing: root.theme.marginS
                AtmoIcon {
                  icon: getIcon(brightnessMonitor ? brightnessMonitor.brightness : 0)
                  pointSize: root.theme.fontSizeXL
                  color: root.theme.mOnSurface
                }

                NValueSlider {
                  tooltipApi: root.pluginApi
                  id: brightnessSlider
                  from: 0
                  to: 1
                  value: brightnessMonitor ? brightnessMonitor.brightness : 0.5
                  stepSize: 0.01
                  enabled: brightnessMonitor ? brightnessMonitor.brightnessControlAvailable : false
                  onMoved: value => {
                    if (brightnessMonitor && brightnessMonitor.brightnessControlAvailable) {
                      brightnessMonitor.setBrightness(value);
                    }
                  }
                  onPressedChanged: (pressed, value) => {
                    if (brightnessMonitor && brightnessMonitor.brightnessControlAvailable) {
                      brightnessMonitor.setBrightness(value);
                    }
                  }
                  Layout.fillWidth: true
                  text: brightnessMonitor ? Math.round(brightnessSlider.value * 100) + "%" : "N/A"
                }
              }
            }
          }
        }
      }
    }
  }
}
