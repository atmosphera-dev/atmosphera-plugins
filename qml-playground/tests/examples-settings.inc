  QtObject {
    id: pmNativeProbe
    function find(item, predicate) {
      if (!item)
        return null;
      if (predicate(item))
        return item;
      for (const child of item.children ?? []) {
        const found = find(child, predicate);
        if (found)
          return found;
      }
      return null;
    }
  }

  IpcHandler {
    target: "pmNative"

    function rows(search: string): string {
      const window = SettingsPanelService.settingsWindow;
      if (!window?.visible)
        return "";
      const list = pmNativeProbe.find(window.contentItem, item => item.visible && item.objectName === "pm-available");
      if (!list)
        return "";
      list.pluginSearchText = search;
      return JSON.stringify(list.pmRows.map(row => ({id: row.id, source: row.source?.url, enabled: row.enabled, downloaded: row.downloaded})));
    }

    function download(id: string): string {
      const window = SettingsPanelService.settingsWindow;
      if (!window?.visible)
        return "";
      const row = pmNativeProbe.find(window.contentItem, item => item.visible && item.modelData?.id === id);
      const button = pmNativeProbe.find(row, item => item.visible && item.enabled && item.objectName === "pm-download");
      if (!button)
        return "";
      const point = button.mapToItem(window.contentItem, button.width / 2, button.height / 2);
      return JSON.stringify({key: row.modelData.key, source: row.modelData.source?.url,
                             x: point.x, y: point.y, width: window.contentItem.width,
                             height: window.contentItem.height, hovering: button.hovering});
    }
  }
