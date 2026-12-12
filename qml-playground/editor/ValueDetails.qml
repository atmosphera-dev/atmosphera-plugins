pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Widgets
import "CardState.js" as Card

SideDrawer {
  id: root
  required property font codeFont
  required property var model
  required property string filterText
  required property string copiedKey
  property string markedKey: ""
  property Component glyph
  signal activated(var row)
  signal foldRequested(string key, bool open)
  signal methodsInView(var keys)
  signal filterRequested(string text)
  signal firstFocusRequested()
  signal memberRevealRequested(string key)

  objectName: "playgroundValueDetails"
  title: model?.path ?? ""
  titleFamily: codeFont.family
  titleElide: Text.ElideMiddle
  Accessible.role: Accessible.Pane
  Accessible.name: "Details: " + title + (model?.type ? ", " + model.type : "")

  headerExtra: Component {
    ValueTypePill {
      theme: root.theme
      codeFont: root.codeFont
      typeName: root.model?.type ?? ""
      note: root.model?.typeNote ?? ""
    }
  }

  bodyContent: Component {
    ColumnLayout {
      spacing: 0

      ValueRows {
        id: rows
        objectName: "playgroundDetailsRows"
        Layout.fillWidth: true
        Layout.margins: root.theme.marginS
        theme: root.theme
        codeFont: root.codeFont
        rows: root.model?.rows ?? []
        glyph: root.glyph
        copiedKey: root.copiedKey
        markedKey: root.markedKey
        keyboard: true
        nativeTabOrder: true
        stackedLinks: true
        viewTop: root.viewTop - y
        viewHeight: root.viewHeight
        onRevealRequested: (rowY, height) => root.reveal(y + rowY, height)
        onActivated: row => root.activated(row)
        onFoldRequested: (key, open) => root.foldRequested(key, open)
        onEscapeRequested: root.dismissed()
        onMethodsInView: keys => root.methodsInView(keys)

        Connections {
          target: root
          function onFirstFocusRequested() { rows.focusRow(Card.stepRow(rows.rows, -1, 1)); }
          function onMemberRevealRequested(key) { rows.revealRow(key); }
        }

        filterControl: Component {
          NTextInput {
            id: search
            objectName: "playgroundDetailsFilter"
            placeholderText: "Filter by name"
            inputIconName: "search"
            text: root.filterText
            inputItem.Accessible.name: placeholderText
            inputItem.Accessible.role: Accessible.EditableText
            onTextEdited: root.filterRequested(text)

            Keys.onDownPressed: rows.focusRow(Card.stepRow(rows.rows, rows.filterIndex, 1))
          }
        }
      }
    }
  }
}
