pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  id: root
  required property var image
  required property var pluginApi
  required property bool selected
  required property bool active
  readonly property var theme: pluginApi.theme
  signal apply

  Accessible.role: Accessible.Button
  Accessible.name: image.id
  Accessible.onPressAction: root.apply()

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginXS
    spacing: root.theme.marginXS

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      Rectangle {
        anchors.fill: thumbnail
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusM
        visible: thumbnail.status === Image.Loading || thumbnail.status === Image.Error
      }

      NImageRounded {
        id: thumbnail
        tooltipApi: root.pluginApi
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Math.round(root.width * 0.67)
        imagePath: root.image.thumbnail
        active: root.active
        normalize: true
        animationIntent: "still"
        fallbackIcon: "image"
        radius: root.theme.radiusM
        borderColor: root.selected ? root.theme.mHover : root.theme.mSurface
        borderWidth: Math.max(1, root.theme.borderL * 1.5)
        imageFillMode: Image.PreserveAspectCrop
      }

      NBusyIndicator {
        anchors.centerIn: thumbnail
        visible: thumbnail.status === Image.Loading
        running: visible
        size: 18
      }

      Rectangle {
        anchors.fill: thumbnail
        color: root.theme.mSurface
        radius: root.theme.radiusM
        visible: thumbnail.status === Image.Ready
        opacity: hover.hovered || root.selected ? 0 : 0.3
        Behavior on opacity { NumberAnimation { duration: root.theme.animationFast } }
      }

      HoverHandler { id: hover }
      TapHandler { onTapped: root.apply() }
    }

    NText {
      Layout.fillWidth: true
      Layout.leftMargin: root.theme.marginS
      Layout.rightMargin: root.theme.marginS
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      pointSize: root.theme.fontSizeXS
      color: hover.hovered || root.selected ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
      text: root.image.id
    }
  }
}
