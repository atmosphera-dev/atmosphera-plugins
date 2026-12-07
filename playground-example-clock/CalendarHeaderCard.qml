// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Cards/CalendarHeaderCard.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Location
import qs.Widgets

// Calendar header with date, month/year, location, and clock
Rectangle {
  id: root
  required property var theme
  Layout.fillWidth: true
  Layout.minimumHeight: implicitHeight
  Layout.preferredHeight: implicitHeight
  implicitHeight: (60 * theme.uiScaleRatio) + theme.margin2M
  radius: theme.radiusL
  color: theme.mPrimary

  // Internal state
  readonly property var now: Time.now
  readonly property bool weatherReady: Settings.data.location.weatherEnabled && (LocationService.data.weather !== null)

  // Expose current month/year for potential synchronization with CalendarMonthCard
  readonly property int currentMonth: now.getMonth()
  readonly property int currentYear: now.getFullYear()

  ColumnLayout {
    id: capsuleColumn
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: clockLoader.left
    anchors.bottom: parent.bottom
    anchors.topMargin: root.theme.marginM
    anchors.bottomMargin: root.theme.marginM
    anchors.rightMargin: root.theme.marginXL
    anchors.leftMargin: root.theme.marginXL
    spacing: 0

    // Combined layout for date, month year, location and time-zone
    RowLayout {
      Layout.fillWidth: true
      height: 60 * root.theme.uiScaleRatio
      clip: true
      spacing: root.theme.marginS

      // Today day number
      NText {
        Layout.preferredWidth: implicitWidth
        elide: Text.ElideNone
        clip: true
        Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
        text: root.now.getDate()
        pointSize: root.theme.fontSizeXXXL * 1.5
        font.weight: root.theme.fontWeightBold
        color: root.theme.mOnPrimary
      }

      // Month, year, location
      ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
        Layout.bottomMargin: root.theme.marginXXS
        Layout.topMargin: -root.theme.marginXXS
        spacing: -root.theme.marginXS

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS

          NText {
            text: I18n.locale.monthName(root.currentMonth, Locale.LongFormat).toUpperCase()
            pointSize: root.theme.fontSizeXL * 1.1
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnPrimary
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBaseline
            elide: Text.ElideRight
          }

          NText {
            text: `${root.currentYear}`
            pointSize: root.theme.fontSizeM
            font.weight: root.theme.fontWeightBold
            color: Qt.alpha(root.theme.mOnPrimary, 0.7)
            Layout.alignment: Qt.AlignBaseline
          }
        }

        RowLayout {
          spacing: 0

          NText {
            text: {
              if (!Settings.data.location.weatherEnabled)
                return "";
              if (!LocationService.locationConfigured)
                return I18n.tr("common.weather-no-location");
              if (!root.weatherReady)
                return I18n.tr("common.weather-loading");
              if (Settings.data.location.hideWeatherCityName)
                return "";
              const chunks = Settings.data.location.name.split(",");
              return chunks[0];
            }
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnPrimary
            Layout.maximumWidth: 150
            elide: Text.ElideRight
          }

          NText {
            text: root.weatherReady && !Settings.data.location.hideWeatherTimezone ? `${Settings.data.location.hideWeatherCityName ? "" : " "}(${LocationService.data.weather.timezone_abbreviation})` : ""
            pointSize: root.theme.fontSizeXS
            color: Qt.alpha(root.theme.mOnPrimary, 0.7)
          }
        }
      }

      // Spacer
      Item {
        Layout.fillWidth: true
      }
    }
  }

  // Analog/Digital clock
  NClock {
    id: clockLoader
    anchors.right: parent.right
    anchors.rightMargin: root.theme.marginXL
    anchors.verticalCenter: parent.verticalCenter
    clockStyle: Settings.data.location.analogClockInCalendar ? "analog" : "digital"
    progressColor: root.theme.mOnPrimary
    Layout.alignment: Qt.AlignVCenter
    now: root.now
  }
}
