// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Clock/ClockPanel.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Modules.Cards as NativeCards

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property real contentPreferredWidth: Math.round((Settings.data.location.showWeekNumberInCalendar ? 440 : 420) * theme.uiScaleRatio)
  readonly property real contentPreferredHeight: content.implicitHeight + theme.margin2L

  ColumnLayout {
    id: content
    x: root.theme.marginL
    y: root.theme.marginL
    width: Math.max(0, root.width - root.theme.margin2L)
    spacing: root.theme.marginM

    Repeater {
      model: Settings.store.listModel(["calendar", "cards"])
      Loader {
        required property var model
        active: model.enabled && (model.id !== "weather-card" || Settings.data.location.weatherEnabled)
        visible: active
        Layout.fillWidth: true
        sourceComponent: {
          switch (model.id) {
          case "calendar-header-card":
            return calendarHeaderCard;
          case "calendar-month-card":
            return calendarMonthCard;
          case "weather-card":
            return weatherCard;
          default:
            return null;
          }
        }
      }
    }
  }

  Component {
    id: calendarHeaderCard
    CalendarHeaderCard {
      theme: root.theme
      Layout.fillWidth: true
    }
  }

  Component {
    id: calendarMonthCard
    CalendarMonthCard {
      theme: root.theme
      tooltipApi: root.pluginApi
      Layout.fillWidth: true
    }
  }

  Component {
    id: weatherCard
    NativeCards.WeatherCard {
      Layout.fillWidth: true
      forecastDays: 5
      showLocation: false
    }
  }
}
