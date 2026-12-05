pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "." as Local
import qs.Commons
import qs.Widgets

// Panel Component
Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null
  property var ipMonitorService: pluginApi?.mainInstance?.ipMonitorService || null
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  // SmartPanel
  readonly property var geometryPlaceholder: panelContainer

  property real contentPreferredWidth: 435 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 530 * root.theme.uiScaleRatio

  readonly property bool allowAttach: true

  // IP data state - read from service
  readonly property var ipData: ipMonitorService?.ipData ?? null
  readonly property string fetchState: ipMonitorService?.fetchState ?? "idle"

  anchors.fill: parent

  Component.onCompleted: {
    if (pluginApi) {
      Logger.i("IpMonitor", "Panel initialized with service data");
    }
  }

  // Trigger refresh via service
  function refreshIp() {
    Logger.d("IpMonitor", "Panel triggering service refresh");
    if (ipMonitorService)
      ipMonitorService.fetchIp();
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

      // Header with refresh button
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NText {
          text: "IP Information"
          font.pointSize: root.theme.fontSizeL * root.theme.uiScaleRatio
          font.weight: Font.Bold
          color: root.theme.mOnSurface
          Layout.fillWidth: true
        }

        NButton {
          text: "Refresh"
          icon: "refresh"
          enabled: root.fetchState !== "loading"
          onClicked: {
            root.refreshIp();
          }
        }
      }

      // Main IP display
      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: ipDisplayLayout.implicitHeight + root.theme.marginL * 2
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusL

        ColumnLayout {
          id: ipDisplayLayout
          anchors.centerIn: parent
          spacing: root.theme.marginM

          AtmoIcon {
            icon: {
              if (root.fetchState === "loading")
                return "loader";
              if (root.fetchState === "error")
                return "alert-circle";
              return "network";
            }
            Layout.alignment: Qt.AlignHCenter
            pointSize: root.theme.fontSizeXXL * 2 * root.theme.uiScaleRatio
            color: {
              if (root.fetchState === "success")
                return root.theme.mPrimary;
              if (root.fetchState === "error")
                return root.theme.mError;
              return root.theme.mOnSurfaceVariant;
            }
          }

          NText {
            Layout.alignment: Qt.AlignHCenter
            text: {
              if (root.fetchState === "loading")
                return "Fetching IP...";
              if (root.fetchState === "error")
                return "Failed to fetch IP";
              if (root.ipData?.ip)
                return root.ipData.ip;
              return "n/a";
            }
            font.pointSize: root.theme.fontSizeXXL * root.theme.uiScaleRatio
            font.weight: Font.Bold
            font.family: Settings.data.ui.fontFixed
            color: root.theme.mOnSurface
          }

          NText {
            visible: root.fetchState === "success" && root.ipData
            Layout.alignment: Qt.AlignHCenter
            text: {
              var parts = [];
              if (root.ipData?.city)
                parts.push(root.ipData.city);
              if (root.ipData?.country)
                parts.push(root.ipData.country);
              return parts.join(", ");
            }
            font.pointSize: root.theme.fontSizeM * root.theme.uiScaleRatio
            color: root.theme.mOnSurfaceVariant
          }
        }
      }

      // Details section
      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: root.theme.marginM
        visible: root.fetchState === "success" && root.ipData

        NText {
          text: pluginApi?.tr("panel.details.title")
          font.pointSize: root.theme.fontSizeM * root.theme.uiScaleRatio
          font.weight: Font.Medium
          color: root.theme.mOnSurface
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors {
              fill: parent
              margins: root.theme.marginM
            }
            spacing: root.theme.marginS

            Repeater {
              model: [
                {
                  label: pluginApi?.tr("panel.details.ip"),
                  value: root.ipData?.ip
                },
                {
                  label: pluginApi?.tr("panel.details.city"),
                  value: root.ipData?.city
                },
                {
                  label: pluginApi?.tr("panel.details.country"),
                  value: root.ipData?.country
                },
                {
                  label: pluginApi?.tr("panel.details.region"),
                  value: root.ipData?.region
                },
                {
                  label: pluginApi?.tr("panel.details.continent"),
                  value: root.ipData?.continent
                },
                {
                  label: pluginApi?.tr("panel.details.postal-code"),
                  value: root.ipData?.postal
                },
                {
                  label: pluginApi?.tr("panel.details.location"),
                  value: root.ipData?.loc
                },
                {
                  label: pluginApi?.tr("panel.details.timezone"),
                  value: root.ipData?.timezone
                },
                {
                  label: pluginApi?.tr("panel.details.currency"),
                  value: root.ipData?.currency
                },
                {
                  label: pluginApi?.tr("panel.details.org"),
                  value: root.ipData?.org
                },
                {
                  label: pluginApi?.tr("panel.details.as-name"),
                  value: root.ipData?.as
                },
              ]

              RowLayout {
                required property int index
                required property var modelData
                Layout.fillWidth: true
                spacing: root.theme.marginM

                NText {
                  text: modelData.label + ":"
                  font.pointSize: root.theme.fontSizeS * root.theme.uiScaleRatio
                  color: root.theme.mOnSurfaceVariant
                  Layout.preferredWidth: 100
                }

                NText {
                  text: modelData.value
                  font.pointSize: root.theme.fontSizeS * root.theme.uiScaleRatio
                  font.family: Settings.data.ui.fontFixed
                  color: root.theme.mOnSurface
                  Layout.fillWidth: index !== 0
                  elide: Text.ElideRight
                }

                AtmoIcon {
                  id: copyIcon
                  visible: index === 0 && root.fetchState === "success"
                  icon: "copy"
                  pointSize: root.theme.fontSizeS * root.theme.uiScaleRatio
                  color: copyHover.containsMouse ? root.theme.mOnSurfaceVariant : root.theme.mPrimary
                  Layout.alignment: Qt.AlignVCenter

                  MouseArea {
                    id: copyHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      var ip = root.ipData?.ip;
                      if (ip && ip !== "n/a") {
                        Quickshell.execDetached(["sh", "-c", `printf '%s' '${ip}' | wl-copy`]);
                        root.pluginApi?.showToast?.(root, { kind: "notice", title: "IP copied to clipboard: " + ip });
                        Logger.d("IpMonitor", "Copied IP to clipboard:", ip);
                      } else {
                        root.pluginApi?.showToast?.(root, { kind: "notice", title: "No IP to copy" });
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
  }
}
