pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  property real contentPreferredWidth: 280 * root.theme.uiScaleRatio
  property real contentPreferredHeight: contentColumn.implicitHeight + root.theme.marginM * 2

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: contentColumn
      anchors {
        top: parent.top
        left: parent.left
        right: parent.right
        margins: root.theme.marginM
      }
      spacing: root.theme.marginM

      // Header
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerContent.implicitHeight + root.theme.marginM * 2

        RowLayout {
          id: headerContent
          anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: root.theme.marginM
          }
          spacing: root.theme.marginS

          AtmoIcon {
            icon: "device-desktop"
            pointSize: root.theme.fontSizeL
            color: root.theme.mPrimary
          }

          NText {
            text: pluginApi?.tr("panel.title")
            pointSize: root.theme.fontSizeL
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }

          NText {
            text: (mainInstance?.activeProfile ?? "") !== "" ? mainInstance?.activeProfile : pluginApi?.tr("panel.no-profile")
            pointSize: root.theme.fontSizeS
            color: (mainInstance?.activeProfile ?? "") !== "" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
          }
        }
      }

      // Avviso monique non installato
      Rectangle {
        Layout.fillWidth: true
        visible: !(mainInstance?.moniqueInstalled ?? true)
        Layout.preferredHeight: notInstalledLayout.implicitHeight + root.theme.marginM * 2
        color: Qt.alpha(root.theme.mError, 0.1)
        radius: root.theme.radiusM
        border.width: root.theme.borderS
        border.color: Qt.alpha(root.theme.mError, 0.3)

        RowLayout {
          id: notInstalledLayout
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginS

          AtmoIcon {
            icon: "alert-circle"
            pointSize: root.theme.fontSizeM
            color: root.theme.mError
          }

          NText {
            text: pluginApi?.tr("panel.not-installed")
            pointSize: root.theme.fontSizeS
            color: root.theme.mError
            Layout.fillWidth: true
            wrapMode: Text.Wrap
          }
        }
      }

      // Lista profili
      NBox {
        Layout.fillWidth: true
        visible: (mainInstance?.moniqueInstalled ?? false) && (mainInstance?.profiles?.length ?? 0) > 0
        Layout.preferredHeight: profilesColumn.implicitHeight + root.theme.marginS * 2

        ColumnLayout {
          id: profilesColumn
          anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: root.theme.marginS
          }
          spacing: root.theme.marginXS

          Repeater {
            model: mainInstance?.profiles ?? []

            NButton {
              required property string modelData
              Layout.fillWidth: true
              text: modelData
              icon: modelData === (mainInstance?.activeProfile ?? "") ? "check" : "device-desktop"
              backgroundColor: modelData === (mainInstance?.activeProfile ?? "") ? Qt.alpha(root.theme.mPrimary, 0.15) : "transparent"
              textColor: modelData === (mainInstance?.activeProfile ?? "") ? root.theme.mPrimary : root.theme.mOnSurface
              enabled: mainInstance?.moniqueInstalled ?? false

              onClicked: {
                mainInstance?.switchProfile(modelData);
                pluginApi?.closePanel(pluginApi?.panelOpenScreen);
              }
            }
          }
        }
      }

      // Nessun profilo salvato
      NText {
        Layout.fillWidth: true
        visible: (mainInstance?.moniqueInstalled ?? false) && (mainInstance?.profiles?.length ?? 0) === 0
        text: pluginApi?.tr("panel.no-profiles")
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
      }
    }
  }
}
