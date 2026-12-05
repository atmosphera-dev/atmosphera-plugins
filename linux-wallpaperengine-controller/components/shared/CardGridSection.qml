import QtQuick
import QtQuick.Layouts

import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var items: []
  property Component cardDelegate: null
  property real minCardWidth: 244 * root.theme.uiScaleRatio
  property real cardGap: root.theme.marginS
  property real cellHeight: 208 * root.theme.uiScaleRatio
  property bool showEmptyState: items.length === 0
  property string emptyIcon: "photo"
  property string emptyText: ""
  property bool paginationVisible: false
  property int currentPage: 0
  property int pageCount: 1
  property int currentPageDisplay: 0
  property int currentPageStartIndex: 0
  property int currentPageEndIndex: 0
  property int totalVisibleCount: 0

  signal previousPageRequested()
  signal nextPageRequested()

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: root.theme.marginS

  NGridView {
    id: gridView
    Layout.fillWidth: true
    Layout.fillHeight: true
    property int columnCount: Math.max(1, Math.floor((availableWidth + root.cardGap) / (root.minCardWidth + root.cardGap)))
    cellWidth: (availableWidth - ((columnCount - 1) * root.cardGap)) / columnCount
    cellHeight: root.cellHeight
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    model: root.items
    delegate: root.cardDelegate

    Rectangle {
      visible: root.showEmptyState
      anchors.centerIn: parent
      color: "transparent"
      width: 320 * root.theme.uiScaleRatio
      height: 140 * root.theme.uiScaleRatio

      ColumnLayout {
        anchors.centerIn: parent
        spacing: root.theme.marginS

        AtmoIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: root.emptyIcon
          pointSize: root.theme.fontSizeXL
          color: root.theme.mOnSurfaceVariant
        }

        NText {
          text: root.emptyText
          color: root.theme.mOnSurfaceVariant
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
        }
      }
    }
  }

  Rectangle {
    Layout.fillWidth: true
    visible: root.paginationVisible
    implicitHeight: paginationRow.implicitHeight + root.theme.marginS * 2
    radius: root.theme.radiusM
    color: Qt.alpha(root.theme.mSurface, 0.78)
    border.width: root.theme.borderS
    border.color: Qt.alpha(root.theme.mOutline, 0.3)

    RowLayout {
      id: paginationRow
      anchors.fill: parent
      anchors.margins: root.theme.marginS
      spacing: root.theme.marginS

      NButton {
        text: pluginApi?.tr("panel.prevPage")
        icon: "chevron-left"
        enabled: root.currentPage > 0
        onClicked: root.previousPageRequested()
      }

      NText {
        text: pluginApi?.tr("panel.pageSummary", {
          current: root.currentPageDisplay,
          total: root.pageCount
        })
        color: root.theme.mOnSurface
        font.weight: Font.Medium
      }

      NText {
        text: pluginApi?.tr("panel.pageRange", {
          start: root.currentPageStartIndex,
          end: root.currentPageEndIndex,
          total: root.totalVisibleCount
        })
        color: root.theme.mOnSurfaceVariant
      }

      Item { Layout.fillWidth: true }

      NButton {
        text: pluginApi?.tr("panel.nextPage")
        icon: "chevron-right"
        enabled: root.currentPage < root.pageCount - 1
        onClicked: root.nextPageRequested()
      }
    }
  }
}
