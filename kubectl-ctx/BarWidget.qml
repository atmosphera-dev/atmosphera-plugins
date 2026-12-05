import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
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

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor
  readonly property bool showErrorBadge: cfg.showErrorBadge ?? defaults.showErrorBadge ?? true
  readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screen?.name)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)

  implicitWidth: isVertical ? capsuleHeight : contentRow.implicitWidth + root.theme.marginM * 2
  implicitHeight: isVertical ? contentRow.implicitHeight + root.theme.marginM * 2 : capsuleHeight

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => {
      if (mouse.button === Qt.RightButton) {
        pluginApi?.showContextMenu(root, []);
      } else {
        if (pluginApi) pluginApi.openPanel(root.screen, root);
      }
    }
  }

  RowLayout {
    id: contentRow
    anchors.centerIn: parent
    spacing: root.theme.marginS

    AtmoIcon {
      icon: "topology-star-3"
      pointSize: root.theme.fontSizeL
      color: {
        if (root.showErrorBadge && root.main?.hasCriticalPod) return root.theme.mError;
        return root.theme.resolveColorKey(root.iconColorKey);
      }
    }

    NText {
      visible: !root.isVertical && root.main?.activeContext !== undefined && root.main?.activeContext !== ""
      text: {
        var ctx = root.main?.activeContext ?? "";
        var ns = root.main?.activeNamespace ?? "";
        if (ctx === "") return "";
        if (ns === "") return ctx;
        return ctx + " / " + ns;
      }
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurface
      elide: Text.ElideRight
      Layout.maximumWidth: capsuleHeight * 3
    }

    // Error badge dot
    Rectangle {
      visible: root.showErrorBadge && (root.main?.hasCriticalPod ?? false)
      width: Math.round(root.theme.fontSizeS * 0.6)
      height: width
      radius: width / 2
      color: root.theme.mError
      Layout.alignment: Qt.AlignVCenter
    }
  }
}
