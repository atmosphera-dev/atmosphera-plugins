  IpcHandler {
    target: "cohortBar"

    function settingsFullscreen(): bool {
      const content = examplesFixture.settingsContent();
      return content?.width === 1920 && content?.height === 1080;
    }

    function barControl(widget: string, query: string, name: string): string {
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
      const row = picker?.searchText === query && examplesFixture.find(popup?.contentItem, item => item.rowData?.key === widget);
      const item = name === "picker" ? combo : name === "row" ? row
        : name === "add" && picker?.currentKey === widget ? editorFixture.find(section, "fixtureBarAdd") : null;
      const box = item?.enabled ? editorFixture.box(win, item) : null;
      return JSON.stringify(box ? [Math.round(box[0] + box[2] / 2), Math.round(box[1] + box[3] / 2)] : null);
    }
  }
