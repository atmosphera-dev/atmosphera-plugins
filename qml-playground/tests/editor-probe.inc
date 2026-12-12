  QtObject {
    id: editorFixture
    readonly property string owner: "@OWNER@"
    property var firstEngine: null
    property var inspections: null
    property var historyReceipt: null
    readonly property var watchedReleases: new Set()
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
    function box(win, item) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return null;
      const point = item.mapToItem(win.contentItem, 0, 0);
      return [point.x, point.y, item.width, item.height];
    }
    function paint(win, item) {
      return {box: box(win, item), fill: item?.color?.toString() ?? "",
        border: item?.border?.width ?? 0, radius: item?.radius ?? 0};
    }
    function control(win, item) {
      return {box: box(win, item), focus: !!item?.activeFocus, enabled: !!item?.enabled,
        hovered: !!item?.hovered, down: !!item?.down, visualFocus: !!item?.visualFocus,
        outlined: !!item?.outlined, text: item?.text ?? "", paint: paint(win, item?.background)};
    }
    function filesPopup(win) {
      // Qt Quick Controls reparents an open Popup to the window overlay.
      for (let item = win.contentItem; item; item = item.parent) {
        const popup = find(item, "playgroundFilesPopup");
        if (popup?.visible)
          return popup;
      }
      return null;
    }
    function results() { return find(window()?.pickerWindow?.contentItem, "playgroundResults"); }
    function searchInput() {
      const picker = window()?.pickerWindow;
      const field = find(picker?.contentItem, "playgroundSearch");
      return picker?.visible && field?.visible ? field.inputItem : null;
    }
    function watchPreview() {
      const item = find(window()?.contentItem, "m9AdmittedPanel");
      let host = item;
      while (host && host.objectName !== "playgroundSurfaceHost") host = host.parent;
      const receipt = host?.receipt;
      if (receipt?.outcome !== "loaded" || !item.previewSource.endsWith("/" + receipt.servingRevisionId + "/SpecialPanel.qml"))
        return null;
      const {pluginKey, viewId, requestId, servingRevisionId: revision} = receipt;
      const source = item.previewSource;
      if (!watchedReleases.has(requestId)) {
        watchedReleases.add(requestId);
        const observe = () => {
          host.releaseAcknowledged.disconnect(observe);
          if (host.receipt?.requestId === requestId && find(host, "m9AdmittedPanel") === item)
            console.info("m9-preview-ack-mounted " + source);
        };
        host.releaseAcknowledged.connect(observe);
      }
      return {pluginKey, viewId, requestId, revision, source};
    }
    function geometry() {
      const win = window();
      const boxes = {};
      for (const region of ["Workspace", "EditorPane", "TitleBand", "TopBar", "LeftBar", "Canvas", "NoticeStrip", "RightBar", "BottomBar"]) {
        const item = find(win?.contentItem, "playground" + region);
        // Archived window legs predate the notice strip; workspace tests
        // assert it separately when checking the current lane partition.
        if (!item && region === "NoticeStrip") continue;
        if (!item) return "{}";
        const point = item.mapToItem(win.contentItem, 0, 0);
        boxes[region] = [point.x, point.y, item.width, item.height];
      }
      const center = find(win.contentItem, "playgroundCanvas").parent;
      const point = center.mapToItem(win.contentItem, 0, 0);
      boxes.CenterColumn = [point.x, point.y, center.width, center.height];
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
    function editorVisible(): bool { return !!editorFixture.window()?.visible; }
    function editorLoaded(): bool { return !!editorFixture.window(); }
    function setDividerFixtureReady(ready: bool): void { editorFixture.engine().ready = ready; }
    function dividerState(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win.contentItem, "playgroundEditorPane");
      const input = editorFixture.find(win.contentItem, "playgroundPaneDividerInput");
      return JSON.stringify({ready: win.workspaceReady, hit: editorFixture.box(win, input),
        width: pane.width, live: win.liveEditorShare, saved: win.editorShare});
    }
    function editorMaximized(): bool { return !!editorFixture.window()?.maximized; }
    function editorMaximizeControl(): string {
      const win = editorFixture.window();
      const button = editorFixture.find(win?.contentItem, "playgroundMaximize");
      return JSON.stringify(!button ? null : {
        box: editorFixture.box(win, button),
        icon: button.contentItem.children[0].icon,
        label: button.label
      });
    }
    function clickEditorMaximize(): bool {
      const button = editorFixture.find(editorFixture.window()?.contentItem, "playgroundMaximize");
      if (!button?.visible || !button.enabled) return false;
      button.click();
      return true;
    }
    function emitFixtureClosed(): void { editorFixture.window().closed(); }
    function editorCloseControl(): string {
      const win = editorFixture.window();
      return JSON.stringify(editorFixture.control(win, editorFixture.find(win?.contentItem, "playgroundClose")));
    }
    function installedVersionLabel(): string {
      const win = editorFixture.window();
      const title = editorFixture.find(win?.contentItem, "playgroundTitle");
      const version = editorFixture.find(win?.contentItem, "playgroundVersion");
      if (!version) return "null";
      return JSON.stringify({text: version.text, accessibleName: version.Accessible.name,
        title: editorFixture.box(win, title), label: editorFixture.box(win, version),
        lineCount: version.lineCount, gap: win.theme.marginS});
    }
    function heroSubtitle(): string {
      const pane = editorFixture.find(editorFixture.window()?.contentItem, "playgroundEditorPane");
      // The archived red payload predates the subtitle's object name.
      return editorFixture.find(pane, "playgroundHeroSubtitle")?.text ?? pane?.children[0]?.children[2]?.text ?? "";
    }
    function addFixturePlugin(name: string): bool {
      const row = editorFixture.engine().editorPlugins().find(plugin => plugin.name === name);
      return !!row && editorFixture.window().addPlugin(row);
    }
    function applyFixtureOpen(key: string, file: string): void { editorFixture.window().openFile(key, file); }
    function applyFixtureControl(): string {
      const win = editorFixture.window();
      const button = editorFixture.find(win?.contentItem, "playgroundApply");
      if (!button?.visible)
        return "null";
      const center = button.mapToItem(win.contentItem, button.width / 2, button.height / 2);
      return JSON.stringify({enabled: button.enabled, point: [Math.round(center.x), Math.round(center.y)]});
    }
    function applyStyle(): string {
      const win = editorFixture.window();
      const find = name => editorFixture.find(win.contentItem, "playground" + name);
      const label = name => {
        const item = find(name);
        return {box: editorFixture.box(win, item), text: item?.text ?? "", color: item?.color?.toString() ?? ""};
      };
      return JSON.stringify({footer: editorFixture.box(win, find("DraftFooter")), lead: label("DraftStatus"),
        detail: label("DraftDetail"), apply: editorFixture.control(win, find("Apply")), scale: win.theme.uiScaleRatio,
        standout: win.theme.mStandout.toString(), neutral: win.theme.mOnSurfaceVariant.toString()});
    }
    function applyFixtureHistory(key: string): void {
      editorFixture.historyReceipt = null;
      editorFixture.engine().history(key).then(receipt => { editorFixture.historyReceipt = receipt; });
    }
    function applyFixtureHistoryReceipt(): string { return JSON.stringify(editorFixture.historyReceipt); }
    function applyFixtureNative(key: string): string {
      const api = Service.getPluginAPI(key);
      return JSON.stringify(api?.mainInstance ? {path: api.pluginDir, value: api.mainInstance.value} : null);
    }
    function applyFixtureEnable(key: string): void { Service.enablePlugin(key, true); }
    function libraryHandoffUnit(): bool {
      const main = editorFixture.main(editorFixture.owner);
      let calls = 0;
      const screen = {name: "refused output"};
      const source = {panelOpenScreen: null, closePanel: output => {
        calls += output === screen ? 1 : 99;
        return false;
      }};
      main.openLibraryFromPanel(source);
      if (calls !== 0 || main.librarySource || main.editorWindow.visible)
        return false;
      source.panelOpenScreen = screen;
      main.openLibraryFromPanel(source);
      main.finishLibraryHandoff();
      return calls === 1 && !main.librarySource && !main.editorWindow.visible;
    }
    function pressLibrary(): bool {
      const win = editorFixture.window();
      const tool = editorFixture.find(win?.contentItem, "playgroundLibraryButton");
      if (!win?.visible || !tool?.visible || !tool.enabled)
        return false;
      tool.clicked();
      return true;
    }
    function libraryRoute(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win?.contentItem, "playgroundEditorPane");
      const tool = editorFixture.find(pane, "playgroundLibraryButton");
      const drawer = editorFixture.find(pane, "playgroundLibraryDrawer");
      const tabs = editorFixture.find(pane, "playgroundSourceTabs");
      const owner = editorFixture.owner;
      // currentPluginId is retained by closed slots for reuse. Inspect native
      // presentation, actual content, owning host and inventory, not that cache.
      const nativePanel = [];
      for (const screen of Quickshell.screens) {
        for (const id of ["pluginPanel1", "pluginPanel2"]) {
          const slot = PanelService.getPanel(id, screen, false);
          if (slot?.currentPluginId === owner)
            nativePanel.push({open: slot.isPanelOpen, visible: slot.isPanelVisible, content: !!slot.pluginInstance,
              owned: slot.currentPluginApi?.panelHost === slot});
        }
      }
      const panelSurfaces = Service.pluginSurfaces(owner).filter(row => row.entryPoint === "panel");
      const panelMounted = nativePanel.some(row => row.open || row.visible || row.content || row.owned) || panelSurfaces.length > 0;
      return JSON.stringify({tool: editorFixture.box(win, tool), drawer: editorFixture.box(win, drawer),
        editor: !!win?.visible, panelMounted, nativePanel, panelSurfaces,
         tabs: tabs?.count ?? 0, pills: win?.workspacePlugins.length ?? 0});
    }
    function openFixtureDetails(): bool {
      const win = editorFixture.window();
      const pane = editorFixture.find(win?.contentItem, "playgroundEditorPane");
      const code = editorFixture.find(pane, "playgroundCodeViewport");
      const offset = code?.source?.text.indexOf("implicitWidth") ?? -1;
      const target = offset >= 0 ? code.targetAt(offset) : null;
      if (!target)
        return false;
      pane.openDetails(target, [], false, "");
      return true;
    }
    function drawerPressState(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win?.contentItem, "playgroundEditorPane");
      const code = editorFixture.find(pane, "playgroundCodeViewport");
      const edit = code?.source;
      if (!edit?.visible || !edit.text.startsWith("import QtQuick"))
        return "null";
      const rect = edit.positionToRectangle(7);
      const mapped = edit.mapToItem(win.contentItem, rect.x, rect.y + rect.height / 2);
      const x = Math.round(mapped.x), y = Math.round(mapped.y);
      const local = edit.mapFromItem(win.contentItem, x, y);
      const view = pane.drawer.view;
      const details = editorFixture.box(win, editorFixture.find(pane, "playgroundValueDetails"));
      const library = editorFixture.box(win, editorFixture.find(pane, "playgroundLibraryDrawer"));
      const viewport = editorFixture.box(win, code);
      return JSON.stringify({view, returnTo: pane.drawer.returnTo, details, library, viewport,
        point: [x, y], offset: edit.positionAt(local.x, local.y), cursor: edit.cursorPosition, focused: edit.activeFocus});
    }
    function libraryCardUnits(key: string): string {
      const win = editorFixture.window();
      const card = editorFixture.find(win.contentItem, "libraryCard:" + key);
      if (!card?.visible || card.busy || card.historyRequest || card.needsHistory)
        return "library fixture did not settle";
      // Deliver synthetic receipts synchronously; restore the real delegate before yielding.
      const original = card.versions;
      const saved = {historyRequest: card.historyRequest, actionRequest: card.actionRequest, versions: original,
        confirming: card.confirming, historyError: card.historyError, feedback: card.feedback};
      try {
        const stale = {}, current = {};
        const commit = original[0]?.commit;
        if (!commit) return "library fixture had no current receipt";
        card.historyRequest = current;
        card.settleHistory(stale, {ok: true, value: []});
        if (card.historyRequest !== current) return "stale history retired new request";
        card.settleHistory(current, {ok: true, value: original});
        if (card.historyRequest || card.versions[0]?.commit !== commit) return "history did not settle";
        card.historyRequest = current;
        card.settleHistory(current, {ok: false, error: "read refused"});
        if (card.historyError !== card.tr("library.failed") || card.versions[0]?.commit !== commit) return "history failure removed rendered receipt or exposed details";
        card.actionRequest = current;
        card.confirming = true;
        card.settleAction(stale, "clear", {ok: true});
        if (!card.confirming || card.actionRequest !== current) return "stale action reset confirmation";
        card.settleAction(current, "clear", {ok: false, error: "write refused"});
        if (!card.confirming || card.feedback !== card.tr("library.failed")) return "action refusal not safely displayed";
        card.actionRequest = current;
        card.settleAction(current, "clear", {ok: true});
        if (card.confirming || card.actionRequest) return "clear success did not retire the action";
        return "PASS";
      } finally {
        Object.assign(card, saved);
      }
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
    function previewUnits(): string {
      let pruned = 0;
      const held = M9Preview.retainRevision(() => ++pruned);
      const first = held.retain(), second = held.retain();
      held.finish();
      first();
      first();
      if (pruned !== 0) return "early prune";
      second();
      held.finish();
      if (pruned !== 1) return "prune count";
      const parts = M9Preview.parts({barWidget: "Special.qml", main: "Main.qml", panel: "Panel.qml"});
      if (parts.map(part => part.edge).join(",") !== "top,left,right,bottom," || parts[4].role !== "panel")
        return "parts";
      const state = {viewId: "view", requestId: "request", status: "loading"};
      const receipt = {viewId: "view", requestId: "request", outcome: "failed", servingRevisionId: "old",
        entries: [{errors: [{relativeFile: "Nested.qml", line: 4}]}]};
      const failed = M9Preview.attempt(state, receipt);
      if (M9Preview.attempt(state, Object.assign({}, receipt, {requestId: "stale"})) !== state
          || failed.serving !== "old" || failed.errors[0].relativeFile !== "Nested.qml"
          || M9Preview.appliedGate([failed]) || !M9Preview.appliedGate([{status: "static-refusal"}]))
        return "receipt";
      return "PASS";
    }
    function watchPreview(): string { return JSON.stringify(editorFixture.watchPreview()); }
    function markedDraft(file: string, text: string): string {
      return JSON.stringify(M9Preview.markSources({[file]: text}).changes[file] ?? text);
    }
    function releasePreview(): string {
      const current = editorFixture.watchPreview();
      if (current)
        editorFixture.window().removePlugin(current.pluginKey);
      return JSON.stringify(current);
    }
    function livePreview(): string {
      const win = editorFixture.window();
      const rows = editorFixture.engine().editorPlugins();
      const owner = win["previewOwner"] ?? win.contentItem;
      const scoped = key => Service.pluginSurfaces(key, owner).map(row =>
        [row.entryPoint, row.status, row.visible, row.revisionId]);
      const item = editorFixture.find(win.contentItem, "m9AdmittedPanel");
      const native = [];
      for (const row of rows)
        for (const surface of Service.pluginSurfaces(row.pluginId))
          if (surface.entryPoint === "panel") native.push(surface.viewId);
      return JSON.stringify({pills: win.workspacePlugins.length, admitted: scoped(rows[0].pluginId),
         refused: scoped(rows[1].pluginId), native, content: !!item?.visible && item.width > 0 && item.height > 0});
    }
    function refusalGeometry(): string {
      const win = editorFixture.window();
      const workspace = win["previewOwner"];
      const refused = editorFixture.engine().editorPlugins()[1].pluginId;
      const frame = workspace?.frames.get(refused)?.values().next().value;
      if (!frame?.visible || frame.width <= 0 || frame.height <= 0)
        return "null";
      const label = frame.children.find(item => item.visible && item["text"] === "No live preview. Click to edit.");
      if (!label || label.width <= 0 || label.height <= 0 || frame.attempt.status !== "static-refusal" || frame.attempt.serving)
        return "null";
      const offset = label.mapToItem(frame, 0, 0);
      const point = frame.mapToItem(win.contentItem, 0, 0);
      return JSON.stringify({pane: [point.x, point.y, frame.width, frame.height],
         caption: [offset.x, offset.y, label.width, label.height]});
    }
    function codeIslandPoint(name: string): string {
      const win = editorFixture.window();
      const row = editorFixture.engine().editorPlugins().find(plugin => plugin.name === name);
      const frame = win.previewOwner.frames.get(row?.pluginId)?.values().next().value;
      if (!win.fullscreen || !frame?.visible || frame.width <= 0 || frame.height <= 0)
        return "null";
      const point = frame.mapToItem(win.contentItem, frame.width / 2, frame.height / 2);
      return JSON.stringify([Math.round(point.x), Math.round(point.y)]);
    }
    function sourceTabState(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win.contentItem, "playgroundEditorPane");
      const hero = editorFixture.find(pane, "playgroundHeroSubtitle");
      const editor = editorFixture.find(pane, "playgroundCodeText");
      const tabs = editorFixture.find(pane, "playgroundSourceTabs");
      const gutter = editorFixture.find(pane, "playgroundCodeGutter");
      const band = editorFixture.find(pane, "playgroundEditorTools") ?? tabs;
      const selected = Array.from(win.previewOwner.frames).filter(([key, frames]) =>
        Array.from(frames.values()).some(frame => frame.selected)).map(([key]) => key);
      const box = item => {
        const point = item.mapToItem(win.contentItem, 0, 0);
        return [point.x, point.y, item.width, item.height];
      };
      return JSON.stringify({opened: win.openedFile, hero: !!hero?.visible,
        visibleSource: editor?.visible && editor.width > 0 && editor.height > 0 ? editor.text : null,
         tabs: tabs?.count ?? 0,
         tabLabel: editorFixture.find(tabs?.currentItem, "playgroundSourceTab")?.text ?? tabs?.currentItem?.text,
         selected,
         readOnly: editor?.readOnly, sourceFocused: !!editor?.activeFocus, gutter: gutter?.text,
         boxes: editor?.visible && gutter?.visible && tabs?.visible ? [pane, band, gutter, editor].map(box) : null});
    }
    function historyButtons(): string {
      const win = editorFixture.window();
      return JSON.stringify(["Undo", "Redo", "FilesButton"].map(name => {
        const button = editorFixture.find(win?.contentItem, "playground" + name);
        if (!button)
          return null;
        const point = button.mapToItem(win.contentItem, button.width / 2, button.height / 2);
        return {visible: button.visible, enabled: button.enabled, focus: button.visualFocus,
          ring: button.background.border.width, x: Math.round(point.x), y: Math.round(point.y), height: button.height};
      }));
    }
    function focusFirstSourceTab(): bool {
      const win = editorFixture.window();
      const tabs = editorFixture.find(win?.contentItem, "playgroundSourceTabs");
      const first = editorFixture.find(tabs?.itemAtIndex(0), "playgroundSourceTab");
      if (!first?.visible || !first.enabled)
        return false;
      first.forceActiveFocus(Qt.TabFocusReason);
      return first.activeFocus;
    }
    function sourceTabPoint(index: int): string {
      const win = editorFixture.window();
      const tabs = editorFixture.find(win.contentItem, "playgroundSourceTabs");
      const button = editorFixture.find(tabs?.itemAtIndex(index), "playgroundSourceTab");
      if (!button?.visible || !button.enabled)
        return "null";
      const point = button.mapToItem(win.contentItem, button.width / 2, button.height / 2);
      return JSON.stringify([Math.round(point.x), Math.round(point.y)]);
    }
    function syntaxState(): string {
      const win = editorFixture.window();
      const edit = editorFixture.find(win.contentItem, "playgroundCodeText");
      if (!win.fullscreen || !edit?.visible)
        return "null";
      const tokens = ["import", '"Fixture calendar"'];
      const boxes = tokens.map(token => {
        const index = edit.text.indexOf(token);
        if (index < 0)
          return null;
        const start = edit.positionToRectangle(index);
        const end = edit.positionToRectangle(index + token.length);
        const point = edit.mapToItem(win.contentItem, start.x, start.y);
        return [Math.round(point.x), Math.round(point.y), Math.round(end.x - start.x), Math.round(start.height)];
      });
      return JSON.stringify({tokens: boxes});
    }
    function filesTarget(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win.contentItem, "playgroundEditorPane");
      const tabs = editorFixture.find(pane, "playgroundSourceTabs");
      const button = editorFixture.find(pane, "playgroundFilesButton");
      if (!tabs?.visible || (!win.fullscreen && !button?.visible))
        return "null";
      const popup = editorFixture.filesPopup(win);
      const pos = button?.visible ? button.mapToItem(win.contentItem, button.width / 2, button.height / 2)
        : pane.mapToItem(win.contentItem, pane.width - tabs.height, tabs.height / 2);
      return JSON.stringify({button: !!button?.visible, popup: !!popup?.visible,
         focused: !!button?.activeFocus, hovered: !!button?.hovered,
         appearance: editorFixture.control(win, button),
         point: [Math.round(pos.x), Math.round(pos.y)]});
    }
    function filesState(): string {
      const win = editorFixture.window();
      const popup = editorFixture.filesPopup(win);
      if (!popup || !win.fileList)
        return "null";
      const find = name => editorFixture.find(popup, "playground" + name);
      const box = item => editorFixture.box(win, item);
      const control = item => editorFixture.control(win, item);
      return JSON.stringify({title: control(find("FilesTitle")), popup: box(popup),
         // The popup item is the parent of both the background and content.
         surface: editorFixture.paint(win, editorFixture.find(popup.parent, "playgroundFilesSurface")),
         mediumRadius: win.theme.radiusM,
         pane: box(editorFixture.find(win.contentItem, "playgroundEditorPane")),
        band: box(editorFixture.find(win.contentItem, "playgroundEditorTools")),
         tool: box(editorFixture.find(win.contentItem, "playgroundFilesButton")),
         buttonNaturalHeight: editorFixture.find(win.contentItem, "playgroundFilesButton")?.implicitHeight,
         scale: win.theme.uiScaleRatio,
         footer: box(editorFixture.find(win.contentItem, "playgroundDraftFooter")),
        viewport: box(editorFixture.find(win.contentItem, "playgroundCodeViewport")),
        listViewport: box(find("FilesListViewport")),
        busy: win.fileList.busy, error: win.fileList.error, add: control(find("NewFile")),
        input: control(find("FileName")), submit: control(find("CreateFile")),
         rows: win.fileList.rows.map(({path}) => {
           const read = find("ReadFile:" + path);
           return {read: control(read), description: read?.fileDescription ?? "",
             paint: editorFixture.paint(win, find("FileRowSurface:" + path)),
             remove: control(find("DeleteFile:" + path))};
        })});
    }
    function draftUnits(): string {
      const key = "source:plugin", file = "Bits.qml";
      const a = M9Documents.select(M9Documents.empty(), key, file, "Plugin");
      const read = M9Documents.settle(a.state, a.read, {ok: true, value: "before"});
      const edited = M9Documents.edit(read, a.state.active, "after");
      if (edited.tabs[0].text !== "after" || M9Documents.edit(edited, {}, "wrong") !== edited
          || M9Documents.close(edited, a.state.active).tabs.length || M9Documents.lineOffset("a\nb\n", 3) !== 4
          || M9Documents.lineOffset("a\nb\n", 4) !== -1)
        return "document identity, close or line location";
      const first = M9Drafts.startWrite(M9Drafts.empty(), file, "first");
      const last = M9Drafts.startWrite(first.state, file, "after");
      const failed = M9Drafts.finishWrite(last.state, last.write, {ok: false});
      if (M9Drafts.finishWrite(last.state, first.write, {ok: true}) !== last.state
          || M9Drafts.status(failed) !== "editor.draft-write-failed" || !M9Drafts.dirty(failed, file)
          || failed.writes.get(file).text !== "after" || M9Drafts.canApply(failed)
          || M9Drafts.forgetWrite(failed, file, last.write) !== failed
          || M9Drafts.dirty(M9Drafts.forgetWrite(failed, file, failed.writes.get(file)), file))
        return "stale write, failed persistence or exact forget";
      const draft = {id: "7", generation: 2, changes: {[file]: "after", "Main.qml": "native only"}};
      const saved = M9Drafts.withJournal(M9Drafts.finishWrite(last.state, last.write, {ok: true}), draft);
      const staged = {draft, generation: 12};
      const error = {relativeFile: file, line: 2, column: 4, message: "Missing value"};
      const bad = M9Preview.feedback(staged, [{generation: 12, status: "failed", errors: [error]}]);
      const refusal = M9Preview.feedback(staged, [{generation: 12, status: "static-refusal", errors: []}]);
      if (M9Preview.feedback(staged, [{generation: 11, status: "loaded", errors: []}])
          || M9Preview.diagnostic(bad.errors, file) !== error || bad.ready || !refusal.ready || refusal.showingDraft
          || !M9Drafts.dirty(saved, file) || M9Drafts.canApply(M9Drafts.withFeedback(saved, bad))
          || M9Drafts.withFeedback(saved, {draft: {id: "7", generation: 1}, ready: true}) !== saved
          || Object.keys(M9Preview.draftChanges(draft.changes, ["Main.qml"])).join() !== file)
        return "matching generation, refusal, diagnostic or file-only edits";
      const applying = M9Drafts.startApply(M9Drafts.withFeedback(saved, refusal));
      const failedApply = M9Drafts.finishApply(applying, draft, {ok: false});
      const typed = M9Drafts.startWrite(applying, file, "newer").state;
      const applied = M9Drafts.finishApply(typed, draft, {ok: true});
      if (applying.applying !== draft || M9Drafts.canApply(applying) || !M9Drafts.canApply(failedApply)
          || M9Drafts.status(failedApply) !== "editor.draft-apply-failed" || applied.journal
          || !M9Drafts.dirty(applied, file) || applied.writes.get(file).text !== "newer")
        return "explicit Apply and typing after request";
      return "PASS";
    }
    function filesUnits(): string {
      const entries = {settings: "Prefs.qml", main: "Main.qml", barWidget: "Odd.qml"};
      const applied = ["Prefs.qml", "Main.qml", "Historical.qml", "Odd.qml", "Gone.qml"];
      const paths = M9EditorFiles.paths(applied, {changes: {"Gone.qml": null, "Sun.qml": "", "Main.qml": "new text"}});
      const shipped = new Set(["Prefs.qml", "Main.qml", "Historical.qml", "Odd.qml"]);
      const rows = M9EditorFiles.project(paths, entries, shipped, true);
      if (rows.map(row => row.path).join() !== "Odd.qml,Main.qml,Prefs.qml,Historical.qml,Sun.qml"
          || rows.map(row => row.roles.join()).join("/") !== "barWidget/main/settings//"
          || rows.filter(row => row.canDelete).map(row => row.path).join() !== "Sun.qml"
          || M9EditorFiles.project(paths, entries, new Set(), false).some(row => row.canDelete))
        return "file projection";
      const clock = {pluginId: "cat:clock"}, weather = {pluginId: "cat:weather"};
      const workspace = [clock, weather], first = {owner: clock}, latest = {owner: clock};
      if (M9EditorFiles.chooseOwner(workspace, {key: clock.pluginId}) !== clock
          || M9EditorFiles.chooseOwner(workspace, null) !== weather || M9EditorFiles.chooseOwner([], null) !== null)
        return "choose owner";
      if (!M9EditorFiles.accepts(workspace, latest, latest) || M9EditorFiles.accepts(workspace, latest, first)
          || M9EditorFiles.accepts([weather], latest, latest) || M9EditorFiles.owns([], latest)
          || M9EditorFiles.owns([{pluginId: clock.pluginId}], latest))
        return "stale owner or request";
      const sun = M9Documents.select(M9Documents.empty(), clock.pluginId, "Sun.qml", "Clock");
      const other = M9Documents.select(sun.state, weather.pluginId, "Sun.qml", "Weather");
      const closed = M9Documents.removeFile(other.state, weather.pluginId, "Sun.qml");
       if (closed.tabs.length !== 1 || closed.active !== sun.state.active
           || M9Documents.settle(closed, other.read, {ok: true, value: "stale"}) !== closed)
        return "close exactly the deleted file";
      return "PASS";
    }
    function documentUnits(): string {
      const file = "nested/SpecialPanel.qml";
      const empty = M9Documents.empty();
      if (empty.tabs.length || M9Documents.activeIndex(empty) !== -1) return "empty";
      const first = M9Documents.select(empty, "source:clock", file, "Clock");
      const again = M9Documents.select(first.state, "source:clock", file, "Clock");
       if (again.read || again.state.tabs.length !== 1 || M9Documents.activeIndex(again.state) !== 0)
        return "duplicate pending request";
      const second = M9Documents.select(again.state, "source:weather", file, "Weather");
       const state = M9Documents.settle(second.state, first.read, {ok: true, value: "<raw>\n"});
      if (M9Documents.activeIndex(state) !== 1 || state.tabs[0].text !== "<raw>\n" || !state.tabs[1].loading)
        return "out of order read";
      if (M9Documents.label(first.state.tabs, first.state.tabs[0]) !== file
          || M9Documents.label(state.tabs, state.tabs[0]) !== "Clock / " + file) return "ambiguous label";
      const removed = M9Documents.removePlugin(state, "source:weather");
      if (removed.tabs.length !== 1 || M9Documents.activeIndex(removed) !== 0
           || M9Documents.settle(removed, second.read, {ok: true, value: "stale"}) !== removed)
        return "read after removal";
      const reopened = M9Documents.select(removed, "source:weather", file, "Weather");
       if (M9Documents.settle(reopened.state, second.read, {ok: true, value: "stale"}) !== reopened.state
           || M9Documents.settle(empty, reopened.read, {ok: true, value: "stale"}) !== empty)
        return "read after reopening or reset";
       const failed = M9Documents.settle(reopened.state, reopened.read, {ok: false});
      if (!failed.tabs[1].failed || failed.tabs[1].loading || failed.tabs[1].text !== undefined) return "error state";
      const retry = M9Documents.select(failed, "source:weather", file, "Weather");
       const settled = M9Documents.settle(retry.state, retry.read, {ok: true, value: ""});
       if (!retry.read || retry.read === reopened.read || settled.tabs.length !== 2
          || settled.tabs[1].text !== "" || settled.tabs[1].failed) return "retry and empty source";
      if (M9Documents.lineNumbers(1) !== "1" || M9Documents.lineNumbers(3) !== "1\n2\n3") return "gutter";
      return "PASS";
    }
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
          || !rows.every(row => row.pluginId.includes(":") && row.previewDirectory.endsWith("/" + row.pluginId + "/1.0.0")))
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
    function pickerPreviews(): string {
      const view = editorFixture.results();
      if (!view?.visible) return "null";
      const rows = [];
      for (let i = 0; i < view.count; ++i) {
        const item = view.itemAtIndex(i);
        const name = editorFixture.find(item, "playgroundResultName");
        const image = editorFixture.find(item, "playgroundInstalledPreview");
        const placeholder = image?.parent.children[0];
        rows.push({name: name?.text, source: String(image?.source ?? ""), status: image?.status,
          placeholder: !!placeholder?.visible});
      }
      return JSON.stringify(rows);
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
    function workspaceMock(): string {
      const win = editorFixture.window();
      const content = win?.contentItem;
      const workspace = editorFixture.find(content, "playgroundWorkspace");
      const canvas = editorFixture.find(workspace, "playgroundCanvas");
      const pill = editorFixture.find(content, "playgroundPill");
      const reset = editorFixture.find(content, "playgroundReset");
      const close = editorFixture.find(content, "playgroundClose");
      function box(item) {
        const p = item.mapToItem(content, 0, 0);
        return [p.x, p.y, item.width, item.height];
      }
      const islands = [];
      for (const frames of workspace.frames.values())
        for (const island of frames.values()) {
          const ring = editorFixture.find(island, "playgroundIslandRing") ?? island.children[island.children.length - 1];
          const piece = editorFixture.find(island, "m9WorkspacePiece");
          islands.push({id: island.hostId, edge: island.edge, index: island.localIndex, box: box(island),
            loaded: island.attempt.status === "loaded", selected: island.selected, ring: ring.visible,
            manual: island["manualPosition"] ? [island.manualPosition.x, island.manualPosition.y] : null,
            saved: island["savedPosition"] ?? null,
            source: String(piece?.sourceFile ?? "")});
        }
      return JSON.stringify({canvas: box(canvas), pill: pill ? box(pill) : null, reset: box(reset), islands,
        close: box(close), closeHovered: !!close["hovered"],
        plugins: win.workspacePlugins.map(row => row.pluginId),
        resetHovered: !!reset["hovered"],
        resetColor: String(reset["foreground"] ?? reset["backgroundColor"]), textColor: String(workspace.theme.mOnSurface),
        radial: !!editorFixture.find(canvas.parent, "playgroundCanvasLight"), opened: win.openedFile?.file ?? ""});
    }
    function workspaceBoundsUnits(): string {
      const canvas = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const frames = canvas?.frames.values().next().value;
      const island = Array.from(frames?.values() ?? []).find(row => !row.edge);
      if (!island || typeof island["boundedPosition"] !== "function" || island.maxX < 2 || island.maxY < 2)
        return "no bounded island";
      const same = (x, y, a, b) => {
        const result = island.boundedPosition(Qt.point(x, y));
        return result.x === a && result.y === b;
      };
      return same(1, 2, 1, 2) && same(island.maxX, 0, island.maxX, 0)
        && same(-100, -50, 0, 0) && same(1e5, 1e5, island.maxX, island.maxY) ? "PASS" : "wrong bounded point";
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
         hovered: pill.hovered, down: pill.down, focused: pill.visualFocus, padding: pill.leftPadding,
         background: String(pill.background.color), restTone: String(pill.theme.mSurfaceVariant)});
    }
    function focusTrace(): string {
      const win = editorFixture.window();
      const pill = editorFixture.find(win?.contentItem, "playgroundPill");
      const icon = editorFixture.find(pill, "playgroundPillRemoveIcon");
      return JSON.stringify({source: !!editorFixture.find(win?.contentItem, "playgroundCodeText")?.activeFocus,
        pillLabel: pill?.label, pillFocus: pill?.activeFocus, pillVisual: pill?.visualFocus,
        pillHover: pill?.hovered, pillIcon: !!icon?.visible, reason: pill?.focusReason});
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
