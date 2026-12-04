import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Widgets

import "../utils/markdown.js" as Markdown

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property string noteId
  required property string content
  required property string noteColor
  property var pluginApi: null
  property bool editing: false

  signal saveRequested(string noteId, string content, string noteColor)
  signal closed()

  visible: false
  z: 1000

  function beginEdit() {
    root.editing = true;
    editor.text = root.content;
    editor.forceActiveFocus();
    editor.cursorPosition = editor.text.length;
  }

  function saveCurrent() {
    root.saveRequested(root.noteId, editor.text, root.noteColor);
    root.editing = false;
  }

  function closePanel() {
    root.editing = false;
    root.closed();
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.22)

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onPressed: (mouse) => mouse.accepted = true
      onClicked: (mouse) => mouse.accepted = true
    }
  }

  Rectangle {
    id: dialog
    width: Math.min(parent.width - (root.theme.marginL * 2), 1120 * root.theme.uiScaleRatio)
    height: Math.min(parent.height - (root.theme.marginL * 2), 820 * root.theme.uiScaleRatio)
    anchors.centerIn: parent
    radius: root.theme.radiusL
    color: root.noteColor || "#FFF9C4"
    border.width: root.theme.borderS
    border.color: Qt.darker(root.noteColor || "#FFF9C4", 1.08)

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        Item { Layout.fillWidth: true }

        AtmoIconButton {
          icon: root.editing ? "check" : "pencil"
          baseSize: 34 * root.theme.uiScaleRatio
          customRadius: root.theme.iRadiusL
          colorBg: Qt.rgba(0, 0, 0, 0.06)
          colorBgHover: Qt.rgba(0, 0, 0, 0.12)
          colorFg: "#37474F"
          colorFgHover: "#37474F"
          colorBorder: "transparent"
          colorBorderHover: "transparent"

          onClicked: {
            if (root.editing) {
              root.saveCurrent();
            } else {
              root.beginEdit();
            }
          }
        }

        AtmoIconButton {
          icon: "arrow-down-right"
          baseSize: 34 * root.theme.uiScaleRatio
          customRadius: root.theme.iRadiusL
          colorBg: Qt.rgba(0, 0, 0, 0.06)
          colorBgHover: Qt.rgba(0, 0, 0, 0.12)
          colorFg: "#37474F"
          colorFgHover: "#37474F"
          colorBorder: "transparent"
          colorBorderHover: "transparent"

          onClicked: root.closePanel()
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: root.theme.radiusM
        color: Qt.rgba(1, 1, 1, 0.28)
        border.width: root.editing ? root.theme.borderM : root.theme.borderS
        border.color: root.editing
          ? (editor.activeFocus ? Qt.darker(root.theme.mPrimary, 1.35) : root.theme.mPrimary)
          : Qt.rgba(0, 0, 0, 0.08)

        Behavior on border.color { ColorAnimation { duration: 150 } }
        Behavior on border.width { NumberAnimation { duration: 150 } }

        Item {
          anchors.fill: parent
          anchors.margins: root.theme.marginM

          NScrollView {
            id: previewScrollView
            anchors.fill: parent
            visible: !root.editing
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            gradientColor: Qt.tint(root.noteColor || "#FFF9C4", Qt.rgba(1, 1, 1, 0.28))

            // Note images (Markdown ![]()) through the shared image owner.
            NImageText {
              id: previewText
              width: previewScrollView.availableWidth
              text: Markdown.render(root.content || "", { noteColor: root.noteColor || "#FFF9C4" })
              format: "rich"
              pointSize: root.theme.fontSizeM
              fontScale: root.theme.uiScaleRatio
              color: "#37474F"
              wrapMode: TextEdit.Wrap
              selectByMouse: true

              onLinkActivated: (link) => Qt.openUrlExternally(link)
            }
          }

          NScrollView {
            id: editorScrollView
            anchors.fill: parent
            visible: root.editing
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            gradientColor: Qt.tint(root.noteColor || "#FFF9C4", Qt.rgba(1, 1, 1, 0.28))

            TextArea {
              id: editor
              height: Math.max(editorScrollView.height, contentHeight)
              color: "#3E2723"
              font.pointSize: root.theme.fontSizeM * root.theme.uiScaleRatio
              wrapMode: TextArea.Wrap
              selectByMouse: true
              selectByKeyboard: true
              persistentSelection: true
              background: Item {}

              Shortcut {
                sequences: [StandardKey.Copy]
                enabled: editor.activeFocus
                onActivated: editor.copy()
              }

              Shortcut {
                sequences: [StandardKey.Cut]
                enabled: editor.activeFocus
                onActivated: editor.cut()
              }

              Shortcut {
                sequences: [StandardKey.Paste]
                enabled: editor.activeFocus
                onActivated: editor.paste()
              }

              Shortcut {
                sequences: [StandardKey.SelectAll]
                enabled: editor.activeFocus
                onActivated: editor.selectAll()
              }

              Shortcut {
                sequences: [StandardKey.Undo]
                enabled: editor.activeFocus
                onActivated: editor.undo()
              }

              Shortcut {
                sequences: [StandardKey.Redo]
                enabled: editor.activeFocus
                onActivated: editor.redo()
              }

              Keys.onPressed: (event) => {
                if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
                  root.saveCurrent();
                  event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                  root.saveCurrent();
                  event.accepted = true;
                }
              }
            }
          }
        }
      }

      NText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        text: root.pluginApi?.tr("editor.hint")
        visible: root.editing
        font.pointSize: (root.theme.fontSizeXS - 1) * root.theme.uiScaleRatio
        color: Qt.rgba(0, 0, 0, 0.35)
      }
    }
  }

  Shortcut {
    sequence: "Escape"
    enabled: root.visible && !root.editing
    context: Qt.WindowShortcut
    onActivated: root.closePanel()
  }
}
