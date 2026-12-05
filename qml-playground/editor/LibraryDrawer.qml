pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
  id: root

  required property var theme
  required property var tr
  required property var catalog
  required property var statusFor
  required property var actions
  required property var detachedFeedback
  property bool showAvailable: false
  readonly property real uiScale: theme.uiScaleRatio
  readonly property var edited: catalog.rows.filter(row => statusFor(row.pluginId).forked)
  signal dismissed()
  signal refreshRequested(string key)
  signal conflictRequested(string key, string name)

  onVisibleChanged: if (!visible) showAvailable = false

  Keys.onEscapePressed: dismissed()

  objectName: "playgroundLibraryDrawer"
  color: theme.mSurfaceVariant
  clip: true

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
        Layout.preferredHeight: 52 * root.uiScale - root.theme.borderS
        Layout.rightMargin: root.theme.marginS
        Layout.leftMargin: root.theme.marginXL
        spacing: root.theme.marginS

        Text {
          Layout.fillWidth: true
          text: root.tr("library.title")
          elide: Text.ElideRight
          color: root.theme.mOnSurface
          font.pixelSize: 16 * root.uiScale
          font.weight: root.theme.fontWeightSemiBold
        }

        WindowIconButton {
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

        ColumnLayout {
          width: scroll.availableWidth
          spacing: 0

          ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: root.theme.marginL
            spacing: root.theme.marginL

            Text {
              objectName: "libraryStatus"
              visible: text !== ""
              Layout.fillWidth: true
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: !root.catalog.supported ? root.tr("panel.unsupported") : root.catalog.error
                || (!root.catalog.ready ? root.tr("panel.loading") : !root.catalog.rows.length ? root.tr("panel.empty")
                : !root.edited.length ? root.tr("library.no-edits") : "")
              color: root.theme.mOnSurface
              font.pixelSize: 13 * root.uiScale
            }

            Repeater {
              model: root.catalog.rows

              delegate: LibraryCard {
                id: card
                required property var modelData
                Layout.fillWidth: true
                theme: root.theme
                tr: root.tr
                plugin: modelData
                status: root.statusFor(modelData.pluginId)
                active: root.visible && root.catalog.ready && status.forked
                visible: status.forked || !!status.conflict || root.showAvailable || !!actionRequest || feedback !== ""
                actions: root.actions
                detachedFeedback: root.detachedFeedback
                onConflictRequested: root.conflictRequested(plugin.pluginId, plugin.name)

                Connections {
                  target: root
                  function onRefreshRequested(key) {
                    if (key === card.plugin.pluginId)
                      card.queueHistory();
                  }
                }
              }
            }

            EditorAction {
              objectName: "libraryAvailable"
              visible: root.catalog.rows.length > root.edited.length || root.showAvailable
              theme: root.theme
              compact: true
              outlined: true
              text: root.tr(root.showAvailable ? "library.hide-available" : "library.show-available")
              onClicked: root.showAvailable = !root.showAvailable
            }
          }
        }
      }
    }
  }
}
