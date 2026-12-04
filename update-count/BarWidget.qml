import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var hostLayout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0
  property bool hovered: false

  // Bar positioning properties
  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.hostLayout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.hostLayout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real barHeight: root.hostLayout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
  readonly property real capsuleHeight: root.hostLayout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.hostLayout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  property string currentIconName: pluginApi?.pluginSettings?.currentIconName || pluginApi?.manifest?.metadata?.defaultSettings?.currentIconName
  property bool hideOnZero: pluginApi?.pluginSettings.hideOnZero || pluginApi?.manifest?.metadata.defaultSettings?.hideOnZero
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property bool isVisible: (settingsConsumer?.updateCount > 0) || !root.hideOnZero
  visible: root.isVisible
  // also set opacity to zero when invisible as we use opacity to hide the barWidgetLoader
  opacity: root.isVisible ? 1.0 : 0.0

  readonly property real contentWidth: isVertical ? root.capsuleHeight : layout.implicitWidth + root.theme.marginS * 2
  readonly property real contentHeight: isVertical ? layout.implicitHeight + root.theme.marginS * 2 : root.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  //
  // ------ Widget ------
  //
  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: root.hovered ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusM
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    Item {
      id: layout
      anchors.centerIn: parent

      implicitWidth: grid.implicitWidth
      implicitHeight: grid.implicitHeight

      GridLayout {
        id: grid
        columns: root.isVertical ? 1 : 2
        rowSpacing: root.theme.marginS
        columnSpacing: root.theme.marginS

        AtmoIcon {
          Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
          icon: root.currentIconName
          color: root.hovered ? root.theme.mOnHover : root.theme.mOnSurface
        }

        NText {
          Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
          text: root.settingsConsumer?.updateCount.toString()
          color: root.hovered ? root.theme.mOnHover : root.theme.mOnSurface
          pointSize: root.barFontSize
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: root.settingsConsumer?.updateCount > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

    onEntered: {
      root.hovered = true;
      buildTooltip();
    }

    onExited: {
      root.hovered = false;
      root.pluginApi?.hideTooltip?.(root);
    }

    onPressed: mouse => {
      root.pluginApi?.hideTooltip?.(root);

      if (mouse.button == Qt.LeftButton && root.settingsConsumer?.updateCount > 0)
        root.settingsConsumer?.startDoSystemUpdate();
      else if (mouse.button == Qt.RightButton)
        root.openWidgetMenu();
    }

  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [{
      id: "run-update-cmd",
      label: "Update",
      icon: "arrow-up-from-arc",
      enabled: root.settingsConsumer?.updateCount > 0
    }], action => {
      if (action === "run-update-cmd")
        root.settingsConsumer?.startDoSystemUpdate();
    });
  }

  function buildTooltip() {
    const updateCount = root.settingsConsumer?.updateCount

    if (updateCount === 0) {
      root.pluginApi?.showTooltip?.(root, pluginApi?.tr("tooltip.noUpdatesAvailable"));
    } else {
      root.pluginApi?.showTooltip?.(root, pluginApi?.tr("tooltip.updatesAvailable"));
    }
  }
}
