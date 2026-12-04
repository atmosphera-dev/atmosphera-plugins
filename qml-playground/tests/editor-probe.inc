  QtObject {
    id: editorFixture
    readonly property string owner: "@OWNER@"
    property var firstEngine: null
    property var inspections: null
    function main(key) { return Service.getPluginAPI(key)?.mainInstance; }
    function engine() { return main(owner)?.backend; }
    function window() { return main(owner)?.editorWindow; }
    function find(item, name) {
      if (!item) return null;
      if (item.objectName === name) return item;
      for (const child of item.children ?? []) {
        const match = find(child, name);
        if (match) return match;
      }
      return null;
    }
    function results() { return find(window()?.pickerWindow?.contentItem, "playgroundResults"); }
    function searchInput() {
      const picker = window()?.pickerWindow;
      const field = find(picker?.contentItem, "playgroundSearch");
      return picker?.visible && field?.visible ? field.inputItem : null;
    }
    function geometry() {
      const win = window();
      const boxes = {};
      for (const region of ["Workspace", "EditorPane", "TitleBand", "TopBar", "LeftBar", "Canvas", "RightBar", "BottomBar"]) {
        const item = find(win?.contentItem, "playground" + region);
        if (!item) return "{}";
        const point = item.mapToItem(win.contentItem, 0, 0);
        boxes[region] = [point.x, point.y, item.width, item.height];
      }
      return JSON.stringify(boxes);
    }
    function readiness() {
      const backend = engine();
      if (Settings.isLoaded && backend?.ready && @ENGINE_MAINS@) {
        firstEngine = backend;
        return "ready";
      }
      return JSON.stringify({settings: Settings.isLoaded, loaded: Service.pluginsFullyLoaded,
        main: !!main(owner), supported: backend?.supported, error: backend?.startupError});
    }
  }
  IpcHandler {
    target: "m9Editor"
    function readiness(): string { return editorFixture.readiness(); }
    function heroSubtitle(): string {
      const pane = editorFixture.find(editorFixture.window()?.contentItem, "playgroundEditorPane");
      // The archived red payload predates the subtitle's object name.
      return editorFixture.find(pane, "playgroundHeroSubtitle")?.text ?? pane?.children[0]?.children[2]?.text ?? "";
    }
    function addFixturePlugin(name: string): bool {
      const row = editorFixture.engine().editorPlugins().find(plugin => plugin.name === name);
      return !!row && editorFixture.window().addPlugin(row);
    }
    function inspectFixtures(): bool {
      const engine = editorFixture.engine();
      const rows = engine.editorPlugins();
      if (rows.length !== 2)
        return false;
      if (typeof engine["inspectPreviewTree"] !== "function") {
        editorFixture.inspections = ["missing"];
        return true;
      }
      const requests = rows.map(row => engine["inspectPreviewTree"](row.pluginId, "panel"));
      requests.push(requests[0].then(() => engine["inspectPreviewTree"](rows[0].pluginId, "panel")));
      Promise.all(requests).then(results => {
        editorFixture.inspections = results.map(result => [result.admitted, result.reason, result.file, result.generation]);
      }, error => { editorFixture.inspections = [String(error)]; });
      return true;
    }
    function inspectionResults(): string { return JSON.stringify(editorFixture.inspections); }
    function startupPreferences(): bool {
      return !Settings.shouldOpenSetupWizard && !Settings.data.general.showChangelogOnStartup;
    }
    function iconsReady(): bool {
      return ["apps", "maximize", "minimize", "plus", "search", "x"].every(name =>
        IconRegistry.resolved[name]?.source?.includes("/atmosphera-icons/"));
    }
    function fullscreen(): string { return String(editorFixture.main(editorFixture.owner)?.editorWindow?.fullscreen ?? false); }
    function sameEngine(): string { return String(editorFixture.firstEngine !== null && editorFixture.engine() === editorFixture.firstEngine); }
    function picker(): string {
      const rows = editorFixture.engine().editorPlugins();
      if (rows.length !== 2 || rows[0].name !== "Zebra Clock" || rows[0].enabled
          || rows[1].name !== "Amber Renderer" || !rows[1].enabled
          || !rows.every(row => row.pluginId.includes(":") && row.preview.toString().endsWith("/1.0.0/preview.png")))
        return JSON.stringify(rows);
      return "PASS";
    }
    function openPicker(): bool {
      const button = editorFixture.find(editorFixture.window()?.contentItem, "playgroundAdd");
      if (!button?.visible || !button.enabled) return false;
      button.clicked();
      return true;
    }
    function addFocused(): bool {
      return editorFixture.find(editorFixture.window()?.contentItem, "playgroundAdd")?.activeFocus ?? false;
    }
    function pickerReleased(): bool {
      const picker = editorFixture.window()?.pickerWindow;
      const view = editorFixture.results();
      return !!picker && !picker.visible && picker._choices.length === 0 && !picker._focusSearchOnActivation
        && !!view && view.count === 0 && !view.itemAtIndex(0);
    }
    function releasePickerRows(): bool {
      const picker = editorFixture.window()?.pickerWindow;
      if (!picker?.visible || picker._choices.length === 0) return false;
      picker.releaseRows();
      picker.releaseRows();
      return picker.visible && picker._choices.length === 0 && !picker._focusSearchOnActivation;
    }
    function searchFocused(): bool { return editorFixture.searchInput()?.activeFocus ?? false; }
    function searchText(): string { return editorFixture.searchInput()?.text ?? ""; }
    function rows(): string {
      const view = editorFixture.results();
      if (!view?.visible) return "null";
      const rows = [];
      for (let i = 0; i < view.count; ++i) {
        const item = view.itemAtIndex(i);
        const name = editorFixture.find(item, "playgroundResultName");
        const status = editorFixture.find(item, "playgroundResultStatus");
        const preview = editorFixture.find(item, "playgroundInstalledPreview");
        rows.push([name?.text, status?.visible ? status.text : "", preview?.status, item?.height]);
      }
      return JSON.stringify(rows);
    }
    function choose(): bool {
      const button = editorFixture.find(editorFixture.results()?.itemAtIndex(0), "playgroundChoose");
      if (!button?.visible || !button.enabled) return false;
      button.activate();
      return true;
    }
    function pill(): string {
      return editorFixture.find(editorFixture.window()?.contentItem, "playgroundPill")?.label ?? "";
    }
    function pillGeometry(): string {
      const win = editorFixture.window();
      const pill = editorFixture.find(win?.contentItem, "playgroundPill");
      const label = editorFixture.find(pill, "playgroundPillLabel");
      const icon = editorFixture.find(pill, "playgroundPillRemoveIcon");
      if (!pill || !label) return "{}";
      function box(item, container) {
        const pt = item.mapToItem(container, 0, 0);
        return [pt.x, pt.y, item.width, item.height];
      }
      return JSON.stringify({pill: box(pill, win.contentItem), label: box(label, pill),
        icon: icon?.visible ? box(icon, pill) : null, lineCount: label.lineCount,
        hovered: pill.hovered, down: pill.down, focused: pill.visualFocus, padding: pill.leftPadding});
    }
    function targetUnchanged(): bool {
      const backend = editorFixture.engine();
      const target = backend.editorPlugins().find(row => row.name === "Zebra Clock");
      return !!target && !target.enabled && !backend.isForked(target.pluginId) && !editorFixture.main(target.pluginId);
    }
    function geometry(): string { return editorFixture.geometry(); }
    function panelOpen(): string {
      return String(Quickshell.screens.some(screen => ["pluginPanel1", "pluginPanel2"].some(id => {
        const panel = PanelService.getPanel(id, screen, false);
        return panel?.currentPluginId === editorFixture.owner && panel.isPanelOpen && !panel.isClosing;
      })));
    }
    function quit(): void { Qt.quit(); }
  }
