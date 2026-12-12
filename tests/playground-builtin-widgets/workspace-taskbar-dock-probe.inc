  QtObject {
    id: cohortWidgetFixture
    function point(item) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return null;
      const p = item.mapToGlobal(item.width / 2, item.height / 2);
      return [Math.round(p.x), Math.round(p.y)];
    }
    function settingsItem(win, item) {
      const box = item?.enabled ? editorFixture.box(win, item) : null;
      return {point: box ? [Math.round(box[0] + box[2] / 2), Math.round(box[1] + box[3] / 2)] : null,
              text: item?.text ?? null, focus: !!item?.activeFocus, hover: !!(item?.hovered || item?.hovering)};
    }
    function targetAt(items, x, y) {
      const p = Qt.point(x, y);
      const hits = items.filter(([, item]) => {
        if (!item?.visible || item.enabled === false || item.width <= 0 || item.height <= 0 || !item.contains(item.mapFromGlobal(p))) return false;
        for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
          if (ancestor.clip && !ancestor.contains(ancestor.mapFromGlobal(p))) return false;
        }
        return true;
      }).map(([name]) => name);
      return hits.join(", ") || "<no control>";
    }
    function appItems(address, widgetId) {
      const row = examplesFixture.liveBarRow(address);
      if (!row || (widgetId && widgetId !== row.widgetId)) return [];
      const item = row.instance;
      const workspace = row.widgetId.endsWith("Workspace") || row.widgetId.endsWith("-workspace");
      return examplesFixture.visibleItems(item, i => workspace ? !!i.presentationIdentity?.appId
                                                               : i.objectName === "taskbarMouseArea")
        .map(i => [workspace ? i.presentationIdentity.appId : i.parent.modelData.appId, i]);
    }
    function settingsControls(name) {
      const content = examplesFixture.settingsContent();
      const popup = examplesFixture.find(content, i => !!i.cohortBarPopup)?.cohortBarPopup;
      const scope = name.startsWith("cohort-gear:") ? content : popup?.visible ? popup.contentItem : null;
      return {popup, items: examplesFixture.visibleItems(scope, i => i.enabled &&
        (i.objectName.startsWith("cohort-gear:") || i.objectName === "cohort-spin-input" || i.objectName === "cohort-apply"))
        .map(i => [i.objectName, i])};
    }
    function placementControls(widget) {
      const content = examplesFixture.settingsContent();
      const section = examplesFixture.find(content, i => i.visible && i.sectionId === "right" && i.availableWidgets);
      const picker = editorFixture.find(section, "cohort-picker");
      const combo = examplesFixture.find(picker, i => !!i.popup);
      const popup = combo?.popup;
      const search = popup?.visible ? editorFixture.find(popup.contentItem, "cohort-search")?.inputItem : null;
      const row = picker?.searchText === "taskbar" && examplesFixture.find(popup?.contentItem, i => i.rowData?.key === widget);
      const add = picker?.currentKey === widget ? editorFixture.find(section, "cohort-add") : null;
      return {popup, picker, items: popup?.visible ? [["search", search], ["row", editorFixture.find(row, "cohort-choice")]]
                                           : [["picker", combo], ["add", add]]};
    }
    function menuControls() {
      const win = PanelService.getPluginPopupMenuWindow(Quickshell.screens[0]);
      const menu = win?.popupContentItem;
      return {win, menu, items: menu?.visible ? examplesFixture.visibleItems(menu.contentItem,
        i => i.objectName.startsWith("cohort-menu:")).map(i => [i.objectName.slice(12), i]) : []};
    }
    function clickItems(role, name, detail) {
      if (role === "settings") return settingsControls(name).items;
      if (role.startsWith("placement:")) return placementControls(role.slice(10)).items;
      if (role.startsWith("app:")) return appItems(role.slice(4), detail);
      if (role === "menu") return menuControls().items;
      if (role === "editor") {
        const win = editorFixture.window();
        const items = ["playgroundCodeViewport", "playgroundApply"].map(id => [id, editorFixture.find(win?.contentItem, id)]);
        for (const frames of win?.previewOwner.frames.values() ?? []) {
          for (const item of frames.values()) items.push([`${item.pluginKey}:${item.edge}`, item]);
        }
        return items;
      }
      return [];
    }
  }

  IpcHandler {
    target: "cohortWidgets"
    function clickState(role: string, name: string, detail: string): string {
      return motionProbe.state(cohortWidgetFixture.clickItems(role, name, detail), name, null, role.startsWith("app:") || role === "menu");
    }
    function clickPoint(role: string, name: string): string {
      return JSON.stringify(cohortWidgetFixture.point(cohortWidgetFixture.clickItems(role, name).find(([id]) => id === name)?.[1]));
    }
    function clickTarget(role: string, name: string, x: int, y: int): string {
      return cohortWidgetFixture.targetAt(cohortWidgetFixture.clickItems(role, name), x, y);
    }
    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }
    function bar(id: string, section: string): string {
      const address = examplesFixture.barAddress(id, section);
      const row = examplesFixture.liveBarRow(address);
      const item = row?.widgetId === id ? row.instance : null;
      if (!item) return "null";
      const workspace = id.endsWith("Workspace") || id.endsWith("-workspace");
      const apps = cohortWidgetFixture.appItems(address, id);
      const top = item.mapToGlobal(0, 0);
      return JSON.stringify({point: cohortWidgetFixture.point(item), size: [item.width, item.height],
        box: [top.x, top.y, item.width, item.height], visible: item.visible, opacity: item.opacity,
        screen: item.screen?.name ?? null, layout: item.layout?.barPosition ?? null, capsuleHeight: item.capsuleHeight,
        pluginSettings: {ready: item.pluginApi?.settingsReady === true, error: item.pluginApi?.settingsError,
          apps: item.widgetSettings?.showApplications, pinned: item.widgetSettings?.showPinnedApps},
        appVisible: item.appVisible, showPinned: item.showPinnedApps, hasWindow: item.hasWindow,
        characterCount: item.characterCount,
        combined: item.combinedModel?.map(row => row.appId),
         apps: apps.map(([appId, i]) => [appId,
                              cohortWidgetFixture.point(i), workspace ? !!examplesFixture.find(i, c => c.containsMouse === true) : !!i.containsMouse]),
         drag: [item.dragSourceIndex, item.dragTargetIndex]});
    }
    function pins(): string { return JSON.stringify(CohortCommons.Settings.data.dock.pinnedApps); }
    function barIds(): string {
      const widgets = CohortCommons.Settings.data.bar.widgets;
      return JSON.stringify({left: widgets.left.map(row => row.id), center: widgets.center.map(row => row.id), right: widgets.right.map(row => row.id)});
    }
    function settingsFullscreen(): bool {
      const content = examplesFixture.settingsContent();
      return content?.width === 1920 && content?.height === 1080;
    }
    function settingsControl(name: string): string {
      const win = SettingsPanelService.settingsWindow;
      const {items, popup} = cohortWidgetFixture.settingsControls(name);
      const item = items.find(([id]) => id === name)?.[1];
      const state = cohortWidgetFixture.settingsItem(win, item);
      state.popup = !!popup?.visible;
      state.page = !!popup?.loadedPage();
      state.edited = item?.userEdited ?? null;
      return JSON.stringify(state);
    }
    function placementControl(widget: string, name: string): string {
      const win = SettingsPanelService.settingsWindow;
      const {items, picker, popup} = cohortWidgetFixture.placementControls(widget);
      const item = items.find(([id]) => id === name)?.[1];
      const state = cohortWidgetFixture.settingsItem(win, item);
      state.popup = !!popup?.visible;
      state.query = picker?.searchText ?? null;
      state.current = picker?.currentKey ?? null;
      return JSON.stringify(state);
    }
    function menu(label: string): string {
      const {items, win, menu} = cohortWidgetFixture.menuControls();
      const item = items.find(([id]) => id === label)?.[1];
      return JSON.stringify({visible: !!win?.visible, popup: !!menu?.visible, hover: !!item?.containsMouse,
                             point: cohortWidgetFixture.point(item), labels: examplesFixture.values(menu?.contentItem, "text")});
    }
    function useCoreDock(key: string): bool {
      Service.disablePlugin(key);
      CohortCommons.Settings.data.dock.enabled = true;
      return true;
    }
    function admission(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const staged = workspace?.tickets.get(key)?.staged;
      const bar = staged?.admissions.barWidget;
      return bar ? JSON.stringify({generation: staged.generation, admitted: bar.admitted,
                                    reason: bar.reason, file: bar.file}) : "null";
    }
    function appliedDirectory(key: string): string { return editorFixture.engine().appliedDirectory(key) || ""; }
  }
