  QtObject {
    id: cohort2Fixture
    property var witnesses: []
    property Component witness: Component {
      CohortWindow.Window {
        width: 500
        height: 260
        visible: true
      }
    }

    function shellPanel(name) {
      return PanelService.getPanel(name, Quickshell.screens[0], false);
    }

    function slot(key) {
      return [shellPanel("pluginPanel1"), shellPanel("pluginPanel2")]
        .find(panel => panel?.currentPluginId === key && panel.isPanelOpen);
    }

    function body(key, kind) {
      const panel = key === "core" ? shellPanel(kind === "weather" ? "controlCenterPanel" : "changelogPanel") : slot(key);
      if (!panel?.isPanelVisible || panel.isOpening || panel.isClosing || panel.opacity < 0.99) return null;
      const view = key === "core" ? panel.panelFeedback.view : panel.pluginInstance;
      return kind === "weather" ? examplesFixture.find(view, item => item.weatherReady && item.forecastDays !== undefined) : view;
    }

    function globalBox(item) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return null;
      const p = item.mapToGlobal(0, 0);
      return [p.x, p.y, item.width, item.height];
    }
  }

  IpcHandler {
    target: "cohortWeatherChangelog"

    function sampleBar(key) {
      return examplesFixture.configuredBarItem("plugin:" + key, "right");
    }

    function clickState(role: string, key: string, detail: string): string {
      if (role === "sample") return motionProbe.barState(key, detail);
      return motionProbe.state([[key, dismissControl(key)]], key, null, true);
    }

    function focusWindows(open: bool): bool {
      for (const win of cohort2Fixture.witnesses) win.destroy();
      cohort2Fixture.witnesses = open ? ["Fixture Alpha", "Fixture Beta"].map(title =>
        cohort2Fixture.witness.createObject(cohort2Fixture, {title})) : [];
      return cohort2Fixture.witnesses.every(win => !!win);
    }

    function barWidget(id: string): string {
      const item = examplesFixture.configuredBarItem(id, id.startsWith("plugin:") ? "right" : "left");
      const box = cohort2Fixture.globalBox(item);
      return JSON.stringify(box ? {box, texts: examplesFixture.values(item, "text")} : null);
    }

    function recordWeather(): bool {
      CohortLocation.LocationService.data.weather = {
        current_weather: {temperature: 23, is_day: 1, weathercode: 0},
        timezone_abbreviation: "PST",
        daily: {time: ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11"],
          weathercode: [0, 1, 2, 3, 0], temperature_2m_max: [25, 24, 22, 21, 26], temperature_2m_min: [12, 11, 10, 9, 13]}
      };
      return true;
    }

    function sampleWeatherTarget(key: string): string {
      const item = sampleBar(key);
      const box = cohort2Fixture.globalBox(item);
      return JSON.stringify(box ? {box, point: [Math.round(box[0] + box[2] / 2), Math.round(box[1] + box[3] / 2)],
        hovered: item.highlighted === true} : null);
    }

    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }

    function coreWeather(open: bool): bool {
      const panel = cohort2Fixture.shellPanel("controlCenterPanel");
      if (!panel) return false;
      if (open) panel.open();
      else panel.close();
      return true;
    }

    function coreChangelog(): bool {
      CohortServices.Version.viewChangelog(Quickshell.screens[0]);
      return true;
    }

    function seenVersion(clear: bool): string {
      if (clear) {
        CohortServices.Version.changelogLastSeenVersion = "";
        CohortCommons.ShellState.setChangelogState({lastSeenVersion: ""});
      }
      return JSON.stringify({current: CohortServices.Version.changelogCurrentVersion,
        memory: CohortServices.Version.changelogLastSeenVersion, path: CohortCommons.ShellState.stateFile});
    }

    function presentation(key: string, kind: string): string {
      const item = cohort2Fixture.body(key, kind);
      const box = cohort2Fixture.globalBox(item);
      if (!box) return "null";
      const texts = examplesFixture.values(item, "text");
      // Release notes can exceed a Quickshell IPC frame. Compare the complete
      // text via hash and retain a bounded prefix plus its original length.
      const preferredWidth = key === "core" ? null : cohort2Fixture.slot(key)?.pluginInstance?.contentPreferredWidth;
      return JSON.stringify({box, preferredWidth, texts: kind === "changelog" ? texts.map(text => ({
        prefix: text.slice(0, 100), length: text.length, hash: Qt.md5(text)})) : texts,
        icons: examplesFixture.values(item, "icon")});
    }

    function panelMounted(key: string): bool {
      return [cohort2Fixture.shellPanel("pluginPanel1"), cohort2Fixture.shellPanel("pluginPanel2")]
        .some(slot => slot?.currentPluginId === key && (slot.isPanelOpen || slot.isPanelVisible ||
          !!slot.pluginInstance || slot.currentPluginApi?.panelHost === slot));
    }

    function captureNative(key: string, kind: string, path: string): bool {
      const item = cohort2Fixture.body(key, kind);
      if (!item) return false;
      examplesFixture.captureStatus = "pending";
      return item.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }

    function dismissControl(key) {
      return examplesFixture.find(cohort2Fixture.body(key, "changelog"), child =>
        child.visible && child.enabled && child.icon === CohortCommons.Icon.check && typeof child.clicked === "function");
    }

    function admission(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const staged = workspace?.tickets.get(key)?.staged;
      if (!staged) return "null";
      const receipts = {};
      for (const [role, row] of Object.entries(staged.admissions))
        receipts[role] = {admitted: row.admitted, reason: row.reason, file: row.file};
      return JSON.stringify({generation: staged.generation, receipts});
    }

    function barPreviews(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const rows = {};
      for (const island of workspace?.frames.get(key)?.values() ?? []) {
        if (island.role !== "barWidget" || island.attempt.status !== "loaded") continue;
        const host = editorFixture.find(island, "playgroundSurfaceHost");
        const part = examplesFixture.find(host, item => typeof item.spacerSize === "number" || typeof item.windowTitle === "string");
        rows[island.edge] = part ? {visible: part.visible, opacity: part.opacity, vertical: part.vertical,
          size: [part.width, part.height], title: part.windowTitle, icon: part.appIconName,
          texts: examplesFixture.renderedValues(part, "text"), names: examplesFixture.renderedValues(part, "name")} : null;
      }
      return JSON.stringify(rows);
    }

    function documentToken(key: string): string {
      const win = editorFixture.window();
      const edit = editorFixture.find(win?.contentItem, "playgroundCodeText");
      return JSON.stringify({control: edit?.text, tab: win?.openedFile?.text, cursor: edit?.cursorPosition,
        editable: !!edit?.visible && !edit.readOnly,
        requestMatches: !!edit?.request && edit.request === win?.openedFile?.request,
        activeMatches: !!edit?.request && edit.request === win?.documents?.active,
        appliedDirectory: editorFixture.engine().appliedDirectory(key)});
    }
  }
