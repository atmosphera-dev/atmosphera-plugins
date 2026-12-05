import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  readonly property string activeColorKey: pluginApi?.pluginSettings?.activeColor ?? pluginApi?.manifest?.metadata?.defaultSettings?.activeColor ?? "primary"

  readonly property bool showProfileLabel: pluginApi?.pluginSettings?.showProfileLabel ?? pluginApi?.manifest?.metadata?.defaultSettings?.showProfileLabel ?? true

  readonly property bool hasActiveProfile: (mainInstance?.activeProfile ?? "") !== ""

  readonly property color resolvedIconColor: {
    var resolved = root.theme.resolveColorKeyOptional(activeColorKey);
    if (!resolved || resolved === "transparent" || resolved.a === 0)
      return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface;
    return resolved;
  }

  readonly property real contentWidth: {
    if (!(mainInstance?.moniqueInstalled ?? false)) {
      return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight);
    }
    if (hasActiveProfile && showProfileLabel) {
      return contentRow.implicitWidth + root.theme.marginM * 2;
    }
    return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight);
  }
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: root.theme.marginS

      AtmoIcon {
        icon: "device-desktop"
        pointSize: root.theme.toOdd((root.layout?.capsuleHeight ?? root.theme.capsuleHeight) * 0.48)
        applyUiScale: false
        color: root.resolvedIconColor
        opacity: 1.0
      }

      NText {
        visible: root.hasActiveProfile && root.showProfileLabel
        text: mainInstance?.activeProfile ?? ""
        pointSize: root.theme.fontSizeXS
        color: root.resolvedIconColor
        Layout.leftMargin: root.theme.marginXS
        Layout.rightMargin: root.theme.marginS
      }
    }
  }

  Process {
    id: openMoniqueProcess
    command: [mainInstance?.moniquePath ?? "monique"]
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("actions.open-monique"),
        "id": "open-monique",
        "icon": "device-desktop-cog",
        "enabled": mainInstance?.moniqueInstalled ?? false
      }
    ], action => {
      if (action === "open-monique") {
        openMoniqueProcess.running = true;
      }
    });
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onEntered: {
      if (root.hasActiveProfile)
        root.pluginApi?.showTooltip?.(root, mainInstance.activeProfile);
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        pluginApi?.openPanel(root.screen, root);
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }
}
