  QtObject {
    id: connectionsFixture
    function bar(identifier, section) {
      return examplesFixture.configuredBarItem(identifier, section);
    }

    function menuOwner(item) {
      for (let parent = item?.parent; parent; parent = parent.parent) {
        if (parent._pluginPresentation?.view === item)
          return parent._pluginPresentation;
      }
      return null;
    }

    function corePanel(name) {
      return PanelService.getPanel(name, Quickshell.screens[0], false);
    }

    function shortcutItem(wrapper) {
      return examplesFixture.find(wrapper, item => item.entryPoint === "controlCenterWidget")?.item;
    }

    function shortcutPanel() {
      const panel = corePanel("controlCenterPanel");
      return panel?.keyboardActive && panel.panelFeedback.view?.visible ? panel.panelFeedback.view : null;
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
        const wrapper = examplesFixture.find(shortcutPanel(), item => item.widgetId === identifier && item.widgetScreen !== undefined);
        return shortcutItem(wrapper);
      }
      return null;
    }

    function vpnPopup(identifier) {
      const host = menuOwner(surface("bar", identifier));
      const popup = PanelService.getPluginPopupMenuWindow(Quickshell.screens[0]);
      return host && popup?.ownsPluginMenu(host) && popup.popupContentItem?.visible ? popup : null;
    }

    function clickItems(role, identifier) {
      if (role === "shortcut") {
        return examplesFixture.visibleItems(shortcutPanel(), item => item.widgetId && item.widgetScreen !== undefined)
          .map(wrapper => [wrapper.widgetId, shortcutItem(wrapper)]);
      }
      if (role === "editor") {
        const content = editorFixture.window()?.contentItem;
        return ["playgroundCodeViewport", "playgroundApply"].map(name => [name, editorFixture.find(content, name)]);
      }
      if (role === "vpn-dismiss") {
        const popup = vpnPopup(identifier);
        if (!popup) return [];
        const outside = popup.contentItem.children.find(item => typeof item.clicked === "function" && item.acceptedButtons !== undefined);
        return [[identifier, outside], ["VPN menu", popup.popupContentItem.contentItem]];
      }
      return [];
    }

    function center(item) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return null;
      const point = item.mapToGlobal(item.width / 2, item.height / 2);
      return [Math.round(point.x), Math.round(point.y)];
    }

    // Test the live geometry, including disabled controls. They do not report
    // hover but still have an intended hit region for the negative gesture.
    function containsPoint(item, point) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return false;
      if (!item.contains(item.mapFromGlobal(point))) return false;
      for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
        if (ancestor.clip && !ancestor.contains(ancestor.mapFromGlobal(point))) return false;
      }
      return true;
    }
  }

  IpcHandler {
    target: "builtinConnections"

    function clickState(role: string, identifier: string, detail: string): string {
      if (role === "bar") return motionProbe.barState(identifier, detail);
      // Watch an ancestor of the shortcut; the background MouseArea separately records the click.
      const receiver = detail === "background"
        ? connectionsFixture.shortcutPanel()?.Window.window?.contentItem : null;
      if (detail === "background" && !receiver) return "null";
      return motionProbe.state(connectionsFixture.clickItems(role, identifier), identifier,
        receiver, role !== "editor");
    }

    function clickPoint(role: string, identifier: string): string {
      const items = connectionsFixture.clickItems(role, identifier);
      const item = items.find(([name, item]) => name === identifier && item?.visible)?.[1];
      return JSON.stringify(connectionsFixture.center(item));
    }

    function clickTarget(role: string, identifier: string, x: int, y: int): string {
      const items = connectionsFixture.clickItems(role, identifier);
      const hits = items.filter(([, item]) => connectionsFixture.containsPoint(item, Qt.point(x, y)))
        .map(([name]) => name);
      if (role === "vpn-dismiss" && hits.includes("VPN menu")) return "VPN menu";
      return hits.join(", ") || "<no control>";
    }

    function controlCenterActive(): bool { return !!connectionsFixture.shortcutPanel(); }

    function controlCenterClickReceipt(): string {
      return JSON.stringify(connectionsFixture.corePanel("controlCenterPanel")?.fixtureBackgroundClickReceipt ?? null);
    }

    function barPressed(identifier: string): string {
      const item = connectionsFixture.surface("bar", identifier);
      const area = examplesFixture.find(item, child => child.acceptedButtons !== undefined && child.pressed !== undefined);
      return JSON.stringify(area?.pressed ?? null);
    }

    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }

    function geometry(role: string, identifier: string): string {
      const item = connectionsFixture.surface(role, identifier);
      if (!item) return "null";
      const center = item.mapToGlobal(item.width / 2, item.height / 2);
      const origin = item.mapToGlobal(0, 0);
      const icon = examplesFixture.find(item, child => child.visible && child._resolved !== undefined && child.hasOwnProperty("maskImage"));
      return JSON.stringify({width: item.width, height: item.height, visible: item.visible,
        settingsReady: item.pluginApi?.settingsReady === true, enabled: item.enabled,
        origin: [Math.round(origin.x), Math.round(origin.y)],
        iconReady: !!icon && (icon._resolved?.type === "svg" ? icon.maskImage?.imageState === "ready" : !!icon._resolved?.char),
        iconName: typeof icon?.icon === "string" ? icon.icon : null,
        preferredWidth: item.contentPreferredWidth,
        point: [Math.round(center.x), Math.round(center.y)], texts: examplesFixture.values(item, "text"),
        icons: examplesFixture.values(item, "icon")});
    }

    function capture(role: string, identifier: string, path: string): bool {
      const item = connectionsFixture.surface(role, identifier);
      if (!item?.visible) return false;
      examplesFixture.captureStatus = "pending";
      return item.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }

    function closeCorePanel(name: string): bool {
      const panel = connectionsFixture.corePanel(name);
      if (!panel?.isPanelOpen) return false;
      panel.close();
      return true;
    }

    function closePlacedPanel(identifier: string): bool {
      const panel = connectionsFixture.placedPanel(identifier);
      return !!panel && panel.currentPluginApi.closePanel(Quickshell.screens[0]);
    }

    function toggleState(slug: string): string {
      switch (slug) {
      case "dark-mode": return JSON.stringify(Settings.data.colorSchemes.darkMode);
      case "night-light": return JSON.stringify({available: ConnectionSystem.ProgramCheckerService.wlsunsetAvailable,
        enabled: Settings.data.nightLight.enabled, forced: Settings.data.nightLight.forced});
      case "keep-awake": return JSON.stringify(ConnectionPower.IdleInhibitorService.isInhibited);
      case "notifications": return JSON.stringify(ConnectionSystem.NotificationService.doNotDisturb);
      case "airplane-mode": return JSON.stringify(ConnectionNetworking.NetworkService.airplaneModeEnabled);
      }
      return "null";
    }

    function sampling(): string {
      return JSON.stringify({stats: Object.keys(ConnectionStats.SystemStatService._registered).sort(),
        network: ConnectionNetworking.NetworkService.wifiAvailable, bluetooth: ConnectionNetworking.BluetoothService.bluetoothAvailable});
    }

    function radios(): string {
      const network = ConnectionNetworking.NetworkService;
      const bluetooth = ConnectionNetworking.BluetoothService;
      return JSON.stringify({wifiAvailable: network.wifiAvailable, wifiEnabled: network.wifiEnabled,
        bluetoothAvailable: bluetooth.bluetoothAvailable, bluetoothEnabled: bluetooth.enabled,
        airplaneMode: network.airplaneModeEnabled});
    }

    function vpnMenu(identifier: string): string {
      const popup = connectionsFixture.vpnPopup(identifier);
      if (!popup) return "null";
      const vpn = ConnectionNetworking.VPNService;
      return JSON.stringify({active: vpn.activeConnections.map(row => row.uuid),
        inactive: vpn.inactiveConnections.map(row => row.uuid),
        rows: popup.popupContentItem.model});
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
