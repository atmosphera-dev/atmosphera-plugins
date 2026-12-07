// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Cards/CalendarMonthCard.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Location
import qs.Services.System
import qs.Widgets
import "Calendar.js" as Calendar

// Calendar month grid with navigation
NBox {
  id: root
  required property var theme
  required property var tooltipApi
  color: theme.mSurfaceVariant
  radius: theme.radiusM
  border.color: theme.boxBorderColor
  border.width: theme.borderS
  HostTooltip {
    id: tooltip
    api: root.tooltipApi
  }
  Layout.fillWidth: true
  implicitHeight: calendarContent.implicitHeight + theme.margin2M

  // Internal state - independent from header
  readonly property var now: Time.now
  property date monthDate: Calendar.shiftMonth(now, 0)
  readonly property int calendarMonth: monthDate.getMonth()
  readonly property int calendarYear: monthDate.getFullYear()
  readonly property int firstDayOfWeek: Settings.data.location.firstDayOfWeek === -1 ? I18n.locale.firstDayOfWeek : Settings.data.location.firstDayOfWeek
  readonly property var days: Calendar.visibleDays(monthDate, firstDayOfWeek)

  // Helper function to check if an event is all-day
  function isAllDayEvent(event) {
    const duration = event.end - event.start;
    const startDate = new Date(event.start * 1000);
    const isAtMidnight = startDate.getHours() === 0 && startDate.getMinutes() === 0;
    return duration === 86400 && isAtMidnight;
  }

  function requestVisibleEvents() {
    if (visible) {
      const first = new Date(calendarYear, calendarMonth, 1);
      const end = new Date(calendarYear, calendarMonth + 1, 1);
      first.setDate(first.getDate() - 30);
      end.setDate(end.getDate() + 30);
      CalendarService.setEventRange(root, first, end);
    } else {
      CalendarService.clearEventRange(root);
    }
  }

  onMonthDateChanged: Qt.callLater(root.requestVisibleEvents)
  onVisibleChanged: Qt.callLater(root.requestVisibleEvents)
  Component.onCompleted: requestVisibleEvents()
  Component.onDestruction: CalendarService.clearEventRange(root)

  function navigate(offset) {
    root.monthDate = Calendar.shiftMonth(root.monthDate, offset);
  }

  // Wheel handler for month navigation
  WheelHandler {
    id: wheelHandler
    target: root
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function (event) {
      if (event.angleDelta.y > 0) {
        // Scroll up - go to previous month
        root.navigate(-1);
        event.accepted = true;
      } else if (event.angleDelta.y < 0) {
        // Scroll down - go to next month
        root.navigate(1);
        event.accepted = true;
      }
    }
  }

  ColumnLayout {
    id: calendarContent
    anchors.fill: parent
    anchors.margins: root.theme.marginM
    spacing: root.theme.marginS

    // Navigation row
    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginS

      Item {
        Layout.preferredWidth: root.theme.marginS
      }

      NText {
        text: I18n.locale.monthName(root.calendarMonth, Locale.LongFormat).toUpperCase() + " " + root.calendarYear
        pointSize: root.theme.fontSizeM
        font.weight: root.theme.fontWeightBold
        color: root.theme.mOnSurface
      }

      NDivider {
        Layout.fillWidth: true
      }

      AtmoIconButton {
        icon: Icon.chevronLeft
        tooltipApi: root.tooltipApi
        onClicked: root.navigate(-1)
      }

      AtmoIconButton {
        icon: Icon.calendar
        tooltipApi: root.tooltipApi
        onClicked: root.monthDate = Calendar.shiftMonth(root.now, 0)
      }

      AtmoIconButton {
        icon: Icon.chevronRight
        tooltipApi: root.tooltipApi
        onClicked: root.navigate(1)
      }
    }

    // Day names header
    RowLayout {
      Layout.fillWidth: true
      spacing: 0

      Item {
        visible: Settings.data.location.showWeekNumberInCalendar
        Layout.preferredWidth: visible ? root.theme.baseWidgetSize * 0.7 : 0
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 7
        rows: 1
        columnSpacing: 0
        rowSpacing: 0

        Repeater {
          model: 7
          Item {
            id: weekday
            required property int index
            Layout.fillWidth: true
            Layout.preferredHeight: root.theme.fontSizeS * 2

            NText {
              anchors.centerIn: parent
              text: {
                const dayIndex = (root.firstDayOfWeek + weekday.index) % 7;
                const dayName = I18n.locale.dayName(dayIndex || 7, Locale.ShortFormat);
                return dayName.substring(0, 2).toUpperCase();
              }
              color: root.theme.mPrimary
              pointSize: root.theme.fontSizeS
              font.weight: root.theme.fontWeightBold
              horizontalAlignment: Text.AlignHCenter
            }
          }
        }
      }
    }

    // Calendar grid with week numbers
    RowLayout {
      id: monthGrid
      Layout.fillWidth: true
      spacing: 0

      function isMultiDayEvent(event) {
        if (root.isAllDayEvent(event)) {
          return false;
        }
        const startDate = new Date(event.start * 1000);
        const endDate = new Date(event.end * 1000);
        const startDateOnly = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate());
        const endDateOnly = new Date(endDate.getFullYear(), endDate.getMonth(), endDate.getDate());
        return startDateOnly.getTime() !== endDateOnly.getTime();
      }

      function getEventColor(event, isToday) {
        if (isMultiDayEvent(event)) {
          return isToday ? root.theme.mOnSecondary : root.theme.mTertiary;
        } else if (root.isAllDayEvent(event)) {
          return isToday ? root.theme.mOnSecondary : root.theme.mSecondary;
        } else {
          return isToday ? root.theme.mOnSecondary : root.theme.mPrimary;
        }
      }

      // Week numbers column
      ColumnLayout {
        visible: Settings.data.location.showWeekNumberInCalendar
        Layout.preferredWidth: visible ? root.theme.baseWidgetSize * 0.7 : 0
        Layout.alignment: Qt.AlignTop
        spacing: root.theme.marginXXS

        Repeater {
          model: root.days.length / 7
          Item {
            id: week
            required property int index
            Layout.preferredWidth: root.theme.baseWidgetSize * 0.7
            Layout.preferredHeight: root.theme.baseWidgetSize * 0.9

            NText {
              anchors.centerIn: parent
              color: Qt.alpha(root.theme.mPrimary, 0.7)
              pointSize: root.theme.fontSizeXXS
              text: Calendar.weekNumber(root.days[week.index * 7], root.firstDayOfWeek)
            }
          }
        }
      }

      // Calendar grid
      GridLayout {
        Layout.fillWidth: true
        columns: 7
        columnSpacing: root.theme.marginXXS
        rowSpacing: root.theme.marginXXS

        Repeater {
          model: root.days

          Item {
            id: cell
            required property date modelData
            readonly property bool currentMonth: modelData.getMonth() === root.calendarMonth
            readonly property bool today: currentMonth && root.calendarYear === root.now.getFullYear() && root.calendarMonth === root.now.getMonth() && modelData.getDate() === root.now.getDate()
            readonly property var events: Settings.data.location.showCalendarEvents && CalendarService.available ? Calendar.eventsOnDate(CalendarService.events, modelData) : []
            Layout.fillWidth: true
            Layout.preferredHeight: root.theme.baseWidgetSize * 0.9

            Rectangle {
              id: dateTile
              width: root.theme.baseWidgetSize * 0.9
              height: root.theme.baseWidgetSize * 0.9
              anchors.centerIn: parent
              radius: root.theme.radiusM
              color: cell.today ? root.theme.mSecondary : "transparent"

              NText {
                anchors.centerIn: parent
                text: cell.modelData.getDate()
                color: {
                  if (cell.today)
                    return root.theme.mOnSecondary;
                  if (cell.currentMonth)
                    return root.theme.mOnSurface;
                  return root.theme.mOnSurfaceVariant;
                }
                opacity: cell.currentMonth ? 1.0 : 0.4
                pointSize: root.theme.fontSizeM
                font.weight: cell.today ? root.theme.fontWeightBold : root.theme.fontWeightMedium
              }

              // Event indicator dots
              Row {
                visible: cell.events.length > 0
                spacing: 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: root.theme.marginXS

                Repeater {
                  model: cell.events

                  Rectangle {
                    required property var modelData
                    width: 4
                    height: width
                    radius: root.theme.radiusXXS
                    color: monthGrid.getEventColor(modelData, cell.today)
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                enabled: Settings.data.location.showCalendarEvents

                onEntered: {
                  const events = cell.events;
                  if (events.length > 0) {
                    const summaries = events.map(event => {
                      if (root.isAllDayEvent(event)) {
                        return [event.summary];
                      } else {
                        const timeFormat = Settings.data.location.use12hourFormat ? "hh:mm AP" : "HH:mm";
                        const start = new Date(event.start * 1000);
                        const startFormatted = I18n.locale.toString(start, timeFormat);
                        const end = new Date(event.end * 1000);
                        const endFormatted = I18n.locale.toString(end, timeFormat);
                        return [`${startFormatted}-${endFormatted} ${event.summary}`];
                      }
                    });
                    // The host's grid uses plain-text cells, unlike its rich single-string tooltip.
                    tooltip.show(dateTile, summaries, "auto", root.theme.tooltipDelay, Settings.data.ui.fontFixed);
                  }
                }

                onClicked: {
                  if (ProgramCheckerService.gnomeCalendarAvailable) {
                    Quickshell.execDetached(["gnome-calendar", "--date", Calendar.appDate(cell.modelData)]);
                  }
                }

                onExited: {
                  tooltip.hide(dateTile);
                }
              }

              Behavior on color {
                ColorAnimation {
                  duration: root.theme.animationFast
                }
              }
            }
          }
        }
      }
    }
  }
}
