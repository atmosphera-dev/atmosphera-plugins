import QtQuick
import QtQuick.Layouts
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  implicitWidth: Math.round(240 * widgetScale)
  implicitHeight: Math.round(140 * widgetScale)
  width: implicitWidth
  height: implicitHeight

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property bool hasData: mainInstance?.hasData ?? false
  readonly property int aqi: hasData ? mainInstance.getAqi() : 0
  readonly property string aqiColor: hasData ? mainInstance.getAqiColor(aqi) : root.theme.mOnSurfaceVariant

  ColumnLayout {
    anchors {
      fill: parent
      margins: root.theme.marginL * root.widgetScale
    }
    spacing: root.theme.marginS * root.widgetScale

    // AQI number
    NText {
      Layout.alignment: Qt.AlignHCenter
      text: root.hasData ? root.aqi.toString() : "--"
      pointSize: root.theme.fontSizeXXL * 2
      font.weight: Font.Bold
      color: root.aqiColor
    }

    // Level label
    NText {
      Layout.alignment: Qt.AlignHCenter
      text: root.hasData ? pluginApi?.tr(root.mainInstance.getAqiLevel(root.aqi)) : pluginApi?.tr("desktop.noData")
      pointSize: root.theme.fontSizeM
      color: root.aqiColor
    }

    // City name
    NText {
      Layout.alignment: Qt.AlignHCenter
      visible: root.hasData
      text: root.mainInstance?.getLocationName() ?? ""
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurfaceVariant
    }

    // PM2.5 / PM10 row
    RowLayout {
      Layout.alignment: Qt.AlignHCenter
      visible: root.hasData
      spacing: root.theme.marginL * root.widgetScale

      NText {
        text: pluginApi?.tr("pollutants.pm25Short", {
                              value: root.hasData ? Math.round(root.mainInstance.pm25 * 10) / 10 : "--"
                            })
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
      }

      NText {
        text: pluginApi?.tr("pollutants.pm10Short", {
                              value: root.hasData ? Math.round(root.mainInstance.pm10 * 10) / 10 : "--"
                            })
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
      }
    }
  }

  // Hover tip overlay
  Rectangle {
    id: hoverTip
    width: root.width - (root.theme.marginL * root.widgetScale)
    height: root.height - (root.theme.marginL * root.widgetScale)
    anchors.centerIn: parent
    radius: root.theme.radiusL
    color: root.theme.mShadow
    visible: false
    opacity: 0

    Behavior on opacity {
      NumberAnimation {
        duration: 200
        easing.type: Easing.InOutQuad
      }
    }

    NText {
      anchors.centerIn: parent
      text: pluginApi?.tr("desktop.tipLeft") + "\n" + pluginApi?.tr("desktop.tipMiddle") + "\n" + pluginApi?.tr("desktop.tipRight")
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurface
      horizontalAlignment: Text.AlignHCenter
    }
  }

  Timer {
    id: hoverTimer
    interval: 1500
    repeat: false
    onTriggered: {
      hoverTip.visible = true;
      hoverTip.opacity = 0.85;
    }
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    hoverEnabled: true

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi)
          pluginApi.togglePanel(null, root);
      } else if (mouse.button === Qt.MiddleButton) {
        root.mainInstance?.refresh();
      } else if (mouse.button === Qt.RightButton) {
        root.pluginApi?.openSettings(root);
      }
    }

    onEntered: {
      hoverTimer.restart();
    }

    onExited: {
      hoverTimer.stop();
      hoverTip.opacity = 0;
      hoverTip.visible = false;
    }
  }
}
