// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Clock/ClockPanel.qml and
// Modules/Cards/CalendarMonthCard.qml; this example doesn't fetch events.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "Calendar.js" as Calendar

Item {
  id: root

  required property var pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property var theme: pluginApi.theme
  readonly property var locale: Qt.locale()
  property date month: Calendar.shiftMonth(clock.date, 0)
  readonly property real contentPreferredWidth: Math.min(340 * theme.uiScaleRatio, layout?.workArea?.width || Infinity)
  readonly property real contentPreferredHeight: calendar.implicitHeight + theme.margin2XL
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight

  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }

  Rectangle {
    anchors.fill: parent
    color: root.theme.mSurface
    radius: root.theme.radiusL
    border.width: root.theme.borderS
    border.color: root.theme.mOutline
  }

  ColumnLayout {
    id: calendar
    anchors.fill: parent
    anchors.margins: root.theme.marginXL
    spacing: root.theme.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: root.theme.marginXS

      Text {
        Layout.fillWidth: true
        text: root.locale.toString(root.month, "MMMM yyyy")
        color: root.theme.mOnSurface
        font.pointSize: root.theme.fontSizeL
        font.weight: root.theme.fontWeightSemiBold
        elide: Text.ElideRight
        Accessible.name: root.pluginApi.tr("calendar") + ": " + text
      }

      Repeater {
        model: [
          { offset: -1, glyph: "‹", label: "previous-month" },
          { offset: 1, glyph: "›", label: "next-month" }
        ]

        delegate: ExampleButton {
          id: navigation
          required property var modelData
          Accessible.name: root.pluginApi.tr(modelData.label)
          implicitWidth: root.theme.baseWidgetSize
          implicitHeight: implicitWidth
          onClicked: root.month = Calendar.shiftMonth(root.month, modelData.offset)

          contentItem: Text {
            anchors.centerIn: parent
            text: navigation.modelData.glyph
            font.pointSize: root.theme.fontSizeM
            color: navigation.down || navigation.hovered ? root.theme.mOnHover : root.theme.mOnSurface
          }

          background: Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: navigation.down || navigation.hovered ? root.theme.mHover : "transparent"
            border.width: navigation.visualFocus ? root.theme.borderS : 0
            border.color: root.theme.mPrimary
          }
        }
      }
    }

    GridLayout {
      Layout.fillWidth: true
      columns: 7
      uniformCellWidths: true
      columnSpacing: 0
      rowSpacing: root.theme.marginXXS

      Repeater {
        model: 7

        delegate: Text {
          required property int index
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          text: root.locale.standaloneDayName((root.locale.firstDayOfWeek - 1 + index) % 7 + 1, Locale.ShortFormat)
          elide: Text.ElideRight
          color: root.theme.mOnSurfaceVariant
          font.pointSize: root.theme.fontSizeXS
        }
      }

      Repeater {
        model: Calendar.visibleDays(root.month, root.locale.firstDayOfWeek)

        delegate: Item {
          id: cell
          required property date modelData
          readonly property bool today: modelData.toDateString() === clock.date.toDateString()
          Layout.fillWidth: true
          Layout.preferredHeight: root.theme.baseWidgetSize

          Rectangle {
            anchors.centerIn: parent
            width: Math.min(cell.width, cell.height)
            height: width
            radius: width / 2
            color: cell.today ? root.theme.mPrimary : "transparent"
          }

          Text {
            anchors.centerIn: parent
            text: cell.modelData.getDate()
            color: cell.today ? root.theme.mOnPrimary : root.theme.mOnSurface
            opacity: cell.modelData.getMonth() === root.month.getMonth() ? 1 : root.theme.opacityHeavy
            font.pointSize: root.theme.fontSizeS
            font.weight: cell.today ? root.theme.fontWeightBold : root.theme.fontWeightRegular
          }
        }
      }
    }
  }
}
