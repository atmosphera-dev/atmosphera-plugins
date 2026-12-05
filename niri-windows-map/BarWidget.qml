import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  // Injected by the plugin system
  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  icon: "map"
  tooltipText: "Niri Windows Map"
  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen ? screen.name : "")
  applyUiScale: false
  colorBg: root.theme.capsuleColor
  colorFg: root.theme.mOnSurface
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: root.theme.capsuleBorderColor
  colorBorderHover: root.theme.capsuleBorderColor

  readonly property string _size: pluginApi?.pluginSettings?.panelSize || "regular"
  readonly property string _corner: pluginApi?.pluginSettings?.corner || "bottomRight"

  readonly property var _sizeNames: ({
                                       "compact": "Compact",
                                       "regular": "Regular",
                                       "large": "Large"
                                     })
  readonly property var _cornerNames: ({
                                         "topLeft": "Top left",
                                         "topCenter": "Top center",
                                         "topRight": "Top right",
                                         "bottomLeft": "Bottom left",
                                         "bottomCenter": "Bottom center",
                                         "bottomRight": "Bottom right"
                                       })

  // Flat context menu: all size + position options in one list with
  // disabled section headers. Options reserve an icon slot on the left;
  // only the current value shows a check icon there
  function _option(key, name, current) {
    let opt = {
      "label": name,
      "id": key,
      "reserveIconSpace": true
    };
    if (current)
      opt.icon = Icon.check;
    return opt;
  }

  function _rootModel() {
    let items = [
          {
            "label": "Size",
            "id": "hdr-size",
            "enabled": false
          }
        ];
    for (const key of ["compact", "regular", "large"])
      items.push(root._option("size:" + key, _sizeNames[key], _size === key));
    items.push({
                 "label": "Position",
                 "id": "hdr-corner",
                 "enabled": false
               });
    for (const key of ["topLeft", "topCenter", "topRight", "bottomLeft", "bottomCenter", "bottomRight"])
      items.push(root._option("corner:" + key, _cornerNames[key], _corner === key));
    return items;
  }

  onClicked: {
    if (pluginApi) {
      // Don't pass this widget as the anchor button — the panel has explicit
      // bottom-right anchors; button-relative positioning would put it at the
      // bar instead.
      pluginApi.openPanel(root.screen);
    }
  }

  onRightClicked: root.openWidgetMenu()

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => root._rootModel(), action => {
      if (action.startsWith("size:"))
        pluginApi.pluginSettings.panelSize = action.substring(5);
      else if (action.startsWith("corner:"))
        pluginApi.pluginSettings.corner = action.substring(7);
      else
        return;

      pluginApi.saveSettings();
    });
  }
}
