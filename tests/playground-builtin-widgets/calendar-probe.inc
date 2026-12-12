  QtObject {
    id: builtinCalendarFixture

    function monthCard(key) {
      const builtIn = key === "core";
      const panel = builtIn ? PanelService.getPanel("clockPanel", Quickshell.screens[0], false) : examplesFixture.panelFor(key);
      return examplesFixture.find(builtIn ? panel?.panelFeedback.view : panel, item =>
        typeof item.calendarMonth === "number" && typeof (builtIn ? item.navigateToPreviousMonth : item.navigate) === "function");
    }

    function center(win, item) {
      const box = editorFixture.box(win, item);
      return box ? [Math.round(box[0] + box[2] / 2), Math.round(box[1] + box[3] / 2)] : null;
    }

    function dots(card, builtIn) {
      const grid = examplesFixture.find(card, item => builtIn ? !!item.daysModel : item.columns === 7 && item.children.some(child => child.events !== undefined));
      const rows = [];
      for (const cell of grid?.children ?? []) {
        const tile = cell.children?.[0];
        const row = tile?.children.find(item => item.spacing === 2);
        if (!row?.visible) continue;
        const d = builtIn ? cell.fixtureDay : cell.modelData;
        if (!d) continue;
        const date = builtIn ? new Date(d.year, d.month, d.day) : d;
        const pos = tile.mapToItem(card, 0, 0);
        const events = builtIn ? grid.parent.getEventsForDate(d.year, d.month, d.day) : cell.events;
        rows.push({date: [date.getFullYear(), date.getMonth() + 1, date.getDate()],
          summaries: events.map(event => event.summary),
          tile: [pos.x, pos.y, tile.width, tile.height],
          dots: row.children.filter(dot => dot.visible && dot.width === 4 && dot.height === 4).map(dot => {
            const offset = dot.mapToItem(tile, 0, 0);
            return [offset.x, offset.y, dot.width, dot.height, String(dot.color)];
          })});
      }
      return rows;
    }
  }

  QtObject {
    id: recordedCalendarProvider
    property var dataset: []
    property var queries: []

    function loadEvents(ahead, behind, callback, now) {
      const start = now - behind * 86400000;
      const end = now + ahead * 86400000;
      const result = dataset.filter(row => row.end * 1000 > start && row.start * 1000 < end);
      queries = [...queries, {ahead, behind, now, start, end, returned: result.map(row => row.uid)}];
      Qt.callLater(() => callback(result, ""));
    }
  }

  IpcHandler {
    target: "builtinCalendar"

    function focusBarClock(key: string): bool {
      const item = examplesFixture.mountedBarWidget(key);
      if (!item) return false;
      item.forceActiveFocus(Qt.TabFocusReason);
      return true;
    }

    function barKeyboard(key: string): string {
      const item = examplesFixture.configuredBarItem("plugin:" + key, "right");
      if (!item) return "null";
      const outline = item.background?.border;
      const win = item.Window.window;
      const center = item.mapToGlobal(item.width / 2, item.height / 2);
      return JSON.stringify({focus: item.activeFocus, tab: item.activeFocusOnTab,
        windowActive: !!win?.active, windowSize: [win?.width, win?.height], point: [Math.round(center.x), Math.round(center.y)],
        border: !!outline && outline.width > 0 && outline.color.toString() === item.pluginApi.theme.mPrimary.toString()});
    }

    function pressBarClock(key: string): bool {
      const item = examplesFixture.configuredBarItem("plugin:" + key, "right");
      if (!item || item.Accessible.role !== Accessible.Button) return false;
      item.Accessible.pressAction();
      return true;
    }

    function settingsFullscreen(): bool {
      const content = examplesFixture.settingsContent();
      return content?.width === 1920 && content?.height === 1080;
    }

    function barControl(widget: string, name: string): string {
      const win = SettingsPanelService.settingsWindow;
      const content = win?.visible ? win.contentItem : null;
      if (content?.width !== 1920 || content?.height !== 1080)
        return "null";
      const section = examplesFixture.find(content, item => item.visible && item.sectionId === "right" && item.availableWidgets);
      const picker = editorFixture.find(section, "fixtureBarPicker");
      const combo = examplesFixture.find(picker, item => !!item.popup);
      const popup = combo?.popup;
      if (name === "search")
        return JSON.stringify(!!examplesFixture.find(popup?.contentItem, item => item.activeFocus && typeof item.cursorPosition === "number"));
      const row = picker?.searchText === "calendar" && examplesFixture.find(popup?.contentItem, item => item.rowData?.key === widget);
      const item = name === "picker" ? combo : name === "row" ? row
        : name === "add" && picker?.currentKey === widget ? editorFixture.find(section, "fixtureBarAdd") : null;
      return motionProbe.state([[name, item]], name);
    }

    function clickState(role: string, name: string, detail: string): string {
      if (role === "placement") return barControl(detail, name);
      const names = ["previous", "today", "next"];
      return motionProbe.state(names.map(id => [id, monthControl(detail, id)]), name, null, true);
    }

    function editState(key: string): string {
      const win = editorFixture.window();
      const edit = editorFixture.find(win?.contentItem, "playgroundCodeText");
      return JSON.stringify({status: editorFixture.engine().libraryStatus(key), tab: win?.openedFile?.text,
        control: edit?.text, cursor: edit?.cursorPosition, focus: edit?.activeFocus,
        requestMatches: edit?.request === win?.openedFile?.request,
        activeMatches: edit?.request === win?.documents?.active,
        draft: win?.draftState(key), appliedDirectory: editorFixture.engine().appliedDirectory(key)});
    }

    function libraryState(): string {
      const win = editorFixture.window();
      const pane = editorFixture.find(win?.contentItem, "playgroundEditorPane");
      const drawer = editorFixture.find(pane, "playgroundLibraryDrawer");
      return JSON.stringify({open: !!pane?.libraryOpen, visible: !!drawer?.visible});
    }

    function focusLibraryControl(key: string, commit: string, name: string): bool {
      const win = editorFixture.window();
      let item;
      if (name === "button") {
        item = editorFixture.find(win?.contentItem, "playgroundLibraryButton");
      } else {
        const drawer = editorFixture.find(win?.contentItem, "playgroundLibraryDrawer");
        if (!drawer?.visible) return false;
        const card = editorFixture.find(drawer, "libraryCard:" + key);
        const version = editorFixture.find(card, "libraryVersion:" + commit);
        item = name === "version" ? version?.children.find(child => child.activeFocusOnTab)
          : name === "restore" ? editorFixture.find(version, "libraryRestore") : null;
      }
      if (!item?.enabled || !builtinCalendarFixture.center(win, item)) return false;
      item.forceActiveFocus(Qt.TabFocusReason);
      return item.activeFocus;
    }

    function barClocks(key: string): string {
      return JSON.stringify(["Clock", "plugin:" + key].map(id => {
        const clock = examplesFixture.configuredBarItem(id, id.startsWith("plugin:") ? "right" : "left");
        return clock?.visible ? {width: clock.contentWidth, height: clock.contentHeight,
          vertical: clock.isBarVertical, texts: examplesFixture.values(clock, "text")} : null;
      }));
    }

    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }

    function panel(key: string): string {
      const core = key === "core" ? PanelService.getPanel("clockPanel", Quickshell.screens[0], false) : null;
      const panel = key === "core" ? (core?.isPanelOpen ? core.panelFeedback.view : null) : examplesFixture.panelFor(key);
      if (!panel?.visible) return "null";
      const card = builtinCalendarFixture.monthCard(key);
      return JSON.stringify({width: panel.width, height: panel.height,
        preferredWidth: panel.contentPreferredWidth, texts: examplesFixture.values(panel, "text"),
        month: card ? [card.calendarYear, card.calendarMonth] : null,
        monthDate: card?.monthDate ?? (card ? new Date(card.calendarYear, card.calendarMonth, 1) : null),
        dots: card ? builtinCalendarFixture.dots(card, key === "core") : [],
        receipts: key === "core" ? [] : (card?.children ?? []).filter(child => child._receipt !== undefined && child.visible).map(child => child._receipt),
        range: card && key === "core" ? CalendarLocation.CalendarService._ranges.get(card) : null});
    }

    function rangeCount(): int { return CalendarLocation.CalendarService._ranges.size; }

    function pendingMonths(): int { return CalendarLocation.CalendarService._monthRequests.size; }

    function recordedProvider(data: string): bool {
      recordedCalendarProvider.dataset = JSON.parse(decodeURIComponent(data));
      CalendarLocation.CalendarService.dataProvider = recordedCalendarProvider;
      CalendarLocation.CalendarService.available = true;
      CalendarLocation.CalendarService.loadEvents();
      return true;
    }

    function providerQueries(): string { return JSON.stringify(recordedCalendarProvider.queries); }

    function corePanel(open: bool): bool {
      const screen = Quickshell.screens[0];
      const panel = PanelService.getPanel("clockPanel", screen, false);
      if (!panel) return false;
      if (panel.isPanelOpen !== open)
        panel.toggle(examplesFixture.configuredBarItem("Clock", "left", screen.name));
      return true;
    }

    function monthControl(key, control) {
      const icons = {previous: CalendarCommons.Icon.chevronLeft, today: CalendarCommons.Icon.calendar, next: CalendarCommons.Icon.chevronRight};
      return examplesFixture.find(builtinCalendarFixture.monthCard(key), item =>
        item.visible && item.enabled && item.icon === icons[control] && typeof item.clicked === "function");
    }

    function monthButton(key: string, control: string): string {
      const button = monthControl(key, control);
      if (!button) return "null";
      const local = button.mapToGlobal(button.width / 2, button.height / 2);
      const area = examplesFixture.find(button, child => child.acceptedButtons !== undefined && child.pressed !== undefined);
      return JSON.stringify({icon: button.icon, hovering: button.hovering, pressed: area?.pressed ?? null,
        point: [Math.round(local.x), Math.round(local.y)]});
    }

    function desktopPreview(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      for (const island of workspace?.frames.get(key)?.values() ?? []) {
        if (island.role !== "desktopWidget") continue;
        const host = editorFixture.find(island, "playgroundSurfaceHost");
        const item = host?._serving?.contentItem;
        if (!item) return "null";
        const rect = item.mapToItem(host, 0, 0, item.width, item.height);
        return JSON.stringify({item: [item.x, item.y, item.width, item.height],
          host: [host.width, host.height], rect: [rect.x, rect.y, rect.width, rect.height], clip: host.clip});
      }
      return "null";
    }

    function admission(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const staged = workspace?.tickets.get(key)?.staged;
      const panel = staged?.admissions.panel;
      if (!panel) return "null";
      return JSON.stringify({generation: staged.generation, admitted: panel.admitted,
        reason: panel.reason, file: panel.file});
    }

    function captureNative(key: string, path: string): bool {
      const core = key === "core" ? PanelService.getPanel("clockPanel", Quickshell.screens[0], false) : null;
      const panel = key === "core" ? core?.panelFeedback.view : examplesFixture.panelFor(key);
      if (!panel?.visible) return false;
      examplesFixture.captureStatus = "pending";
      return panel.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }
  }
