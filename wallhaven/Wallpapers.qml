pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.Widgets
import "Query.js" as Query

FocusScope {
  id: root

  required property var pluginApi
  required property string screenName
  required property string filterText
  required property bool active
  readonly property var theme: pluginApi.theme
  readonly property string filterPlaceholder: pluginApi.tr("search")
  readonly property var images: Query.visibleImages(search.result, search.loading)
  readonly property string error: search.result.error || actions.error

  function navigate(event) {
    const command = pluginApi.wallpaper.navigationCommand(event);
    if (command === "activate" || command === "space") {
      if (!event.isAutoRepeat)
        actions.apply(images[grid.currentIndex]);
      return true;
    }
    const perPage = grid.columns * Math.max(1, Math.floor(grid.height / grid.cellHeight));
    if (command === "up" || command === "down" || command === "left" || command === "right"
        || command === "home" || command === "end" || command === "page-up" || command === "page-down") {
      grid.currentIndex = Query.navigationIndex(command, grid.currentIndex, grid.count, grid.columns, perPage);
      return true;
    }
    return false;
  }

  WallhavenSearch {
    id: search
    pluginApi: root.pluginApi
    active: root.active
    filterText: root.filterText
  }

  WallpaperActions {
    id: actions
    pluginApi: root.pluginApi
    active: root.active
    screenName: root.screenName
    results: search.result
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: root.theme.marginM

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      NGridView {
        id: grid
        anchors.fill: parent
        readonly property int columns: root.Screen.width > 1920 ? 5 : 4
        visible: !search.loading && !search.result.error && count > 0
        focus: true
        interactive: true
        keyNavigationEnabled: true
        keyNavigationWraps: false
        highlightFollowsCurrentItem: false
        currentIndex: -1
        model: root.images
        cellWidth: Math.floor((availableWidth - leftMargin - rightMargin) / columns)
        cellHeight: Math.floor(cellWidth * 0.7) + root.theme.marginXS + root.theme.fontSizeXS + root.theme.marginM
        leftMargin: root.theme.marginS
        rightMargin: root.theme.marginS
        topMargin: root.theme.marginS
        bottomMargin: root.theme.marginS

        onModelChanged: {
          currentIndex = -1;
          positionViewAtBeginning();
        }
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, GridView.Contain)
        onKeyPressed: event => event.accepted = root.navigate(event)

        delegate: WallpaperTile {
          required property int index
          required property var modelData
          width: grid.cellWidth
          height: grid.cellHeight
          selected: grid.currentIndex === index
          active: root.active && grid.visible
          image: modelData
          pluginApi: root.pluginApi
          onApply: {
            grid.forceActiveFocus();
            grid.currentIndex = index;
            actions.apply(modelData);
          }
        }
      }

      Rectangle {
        anchors.fill: parent
        color: root.theme.mSurface
        radius: root.theme.radiusM
        border.color: root.theme.mOutline
        border.width: root.theme.borderS
        visible: search.loading || !!root.error || grid.count === 0

        ColumnLayout {
          anchors.centerIn: parent
          width: parent.width - 2 * root.theme.marginL
          spacing: root.theme.marginM

          NBusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            visible: search.loading
            running: visible
            size: root.theme.baseWidgetSize * 1.5
            color: root.theme.mPrimary
          }

          AtmoIcon {
            Layout.alignment: Qt.AlignHCenter
            visible: !search.loading
            icon: root.error ? "alert-circle" : "image"
            pointSize: root.theme.fontSizeXXL
            color: root.error ? root.theme.mError : root.theme.mOnSurfaceVariant
          }

          NText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: root.error && !search.loading ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
            text: root.pluginApi.tr(search.loading ? "loading" : root.error || "no-results", {status: search.result.status ?? 0})
          }
        }
      }
    }

    RowLayout {
      Layout.alignment: Qt.AlignHCenter
      visible: !search.result.error
      spacing: root.theme.marginS

      AtmoIconButton {
        tooltipApi: root.pluginApi
        icon: "chevron-left"
        enabled: !search.loading && search.result.page > 1
        onClicked: search.showPage(search.result.page - 1)
      }

      RowLayout {
        spacing: root.theme.marginXS

        NText { text: root.pluginApi.tr("page-prefix") }

        NTextInput {
          id: pageInput
          tooltipApi: root.pluginApi
          text: String(search.result.page ?? 1)
          Layout.preferredWidth: minimumInputWidth
          Layout.maximumWidth: minimumInputWidth
          Layout.fillWidth: false
          minimumInputWidth: 50 * root.theme.uiScaleRatio
          horizontalAlignment: Text.AlignHCenter
          inputMethodHints: Qt.ImhDigitsOnly
          enabled: !search.loading
          showClearButton: false

          onEditCommitted: {
            search.showPage(pageInput.text);
            pageInput.text = Qt.binding(() => String(search.result.page ?? 1));
            pageInput.inputItem.focus = false;
          }
        }

        NText { text: root.pluginApi.tr("page-suffix", {total: search.result.lastPage ?? 1}) }
      }

      AtmoIconButton {
        tooltipApi: root.pluginApi
        icon: "chevron-right"
        enabled: !search.loading && search.result.page < search.result.lastPage
        onClicked: search.showPage(search.result.page + 1)
      }
    }
  }
}
