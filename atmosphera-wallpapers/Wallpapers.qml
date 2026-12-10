pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Widgets
import "Catalog.js" as Catalog

FocusScope {
  id: root

  required property var pluginApi
  required property string screenName
  required property string filterText
  required property bool active

  readonly property var theme: pluginApi.theme
  readonly property string filterPlaceholder: tr("filter")
  readonly property var pictures: Catalog.filterPictures(catalog.indexResult.pictures, filterText)

  function tr(key, args) {
    return root.pluginApi?.tr(key, args) ?? "";
  }

  function emptyMessage() {
    const result = catalog.indexResult;
    return root.tr(result.state === "ready" ? "noMatches" : result.state, {status: result.status ?? ""});
  }

  WallpaperCatalog {
    id: catalog
    pluginApi: root.pluginApi
    screenName: root.screenName
    active: root.active
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: root.theme.marginS

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: noticeLabel.implicitHeight + 2 * root.theme.marginS
      radius: root.theme.radiusM
      color: root.theme.mSurfaceVariant
      visible: !!catalog.notice

      NText {
        id: noticeLabel
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: catalog.notice ? root.tr(catalog.notice.state, {title: catalog.notice.title ?? "", detail: catalog.notice.detail ?? ""}) : ""
        color: catalog.busy ? root.theme.mOnSurface : root.theme.mError
      }
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      GridView {
        id: grid

        readonly property int columns: Math.max(1, Math.floor(width / (root.theme.baseWidgetSize * 4)))

        anchors.fill: parent
        visible: root.pictures.length > 0
        clip: true
        focus: visible
        keyNavigationEnabled: true
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round(cellWidth * 0.65 + root.theme.baseWidgetSize)
        model: root.pictures

        function activate(star) {
          if (currentIndex < 0 || !root.pictures[currentIndex] || catalog.busy)
            return;
          const picture = root.pictures[currentIndex];
          if (star)
            catalog.toggleFavorite(picture);
          else
            catalog.download(picture, false);
        }

        function handleKey(event) {
          if (event.modifiers !== Qt.NoModifier)
            return false;
          if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_F) {
            if (!event.isAutoRepeat)
              activate(event.key === Qt.Key_F);
            return true;
          }
          const pageSize = columns * Math.max(1, Math.floor(height / cellHeight));
          const next = Catalog.navigationIndex(event.key, currentIndex, count, pageSize);
          if (next < 0)
            return false;
          currentIndex = next;
          positionViewAtIndex(next, GridView.Contain);
          return true;
        }

        Keys.onPressed: event => event.accepted = grid.handleKey(event)
        ScrollBar.vertical: ScrollBar {}

        delegate: WallpaperTile {
          required property int index
          required property var modelData
          readonly property var favoriteEntry: catalog.favorite(modelData)

          width: grid.cellWidth
          height: grid.cellHeight
          api: root.pluginApi
          theme: root.theme
          picture: modelData
          previewUnavailableLabel: root.tr("previewUnavailable")
          favoriteLabel: root.tr(catalog.shouldStar(favoriteEntry) ? "addFavorite" : "removeFavorite")
          thumbnailUrl: root.active ? catalog.baseUrl + modelData.thumbnail : ""
          selected: grid.activeFocus && grid.currentIndex === index
          busy: catalog.busy
          favoriteOn: favoriteEntry !== null

          function selectTile() {
            grid.currentIndex = index;
            grid.forceActiveFocus();
          }

          onApply: {
            selectTile();
            catalog.download(modelData, false);
          }
          onToggleFavorite: {
            selectTile();
            catalog.toggleFavorite(modelData);
          }
        }
      }

      ColumnLayout {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 2 * root.theme.marginL)
        spacing: root.theme.marginM
        visible: !grid.visible

        AtmoIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: "wallpaper-selector"
          pointSize: root.theme.fontSizeXXL
          color: root.theme.mOnSurface
        }

        NText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          text: root.emptyMessage()
        }

        NButton {
          Layout.alignment: Qt.AlignHCenter
          visible: catalog.indexResult.state !== "ready" && catalog.indexResult.state !== "loading"
          focus: !grid.visible && visible
          keyboardAccessible: true
          text: root.tr("retry")
          onClicked: catalog.load()
        }
      }
    }
  }
}
