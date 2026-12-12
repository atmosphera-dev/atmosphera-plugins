  QtObject {
    id: hardwareFixture
    property int batteryClicks: 0
    property var batteryArea: null

    function bar(identifier, section) {
      return examplesFixture.configuredBarItem(identifier, section);
    }

    function corePanel(name) {
      return PanelService.getPanel(name, Quickshell.screens[0], false);
    }

    function placedPanel(identifier) {
      const item = bar(identifier, "right");
      const api = item?.pluginApi;
      const panel = api?.panelHost;
      return panel?.isPanelOpen && panel.currentPluginApi === api ? panel : null;
    }

    function surface(role, identifier) {
      if (role === "bar")
        return bar(identifier, identifier.startsWith("plugin:") ? "right" : "left");
      if (role === "panel") {
        if (identifier.startsWith("plugin:")) {
          const panel = placedPanel(identifier);
          return panel?.pluginInstance ?? null;
        }
        if (identifier.includes(":")) return examplesFixture.panelFor(identifier);
        const panel = corePanel(identifier);
        return panel?.isPanelOpen ? panel.panelFeedback.view : null;
      }
      if (role === "shortcut") {
        const panel = surface("panel", "controlCenterPanel");
        const wrapper = examplesFixture.find(panel, item => item.widgetId === identifier && item.widgetScreen !== undefined);
        return examplesFixture.find(wrapper, item => item.entryPoint === "controlCenterWidget")?.item;
      }
      return null;
    }
  }

  IpcHandler {
    target: "builtinHardware"

    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }

    function clickState(role: string, address: string, widgetId: string): string {
      return role === "bar" ? motionProbe.barState(address, widgetId) : "null";
    }

    function geometry(role: string, identifier: string): string {
      const item = hardwareFixture.surface(role, identifier);
      if (!item) return "null";
      const center = item.mapToGlobal(item.width / 2, item.height / 2);
      return JSON.stringify({width: item.width, height: item.height, visible: item.visible,
        settingsReady: item.pluginApi?.settingsReady === true, showAtmospheraPerformance: item.showAtmospheraPerformance,
        preferredWidth: item.contentPreferredWidth,
        point: [Math.round(center.x), Math.round(center.y)], texts: examplesFixture.values(item, "text"),
        icons: examplesFixture.values(item, "icon")});
    }

    function barState(identifier: string, section: string): string {
      const item = hardwareFixture.bar(identifier, section);
      if (!item) return "null";
      const api = item.pluginApi;
      return JSON.stringify({visible: item.visible, ready: item.isReady, percent: item.percent,
        displayMode: item.displayMode, hideIfNotDetected: item.hideIfNotDetected,
        viewSettings: item.widgetSettings, apiSettings: api?.pluginSettings, apiReady: api?.settingsReady,
        settingsError: api?.settingsError, placement: api?.placement, screen: item.screen?.name});
    }

    function watchBattery(identifier: string): bool {
      const item = hardwareFixture.bar(identifier, "right");
      const area = examplesFixture.find(item, child => child.visible && child.containsMouse !== undefined && child.clicked !== undefined);
      if (!area) return false;
      hardwareFixture.batteryArea = area;
      hardwareFixture.batteryClicks = 0;
      area.clicked.connect(() => { hardwareFixture.batteryClicks++; });
      return true;
    }

    function batteryClick(identifier: string): string {
      const item = hardwareFixture.bar(identifier, "right");
      const panel = item?.pluginApi?.panelHost;
      const area = hardwareFixture.batteryArea;
      return JSON.stringify({clicks: hardwareFixture.batteryClicks, hovered: area?.containsMouse,
        mouse: area ? [area.mouseX, area.mouseY, area.width, area.height] : null,
        ownsPanel: !!panel?.isPanelOpen && panel.currentPluginApi === item.pluginApi,
        slot: panel?.currentPluginId, panelVisible: !!examplesFixture.panelFor(identifier.substring(7))});
    }

    function capture(role: string, identifier: string, path: string): bool {
      const item = hardwareFixture.surface(role, identifier);
      if (!item?.visible) return false;
      examplesFixture.captureStatus = "pending";
      return item.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }

    function closeCorePanel(name: string): bool {
      const panel = hardwareFixture.corePanel(name);
      if (!panel?.isPanelOpen) return false;
      panel.close();
      return true;
    }

    function closePlacedPanel(identifier: string): bool {
      const panel = hardwareFixture.placedPanel(identifier);
      return !!panel && panel.currentPluginApi.closePanel(Quickshell.screens[0]);
    }

    function sampling(): string {
      return JSON.stringify({stats: Object.keys(HardwareStats.SystemStatService._registered).sort(),
        keys: Object.keys(HardwareKeys.LockKeysService._registered).sort()});
    }

    function admissions(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const staged = workspace?.tickets.get(key)?.staged;
      return JSON.stringify(staged ? {generation: staged.generation, entries: staged.admissions} : null);
    }

    function openSource(key: string, file: string): bool {
      const win = editorFixture.window();
      if (!win?.visible) return false;
      win.openFile(key, file);
      return true;
    }
  }
