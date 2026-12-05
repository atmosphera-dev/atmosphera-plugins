pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "Documents.js" as Documents

Rectangle {
  id: root

  required property var theme
  required property var tr
  required property string heading
  required property var source
  required property color tint
  required property bool chosen
  required property bool available
  signal used()
  signal edited(string value)
  readonly property bool choice: heading !== ""
  readonly property real uiScale: theme.uiScaleRatio
  readonly property real gutterWidth: Math.max(42 * uiScale, lineNumbers.implicitWidth)

  color: root.choice ? Qt.alpha(tint, 0.11) : "transparent"
  implicitHeight: column.implicitHeight

  ColumnLayout {
    id: column
    anchors.fill: parent
    spacing: 0

    Rectangle {
      visible: root.choice
      Layout.fillWidth: true
      color: Qt.alpha(root.tint, root.chosen ? 0.24 : 0.16)
      implicitHeight: headingRow.implicitHeight + 2 * root.theme.marginXS

      RowLayout {
        id: headingRow
        anchors.fill: parent
        anchors.leftMargin: root.theme.marginL
        anchors.rightMargin: root.theme.marginL
        spacing: root.theme.marginL

        Item {
          Layout.preferredWidth: root.gutterWidth
        }

        Text {
          Layout.fillWidth: true
          elide: Text.ElideRight
          text: root.heading
          textFormat: Text.PlainText
          color: root.theme.mOnSurface
          font.pixelSize: 13 * root.uiScale
          font.weight: root.theme.fontWeightSemiBold
        }

        EditorAction {
          objectName: "conflictUseThis"
          theme: root.theme
          text: root.tr(root.chosen ? "conflict.using-this" : "conflict.use-this")
          ink: root.theme.mOnSurface
          compact: true
          outlined: true
          enabled: root.available
          onClicked: root.used()
        }
      }
    }

    Flickable {
      Layout.fillWidth: true
      Layout.preferredHeight: body.implicitHeight + 2 * root.theme.marginS
      contentHeight: height
      contentWidth: Math.max(width, body.implicitWidth + 2 * root.theme.marginL)
      flickableDirection: Flickable.HorizontalFlick
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      ScrollBar.horizontal: ScrollBar {}

      RowLayout {
        id: body
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: root.theme.marginS
        anchors.leftMargin: root.theme.marginL
        spacing: root.theme.marginL

        Text {
          id: lineNumbers
          visible: root.source !== null
          Layout.alignment: Qt.AlignTop
          Layout.preferredWidth: root.gutterWidth
          horizontalAlignment: Text.AlignRight
          text: Documents.lineNumbers(code.lineCount)
          Accessible.ignored: true
          color: root.theme.mOnSurfaceVariant
          font: code.font
        }

        TextEdit {
          id: code
          property bool loaded: false
          objectName: "conflictSourceText"
          visible: root.source !== null
          focusPolicy: root.source !== null && root.choice && root.available ? Qt.StrongFocus : Qt.NoFocus
          selectByMouse: true
          readOnly: !root.choice || !root.available
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.NoWrap
          text: root.source ?? ""
          color: root.theme.mOnSurface
          font.family: "monospace"
          font.pixelSize: 14 * root.uiScale
          Accessible.name: root.heading
          Component.onCompleted: loaded = true
          onTextChanged: if (loaded && !readOnly) root.edited(text)
        }

        Text {
          visible: root.source === null
          text: root.tr("conflict.removed")
          color: root.theme.mOnSurfaceVariant
          font.pixelSize: root.theme.fontSizeS
        }
      }
    }
  }
}
