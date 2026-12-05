import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Compact color pill: circle + hex code + optional paste icon.
// Opens NColorPickerDialog on click. Used in pairs (bg + text) per keybind category.
Rectangle {
  property var theme
  id: pill

  property var screen
  property string hexValue: ""
  property color displayColor: "#888888"
  property bool textMode: false
  property string letter: "A"
  property color textModeBg: "#444444"
  property string clipboardHex: ""
  property string placeholderText: ""

  signal colorPicked(color value)
  signal pasteRequested(string hex)

  readonly property bool hasClipboardColor: clipboardHex.length > 0 &&
                                            clipboardHex.toLowerCase() !== hexValue.toLowerCase()

  implicitWidth: 150
  implicitHeight: Math.round(pill.theme.baseWidgetSize * 1.1)

  radius: pill.theme.iRadiusM
  color: pill.theme.mSurface
  border.color: mouseArea.containsMouse ? pill.theme.mPrimary : pill.theme.mOutline
  border.width: pill.theme.borderS

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      var startColor = pill.hexValue.length > 0 ? pill.hexValue : pill.displayColor;
      var dialog = dialogFactory.createObject(Overlay.overlay, {
        "selectedColor": startColor,
        "screen": pill.screen
      }) as NColorPickerDialog;
      if (!dialog) return;
      dialog.colorSelected.connect(function(c) {
        pill.colorPicked(c);
      });
      dialog.open();
    }
  }

  Component {
    id: dialogFactory
    NColorPickerDialog {}
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: pill.theme.marginS
    anchors.rightMargin: pill.theme.marginS
    spacing: pill.theme.marginS

    Rectangle {
      Layout.preferredWidth: pill.height * 0.62
      Layout.preferredHeight: pill.height * 0.62
      radius: width / 2
      color: pill.textMode ? pill.textModeBg : pill.displayColor
      border.color: pill.theme.mOutline
      border.width: pill.theme.borderS

      NText {
        anchors.centerIn: parent
        visible: pill.textMode
        text: pill.letter
        color: pill.displayColor
        font.weight: pill.theme.fontWeightBold
        pointSize: pill.theme.fontSizeS
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      text: pill.hexValue.length > 0
            ? pill.hexValue.toUpperCase()
            : (pill.placeholderText.length > 0 ? pill.placeholderText : "auto")
      family: Settings.data.ui.fontFixed
      color: pill.hexValue.length > 0 ? pill.theme.mOnSurface : pill.theme.mOnSurfaceVariant
      pointSize: pill.theme.fontSizeXS
      elide: Text.ElideRight
    }

    Rectangle {
      Layout.preferredWidth: pill.height * 0.62
      Layout.preferredHeight: pill.height * 0.62
      visible: pill.hasClipboardColor
      radius: width / 2
      color: pasteArea.containsMouse ? pill.theme.mPrimary : pill.theme.mSurfaceVariant
      border.color: pill.theme.mOutline
      border.width: pill.theme.borderS

      AtmoIcon {
        anchors.centerIn: parent
        icon: "clipboard"
        color: pasteArea.containsMouse ? pill.theme.mOnPrimary : pill.theme.mOnSurfaceVariant
        pointSize: pill.theme.fontSizeS
      }

      MouseArea {
        id: pasteArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.pasteRequested(pill.clipboardHex)
      }

      ToolTip.visible: pasteArea.containsMouse && pill.clipboardHex.length > 0
      ToolTip.text: pill.clipboardHex.toUpperCase()
      ToolTip.delay: 400
    }
  }
}
