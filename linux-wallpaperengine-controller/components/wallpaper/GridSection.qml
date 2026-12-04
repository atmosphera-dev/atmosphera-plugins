pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtMultimedia

import "../shared"

import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var mainInstance: null
  property var wallpapers: []
  property string pendingPath: ""
  property string selectedPath: ""
  property bool scanningWallpapers: false
  property int wallpaperItemsCount: 0
  property int visibleWallpaperCount: 0
  property int currentPage: 0
  property int pageCount: 1
  property int currentPageDisplay: 0
  property int currentPageStartIndex: 0
  property int currentPageEndIndex: 0
  property bool paginationVisible: false
  property var propertyCompatibilityBadgeIconForPath: null
  property var propertyCompatibilityBadgeTextForPath: null
  property var propertyCompatibilityBadgeColorForPath: null
  property var propertyCompatibilityBadgeBackgroundForPath: null
  property var resolutionBadgeIcon: null
  property var resolutionBadgeLabel: null
  property var typeLabel: null
  property var typeBadgeIcon: null
  property var dynamicBadgeIcon: null
  property var badgeOrder: []
  property var isVideoMotion: null

  function showBadge(key, modelData) {
    const order = root.badgeOrder || [];
    if (order.indexOf(key) < 0) {
      return false;
    }

    if (key === "type") {
      return root.typeLabel && root.typeLabel(modelData.type).length > 0;
    }
    if (key === "dynamic") {
      return true;
    }
    if (key === "music") {
      return !!modelData.hasEmbeddedAudio;
    }
    if (key === "reactive") {
      return !!modelData.hasAudioReactive;
    }
    if (key === "approved") {
      return !!modelData.approved;
    }
    if (key === "resolution") {
      return root.resolutionBadgeIcon && root.resolutionBadgeIcon(modelData.resolution).length > 0;
    }
    if (key === "compatibility") {
      return root.propertyCompatibilityBadgeTextForPath
        && root.propertyCompatibilityBadgeTextForPath(String(modelData.path || "")).length > 0;
    }

    return false;
  }

  signal wallpaperActivated(string path)
  signal previousPageRequested()
  signal nextPageRequested()

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: root.theme.marginS

  Component {
    id: wallpaperCardDelegate

Rectangle {
        id: tileCard
        required property var modelData
        readonly property var wallpaperData: modelData
       readonly property bool isPending: root.pendingPath === modelData.path
       readonly property bool isSelected: root.selectedPath === modelData.path
       readonly property bool isMotion: modelData.motionPreview && modelData.motionPreview.length > 0
       readonly property bool isVideoMotion: root.isVideoMotion && root.isVideoMotion(modelData.motionPreview)
       readonly property bool isInView: {
         const gv = GridView.view;
         const cellY = y - gv.contentY;
         return cellY + height > -50 && cellY < gv.height + 50;
       }
       width: GridView.view.cellWidth
       height: GridView.view.cellHeight
       radius: root.theme.radiusL
       color: Qt.alpha(root.theme.mSurface, 0.82)
       border.width: isPending ? 2 : (isSelected ? 1 : 0)
       border.color: isPending ? root.theme.mPrimary : Qt.alpha(root.theme.mOutline, 0.45)
       clip: true

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        spacing: root.theme.marginXS

        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 136 * root.theme.uiScaleRatio
          radius: root.theme.radiusM
          color: root.theme.mSurfaceVariant
          clip: true

          // Workshop previews can be any format: through the shared owner.
          NImage {
            anchors.fill: parent
            visible: modelData.thumb && modelData.thumb.length > 0
            source: visible ? modelData.thumb : ""
            fillMode: Image.PreserveAspectCrop
            cache: false
          }

          Loader {
            anchors.fill: parent
            active: tileCard.isMotion
            sourceComponent: tileCard.isVideoMotion ? motionVideoComponent : motionAnimatedComponent
          }

          Component {
            id: motionAnimatedComponent

            NImage {
              anchors.fill: parent
              source: modelData.motionPreview || ""
              animationIntent: "preserve"
              fillMode: Image.PreserveAspectCrop
              cache: false
              playing: tileCard.isInView
            }
          }

          Component {
            id: motionVideoComponent

            Video {
              anchors.fill: parent
              autoPlay: tileCard.isInView
              loops: MediaPlayer.Infinite
              muted: true
              fillMode: VideoOutput.PreserveAspectCrop
              source: "file://" + modelData.motionPreview
              visible: tileCard.isInView
            }
          }

          AtmoIcon {
            anchors.centerIn: parent
            visible: (!modelData.thumb || modelData.thumb.length === 0) && (!modelData.motionPreview || modelData.motionPreview.length === 0)
            icon: "photo"
            pointSize: root.theme.fontSizeXL
            color: root.theme.mOnSurfaceVariant
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          NText {
            Layout.fillWidth: true
            text: modelData.name
            color: root.theme.mOnSurface
            elide: Text.ElideRight
            font.weight: Font.Medium
          }

          AtmoIcon {
            visible: root.selectedPath === modelData.path
            icon: "check"
            pointSize: root.theme.fontSizeL
            color: root.theme.mPrimary
          }
        }

        Item {
          id: badgeContainer
          Layout.fillWidth: true
          Layout.preferredHeight: badgeFlow.implicitHeight
          readonly property var visibleBadgeKeys: {
            const ordered = root.badgeOrder || [];
            const result = [];
            for (const key of ordered) {
              if (root.showBadge(String(key || ""), modelData)) {
                result.push(String(key || ""));
              }
            }
            return result;
          }

          Flow {
            id: badgeFlow
            width: parent.width
            spacing: root.theme.marginXS

            Repeater {
              model: badgeContainer.visibleBadgeKeys

              WallpaperBadge {
                theme: root.theme
                required property var modelData
                compact: true
                badgeIcon: {
                  const key = String(modelData || "");
                  if (key === "type") return root.typeBadgeIcon ? root.typeBadgeIcon(tileCard.wallpaperData.type) : "category";
                  if (key === "dynamic") return root.dynamicBadgeIcon ? root.dynamicBadgeIcon(!!tileCard.wallpaperData.dynamic) : (tileCard.wallpaperData.dynamic ? "player-play" : "player-stop");
                  if (key === "music") return "volume";
                  if (key === "reactive") return "wave-sine";
                  if (key === "approved") return "rosette-discount-check";
                  if (key === "resolution") return "aspect-ratio";
                  if (key === "compatibility") return "settings-cog";
                  return "";
                }
                badgeColor: {
                  const key = String(modelData || "");
                  if (key === "type") return root.theme.mSecondary;
                  if (key === "dynamic") return tileCard.wallpaperData.dynamic ? root.theme.mTertiary : root.theme.mOnSurfaceVariant;
                  if (key === "music") return root.theme.mPrimary;
                  if (key === "reactive") return root.theme.mSecondary;
                  if (key === "approved") return root.theme.mPrimary;
                  if (key === "resolution") return root.theme.mOnSurfaceVariant;
                  if (key === "compatibility") {
                    const cPath = String(tileCard.wallpaperData.path || "");
                    return root.propertyCompatibilityBadgeColorForPath ? root.propertyCompatibilityBadgeColorForPath(cPath) : root.theme.mError;
                  }
                  return root.theme.mOnSurfaceVariant;
                }
                badgeBgColor: {
                  const key = String(modelData || "");
                  if (key === "type") return Qt.alpha(root.theme.mSecondary, 0.18);
                  if (key === "dynamic") return Qt.alpha(root.theme.mTertiary, 0.18);
                  if (key === "music") return Qt.alpha(root.theme.mPrimary, 0.16);
                  if (key === "reactive") return Qt.alpha(root.theme.mSecondary, 0.16);
                  if (key === "approved") return Qt.alpha(root.theme.mPrimary, 0.16);
                  if (key === "resolution") return Qt.alpha(root.theme.mSurfaceVariant, 0.24);
                  if (key === "compatibility") {
                    const cPath = String(tileCard.wallpaperData.path || "");
                    const cColor = root.propertyCompatibilityBadgeColorForPath ? root.propertyCompatibilityBadgeColorForPath(cPath) : root.theme.mError;
                    return root.propertyCompatibilityBadgeBackgroundForPath ? root.propertyCompatibilityBadgeBackgroundForPath(cPath) : Qt.alpha(cColor, 0.16);
                  }
                  return Qt.alpha(root.theme.mSurfaceVariant, 0.24);
                }
              }
            }
          }
        }
      }

       MouseArea {
         anchors.fill: parent
         enabled: root.mainInstance?.engineAvailable ?? false
         hoverEnabled: true
         onClicked: root.wallpaperActivated(modelData.path)
       }
    }
  }

  CardGridSection {
    Layout.fillWidth: true
    Layout.fillHeight: true
    pluginApi: root.pluginApi
    items: root.wallpapers
    cardDelegate: wallpaperCardDelegate
    cellHeight: 208 * root.theme.uiScaleRatio
    showEmptyState: root.wallpapers.length === 0 && !root.scanningWallpapers
    emptyIcon: "photo"
    emptyText: root.wallpaperItemsCount === 0
      ? pluginApi?.tr("panel.emptyAll")
      : pluginApi?.tr("panel.emptyFiltered")
    paginationVisible: root.paginationVisible
    currentPage: root.currentPage
    pageCount: root.pageCount
    currentPageDisplay: root.currentPageDisplay
    currentPageStartIndex: root.currentPageStartIndex
    currentPageEndIndex: root.currentPageEndIndex
    totalVisibleCount: root.visibleWallpaperCount
    onPreviousPageRequested: root.previousPageRequested()
    onNextPageRequested: root.nextPageRequested()
  }
}
