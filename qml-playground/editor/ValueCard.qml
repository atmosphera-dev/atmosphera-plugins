pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import "CardState.js" as State

Item {
  id: root
  required property var theme
  required property font codeFont
  required property var model
  required property real room
  property bool keyboard: false
  property Component glyph
  property string copiedKey: ""
  readonly property bool hovered: hover.hovered
  readonly property real unit: theme.uiScaleRatio
  readonly property var rows: model?.rows ?? []
  readonly property real naturalHeight: head.implicitHeight + contents.implicitHeight + 2 * theme.marginM + theme.marginXS
  signal activated(var row)
  signal foldRequested(string key, bool open)
  signal methodsInView(var keys)
  signal escapeRequested()

  objectName: "playgroundValueCard"
  implicitWidth: Math.min(520 * unit, Math.max(240 * unit, head.implicitWidth + 4 * theme.marginM,
    measure.advanceWidth + 9 * theme.marginM))
  implicitHeight: Math.min(naturalHeight, room)
  visible: model !== null && height > 0
  opacity: visible ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: root.theme.animationFast ?? 0 } }
  Accessible.role: Accessible.ToolTip
  Accessible.name: [model?.path, model?.type, model?.typeNote, model?.summary || rows.find(row => row.kind === "value")?.text,
    rows.some(row => row.icon === "layout-grid") ? "varies across repeated items, showing the first" : ""].filter(Boolean).join(", ")

  function focusFirst() {
    const index = State.stepRow(root.rows, -1, 1);
    if (index < 0)
      root.forceActiveFocus(Qt.TabFocusReason);
    else
      contents.focusRow(index);
  }

  function resetScroll() {
    scroll.contentY = scroll.originY;
  }

  Keys.onPressed: event => {
    if (root.keyboard && !State.isModifierKey(event.key)) {
      root.escapeRequested();
      event.accepted = true;
    }
  }

  TextMetrics {
    id: measure
    font: root.codeFont
    text: root.rows.reduce((longest, row) => {
      if (row.kind === "heading")
        return longest;
      const line = [row.name, row.params, row.text, row.type, row.aside].filter(Boolean).join(" ");
      return line.length > longest.length ? line : longest;
    }, "")
  }

  Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusS
    color: root.theme.mSurfaceVariant
    border.width: root.theme.borderS
    border.color: root.theme.mOutline
    layer.enabled: root.visible
    layer.effect: MultiEffect {
      shadowEnabled: true
      shadowColor: root.theme.mShadow
      shadowOpacity: 0.45
      shadowVerticalOffset: 8 * root.unit
      blurMax: 24
    }
  }

  HoverHandler { id: hover }
  // Claim card gestures without giving the viewport's editor the press or wheel.
  WheelHandler { blocking: true }
  MouseArea { anchors.fill: parent; preventStealing: true; acceptedButtons: Qt.AllButtons }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginM
    spacing: root.theme.marginXS

    RowLayout {
      id: head
      Layout.fillWidth: true
      Layout.leftMargin: root.theme.marginM
      Layout.rightMargin: root.theme.marginM
      spacing: root.theme.marginL
      Text {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        text: root.model?.path ?? ""
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
        color: root.theme.mOnSurfaceVariant
        font.family: root.codeFont.family
        font.pointSize: root.theme.fontSizeS
      }
      ValueTypePill {
        Layout.alignment: Qt.AlignTop
        theme: root.theme
        codeFont: root.codeFont
        typeName: root.model?.type ?? ""
        note: root.model?.typeNote ?? ""
      }
    }

    Flickable {
      id: scroll
      Layout.fillWidth: true
      Layout.fillHeight: true
      contentWidth: width
      contentHeight: contents.height
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      ScrollBar.vertical: ScrollBar {}

      ValueRows {
        id: contents
        theme: root.theme
        codeFont: root.codeFont
        rows: root.rows
        glyph: root.glyph
        width: scroll.width
        viewTop: scroll.contentY
        viewHeight: scroll.height
        keyboard: root.keyboard
        copiedKey: root.copiedKey
        onActivated: row => root.activated(row)
        onFoldRequested: (key, open) => root.foldRequested(key, open)
        onEscapeRequested: root.escapeRequested()
        onMethodsInView: keys => root.methodsInView(keys)
        onRevealRequested: (y, h) => { scroll.contentY = Math.max(0, Math.min(y, Math.max(scroll.contentY, y + h - scroll.height))); }
      }
    }
  }
}
