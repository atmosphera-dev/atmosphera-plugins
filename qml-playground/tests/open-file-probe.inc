  QtObject {
    id: openFileFixture
    readonly property string owner: "@OWNER@"
    // Shell services must not start before the shell has loaded its settings.
    property bool watching: false
    property var toasts: []
    // The open abandoned by openThenClose: running, held, failed or settled.
    property string abandoned: ""
    property var releaseAbandoned: null
    function main() { return Service.getPluginAPI(owner)?.mainInstance; }
    function window() { return main()?.editorWindow; }
    function find(item, name) {
      if (!item) return null;
      if (item.objectName === name) return item;
      for (const child of item.children ?? []) {
        const match = find(child, name);
        if (match) return match;
      }
      return null;
    }
  }
  Connections {
    target: openFileFixture.watching ? ToastService.host : null
    function onRequested(toast) {
      openFileFixture.toasts = openFileFixture.toasts.concat({title: toast.title, description: toast.description});
    }
  }
  IpcHandler {
    target: "openFileProbe"
    function state(): string {
      openFileFixture.watching = true;
      const main = openFileFixture.main();
      const win = openFileFixture.window();
      const paths = new Map((main?.backend.knownFiles ?? []).map(item => [item.key, item.path]));
      const active = win?.openedFile ?? null;
      return JSON.stringify({
        ready: Settings.isLoaded && ShellRegistration.ipcReady && !!main?.backend.ready,
        error: main?.backend.startupError ?? "", loaded: !!win, visible: !!win?.visible,
        tabs: (win?.documents.tabs ?? []).map(tab => paths.get(tab.key) ?? tab.key),
        workspace: (main?.backend.workspaceKeys ?? []).map(key => paths.get(key) ?? key),
        active: active ? paths.get(active.key) ?? active.key : "", text: active?.text ?? null,
        shown: openFileFixture.find(win?.contentItem, "playgroundCodeText")?.text ?? null,
        writing: win?.openedDraft.writes.size ?? 0,
        draft: active ? win.openedDraft.journal?.changes[active.file] ?? null : null,
        abandoned: openFileFixture.abandoned, toasts: openFileFixture.toasts
      });
    }
    function edit(text: string): bool {
      const source = openFileFixture.find(openFileFixture.window()?.contentItem, "playgroundCodeText");
      if (!source || source.readOnly) return false;
      source.text = text;
      return true;
    }
    function close(): bool {
      const button = openFileFixture.find(openFileFixture.window()?.contentItem, "playgroundClose");
      if (!button?.visible) return false;
      button.click();
      return true;
    }
    // The two races below need both steps in one event loop turn.
    // The engine runs as usual, but its result waits for releaseAbandoned.
    function openThenClose(path: string): string {
      const win = openFileFixture.window();
      const openFile = win.requestOpenFile;
      let opening = null;
      openFileFixture.abandoned = "running";
      win.requestOpenFile = item => opening = openFile(item).then(result => new Promise(resolve => {
        openFileFixture.releaseAbandoned = () => resolve(result);
        openFileFixture.abandoned = result.ok && result.value?.item ? "held" : "failed";
      }));
      const receipt = openFileFixture.main().fileRequests.open(path);
      win.requestOpenFile = openFile;
      // The window added its handler first, so it has finished when this runs.
      opening?.then(() => openFileFixture.abandoned = "settled");
      win.visible = false;
      return receipt;
    }
    function releaseAbandoned(): bool {
      if (openFileFixture.abandoned !== "held") return false;
      openFileFixture.releaseAbandoned();
      return true;
    }
    function closedThenOpen(path: string): string {
      const old = openFileFixture.window();
      old.closed();
      const receipt = openFileFixture.main().fileRequests.open(path);
      return JSON.stringify({receipt, replaced: openFileFixture.window() !== old});
    }
    function quit(): void { Qt.quit(); }
  }
