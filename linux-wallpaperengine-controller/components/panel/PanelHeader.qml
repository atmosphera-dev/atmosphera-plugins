import QtQuick
import QtQuick.Layouts

import qs.Widgets

Rectangle {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var mainInstance: null
  property Item positionTarget: null
  property bool scanningCompatibility: false
  property string searchText: ""
  property string selectedType: "all"
  property string selectedResolution: "all"
  property string sortMode: "name"
  property bool sortAscending: true
  property var typeLabel: null
  property var resolutionFilterLabel: null
  property var sortLabel: null
  property real filterButtonWidth: 220 * root.theme.uiScaleRatio
  property real sortButtonWidth: 220 * root.theme.uiScaleRatio

  signal compatibilityQuickCheckRequested()
  signal reloadRequested()
  signal toggleRunRequested()
  signal settingsRequested()
  signal searchTextUpdateRequested(string text)
  signal clearSearchRequested()

  signal filterDropdownToggleRequested(real x, real y, real width)
  signal sortDropdownToggleRequested(real x, real y, real width)
  function mapButtonGeometry(item) {
    if (!item || !root.positionTarget) {
      return { x: 0, y: 0, width: 0 };
    }

    const pos = item.mapToItem(root.positionTarget, 0, item.height + root.theme.marginXS);
    return {
      x: pos.x,
      y: pos.y,
      width: item.width
    };
  }

  Layout.fillWidth: true
  Layout.preferredHeight: headerColumn.implicitHeight + root.theme.marginS * 2
  Layout.minimumHeight: Layout.preferredHeight
  radius: root.theme.radiusL
  color: Qt.alpha(root.theme.mSurfaceVariant, 0.35)
  border.width: root.theme.borderS
  border.color: Qt.alpha(root.theme.mOutline, 0.35)

  ColumnLayout {
    id: headerColumn
    anchors.fill: parent
    anchors.margins: root.theme.marginS
    spacing: root.theme.marginS

    RowLayout {
      Layout.fillWidth: true
      Layout.preferredHeight: 48 * root.theme.uiScaleRatio
      spacing: root.theme.marginXS

      NTextInput {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        Layout.minimumWidth: 260 * root.theme.uiScaleRatio
        placeholderText: pluginApi?.tr("panel.searchPlaceholder")
        text: root.searchText
        onTextChanged: root.searchTextUpdateRequested(text)
      }

      AtmoIconButton {
        tooltipApi: root.pluginApi
        Layout.alignment: Qt.AlignVCenter
        visible: root.searchText.length > 0
        icon: "x"
        tooltipText: pluginApi?.tr("panel.searchClear")
        onClicked: root.clearSearchRequested()
      }

      Rectangle {
        id: filterButton
        Layout.preferredWidth: root.filterButtonWidth
        Layout.maximumWidth: root.filterButtonWidth
        Layout.preferredHeight: 42 * root.theme.uiScaleRatio
        radius: root.theme.radiusL
        color: Qt.alpha(root.theme.mSurfaceVariant, 0.42)
        border.width: root.theme.borderS
        border.color: Qt.alpha(root.theme.mOutline, 0.45)

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: root.theme.marginS
          anchors.rightMargin: root.theme.marginS
          spacing: root.theme.marginXXS

          AtmoIcon {
            icon: "adjustments-horizontal"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
          }

          NText {
            Layout.fillWidth: true
            text: pluginApi?.tr("panel.filterButtonSummary", {
              type: root.typeLabel ? root.typeLabel(root.selectedType) : ""
            })
            color: root.theme.mOnSurface
            elide: Text.ElideRight
          }

          AtmoIcon {
            icon: "chevron-down"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurfaceVariant
          }
        }

        MouseArea {
          anchors.fill: parent
          onClicked: {
            const geometry = root.mapButtonGeometry(filterButton);
            root.filterDropdownToggleRequested(geometry.x, geometry.y, geometry.width);
          }
        }
      }

      Rectangle {
        id: sortButton
        Layout.preferredWidth: root.sortButtonWidth
        Layout.maximumWidth: root.sortButtonWidth
        Layout.preferredHeight: 42 * root.theme.uiScaleRatio
        radius: root.theme.radiusL
        color: Qt.alpha(root.theme.mSurfaceVariant, 0.42)
        border.width: root.theme.borderS
        border.color: Qt.alpha(root.theme.mOutline, 0.45)

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: root.theme.marginS
          anchors.rightMargin: root.theme.marginS
          spacing: root.theme.marginXXS

          AtmoIcon {
            icon: "arrows-sort"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurface
          }

          NText {
            Layout.fillWidth: true
            text: pluginApi?.tr("panel.sortButtonSummary", {
              direction: root.sortAscending ? "↑" : "↓",
              sort: root.sortLabel ? root.sortLabel(root.sortMode) : ""
            })
            color: root.theme.mOnSurface
            elide: Text.ElideRight
          }

          AtmoIcon {
            icon: "chevron-down"
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurfaceVariant
          }
        }

        MouseArea {
          anchors.fill: parent
          onClicked: {
            const geometry = root.mapButtonGeometry(sortButton);
            root.sortDropdownToggleRequested(geometry.x, geometry.y, geometry.width);
          }
        }
      }

      Item {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
      }

      Rectangle {
        radius: root.theme.radiusL
        color: Qt.alpha(root.theme.mSurfaceVariant, 0.34)
        border.width: root.theme.borderS
        border.color: Qt.alpha(root.theme.mOutline, 0.35)
        implicitWidth: actionButtons.implicitWidth + root.theme.marginS * 2
        implicitHeight: actionButtons.implicitHeight + root.theme.marginXS * 2

        RowLayout {
          id: actionButtons
          anchors.fill: parent
          anchors.margins: root.theme.marginXS
          spacing: root.theme.marginXXS

          AtmoIconButton {
            tooltipApi: root.pluginApi
            enabled: !(mainInstance?.scanningWallpapers ?? false)
            icon: "refresh"
            colorFg: root.theme.mOnSurface
            tooltipText: pluginApi?.tr("panel.refreshWallpapers")
            onClicked: root.reloadRequested()
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            visible: (mainInstance?.engineAvailable ?? false)
            enabled: !root.scanningCompatibility
            icon: "shield-search"
            colorFg: root.theme.mOnSurface
            tooltipText: pluginApi?.tr("panel.compatibilityQuickCheck")
            onClicked: root.compatibilityQuickCheckRequested()
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            enabled: mainInstance?.engineAvailable ?? false
            icon: mainInstance?.engineRunning ? "player-stop" : "player-play"
            colorFg: root.theme.mOnSurface
            tooltipText: mainInstance?.engineRunning ? pluginApi?.tr("panel.stop") : pluginApi?.tr("panel.start")
            onClicked: root.toggleRunRequested()
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "settings"
            colorFg: root.theme.mOnSurface
            tooltipText: pluginApi?.tr("menu.settings")
            onClicked: root.settingsRequested()
          }
        }
      }
    }

  }
}
