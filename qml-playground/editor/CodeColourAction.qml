pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import qs.Widgets

EditorAction {
  id: root

  required property string scheme
  required property var tr
  signal schemeRequested(string scheme)

  objectName: "playgroundCodeColourAction"
  compact: true
  text: root.tr("editor.code-colour-" + root.scheme)
  tooltipText: root.tr("editor.code-colours")
  Accessible.description: tooltipText
  onClicked: root.toggleMenu()

  function toggleMenu(): void {
    if (schemes.visible) {
      schemes.close();
    } else {
      if (!root.activeFocus)
        root.forceActiveFocus(Qt.OtherFocusReason);
      schemes.open();
    }
  }

  ButtonGroup { id: selection }

  Menu {
    id: schemes
    objectName: "playgroundCodeColourMenu"
    parent: root
    y: root.height
    popupType: Popup.Item
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    title: root.tooltipText
    padding: root.theme.marginXS
    implicitWidth: Math.max(rich.implicitWidth, balanced.implicitWidth, simple.implicitWidth) + leftPadding + rightPadding
    font.pixelSize: 12 * root.uiScale
    font.weight: root.theme.fontWeightMedium

    background: Rectangle {
      radius: root.theme.radiusXS
      color: root.theme.mSurfaceVariant
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    SchemeRow { id: rich; value: "rich" }
    SchemeRow { id: balanced; value: "balanced" }
    SchemeRow { id: simple; value: "simple" }
  }

  component SchemeRow: MenuItem {
    id: row
    required property string value

    objectName: "playgroundCodeColour-" + row.value
    text: root.tr("editor.code-colour-" + row.value)
    checkable: true
    checked: root.scheme === row.value
    ButtonGroup.group: selection
    onTriggered: root.schemeRequested(row.value)
    spacing: root.theme.marginS
    horizontalPadding: root.horizontalPadding
    verticalPadding: root.theme.marginXS
    implicitHeight: Math.max(root.implicitHeight, implicitContentHeight + topPadding + bottomPadding)
    indicator: null

    contentItem: RowLayout {
      spacing: row.spacing

      Item {
        Layout.preferredHeight: check.implicitHeight
        Layout.preferredWidth: check.implicitWidth

        AtmoIcon {
          id: check
          anchors.centerIn: parent
          visible: row.checked
          applyUiScale: false
          icon: "check"
          pointSize: row.font.pixelSize
          color: row.highlighted ? root.theme.mOnHover : root.theme.mOnSurface
        }
      }

      Text {
        Layout.fillWidth: true
        text: row.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font: row.font
        color: row.highlighted ? root.theme.mOnHover : root.theme.mOnSurface
      }
    }

    background: Rectangle {
      radius: root.theme.radiusXS
      color: row.highlighted ? root.theme.mHover : "transparent"
    }
  }
}
