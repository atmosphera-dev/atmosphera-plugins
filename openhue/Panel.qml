pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null

  // SmartPanel properties (required for panel behavior)
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  readonly property bool panelAnchorRight: true

  // Preferred dimensions
  property real contentPreferredWidth: 420 * root.theme.uiScaleRatio
  property real contentPreferredHeight: panelContainer.implicitHeight + root.theme.marginL * 2

  property int activeTabIdx: 0

  anchors.fill: parent

  Component.onCompleted: {
    if (pluginApi) {
      pluginApi.mainInstance.refresh()
    }
  }

  onPluginApiChanged: {
    if (pluginApi) {
      pluginApi.mainInstance.refresh()
    }
  }

  ColumnLayout {
    id: panelContainer
    anchors {
      fill: parent
      margins: root.theme.marginL
    }
    spacing: root.theme.marginL

    // header
    NBox {
      Layout.fillWidth: true
      implicitHeight: headerRow.implicitHeight + (root.theme.marginM * 2)

      RowLayout {
        id: headerRow
        anchors {
          fill: parent
          margins: root.theme.marginM
        }
        spacing: root.theme.marginM

        AtmoIcon {
          icon: "lamp"
          pointSize: root.theme.fontSizeXXL
          color: root.theme.mPrimary
        }

        NText {
          text: "Hue lights"
          pointSize: root.theme.fontSizeL
          font.weight: root.theme.fontWeightBold
          color: root.theme.mOnSurface
          Layout.fillWidth: true
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "close"
          tooltipText: "Close"
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: {
            pluginApi.closePanel(screen)
          }
        }
      }
    }

    // Rooms/Lights tab switcher
    NTabBar {
      id: tabs
      Layout.fillWidth: true
      currentIndex: activeTabIdx
      onCurrentIndexChanged: root.activeTabIdx = currentIndex

      NTabButton {
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        text: "Lights"
        tabIndex: 0
        checked: tabs.currentIndex === tabIndex
      }

      NTabButton {
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        text: "Rooms"
        tabIndex: 1
        checked: tabs.currentIndex === tabIndex
      }
    }

    // Brightness controls
    // Stacklayout used to switch between "lights" and "rooms" views
    StackLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      currentIndex: root.activeTabIdx

      // Lights
      NScrollView {
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
          spacing: root.theme.marginM
          width: parent.width

          Repeater {
            model: pluginApi.mainInstance.lights

            NBox {
              id: lightBox
              Layout.fillWidth: true
              Layout.preferredHeight: lightCol.implicitHeight + (root.theme.marginM * 2)

              required property var modelData
              readonly property string id: modelData.id || "0"
              readonly property string name: modelData.name || "Unknown light"
              readonly property real brightness: modelData.brightness || 0.0
              readonly property bool dimmable: modelData.dimmable !== undefined ? modelData.dimmable : true
              readonly property bool isOn: modelData.on || false

              RowLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginL
                spacing: root.theme.marginM

                ColumnLayout {
                  id: lightCol
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NLabel {
                    label: lightBox.name
                    labelColor: root.theme.mPrimary
                    Layout.fillWidth: true
                  }

                  NValueSlider {
                    tooltipApi: root.pluginApi
                    visible: lightBox.dimmable
                    Layout.fillWidth: true
                    from: 1
                    to: 100
                    value: lightBox.brightness
                    stepSize: 1
                    heightRatio: 0.5
                    text: Math.round(value) + "%"
                    enabled: true
                    onMoved: value => {
                      root.pluginApi.mainInstance.setLightBrightness(lightBox.id, value)
                    }
                  }
                }

                NToggle {
                  checked: lightBox.isOn
                  onToggled: {
                    root.pluginApi.mainInstance.setLightOnState(lightBox.id, !lightBox.isOn)
                  }
                }
              }
            }
          }
        }
      }

      // Rooms
      NScrollView {
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
          spacing: root.theme.marginM
          width: parent.width

          Repeater {
            model: pluginApi.mainInstance.rooms

            NBox {
              id: roomBox
              Layout.fillWidth: true
              Layout.preferredHeight: roomCol.implicitHeight + (root.theme.marginM * 2)

              required property var modelData
              readonly property string id: modelData.id || "0"
              readonly property string name: modelData.name || "Unknown room"
              readonly property real brightness: modelData.brightness || 0.0
              readonly property bool isOn: modelData.on || false

              RowLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginL
                spacing: root.theme.marginM

                ColumnLayout {
                  id: roomCol
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NLabel {
                    label: roomBox.name
                    labelColor: root.theme.mPrimary
                    Layout.fillWidth: true
                  }

                  NValueSlider {
                    tooltipApi: root.pluginApi
                    Layout.fillWidth: true
                    from: 1
                    to: 100
                    value: roomBox.brightness
                    stepSize: 1
                    heightRatio: 0.5
                    text: Math.round(value) + "%"
                    enabled: true
                    onMoved: value => {
                      root.pluginApi.mainInstance.setRoomBrightness(roomBox.id, value)
                    }
                  }
                }

                NToggle {
                  checked: roomBox.isOn
                  onToggled: {
                    root.pluginApi.mainInstance.setRoomOnState(roomBox.id, !roomBox.isOn)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
