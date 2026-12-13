  QtObject {
    id: examplesFixture
    property var panelInstances: new Map()
    property int nextPanelInstanceId: 0

    function placementAddress(screen, edge, section, index) {
      // Quickshell's CLI splits string arguments on commas, even inside JSON.
      return `${encodeURIComponent(screen)}:${edge}:${section}:${index}`;
    }

    function barAddress(widgetId, section, screen = Quickshell.screens[0]?.name) {
      // Choose from configured slots, not from whichever instance mounts first.
      if (!screen || !section) return "";
      const slots = Settings.getBarWidgetsForScreen(screen)?.[section] ?? [];
      const edge = Settings.getBarPositionForScreen(screen);
      const addresses = [];
      for (let index = 0; index < slots.length; ++index) {
        if (slots[index].id === widgetId) addresses.push(placementAddress(screen, edge, section, index));
      }
      return addresses.length === 1 ? addresses[0] : "";
    }

    function liveBarRows() {
      // The registry supplies each exact instance. The loader supplies its live edge.
      const rows = [];
      for (const row of Object.values(BarService.widgetInstances)) {
        const placement = row?.instance?.parent?.surfacePlacement;
        if (!placement?.edge || placement.output !== row.screenName ||
            placement.section !== row.section || placement.index !== row.index) continue;
        const address = placementAddress(row.screenName, placement.edge, row.section, row.index);
        rows.push({address, screen: row.screenName, widgetId: row.widgetId, instance: row.instance});
      }
      return rows;
    }

    function liveBarRow(address, rows = liveBarRows()) {
      const matches = rows.filter(row => row.address === address);
      return matches.length === 1 ? matches[0] : null;
    }

    function configuredBarItem(widgetId, section, screen) {
      const row = liveBarRow(barAddress(widgetId, section, screen));
      return row?.widgetId === widgetId ? row.instance : null;
    }

    function mountedBarWidget(key) {
      const item = configuredBarItem("plugin:" + key, "right");
      return item?.visible ? item : null;
    }

    function rememberPanelInstance(api) {
      if (!api)
        return "";
      const instanceId = "panel-instance-" + ++nextPanelInstanceId;
      panelInstances.set(instanceId, api);
      return instanceId;
    }

    function panelFor(key) {
      const screen = Quickshell.screens[0];
      for (const name of ["pluginPanel1", "pluginPanel2"]) {
        const panel = PanelService.getPanel(name, screen, false);
        if (panel?.currentPluginId === key && panel.isPanelOpen)
          return panel.pluginInstance;
      }
      return null;
    }
    function settingsContent() {
      const window = SettingsPanelService.settingsWindow;
      return window?.visible ? window.contentItem : null;
    }
    function values(item, property) {
      if (!item?.visible) return [];
      const value = item[property];
      const rows = (typeof value === "string" || typeof value === "number") && value !== "" ? [String(value)] : [];
      return rows.concat(...(item.children ?? []).map(child => values(child, property)));
    }
    function effectiveOpacity(item) {
      let opacity = 1;
      for (let current = item; current && opacity > 0; current = current.parent)
        opacity *= current.opacity;
      return opacity;
    }
    function renderedValues(item, property) {
      if (!item?.visible || !(effectiveOpacity(item) > 0)) return [];
      const value = item[property];
      const rows = (typeof value === "string" || typeof value === "number") && value !== "" ? [String(value)] : [];
      return rows.concat(...(item.children ?? []).map(child => renderedValues(child, property)));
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
    property string captureStatus: ""
    property string recording: ""

    function sampleGeometry() {
      const content = editorFixture.window()?.contentItem;
      const workspace = editorFixture.find(content, "playgroundWorkspace");
      const rows = [];
      for (const frames of workspace.frames.values())
        for (const island of frames.values()) {
          const surface = editorFixture.find(island, "playgroundSurfaceHost");
          const ring = editorFixture.find(island, "playgroundIslandRing");
          const point = island.mapToItem(content, 0, 0);
          rows.push({id: island.hostId, role: island.role, file: island.file,
            geometry: [point.x, point.y, island.width, island.height],
            preferred: [surface.preferredWidth, surface.preferredHeight],
            status: surface.status, attempt: island.attempt.status, revision: surface.receipt?.servingRevisionId ?? "",
            stale: !!island.previewNotice, ring: ring.visible, ringColor: ring.border.color.toString(),
            standout: island.theme.mStandout.toString(), primary: island.theme.mPrimary.toString()});
        }
      const canvas = editorFixture.find(workspace, "playgroundCanvas");
      const bottom = editorFixture.find(workspace, "playgroundBottomBar");
      return {islands: rows, canvasHeight: canvas.height, bottomY: bottom.mapToItem(content, 0, 0).y,
        notices: workspace.previewNotice ?? workspace["previewNotices"]};
    }
  }

  FrameAnimation {
    running: examplesFixture.recording !== ""
    onTriggered: {
      const sample = examplesFixture.sampleGeometry();
      sample.label = examplesFixture.recording;
      sample.frame = currentFrame;
      console.info("CLOCK_FRAME", JSON.stringify(sample));
    }
  }

  IpcHandler {
    target: "m9Examples"

    function barAddress(widgetId: string, section: string): string {
      return examplesFixture.barAddress(widgetId, section);
    }

    function recordGeometry(label: string): void { examplesFixture.recording = label; }
    function clockIslands(): string { return JSON.stringify(examplesFixture.sampleGeometry().islands); }
    function revealSource(offset: int): bool {
      const content = editorFixture.window()?.contentItem;
      const source = editorFixture.find(content, "playgroundCodeText");
      const viewport = editorFixture.find(content, "playgroundCodeViewport");
      if (!source?.visible || offset < 0 || offset >= source.length) return false;
      const rect = source.positionToRectangle(offset);
      const point = source.mapToItem(viewport.contentItem, rect.x, rect.y);
      viewport.contentY = Math.max(viewport.originY, Math.min(viewport.originY + viewport.contentHeight - viewport.height,
        point.y - viewport.height / 2));
      return true;
    }
    function sourcePoint(offset: int): string {
      const content = editorFixture.window()?.contentItem;
      const source = editorFixture.find(content, "playgroundCodeText");
      if (!source?.visible || offset < 0 || offset >= source.length) return "null";
      const rect = source.positionToRectangle(offset);
      const point = source.mapToItem(content, rect.x + 2, rect.y + rect.height / 2);
      const viewport = editorFixture.find(content, "playgroundCodeViewport");
      const local = viewport.mapFromItem(content, point);
      if (!viewport.contains(local)) return "null";
      return JSON.stringify([Math.round(point.x), Math.round(point.y)]);
    }
    function highlightState(key: string): string {
      const win = editorFixture.window();
      const content = win.contentItem;
      const workspace = editorFixture.find(content, "playgroundWorkspace");
      const panel = Array.from(workspace.frames.get(key)?.values() ?? []).find(island => island.role === "panel");
      if (!panel) return "null";
      const host = editorFixture.find(panel, "playgroundSurfaceHost");
      const served = host?._serving?.contentItem;
      function box(item) {
        const rect = item.mapToItem(content, 0, 0, item.width, item.height);
        return [rect.x, rect.y, rect.width, rect.height];
      }
      const targets = examplesFixture.visibleItems(served, item => item.toString().startsWith("QQuickColumnLayout"));
      const weekdays = examplesFixture.visibleItems(served, item => typeof item["text"] === "string"
        && Number.isInteger(item["index"]) && item["index"] >= 0 && item["index"] < 7);
      const dayCells = examplesFixture.visibleItems(served, item => typeof item["today"] === "boolean"
        && item["modelData"] instanceof Date);
      const outlines = examplesFixture.visibleItems(workspace, item => item.objectName === "playgroundSourceOutline");
      const source = editorFixture.find(content, "playgroundCodeText");
      return JSON.stringify({layout: targets.map(box), weekdays: weekdays.map(box), dayCells: dayCells.map(box),
        location: panel.highlightLocation, sourceFocused: !!source?.activeFocus, caret: source?.cursorPosition,
        outlines: outlines.map(item => ({box: box(item), enabled: item.enabled, border: item.border.width,
          color: item.border.color.toString()})), primary: panel.theme.mPrimary.toString(),
        attempt: panel.attempt, applied: editorFixture.engine().appliedDirectory(key)});
    }
    function insertSource(offset: int, text: string): bool {
      const source = editorFixture.find(editorFixture.window()?.contentItem, "playgroundCodeText");
      if (!source?.visible || source.readOnly || offset > source.text.length) return false;
      source.insert(offset, text);
      return true;
    }

    function settingsVisible(): bool { return !!examplesFixture.settingsContent(); }
    function settingsFullscreen(): bool {
      const content = examplesFixture.settingsContent();
      return content?.width === 1920 && content?.height === 1080;
    }
    function nativeInstance(key: string, placement: string): string {
      let api;
      if (placement === "bar") {
        api = examplesFixture.mountedBarWidget(key)?.pluginApi;
      } else if (placement === "unplaced") {
        const base = Service.getPluginAPI(key);
        if (base)
          api = PluginInstances.createInvocationApi(base);
      }
      return examplesFixture.rememberPanelInstance(api);
    }
    function nativeDesktopInstance(key: string, screenName: string, index: int): string {
      // This is the exact placement reported by the mounted desktop delegate.
      return examplesFixture.rememberPanelInstance(PluginInstances.apiFor(key, {kind: "desktop", screenName, index}));
    }
    function nativePanel(key: string, verb: string, instanceId: string): bool {
      const api = examplesFixture.panelInstances.get(instanceId);
      if (!api) {
        console.warn("Unknown native panel instance id: " + JSON.stringify(instanceId));
        return false;
      }
      return Service.invokePluginPanel(key, verb, Quickshell.screens[0], null, api);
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
      const label = diagnostic?.contentItem;
      const paint = diagnostic?.background;
      const window = source.Window.window;
      return JSON.stringify({diagnostic: box(diagnostic), text: diagnostic?.text ?? "", clickable: diagnostic?.enabled ?? false,
        hovered: diagnostic?.hovered ?? false, visualFocus: diagnostic?.visualFocus ?? false,
        outline: paint?.border?.width ?? 0, windowActive: window?.active ?? false,
        focusItem: window?.activeFocusItem?.objectName ?? "",
        label: box(label), labelHeight: label?.contentHeight ?? 0, lineCount: label?.lineCount ?? 0,
        source: box(source), highlight: box(highlight), viewport: box(viewport), footer: box(footer),
        caretY: source.mapToItem(content, 0, source.cursorRectangle.y).y,
        cursor: source.cursorPosition, focused: source.activeFocus, undo: source.canUndo});
    }
    function closeSourceTab(file: string): bool {
      const win = editorFixture.window();
      const tab = win.documents.tabs.find(tab => tab.key === win.openedFile?.key && tab.file === file);
      const pane = editorFixture.find(win.contentItem, "playgroundEditorPane");
      if (!tab || !pane) return false;
      pane.tabClosed(tab.request);
      return !win.documents.tabs.some(open => open.request === tab.request);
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
      const strip = editorFixture.find(workspace, "playgroundNoticeStrip");
      const tooltip = strip?.data.find(item => item.objectName === "playgroundNoticeTooltip");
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
      return JSON.stringify({workspace: box(workspace), strip: strip ? box(strip) : null, surfaces,
         tooltip: tooltip?.visible ? {text: tooltip.text, truncated: tooltip.contentItem.truncated,
           box: box(tooltip.background), contentBox: box(tooltip.contentItem),
           content: [tooltip.contentItem.contentWidth, tooltip.contentItem.contentHeight]} : null,
        warnings: warnings.map(item => ({
        text: item.text, box: box(item), truncated: item.truncated,
        content: [item.contentWidth, item.contentHeight]}))});
    }
    function captureStatus(): string { return examplesFixture.captureStatus; }
  }
