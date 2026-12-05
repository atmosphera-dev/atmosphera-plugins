import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property ShellScreen screen
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  readonly property var mainInstance: pluginApi?.mainInstance ?? null
  readonly property var settingsConsumer: pluginApi?.settingsContext?.current() ? mainInstance?.settingsConsumerFor(pluginApi.settingsContext) : null
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)
  readonly property bool showBarText: settingsConsumer?.setting("showBarText", true) ?? true
  readonly property color stateColor: settingsConsumer?.connected ? root.theme.mPrimary : (settingsConsumer?.connecting ? root.theme.mSecondary : root.theme.mOnSurfaceVariant)

  implicitWidth: isVertical ? capsuleHeight : Math.round(contentRow.implicitWidth + root.theme.margin2M)
  implicitHeight: isVertical ? Math.round(contentRow.implicitHeight + root.theme.margin2M) : capsuleHeight

  onSettingsConsumerChanged: settingsConsumer?.activate(pluginApi)
  Component.onCompleted: settingsConsumer?.activate(pluginApi)

  Rectangle {
    anchors.fill: parent
    radius: root.theme.radiusM
    color: root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: root.theme.marginXS

      Image {
        property real iconSize: root.theme.toOdd(root.capsuleHeight * 0.42)

        Layout.preferredWidth: iconSize
        Layout.preferredHeight: iconSize
        source: Qt.resolvedUrl("assets/hermesagent.svg")
        sourceSize.width: iconSize
        sourceSize.height: iconSize
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        opacity: root.settingsConsumer?.sessionActive ? 1.0 : 0.72
      }

      NText {
        visible: root.showBarText && !root.isVertical
        text: root.settingsConsumer?.connecting ? pluginApi?.tr("widget.connecting") : pluginApi?.tr("widget.label")
        pointSize: root.barFontSize
        applyUiScale: false
        color: root.stateColor
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      hoverEnabled: true
      onClicked: mouse => {
        if (mouse.button === Qt.LeftButton) {
          pluginApi?.togglePanel(screen, root);
        } else if (mouse.button === Qt.RightButton) {
          pluginApi?.showContextMenu(root, []);
        }
      }
      onEntered: root.pluginApi?.showTooltip?.(root, root.settingsConsumer?.statusText ?? "", { side: "auto" })
      onExited: root.pluginApi?.hideTooltip?.(root)
    }
  }
}
