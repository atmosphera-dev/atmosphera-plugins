  QtObject {
    id: examplesFixture
    function panelFor(key) {
      const screen = Quickshell.screens[0];
      for (const name of ["pluginPanel1", "pluginPanel2"]) {
        const panel = PanelService.getPanel(name, screen, false);
        if (panel?.currentPluginId === key && panel.isPanelOpen)
          return panel.pluginInstance;
      }
      return null;
    }
    function managerPanel() { return panelFor("@MANAGER@"); }
    function values(item, property) {
      if (!item?.visible) return [];
      const value = item[property];
      const rows = (typeof value === "string" || typeof value === "number") && value !== "" ? [String(value)] : [];
      return rows.concat(...(item.children ?? []).map(child => values(child, property)));
    }
    function find(item, predicate) {
      if (!item) return null;
      if (predicate(item)) return item;
      for (const child of item.children ?? []) {
        const found = find(child, predicate);
        if (found) return found;
      }
      return null;
    }
    function visibleItems(item, predicate) {
      if (!item?.visible) return [];
      const result = predicate(item) ? [item] : [];
      for (const child of item.children ?? [])
        result.push(...visibleItems(child, predicate));
      return result;
    }
    function downloadButton(key) {
      const row = find(managerPanel(), item => item.visible && item["modelData"]?.id === key);
      return find(row, item => item.visible && item.enabled && item["icon"] === "download");
    }
    property string captureStatus: ""
  }

  IpcHandler {
    target: "m9Examples"

    function openManager(): bool {
      return Service.invokePluginPanel("@MANAGER@", "open", Quickshell.screens[0], null);
    }

    function catalogRows(): string {
      if (!examplesFixture.managerPanel()) return "null";
      return JSON.stringify(Service.availablePlugins.filter(row => row.source?.url === @SOURCE@)
        .map(row => [row.id.split(":").pop(), row.downloaded]));
    }
    function showAvailable(): bool {
      const tabs = examplesFixture.find(examplesFixture.managerPanel(), item => item["distributeEvenly"] === true && item["currentIndex"] !== undefined);
      if (!tabs) return false;
      tabs.currentIndex = 1;
      return true;
    }
    function download(key: string): bool {
      const button = examplesFixture.downloadButton(key);
      if (!button) return false;
      button.clicked();
      return true;
    }
    function closeManager(): bool {
      return Service.invokePluginPanel("@MANAGER@", "close", Quickshell.screens[0], null);
    }
    function nativePanel(key: string, verb: string): bool {
      return Service.invokePluginPanel(key, verb, Quickshell.screens[0], null);
    }
    function nativeText(key: string): string {
      return JSON.stringify(examplesFixture.values(examplesFixture.panelFor(key), "text"));
    }
    function choose(name: string): bool {
      const view = editorFixture.results();
      for (let i = 0; i < view?.count; i++) {
        const item = view.itemAtIndex(i);
        const title = editorFixture.find(item, "playgroundResultName");
        const button = editorFixture.find(item, "playgroundChoose");
        if (title?.text === name && button?.visible && button.enabled) {
          button.activate();
          return true;
        }
      }
      return false;
    }
    function workspace(): string {
      const win = editorFixture.window();
      const content = win?.contentItem;
      const workspace = editorFixture.find(content, "playgroundWorkspace");
      if (!workspace) return "null";
      function box(item) {
        const p = item.mapToItem(content, 0, 0);
        return [p.x, p.y, item.width, item.height];
      }
      const islands = [];
      for (const frames of workspace.frames.values())
        for (const island of frames.values()) {
          const surface = editorFixture.find(island, "playgroundSurfaceHost");
          const ring = editorFixture.find(island, "playgroundIslandRing");
          islands.push({key: island.pluginKey, role: island.role, file: island.file, edge: island.edge,
            index: island.localIndex, box: box(island), texts: examplesFixture.values(surface, "text"),
            icons: examplesFixture.values(surface, "icon"), loaded: island.attempt.status === "loaded",
            attempt: island.attempt,
            selected: island.selected, ring: ring?.visible ?? false});
        }
      return JSON.stringify({islands, opened: win.openedFile, canvas: box(editorFixture.find(workspace, "playgroundCanvas"))});
    }
    function capturePanel(key: string, path: string): bool {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      for (const frames of workspace.frames.values())
        for (const island of frames.values()) {
          if (island.pluginKey !== key || island.role !== "panel" || island.attempt.status !== "loaded") continue;
          const surface = editorFixture.find(island, "playgroundSurfaceHost");
          examplesFixture.captureStatus = "pending";
          return surface.grabToImage(result => {
            examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
          });
        }
      return false;
    }
    function warningEdit(offset: int): bool {
      const source = editorFixture.find(editorFixture.window()?.contentItem, "playgroundCodeText");
      if (!source?.visible || (offset >= 0 && source.text[offset] !== "}") || (offset < 0 && !source.canUndo))
        return false;
      if (offset < 0)
        source.undo();
      else
        source.remove(offset, offset + 1);
      return true;
    }
    function diagnosticGeometry(): string {
      const content = editorFixture.window()?.contentItem;
      const diagnostic = editorFixture.find(content, "playgroundDiagnostic");
      const source = editorFixture.find(content, "playgroundCodeText");
      const highlight = editorFixture.find(content, "playgroundErrorLine");
      const viewport = editorFixture.find(content, "playgroundCodeViewport");
      const footer = editorFixture.find(content, "playgroundDraftFooter");
      if (!source?.visible) return "null";
      function box(item) {
        if (!item?.visible) return null;
        const p = item.mapToItem(content, 0, 0);
        return [p.x, p.y, item.width, item.height];
      }
      return JSON.stringify({diagnostic: box(diagnostic), text: diagnostic?.text ?? "", clickable: diagnostic?.enabled ?? false,
        source: box(source), highlight: box(highlight), viewport: box(viewport), footer: box(footer),
        caretY: source.mapToItem(content, 0, source.cursorRectangle.y).y,
        cursor: source.cursorPosition, focused: source.activeFocus, undo: source.canUndo});
    }
    function warningGeometry(key: string, message: string): string {
      const content = editorFixture.window()?.contentItem;
      const workspace = editorFixture.find(content, "playgroundWorkspace");
      if (!workspace) return "null";
      function box(item) {
        const p = item.mapToItem(content, 0, 0);
        return [p.x, p.y, item.width, item.height];
      }
      const warnings = examplesFixture.visibleItems(workspace, item =>
        typeof item["text"] === "string" && item["text"].endsWith(message));
      const surfaces = [];
      for (const frames of workspace.frames.values()) {
        for (const island of frames.values()) {
          const host = editorFixture.find(island, "playgroundSurfaceHost");
          const serving = host?._serving?.contentItem;
          if (serving?.visible && serving.width > 0 && serving.height > 0)
            surfaces.push({key: island.pluginKey, role: island.role, edge: island.edge, box: box(serving),
              host: box(host), texts: island.pluginKey === key ? examplesFixture.values(serving, "text") : []});
        }
      }
      return JSON.stringify({workspace: box(workspace), surfaces, warnings: warnings.map(item => ({
        text: item.text, box: box(item), truncated: item.truncated,
        content: [item.contentWidth, item.contentHeight]}))});
    }
    function captureStatus(): string { return examplesFixture.captureStatus; }
  }
