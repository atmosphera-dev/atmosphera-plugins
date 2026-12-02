import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Services.System
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  // Plugin API (injected by PluginService)
  property var pluginApi: null
  readonly property var hostLayout: pluginApi?.layoutFor(root)
  // Results belong to this API's selected configuration client.
  readonly property var updater: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Per-screen bar properties (for multi-monitor and vertical bar support)
  readonly property string screenName: screen.name ?? ""
  readonly property string barPosition: root.hostLayout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isBarVertical: root.hostLayout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.hostLayout?.capsuleHeight ?? Style.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.hostLayout?.barFontSize ?? Style.getBarFontSizeForScreen(screenName)

  // Customizable appearance
  readonly property bool boldText: pluginApi?.pluginSettings?.boldText ?? pluginApi?.manifest?.metadata?.defaultSettings?.boldText ?? true

  // Customizable icon
  readonly property string iconName: pluginApi?.pluginSettings?.iconName || pluginApi?.manifest?.metadata?.defaultSettings?.iconName
  readonly property bool useDistroLogo: pluginApi?.pluginSettings?.useDistroLogo ?? pluginApi?.manifest?.metadata?.defaultSettings?.useDistroLogo ?? false
  readonly property string customIconPath: pluginApi?.pluginSettings?.customIconPath ?? pluginApi?.manifest?.metadata?.defaultSettings?.customIconPath ?? ""
  readonly property bool enableColorization: pluginApi?.pluginSettings?.enableColorization ?? pluginApi?.manifest?.metadata?.defaultSettings?.enableColorization ?? false
  readonly property string iconColorKey: pluginApi?.pluginSettings?.iconColor ?? pluginApi?.manifest?.metadata?.defaultSettings?.iconColor ?? "none"
  readonly property color iconColor: enableColorization ? AtmoColor.resolveColorKey(iconColorKey) : AtmoColor.mPrimary

  // Content dimensions (visual capsule size)
  readonly property real contentWidth: isBarVertical ? capsuleHeight : layout.implicitWidth + Style.marginM * 2
  readonly property real contentHeight: isBarVertical ? layout.implicitHeight + Style.marginM * 2 : capsuleHeight

  // Widget dimensions (extends to full bar height for better click area)
  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // Hide on empty
  visible: (root.updater?.updates ?? []).length | !(pluginApi.pluginSettings.hideOnEmpty ?? pluginApi.manifest.metadata.defaultSettings.hideOnEmpty)

  // Tooltip Text
  property string tooltipText: (root.updater?.systemStr ?? "") + ((root.updater?.aurStr ?? "") ? "\n" + (root.updater?.aurStr ?? "") : "") + ((root.updater?.flatpakStr ?? "") ? "\n" + (root.updater?.flatpakStr ?? "") : "")
  property string tooltipTextTrimmed: root.tooltipText.split("\n").slice(0, 30).join("\n")

  // Visual capsule - centered within the full click area
  Rectangle {
    id: visualCapsule
    x: Style.pixelAlignCenter(parent.width, width)
    y: Style.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? AtmoColor.mHover : ((root.updater?.noctaliaUpdate ?? false) ? "#40" + AtmoColor.mTertiary.toString().slice(1) : Style.capsuleColor)
    radius: Style.radiusL
    border.color: Style.capsuleBorderColor
    border.width: Style.capsuleBorderWidth
    Item {
      id: layout
      anchors.centerIn: parent
      implicitWidth: contentHorizontal.visible ? contentHorizontal.implicitWidth : contentVertical.implicitWidth
      implicitHeight: contentHorizontal.visible ? contentHorizontal.implicitHeight : contentVertical.implicitHeight

      RowLayout { // Horizontal Widget
        id: contentHorizontal
        visible: !root.isBarVertical
        anchors.centerIn: parent
        spacing: Style.marginS
        AtmoIcon { // Theme icon
          visible: !(root.updater?.refreshing ?? false) && root.customIconPath === "" && !root.useDistroLogo
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : ((root.updater?.noctaliaUpdate ?? false) ? AtmoColor.mHover : root.iconColor)
          icon: ((root.updater?.noctaliaUpdate ?? false) | mouseArea.containsMouse) ? root.iconName + "-filled" : root.iconName
        }
        NImageIcon { // Custom file or distro logo, through the shared image owner
          visible: !(root.updater?.refreshing ?? false) && (root.useDistroLogo || root.customIconPath !== "")
          Layout.preferredWidth: root.capsuleHeight * 0.6
          Layout.preferredHeight: root.capsuleHeight * 0.6
          source: {
            if (root.useDistroLogo)
              return HostService.osLogo;
            if (root.customIconPath !== "")
              return root.customIconPath.startsWith("file://") ? root.customIconPath : "file://" + root.customIconPath;
            return "";
          }
          smooth: true
          layer.enabled: root.enableColorization && (root.useDistroLogo || root.customIconPath !== "")
          layer.effect: ShaderEffect {
            property color targetColor: mouseArea.containsMouse ? AtmoColor.mOnHover : root.iconColor
            property real colorizeMode: 2.0
            fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
          }
        }
        AtmoIcon { // Loading spinner
          icon: "loader"
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurfaceVariant
          visible: (root.updater?.refreshing ?? false)

          RotationAnimator on rotation {
            running: (root.updater?.refreshing ?? false)
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
          }
        }
        NText { // Count
          visible: !(root.updater?.refreshing ?? false)
          text: ((root.updater?.updates ?? []).length).toString()
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : ((root.updater?.noctaliaUpdate ?? false) ? AtmoColor.mSecondary : AtmoColor.mOnSurface)
          pointSize: root.barFontSize
          applyUiScale: false
          font.weight: root.boldText ? Font.Bold : Font.Normal
        }
      }

      ColumnLayout { // Vertical Widget
        id: contentVertical
        visible: root.isBarVertical
        anchors.centerIn: parent
        spacing: Style.marginS
        NText { // Count
          visible: !(root.updater?.refreshing ?? false)
          text: (root.updater?.updates ?? []).length.toString()
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : ((root.updater?.noctaliaUpdate ?? false) ? AtmoColor.mSecondary : AtmoColor.mOnSurface)
          pointSize: root.barFontSize
          applyUiScale: false
          font.weight: root.boldText ? Font.Bold : Font.Normal
        }
        AtmoIcon { // Theme icon
          visible: !(root.updater?.refreshing ?? false) && root.customIconPath === "" && !root.useDistroLogo
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : ((root.updater?.noctaliaUpdate ?? false) ? AtmoColor.mHover : root.iconColor)
          icon: ((root.updater?.noctaliaUpdate ?? false) | mouseArea.containsMouse) ? root.iconName + "-filled" : root.iconName
        }
        NImageIcon { // Custom file or distro logo, through the shared image owner
          visible: !(root.updater?.refreshing ?? false) && (root.useDistroLogo || root.customIconPath !== "")
          Layout.preferredWidth: root.capsuleHeight * 0.6
          Layout.preferredHeight: root.capsuleHeight * 0.6
          source: {
            if (root.useDistroLogo)
              return HostService.osLogo;
            if (root.customIconPath !== "")
              return root.customIconPath.startsWith("file://") ? root.customIconPath : "file://" + root.customIconPath;
            return "";
          }
          smooth: true
          layer.enabled: root.enableColorization && (root.useDistroLogo || root.customIconPath !== "")
          layer.effect: ShaderEffect {
            property color targetColor: mouseArea.containsMouse ? AtmoColor.mOnHover : root.iconColor
            property real colorizeMode: 2.0
            fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
          }
        }
        AtmoIcon { // Loading spinner
          icon: "loader"
          color: mouseArea.containsMouse ? AtmoColor.mOnHover : AtmoColor.mOnSurfaceVariant
          visible: (root.updater?.refreshing ?? false)

          RotationAnimator on rotation {
            running: (root.updater?.refreshing ?? false)
            from: 0
            to: 360
            duration: 1000
            loops: Animation.Infinite
          }
        }
      }
    }
  }

  NPopupContextMenu { // Context menu
    id: contextMenu
    model: [
      {
        "label": pluginApi.tr("context.refresh"),
        "action": "refresh",
        "icon": "refresh"
      },
      {
        "label": pluginApi.tr("context.update"),
        "action": "update",
        "icon": "arrow-big-down-lines"
      },
      {
        "label": pluginApi.tr("context.settings"),
        "action": "settings",
        "icon": "settings"
      }
    ]

    onTriggered: action => {
      // Always close the menu first
      contextMenu.close();
      PanelService.closeContextMenu(screen);

      // Handle actions
      if (action === "refresh") {
        Logger.d("Arch Updater", "Refreshing from context menu...");
        root.updater?.refresh(); // Refresh available updates
      } else if (action === "update") {
        Logger.d("Arch Updater", "Updating from context menu...");
        root.updater?.update(); // Update
      } else if (action === "settings") {
        Logger.d("Arch Updater", "Opening settings from context menu...");
        BarService.openPluginSettings(screen, pluginApi.manifest); // Open plugin settings
      }
    }
  }

  MouseArea { // MouseArea at root level for extended click area
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        Logger.d("Arch Updater", "Opening panel from bar...");
        pluginApi.openPanel(root.screen, root); // Open panel
      } else if (mouse.button === Qt.RightButton) {
        Logger.d("Arch Updater", "Opening context menu from bar...");
        PanelService.showContextMenu(contextMenu, root, screen); // Open context menu
      } else if (mouse.button === Qt.MiddleButton) {
        Logger.d("Arch Updater", "Refreshing from bar...");
        root.updater?.refresh(); // Refresh available updates
      }
    }
    onEntered: {
      // Tooltip shows available updates for both system and flatpak
      if (pluginApi.pluginSettings.tooltip ?? pluginApi.manifest.metadata.defaultSettings.tooltip) {
        TooltipService.show(root, ((root.updater?.noctaliaUpdate ?? false) ? pluginApi.tr("tooltip.noctaliaUpdates") : pluginApi.tr("tooltip.availableUpdates")) + "\n---------------\n" + (root.tooltipTextTrimmed !== root.tooltipText ? root.tooltipTextTrimmed + "\n..." : root.tooltipTextTrimmed), (root.hostLayout?.tooltipDirection ?? BarService.getTooltipDirection(root.screen?.name)));
      }
    }

    onExited: {
      TooltipService.hide();
    }
  }
}
