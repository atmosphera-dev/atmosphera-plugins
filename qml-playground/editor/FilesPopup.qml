pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

Popup {
  id: root

  required property var theme
  required property var tr
  required property var list
  required property real paneWidthLimit
  required property real paneHeightLimit
  property bool naming: false
  property bool keyboardDismissal: false
  readonly property var rows: list?.rows ?? []
  readonly property var request: list?.request
  readonly property real uiScale: theme.uiScaleRatio
  signal dismissed(bool keyboard)
  signal readRequested(string file)
  signal newRequested(string file)
  signal deleteRequested(string file)

  width: Math.min(380 * uiScale, paneWidthLimit)
  height: Math.min(paneHeightLimit, implicitHeight)
  padding: theme.borderS
  modal: true
  dim: false
  focus: true
  closePolicy: Popup.CloseOnPressOutside
  visible: !!list
  onClosed: {
    naming = false;
    fileName.clear();
    const keyboard = keyboardDismissal;
    keyboardDismissal = false;
    dismissed(keyboard);
  }

  function dismissFromKeyboard() {
    keyboardDismissal = true;
    close();
  }

  function beginNaming() {
    fileName.clear();
    naming = true;
    fileName.forceActiveFocus(Qt.TabFocusReason);
  }

  function submitName() {
    if (!list?.busy && fileName.text.length)
      newRequested(fileName.text);
  }

  function finishNaming() {
    naming = false;
    fileName.clear();
  }

  onRequestChanged: if (naming) finishNaming()

  background: Item {
    Rectangle {
      id: surface
      objectName: "playgroundFilesSurface"
      anchors.fill: parent
      radius: root.theme.radiusM
      color: root.theme.mSurfaceVariant
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    NDropShadow {
      anchors.fill: surface
      source: surface
      autoPaddingEnabled: true
    }
  }

  contentItem: ColumnLayout {
    objectName: "playgroundFilesPopup"
    spacing: 0
    focus: true
    Keys.onEscapePressed: root.dismissFromKeyboard()

    Text {
      objectName: "playgroundFilesTitle"
      Layout.fillWidth: true
      Layout.leftMargin: root.theme.marginL
      Layout.rightMargin: root.theme.marginL
      Layout.topMargin: root.theme.marginL
      Layout.bottomMargin: root.theme.marginM
      text: root.list ? root.tr("editor.files-title", {plugin: root.list.request.owner.name}) : ""
      color: root.theme.mOnSurface
      font.weight: root.theme.fontWeightSemiBold
      font.pixelSize: 14 * root.uiScale
      elide: Text.ElideRight
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    ScrollView {
      objectName: "playgroundFilesListViewport"
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: rowsColumn.implicitHeight
      contentWidth: availableWidth
      contentHeight: rowsColumn.implicitHeight
      clip: true
      ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

      ColumnLayout {
        id: rowsColumn
        width: parent?.width ?? 0
        spacing: 0

        Repeater {
          model: root.rows

          delegate: FileRow {
            required property var modelData
            Layout.fillWidth: true
            enabled: !root.list?.busy
            theme: root.theme
            file: modelData.path
            description: modelData.roles.length ? modelData.roles.map(role => root.tr("editor.role-" + role)).join(root.tr("editor.role-separator"))
              : modelData.canDelete ? root.tr("editor.own-file") : ""
            canDelete: modelData.canDelete
            showFileIcon: root.opened
            deleteLabel: root.tr("editor.delete-file", {file})
            onReadRequested: root.readRequested(file)
            onDeleteRequested: root.deleteRequested(file)
          }
        }
      }
    }

    Text {
      Layout.fillWidth: true
      Layout.margins: root.theme.marginM
      visible: !!root.list?.error || (!!root.list?.busy && !root.rows.length)
      text: root.tr(root.list?.error || "editor.files-loading")
      color: root.theme.mOnSurface
      font.pixelSize: 12 * root.uiScale
      wrapMode: Text.WordWrap
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    EditorAction {
      Layout.fillWidth: true
      Layout.topMargin: root.theme.marginXS
      Layout.bottomMargin: root.theme.marginXS
      objectName: "playgroundNewFile"
      visible: !root.naming
      enabled: !root.list?.busy && !!root.list
      theme: root.theme
      leading: true
      ink: root.theme.mPrimary
      text: root.tr("editor.new-file")
      iconName: "file-plus"
      onClicked: root.beginNaming()
    }

    RowLayout {
      visible: root.naming
      Layout.fillWidth: true
      Layout.margins: root.theme.marginS
      spacing: root.theme.marginS

      TextField {
        id: fileName
        objectName: "playgroundFileName"
        Layout.fillWidth: true
        enabled: !root.list?.busy
        Accessible.name: root.tr("editor.file-name")
        placeholderText: root.tr("editor.file-name")
        placeholderTextColor: root.theme.mOnSurfaceVariant
        color: root.theme.mOnSurface
        padding: root.theme.marginM
        font.pixelSize: 13 * root.uiScale
        selectByMouse: true
        onAccepted: root.submitName()

        background: Rectangle {
          radius: root.theme.radiusXS
          color: root.theme.mSurface
          border.width: root.theme.borderS
          border.color: fileName.activeFocus ? root.theme.mPrimary : root.theme.mOutline
        }
      }

      NButton {
        objectName: "playgroundCreateFile"
        enabled: !root.list?.busy && fileName.text.length > 0
        keyboardAccessible: true
        outlined: true
        backgroundColor: root.theme.mPrimary
        text: root.tr("editor.create-file")
        onClicked: root.submitName()
      }
    }
  }
}
