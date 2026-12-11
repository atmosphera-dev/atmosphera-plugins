pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

FocusScope {
  id: root
  required property var theme
  required property var tr
  required property string title
  property string titleFamily: uiFont.font.family
  property int titleElide: Text.ElideRight
  property Component headerExtra
  required property Component bodyContent
  readonly property real viewTop: drawerFlick.contentY
  readonly property real viewHeight: scroll.availableHeight
  signal dismissed()

  width: Math.min(440 * theme.uiScaleRatio, parent?.width ?? 0)
  z: 1
  clip: true
  Keys.onEscapePressed: root.dismissed()

  function reveal(y: real, height: real) {
    drawerFlick.contentY = Math.max(0, Math.min(drawerFlick.contentHeight - scroll.availableHeight,
      Math.min(y, Math.max(viewTop, y + height - viewHeight))));
  }

  function resetScroll() { drawerFlick.contentY = 0; }

  FontMetrics { id: uiFont }

  Rectangle {
    anchors.fill: parent
    color: root.theme.mSurfaceVariant
    // The empty part of the covering drawer must not activate the code below.
    MouseArea { anchors.fill: parent }
  }

  RowLayout {
    anchors.fill: parent
    spacing: 0

    Rectangle {
      Layout.fillHeight: true
      Layout.preferredWidth: root.theme.borderS
      color: root.theme.mOutline
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: 0

      RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 52 * root.theme.uiScaleRatio - root.theme.borderS
        Layout.rightMargin: root.theme.marginS
        Layout.leftMargin: root.theme.marginXL
        spacing: root.theme.marginS

        Text {
          Layout.fillWidth: true
          text: root.title
          textFormat: Text.PlainText
          elide: root.titleElide
          color: root.theme.mOnSurface
          font.family: root.titleFamily
          font.pixelSize: 16 * root.theme.uiScaleRatio
          font.weight: root.theme.fontWeightSemiBold
          Accessible.role: Accessible.Heading
          Accessible.name: text
        }

        Loader { visible: !!root.headerExtra; sourceComponent: root.headerExtra }

        WindowIconButton {
          objectName: "playgroundDrawerClose"
          theme: root.theme
          iconName: "x"
          label: root.tr("editor.close")
          onClicked: root.dismissed()
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: root.theme.borderS
        color: root.theme.mOutline
      }

      ScrollView {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        Flickable {
          id: drawerFlick
          contentWidth: scroll.availableWidth
          contentHeight: body.height
          boundsBehavior: Flickable.StopAtBounds

          Loader {
            id: body
            width: drawerFlick.contentWidth
            sourceComponent: root.bodyContent
          }
        }
      }
    }
  }
}
