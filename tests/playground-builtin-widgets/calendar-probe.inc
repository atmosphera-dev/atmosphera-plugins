  QtObject {
    id: builtinCalendarFixture

    function monthCard(key) {
      return examplesFixture.find(examplesFixture.panelFor(key), item =>
        typeof item.calendarMonth === "number" && typeof item.navigate === "function");
    }
  }

  IpcHandler {
    target: "builtinCalendar"

    function barClocks(key: string): string {
      return JSON.stringify(["Clock", "plugin:" + key].map(id => {
        const clock = BarService.getWidgetWithMetadata(id, Quickshell.screens[0]?.name)?.instance;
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
      const panel = examplesFixture.panelFor(key);
      if (!panel?.visible) return "null";
      const card = builtinCalendarFixture.monthCard(key);
      return JSON.stringify({width: panel.width, height: panel.height,
        preferredWidth: panel.contentPreferredWidth, texts: examplesFixture.values(panel, "text"),
        month: card ? [card.calendarYear, card.calendarMonth] : null,
        range: card ? CalendarLocation.CalendarService._ranges.get(card) : null});
    }

    function rangeCount(): int { return CalendarLocation.CalendarService._ranges.size; }

    function clickMonthButton(key: string, control: string): bool {
      const icons = {previous: CalendarCommons.Icon.chevronLeft, today: CalendarCommons.Icon.calendar, next: CalendarCommons.Icon.chevronRight};
      if (!["previous", "today", "next"].includes(control)) return false;
      const button = examplesFixture.find(builtinCalendarFixture.monthCard(key), item =>
        item.visible && item.enabled && item.icon === icons[control] && typeof item.clicked === "function");
      if (!button) return false;
      button.clicked();
      return true;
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
      const panel = examplesFixture.panelFor(key);
      if (!panel?.visible) return false;
      examplesFixture.captureStatus = "pending";
      return panel.grabToImage(result => {
        examplesFixture.captureStatus = result.saveToFile(path) ? "saved" : "failed";
      });
    }
  }
