  IpcHandler {
    target: "cohortDockToplevels"

    function inventory(key: string, appId: string): string {
      const main = Service.getPluginAPI(key)?.mainInstance;
      const screen = Quickshell.screens[0];
      const root = main?.data[0]?.instances?.find(row => row.modelData === screen);
      if (!root) return "null";
      const seen = new Set();
      function tile(item) {
        if (!item || seen.has(item)) return null;
        seen.add(item);
        if (item.objectName === "dockAppButton" && item.appId === appId && item.visible && item.width > 0 && item.height > 0)
          return {running: item.isRunning, width: item.width, height: item.height};
        for (const child of [item.contentItem, item.item, ...(item.data ?? []), ...(item.children ?? [])]) {
          const button = tile(child);
          if (button) return button;
        }
        return null;
      }
      const isPresent = DockFixtureWayland.ToplevelManager.toplevels.values.some(window => window.appId === appId);
      return JSON.stringify({present: isPresent, model: root.dockApps.filter(row => row.appId === appId).length,
        windowCount: root.dockApps.length, tile: tile(root)});
    }
  }
