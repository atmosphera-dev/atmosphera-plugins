pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 320 * root.theme.uiScaleRatio
  property real contentPreferredHeight: panelColumn.implicitHeight + root.theme.marginXL * 2

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property bool hasData: mainInstance?.hasData ?? false
  readonly property int aqi: hasData ? mainInstance.getAqi() : 0
  readonly property string aqiColor: hasData ? mainInstance.getAqiColor(aqi) : root.theme.mOnSurfaceVariant
  readonly property string levelKey: hasData ? mainInstance.getAqiLevel(aqi) : "levels.unknown"

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: panelColumn
      anchors {
        left: parent.left
        right: parent.right
        top: parent.top
        margins: root.theme.marginXL
      }

      // ======== Data content (hidden when no data) ========
      ColumnLayout {
        Layout.fillWidth: true
        visible: root.hasData

        // ======== HERO: giant AQI number ========
        Item {
          Layout.preferredHeight: root.theme.marginL
        }

        NText {
          Layout.alignment: Qt.AlignHCenter
          text: root.hasData ? root.aqi.toString() : "--"
          pointSize: root.theme.fontSizeXXL * 3.5
          font.weight: Font.Bold
          color: root.aqiColor
        }

        // Level label
        NText {
          Layout.alignment: Qt.AlignHCenter
          text: pluginApi?.tr(root.levelKey)
          pointSize: root.theme.fontSizeL
          font.weight: Font.DemiBold
          color: root.aqiColor
        }

        Item {
          Layout.preferredHeight: root.theme.marginS
        }

        // Scale label
        NText {
          Layout.alignment: Qt.AlignHCenter
          text: pluginApi?.tr(root.mainInstance?.aqiScale === "eu" ? "scale.eu" : "scale.us")
          pointSize: root.theme.fontSizeS
          color: root.theme.mOnSurfaceVariant
        }

        Item {
          Layout.preferredHeight: root.theme.marginM
        }

        // ======== Location pill ========
        Rectangle {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: locationText.implicitWidth + root.theme.marginL * 2
          Layout.preferredHeight: locationText.implicitHeight + root.theme.marginS * 2
          radius: height / 2
          color: root.theme.mSurfaceVariant

          NText {
            id: locationText
            anchors.centerIn: parent
            text: {
              var parts = [];
              var city = root.mainInstance?.getLocationName() ?? "";
              if (city)
                parts.push(city);
              var update = root.mainInstance?.lastUpdate ?? "";
              if (update)
                parts.push(update);
              return parts.join(" · ");
            }
            pointSize: root.theme.fontSizeS
            color: root.theme.mOnSurfaceVariant
          }
        }

        Item {
          Layout.preferredHeight: root.theme.marginXL
        }

        // ======== Pollutant rows ========
        Repeater {
          model: root.hasData ? [
                                  {
                                    key: "pm25",
                                    value: root.mainInstance.pm25,
                                    pollutant: "pm25"
                                  },
                                  {
                                    key: "pm10",
                                    value: root.mainInstance.pm10,
                                    pollutant: "pm10"
                                  },
                                  {
                                    key: "ozone",
                                    value: root.mainInstance.ozone,
                                    pollutant: "ozone"
                                  },
                                  {
                                    key: "no2",
                                    value: root.mainInstance.no2,
                                    pollutant: "no2"
                                  },
                                  {
                                    key: "co",
                                    value: root.mainInstance.co,
                                    pollutant: "co"
                                  },
                                  {
                                    key: "so2",
                                    value: root.mainInstance.so2,
                                    pollutant: "so2"
                                  }
                                ] : []

          delegate: ColumnLayout {
            required property var modelData
            required property int index
            Layout.fillWidth: true

            // Divider (top, except first)
            Rectangle {
              visible: index > 0
              Layout.fillWidth: true
              height: 1
              color: root.theme.mOutline
              opacity: 0.3
            }

            // Row content
            RowLayout {
              Layout.fillWidth: true
              Layout.topMargin: root.theme.marginM
              Layout.bottomMargin: root.theme.marginM
              spacing: root.theme.marginS

              // Colored dot
              Rectangle {
                width: 6 * root.theme.uiScaleRatio
                height: width
                radius: width / 2
                color: root.mainInstance?.getPollutantColor(modelData.pollutant, modelData.value) ?? root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignVCenter
              }

              // Name
              NText {
                Layout.fillWidth: true
                text: pluginApi?.tr("pollutants." + modelData.key)
                pointSize: root.theme.fontSizeM
                color: root.theme.mOnSurface
              }

              // Value
              NText {
                text: Math.round(modelData.value * 10) / 10
                pointSize: root.theme.fontSizeM
                font.weight: Font.DemiBold
                color: root.theme.mOnSurface
              }

              // Unit
              NText {
                text: pluginApi?.tr("unit.ugm3")
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignBaseline
              }
            }
          }
        }
      }

      // ======== No data / loading / error overlay ========
      ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: root.theme.marginXL * 3
        Layout.bottomMargin: root.theme.marginXL * 3
        visible: !root.hasData
        spacing: root.theme.marginM

        NText {
          Layout.alignment: Qt.AlignHCenter
          text: {
            if (root.mainInstance?.loading)
              return pluginApi?.tr("panel.loading");
            if (root.mainInstance?.errorMessage)
              return root.mainInstance.errorMessage;
            return pluginApi?.tr("panel.noData");
          }
          pointSize: root.theme.fontSizeL
          color: root.theme.mOnSurfaceVariant
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          Layout.fillWidth: true
        }
      }

      Item {
        Layout.preferredHeight: root.theme.marginXL
      }

      // ======== Footer ========
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.refresh")
          onClicked: {
            Logger.d("Air Quality", "Refreshing from panel...");
            root.mainInstance?.refresh();
          }
        }

        AtmoIconButton {
          icon: "settings"
          onClicked: {
            if (!pluginApi)
              return;
            Logger.d("Air Quality", "Opening settings from panel...");
            pluginApi.openSettings(root, {closeSource: true});
          }
        }
      }
    }
  }
}
