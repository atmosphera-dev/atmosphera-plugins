import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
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

  property real contentPreferredWidth: 300 * root.theme.uiScaleRatio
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

      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: boxContent.implicitHeight + root.theme.marginM * 2

        ColumnLayout {
          id: boxContent
          anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: root.theme.marginM
          }
          spacing: root.theme.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            CloudflareIcon {
              theme: root.theme
              pointSize: root.theme.fontSizeL
              color: (mainInstance?.warpConnected ?? false) ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }

            NText {
              text: pluginApi?.tr("panel.title")
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            NText {
              text: (mainInstance?.warpConnected ?? false) ? pluginApi?.tr("panel.status.connected") : pluginApi?.tr("panel.status.disconnected")
              pointSize: root.theme.fontSizeS
              color: (mainInstance?.warpConnected ?? false) ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }
          }

          RowLayout {
            Layout.fillWidth: true
            visible: (mainInstance?.warpMode ?? "") !== ""
            spacing: root.theme.marginS

            NText {
              text: pluginApi?.tr("panel.mode") + ":"
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
            }

            NText {
              text: mainInstance?.warpMode ?? ""
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurface
              font.family: Settings.data.ui.fontFixed
            }
          }

          Rectangle {
            Layout.fillWidth: true
            visible: !(mainInstance?.warpInstalled ?? true)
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
        }
      }

      NButton {
        Layout.fillWidth: true
        text: (mainInstance?.warpConnected ?? false) ? pluginApi?.tr("context.disconnect") : pluginApi?.tr("context.connect")
        icon: (mainInstance?.warpConnected ?? false) ? "plug-x" : "plug"
        backgroundColor: (mainInstance?.warpConnected ?? false) ? root.theme.mError : root.theme.mPrimary
        textColor: (mainInstance?.warpConnected ?? false) ? root.theme.mOnError : root.theme.mOnPrimary
        enabled: mainInstance?.warpInstalled ?? false

        onClicked: {
          mainInstance?.toggleWarp();
          pluginApi?.closePanel(pluginApi?.panelOpenScreen);
        }
      }
    }
  }
}
