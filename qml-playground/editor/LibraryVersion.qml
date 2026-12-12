pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
  id: root

  required property var theme
  required property var tr
  required property var version
  required property bool desktop
  required property string currentLabel
  required property bool naming
  required property bool canRename
  required property bool canRestore
  readonly property real uiScale: theme.uiScaleRatio
  readonly property bool interacting: hover.hovered || body.activeFocus || naming
  signal renameRequested()
  signal nameDismissed()
  signal nameSubmitted(string name)
  signal restoreRequested()

  objectName: "libraryVersion:" + version.commit
  implicitHeight: Math.max(40 * uiScale, body.implicitHeight)
  color: interacting ? Qt.alpha(theme.mOnSurface, 0.05) : "transparent"

  HoverHandler { id: hover }

  FocusScope {
    id: body
    anchors.fill: parent
    implicitHeight: layout.implicitHeight + 2 * root.theme.marginS
    activeFocusOnTab: true
    Accessible.name: root.version.label

    Rectangle {
      anchors.fill: parent
      visible: body.activeFocus && !root.naming && !rename.activeFocus && !restore.activeFocus
      color: "transparent"
      border.width: root.theme.borderS
      border.color: root.theme.mPrimary
    }

    ColumnLayout {
      id: layout
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: root.theme.marginL
      anchors.rightMargin: root.theme.marginL
      spacing: root.theme.marginS

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        Rectangle {
          Layout.preferredWidth: 10 * root.uiScale
          Layout.preferredHeight: width
          radius: width / 2
          border.width: 2 * root.theme.borderS
          border.color: root.desktop ? root.theme.mTertiary : root.theme.mOnSurfaceVariant
          color: root.desktop ? root.theme.mTertiary : "transparent"
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 0

          Text {
            objectName: "libraryVersionLabel"
            Layout.fillWidth: true
            text: root.version.label
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.theme.mOnSurface
            font.pixelSize: 13 * root.uiScale
            font.weight: root.theme.fontWeightMedium
          }

          Text {
            Layout.fillWidth: true
            visible: !!root.version.name
            text: root.version.date ? Qt.formatDateTime(new Date(root.version.date), "hh:mm") : ""
            elide: Text.ElideRight
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: 12 * root.uiScale
          }
        }

        Text {
          objectName: "libraryDesktop"
          visible: root.desktop && !root.interacting
          text: root.currentLabel
          color: root.theme.mTertiary
          font.pixelSize: 12 * root.uiScale
        }

        EditorAction {
          id: rename
          objectName: "libraryRename"
          visible: root.interacting && !root.naming
          enabled: root.canRename
          theme: root.theme
          compact: true
          outlined: true
          iconName: "pencil"
          Accessible.name: root.tr("library.name-version")
          onClicked: root.renameRequested()
        }

        EditorAction {
          id: restore
          objectName: "libraryRestore"
          visible: root.interacting && !root.naming && !root.version.current
          enabled: root.canRestore
          theme: root.theme
          compact: true
          outlined: true
          text: root.tr("library.restore")
          onClicked: root.restoreRequested()
        }
      }

      RowLayout {
        Layout.fillWidth: true
        visible: root.naming
        spacing: root.theme.margin2S

        TextField {
          id: nameInput
          objectName: "libraryNameInput"
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          color: root.theme.mOnSurface
          padding: root.theme.marginS
          font.pixelSize: 13 * root.uiScale
          placeholderText: root.tr("library.name-version")
          placeholderTextColor: root.theme.mOnSurfaceVariant
          background: Rectangle {
            radius: root.theme.radiusXS
            color: root.theme.mSurface
            border.width: root.theme.borderS
            border.color: nameInput.activeFocus ? root.theme.mPrimary : root.theme.mOutline
          }
          onVisibleChanged: {
            if (visible) {
              text = root.version.name || "";
              forceActiveFocus(Qt.TabFocusReason);
              selectAll();
            }
          }
          onAccepted: if (root.canRename) root.nameSubmitted(text)
        }

        EditorAction {
          theme: root.theme
          compact: true
          outlined: true
          text: root.tr("actions.cancel")
          onClicked: root.nameDismissed()
        }

        EditorAction {
          objectName: "librarySaveName"
          theme: root.theme
          compact: true
          outlined: true
          enabled: root.canRename
          text: root.tr("library.save-name")
          onClicked: root.nameSubmitted(nameInput.text)
        }
      }
    }
  }
}
