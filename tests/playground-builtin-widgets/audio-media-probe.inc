  IpcHandler {
    target: "cohortAudioMedia"

    function barInstance(id) {
      return examplesFixture.configuredBarItem(id, id.startsWith("plugin:") ? "right" : "left");
    }

    function clickState(role: string, id: string, detail: string): string {
      if (role === "mute") {
        const win = PanelService.getPluginPopupMenuWindow(Quickshell.screens[0]);
        return motionProbe.state([[id, muteControl(win?.popupContentItem)]], id, null, true);
      }
      return role === "bar" ? motionProbe.barState(id, detail) : "null";
    }

    function muteControl(menu) {
      return menu?.visible && examplesFixture.find(menu.contentItem,
        child => child.visible && child.modelData?.pluginId === "toggle-mute");
    }

    function barWidget(id: string): string {
      const item = barInstance(id);
      if (!item?.visible || item.width <= 0 || item.height <= 0) return "null";
      const p = item.mapToGlobal(0, 0);
      const hover = examplesFixture.find(item, child => child.visible && child.containsMouse === true);
      const pressed = hover?.pressedButtons ?? 0;
      const spectrum = examplesFixture.find(item, child => child.visible && child.width > 0 && child.height > 0
        && typeof child.values?.length === "number");
      return JSON.stringify({box: [p.x, p.y, item.width, item.height], texts: examplesFixture.values(item, "text"),
        icons: examplesFixture.values(item, "icon"), hovered: !!hover, rightPressed: !!(pressed & Qt.RightButton), bands: spectrum ? Array.from(spectrum.values) : [],
        lease: item.spectrumComponentId ?? null});
    }

    function captureBar(id: string, path: string): bool {
      const item = barInstance(id);
      if (!item?.visible || item.width <= 0 || item.height <= 0) return false;
      examplesFixture.captureStatus = "pending";
      return item.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }

    function volumeShortcutSlot(key) {
      const panel = PanelService.getPanel("controlCenterPanel", Quickshell.screens[0], false);
      if (!panel?.keyboardActive) return null;
      return examplesFixture.find(panel.panelFeedback.view, child => child.widgetId === "plugin:" + key
        && child.listSection === "left");
    }

    function volumeShortcutCard(slot, key) {
      return examplesFixture.find(slot, child => child.pluginApi?.pluginId === key
        && child.localOutputVolume !== undefined && child.localInputVolume !== undefined);
    }

    function volumeShortcut(key: string): string {
      const slot = volumeShortcutSlot(key);
      const card = volumeShortcutCard(slot, key);
      if (!card?.visible) return "null";
      function box(item) {
        const p = item.mapToGlobal(0, 0);
        // Round to logical pixels to avoid subpixel rounding differences in the layout.
        return [p.x, p.y, item.width, item.height].map(Math.round);
      }
      const sliders = [];
      function collect(item) {
        if (item.stepSize === 0.01 && item.heightRatio === 0.5 && item.visible)
          sliders.push(box(item));
        for (const child of item.children ?? []) collect(child);
      }
      collect(card);
      sliders.sort((a, b) => a[0] - b[0]);
      return JSON.stringify({lane: box(slot.parent), card: box(card), sliders});
    }

    function captureVolumeShortcut(key: string, path: string): bool {
      const slot = volumeShortcutSlot(key);
      if (!slot) return false;
      examplesFixture.captureStatus = "pending";
      return slot.parent.parent.parent.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }

    function audioState(): string {
      return JSON.stringify({output: CohortMedia.AudioService.volume, input: CohortMedia.AudioService.inputVolume,
        muted: CohortMedia.AudioService.muted, inputMuted: CohortMedia.AudioService.inputMuted,
        title: CohortMedia.MediaService.trackTitle, playing: CohortMedia.MediaService.isPlaying,
        streams: CohortMedia.AudioService.appStreams.map(node => ({id: node.id, volume: node.audio?.volume})),
        values: CohortMedia.SpectrumService.values});
    }

    function panel(key: string): string {
      const item = examplesFixture.panelFor(key);
      return JSON.stringify(item?.visible && item.width > 0 && item.height > 0
        ? {width: item.contentPreferredWidth, size: [item.width, item.height], texts: examplesFixture.values(item, "text")} : null);
    }

    function captureIsland(key: string, role: string, path: string): bool {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      for (const island of workspace?.frames.get(key)?.values() ?? []) {
        if (island.role !== role || (island.edge && island.edge !== "top")) continue;
        examplesFixture.captureStatus = "pending";
        return island.grabToImage(result => {
          examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
        });
      }
      return false;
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

    function menuPoint(id: string): string {
      const screen = Quickshell.screens[0];
      const win = PanelService.getPluginPopupMenuWindow(screen);
      // The menu is a separate PopupWindow (not a child Item in the overlay).
      const menu = win?.popupContentItem;
      const bar = barInstance(id);
      const origin = bar?.mapToGlobal(0, 0);
      const state = {hostVisible: !!win?.visible, menuVisible: !!menu?.visible,
        presentation: win?.presentationGeneration ?? null, content: win?._contentGeneration ?? null,
        bar: origin ? [origin.x, origin.y, bar.width, bar.height] : null, displayMode: bar?.displayMode ?? null};
      if (!state.hostVisible || !state.menuVisible) return JSON.stringify(state);
      state.texts = examplesFixture.values(menu.contentItem, "text");
      const item = muteControl(menu);
      if (!item || item.width <= 0 || item.height <= 0) return JSON.stringify(state);
      const p = item.mapToGlobal(item.width / 2, item.height / 2);
      state.point = [Math.round(p.x), Math.round(p.y)];
      return JSON.stringify(state);
    }
    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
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

  }
