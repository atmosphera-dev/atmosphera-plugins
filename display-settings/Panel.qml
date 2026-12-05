import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 500 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 640 * root.theme.uiScaleRatio

  anchors.fill: parent

  readonly property var mainInst: pluginApi?.mainInstance
  readonly property var configClient: mainInst?.settingsConsumerFor(pluginApi?.settingsContext)
  readonly property var liveOutputs: mainInst?.liveOutputs || []
  readonly property var niriOutputs: configClient?.outputs || []
  readonly property bool isNiri: mainInst?.isNiri || false
  readonly property bool loading: (mainInst?.liveLoading || false) || (configClient?.loading || false)
  readonly property bool modifying: mainInst?.modifying || false

  readonly property var transforms: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"]

  readonly property string subtitleText: {
    if (loading) return pluginApi?.tr("panel.loading")
    var count = liveOutputs.length
    if (count === 1) return pluginApi?.tr("panel.singleOutput")
    return pluginApi?.tr("panel.outputCount", { count: count })
  }

  onVisibleChanged: {
    if (!mainInst) return
    if (visible) {
      mainInst.refresh(root.pluginApi?.settingsContext)
      mainInst.startMonitor()
    } else {
      mainInst.stopMonitor()
    }
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors { fill: parent; margins: root.theme.marginL }
      spacing: root.theme.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXXS

          NText {
            text: pluginApi?.tr("panel.title")
            pointSize: root.theme.fontSizeL; font.weight: Font.Bold; color: root.theme.mOnSurface
            Layout.fillWidth: true
          }
          NText {
            text: root.subtitleText
            pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant
          }
        }

        AtmoIconButton {
          icon: "reload"; baseSize: 28
          enabled: !root.loading && !root.modifying
          onClicked: { if (root.mainInst) root.mainInst.refresh(root.pluginApi?.settingsContext) }
        }

        AtmoIconButton {
          icon: "x"; baseSize: 28
          onClicked: pluginApi?.closePanel(pluginApi.panelOpenScreen)
        }
      }

      Flickable {
        id: flickable
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
          id: contentCol
          width: flickable.width
          spacing: root.theme.marginM

          ColumnLayout {
            visible: root.loading && root.liveOutputs.length === 0
            Layout.fillWidth: true
            Layout.topMargin: root.theme.marginXL
            spacing: root.theme.marginM

            AtmoIcon {
              icon: "loader"; color: root.theme.mPrimary; pointSize: root.theme.fontSizeXXL
              Layout.alignment: Qt.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.loading")
              color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeM
              Layout.alignment: Qt.AlignHCenter
            }
          }

          ColumnLayout {
            visible: !root.loading && root.liveOutputs.length === 0
            Layout.fillWidth: true
            Layout.topMargin: root.theme.marginXL
            spacing: root.theme.marginM

            AtmoIcon {
              icon: "device-desktop-off"; color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeXXL
              Layout.alignment: Qt.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.noOutputs")
              color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeM
              Layout.alignment: Qt.AlignHCenter
            }
          }

          ColumnLayout {
            visible: root.isNiri && !root.loading && root.liveOutputs.length > 0
            Layout.fillWidth: true
            spacing: root.theme.marginM

            RowLayout {
              spacing: root.theme.marginS
              AtmoIcon { icon: "activity"; color: root.theme.mPrimary; pointSize: root.theme.fontSizeS }
              NText {
                text: pluginApi?.tr("panel.liveSection")
                pointSize: root.theme.fontSizeM; font.weight: Font.DemiBold; color: root.theme.mOnSurface
              }
            }

            Repeater {
              model: root.liveOutputs
              delegate: NiriLiveCard {
                output: modelData
                pluginApi: root.pluginApi
                modifying: root.modifying
                transforms: root.transforms
                onModeRequested: label => root.mainInst?.setMode(output.name, label)
                onScaleRequested: scale => root.mainInst?.setScale(output.name, scale)
                onAutoScaleRequested: root.mainInst?.setScale(output.name, "auto")
                onTransformRequested: t => root.mainInst?.setTransform(output.name, t)
                onVrrToggleRequested: root.mainInst?.setVrr(output.name, !output.vrrEnabled)
                onPowerToggleRequested: root.mainInst?.setPower(output.name, !output.enabled)
              }
            }
          }

          ColumnLayout {
            visible: !root.isNiri && !root.loading && root.liveOutputs.length > 0
            Layout.fillWidth: true
            spacing: root.theme.marginM

            RowLayout {
              spacing: root.theme.marginS
              AtmoIcon { icon: "activity"; color: root.theme.mPrimary; pointSize: root.theme.fontSizeS }
              NText {
                text: pluginApi?.tr("panel.liveSection")
                pointSize: root.theme.fontSizeM; font.weight: Font.DemiBold; color: root.theme.mOnSurface
              }
            }

            NText {
              text: pluginApi?.tr("panel.liveDescriptionWlr")
              pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
            }

            Repeater {
              model: root.liveOutputs
              delegate: WlrCard {
                output: modelData
                pluginApi: root.pluginApi
              }
            }
          }

          ColumnLayout {
            visible: root.isNiri && !root.loading && root.niriOutputs.length > 0
            Layout.fillWidth: true
            spacing: root.theme.marginM

            NDivider { Layout.fillWidth: true }

            NText {
              text: pluginApi?.tr("panel.niriSection")
              pointSize: root.theme.fontSizeM; font.weight: Font.DemiBold; color: root.theme.mOnSurface
            }

            NText {
              text: pluginApi?.tr("panel.niriDescription")
              pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
            }

            Repeater {
              model: root.niriOutputs
              delegate: NiriConfigCard {
                output: modelData
                pluginApi: root.pluginApi
              }
            }
          }

          ColumnLayout {
            visible: root.isNiri && !root.loading && root.niriOutputs.length === 0 && root.liveOutputs.length > 0
            Layout.fillWidth: true
            spacing: root.theme.marginS

            NDivider { Layout.fillWidth: true }

            NText {
              text: pluginApi?.tr("panel.niriSection")
              pointSize: root.theme.fontSizeM; font.weight: Font.DemiBold; color: root.theme.mOnSurfaceVariant
            }
            NText {
              text: pluginApi?.tr("panel.noNiriOutputs")
              pointSize: root.theme.fontSizeXS; color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
            }
          }
        }
      }
    }
  }
}
