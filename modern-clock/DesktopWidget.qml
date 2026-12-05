import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  showBackground: false
  roundedCorners: false
  
  property var pluginApi: null
  readonly property var now: Time.now

  // DateTime Colour
  readonly property bool colourChoice: widgetData?.colourChoice ?? true

    readonly property color dayColour: colourChoice
      ? root.theme.resolveColorKey(widgetData?.dayColourChoice ?? "secondary")
      : (widgetData?.dayColourPicker ?? "black")

    readonly property color dateColour: colourChoice
      ? root.theme.resolveColorKey(widgetData?.dateColourChoice ?? "secondary")
      : (widgetData?.dateColourPicker ?? "black")

    readonly property color timeColour: colourChoice
      ? root.theme.resolveColorKey(widgetData?.timeColourChoice ?? "secondary")
      : (widgetData?.timeColourPicker ?? "black")

  // Font
  readonly property string customDayFont: widgetData?.customDayFont ?? root.customFont ?? Settings.data.ui.fontDefault
  readonly property string customDateFont: widgetData?.customDateFont ?? root.customFont ?? Settings.data.ui.fontDefault
  readonly property string customTimeFont: widgetData?.customTimeFont ?? root.customFont ?? Settings.data.ui.fontDefault
  readonly property real dayFontSize: widgetData?.dayFontSize ?? 1.0
  readonly property real dateFontSize: widgetData?.dateFontSize ?? 1.0
  readonly property real timeFontSize: widgetData?.timeFontSize ?? 1.0

  readonly property real textOpacity: widgetData?.textOpacity ?? 1.0
  readonly property real contentPadding: Math.round(root.theme.marginL * widgetScale)

  // Width = Max(FontWidth) + padding
  implicitWidth: Math.round(Math.max(
      (root.theme.fontSizeXXL * dayFontSize) * 9,   
      (root.theme.fontSizeM * dateFontSize) * 11, 
      (root.theme.fontSizeM * timeFontSize) * 10
  ) * widgetScale + (contentPadding * 2))

// Height = sum of fontSize + spacings + margins
  implicitHeight: Math.round((
      ((root.theme.fontSizeXXL * dayFontSize) + 
       (root.theme.fontSizeM * dateFontSize) + 
       (root.theme.fontSizeM * timeFontSize)) 
      * widgetScale * 1.4 // distance between lines of text
  ) + (root.theme.marginS * 2) + (contentPadding * 2))

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginS

    NText {
        opacity: textOpacity
        text: timeNowFormat("dddd").toUpperCase()
        font.pointSize: (root.theme.fontSizeXXL * dayFontSize) * widgetScale
        minimumPointSize: root.theme.fontSizeM * widgetScale
        color: dayColour
        wrapMode: Text.WordWrap
        Layout.alignment: Qt.AlignHCenter
        family: root.customDayFont ?? root.customFont
      }

      NText {
        opacity: textOpacity
        text: timeNowFormat("dd MMM yyyy").toUpperCase()
        font.pointSize: (root.theme.fontSizeM * dateFontSize) * widgetScale
        minimumPointSize: root.theme.fontSizeM * widgetScale
        color: dateColour
        wrapMode: Text.WordWrap
        Layout.alignment: Qt.AlignHCenter
        family: root.customDateFont ?? root.customFont
      }

      NText {
        opacity: textOpacity
        text: "- " + timeNowFormat("h:mm AP") + " -"
        font.pointSize: (root.theme.fontSizeM * timeFontSize) * widgetScale
        minimumPointSize: root.theme.fontSizeM * widgetScale
        color: timeColour
        wrapMode: Text.WordWrap
        Layout.alignment: Qt.AlignHCenter
        family: root.customTimeFont ?? root.customFont
      }
  }

  function timeNowFormat(format) {
    var currentTimeString = "";
    var timeStrings = I18n.locale.toString(root.now, format).split(" ");

    timeStrings.forEach((element, index) => {
      if (index === timeStrings.length - 1) {
        currentTimeString += element;
      }
      else {
        currentTimeString += element + " ";
      }
    
    });
    return currentTimeString;
  }
}
