import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Panel Component
Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null

  // SmartPanel
  readonly property var geometryPlaceholder: panelContainer

  property real contentPreferredWidth: 440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 580 * root.theme.uiScaleRatio

  readonly property bool allowAttach: true
  // readonly property bool panelAnchorHorizontalCenter: true
  // readonly property bool panelAnchorVerticalCenter: true
  // readonly property bool panelAnchorTop: false
  // readonly property bool panelAnchorBottom: false
  // readonly property bool panelAnchorLeft: false
  // readonly property bool panelAnchorRight: false

  anchors.fill: parent

  Component.onCompleted: {
    if (pluginApi) {
      Logger.i("HelloWorld", "Panel initialized");
    }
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
      spacing: root.theme.marginL

      // Content area
      Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusL

        ColumnLayout {
          anchors.centerIn: parent
          spacing: root.theme.marginL

          // Large hello message
          AtmoIcon {
            icon: "noctalia"
            Layout.alignment: Qt.AlignHCenter
            pointSize: root.theme.fontSizeXXL * 3 * root.theme.uiScaleRatio
          }

          // Core I18n translation example
          NText {
            Layout.alignment: Qt.AlignHCenter
            text: I18n.tr("system.welcome-back")
            pointSize: root.theme.fontSizeL
            font.weight: Font.Medium
            color: root.theme.mOnSurface
          }

          // Local pluginApi translation
          NText {
            Layout.alignment: Qt.AlignHCenter
            text: pluginApi?.tr("panel.test")
            pointSize: root.theme.fontSizeL
            font.weight: Font.Medium
            color: root.theme.mOnSurface
          }

          NText {
            Layout.alignment: Qt.AlignHCenter
            text: pluginApi?.pluginSettings?.message ?? pluginApi?.manifest?.metadata?.defaultSettings?.message ?? ""
            font.pointSize: root.theme.fontSizeXXL * root.theme.uiScaleRatio
            font.weight: Font.Bold
            color: root.theme.mPrimary
          }

          // Button to open plugin settings - demonstrates using panelOpenScreen
          NButton {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: root.theme.marginL
            text: pluginApi?.tr("panel.open-settings") || "Open Plugin Settings"
            icon: "settings"

            onClicked: pluginApi?.openSettings(root)
          }
        }
      }

      // Info section
      ColumnLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NText {
          text: "Plugin Information"
          font.pointSize: root.theme.fontSizeM * root.theme.uiScaleRatio
          font.weight: Font.Medium
          color: root.theme.mOnSurface
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: infoColumn.implicitHeight + root.theme.marginM * 2
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: infoColumn
            anchors {
              fill: parent
              margins: root.theme.marginM
            }
            spacing: root.theme.marginS

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginM

              NText {
                text: "Plugin ID:"
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 100
              }

              NText {
                text: pluginApi?.pluginId || "unknown"
                font.pointSize: root.theme.fontSizeS
                font.family: Settings.data.ui.fontFixed
                color: root.theme.mOnSurface
                Layout.fillWidth: true
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginM

              NText {
                text: "Plugin Dir:"
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 100
              }

              NText {
                text: pluginApi?.pluginDir || "unknown"
                font.pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurface
                Layout.fillWidth: true
                elide: Text.ElideMiddle
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginM

              NText {
                text: "IPC Commands:"
                font.pointSize: root.theme.fontSizeS
                 font.family: Settings.data.ui.fontFixed
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 100
              }

              NText {
                text: "setMessage"
                font.pointSize: root.theme.fontSizeS
                font.family: Settings.data.ui.fontFixed
                color: root.theme.mOnSurface
                Layout.fillWidth: true
              }
            }
          }
        }

        // IPC Examples
        Text {
          Layout.topMargin: root.theme.marginM
          text: "Try these IPC commands:"
          font.pointSize: root.theme.fontSizeM * root.theme.uiScaleRatio
          font.weight: Font.Medium
          color: root.theme.mOnSurface
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: examplesColumn.implicitHeight + root.theme.marginM * 2
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: examplesColumn
            anchors {
              fill: parent
              margins: root.theme.marginM
            }
            spacing: root.theme.marginS

            NText {
              text: "$ qs -c noctalia-shell ipc call plugin:hello-world setMessage \"Bonjour\""
              font.pointSize: root.theme.fontSizeS
              font.family: Settings.data.ui.fontFixed
              color: root.theme.mPrimary
              Layout.fillWidth: true
              wrapMode: Text.WrapAnywhere
            }

            NText {
              text: "$ qs -c noctalia-shell ipc call plugin:hello-world toggle"
              font.pointSize: root.theme.fontSizeS
              font.family: Settings.data.ui.fontFixed
              color: root.theme.mPrimary
              Layout.fillWidth: true
              wrapMode: Text.WrapAnywhere
            }
          }
        }
      }
    }
  }
}
