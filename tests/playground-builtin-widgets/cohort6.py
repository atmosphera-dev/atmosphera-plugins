"""Cohort 6 through the existing M9 acceptance fixture."""

import json
import os
import shlex
import subprocess
from pathlib import Path
from urllib.parse import quote

from fixture_ipc import bar_address, click_current, focus_source, load_motion_probe, read, refocus_playground

SLUGS = ("custom-button", "desktop-app-shortcut", "session-menu", "launcher", "settings", "control-center")
BAR = dict(zip((slug for slug in SLUGS if slug != "desktop-app-shortcut"),
               ("CustomButton", "SessionMenu", "Launcher", "Settings", "ControlCenter")))
SMART_PANELS = ("session-menu", "control-center")
PREFIX = "playground-example-"


def setup_fixture(args):
    return Widgets(args.mode, args.check_apply, SLUGS)


def settled_mount(row, needs_settings):
    return row if row and (not needs_settings or row.get("settingsReady") is True) else None


def click_widget(call, target, role, name, effect, what):
    from editor import fixture_input, until
    from integration import require

    placement = bar_address(call, name, "right" if name.startswith("plugin:") else "left") if role == "bar" else None
    return click_current(call, target, role, name, fixture_input, until, require, effect, what, placement=placement)


def close_with_escape(call, slug, key, opened, send, until, what):
    if slug in SMART_PANELS:
        until(lambda: call("cohort6", "panelKeyboardReady", slug, key) == "true",
              f"{key or slug} panel host did not receive keyboard focus")
    send("key", "esc")
    until(lambda: not opened(), what)


class Widgets:
    def __init__(self, mode, check_apply, slugs):
        self.mode, self.check_apply, self.slugs = mode, check_apply, slugs
        self.installed_keys = []

    def prepare(self, profile, shell, owner):
        from integration import put_json, require

        version = shell / "VERSION"
        if version.read_text().strip() == "0.14.0":
            version.write_text("0.14.1\n")
        if self.mode == "playground":
            return
        source = owner.split(":", 1)[0]
        settings = profile / "config/settings"
        rows = [[], []]
        for i, category in enumerate(("core", "plugin")):
            for slug, core in BAR.items():
                widget = core if not i else f"plugin:{source}:{PREFIX}{slug}"
                row = {"id": widget}
                if slug == "custom-button":
                    fields = dict(leftClickExec=f"touch {profile / ('custom-' + category + '.log')}",
                                  icon="heart", showIcon=True, ipcIdentifier=f"demo-{category}")
                    if i:
                        row["instanceSettings"] = fields
                    else:
                        row.update(fields)
                rows[i].append(row)
        put_json(settings / "bar.json", {"position": "top", "widgets": {
            "left": rows[0], "center": [], "right": rows[1]}})
        put_json(settings / "controlCenter.json", {"shortcuts": {"left": [{
            "id": f"plugin:{source}:{PREFIX}custom-button",
        }], "right": []}})
        put_json(settings / "desktopWidgets.json", {"enabled": True, "gridSnap": False, "monitorWidgets": [{
            "name": "Virtual-1", "widgets": [{"id": widget, "x": x, "y": 200, "appId": "cmake-gui",
                                                "singleClick": True, "customLabel": "CMake"}
                                               for widget, x in (("AppShortcut", 180),
                                                   (f"plugin:{source}:{PREFIX}desktop-app-shortcut", 460))]}]})
        desktop = shell / "Modules/DesktopWidgets/DesktopWidgets.qml"
        marker = "      id: window\n"
        original = desktop.read_text()
        require(original.count(marker) == 1, "desktop host fixture marker changed")
        desktop.write_text(original.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
                           .replace(marker, marker + load_motion_probe(editor=False) + DESKTOP, 1))

    def fixture(self):
        return "", PROBE

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        from integration import put_json, require

        plugins = {key.split(":" + PREFIX, 1)[1]: (key, title, payload) for key, title, payload in installed}
        require(set(plugins) == set(self.slugs), f"unexpected installed plugins: {list(plugins)}")
        self.installed_keys = [key for key, _, _ in installed]
        if self.mode == "playground":
            self.playground(profile, plugins, call, fullscreen_editor, capture)
            return
        entries = {key: {file: call("cohort6", "compileEntry", key, file) for file in
                         json.loads((payload / "manifest.json").read_text())["entryPoints"].values()}
                   for key, _, payload in installed}
        put_json(profile / "compiled-entries.json", entries)
        require(all(status == "ready" for files in entries.values() for status in files.values()), str(entries))
        self.native(profile, plugins, call)

    def native(self, profile, plugins, call):
        from editor import fixture_input, until
        from integration import put_json

        mounts = {}
        for slug in self.slugs:
            key = plugins[slug][0]
            desktop = slug == "desktop-app-shortcut"
            target, method = ("cohort6Desktop", "shortcut") if desktop else ("cohort6", "bar")
            mounts[slug] = {}
            for category, widget in (("core", "AppShortcut" if desktop else BAR[slug]), ("plugin", "plugin:" + key)):
                mounts[slug][category] = until(
                    lambda: settled_mount(read(call, target, method, widget, ""), category == "plugin" and not desktop),
                    f"{widget} did not mount with settled settings")
            put_json(profile / "mounted-widgets.json", mounts)
        print(f"PASS {self.mode}: all {len(self.slugs)} built-in and plugin pairs mounted", flush=True)
        if self.mode == "cold":
            return

        self.custom_button_live_edit(profile, plugins["custom-button"][0], call)

        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        env = dict(os.environ, NIRI_SOCKET=str(socket), WAYLAND_DISPLAY=socket.name.split(".")[1],
                   XDG_RUNTIME_DIR=str(socket.parent))

        def windows():
            return {w["id"]: w for w in json.loads(subprocess.check_output(["niri", "msg", "-j", "windows"], env=env))
                    if "cmake" in (w.get("app_id") or "").lower()}

        fixture_input("move", 960, 700)
        subprocess.run(["grim", "-o", "Virtual-1", str(profile / "native-comparison.png")],
                       env=env, check=True, timeout=10)
        for slug, (key, _, _) in plugins.items():
            preview = profile / f"preview-{slug}.png"
            target, widget = ("cohort6Desktop", "shortcut") if slug == "desktop-app-shortcut" else ("cohort6", "bar")
            call(target, widget, "plugin:" + key, str(preview))
            until(lambda: preview.is_file(), f"no guest-rendered preview for {slug}")

        receipts = {}
        for slug in self.slugs:
            key = plugins[slug][0]
            receipts[slug] = {}
            for category in ("core", "plugin"):
                desktop = slug == "desktop-app-shortcut"
                widget = "plugin:" + key if category == "plugin" else "AppShortcut" if desktop else BAR[slug]
                if desktop:
                    prior = windows()
                    shown = click_widget(call, "cohort6Desktop", "desktop", widget,
                                         lambda: next((w for id_, w in windows().items() if id_ not in prior), None),
                                         f"{category} app shortcut did not launch CMake")
                    subprocess.run(["niri", "msg", "action", "close-window", "--id", str(shown["id"])], env=env, check=True)
                    until(lambda: shown["id"] not in windows(), "CMake fixture window stayed open")
                elif slug == "custom-button":
                    shown = click_widget(call, "cohort6", "bar", widget,
                                         lambda: (profile / f"custom-{category}.log").exists(),
                                         f"{category} Custom Button command did not complete")
                else:
                    panel_key = key if category == "plugin" else ""
                    opened = lambda: read(call, "cohort6", "opened", slug, panel_key)
                    shown = click_widget(call, "cohort6", "bar", widget, opened,
                                         f"{category} {slug} did not open its destination")
                    close_with_escape(call, slug, panel_key, opened, fixture_input, until,
                                      f"{category} {slug} stayed open after Escape")
                receipts[slug][category] = shown
                put_json(profile / "native-clicks.json", receipts)
            print(f"PASS native main click for built-in and plugin {slug}", flush=True)

    def custom_button_live_edit(self, profile, key, call):
        from editor import fixture_input, until
        from integration import put_json, require

        def state():
            return read(call, "cohort6", "customButtonState", key)

        def edit(marker, **settings):
            fields = {"onClicked": command_receipt(profile, marker), "generalTooltipText": f"{marker} fixture tooltip",
                      **settings}
            require(call("cohort6", "editCustomButton", key, quote(json.dumps(fields), safe="")) == "true",
                    "Custom Button settings edit was not started")
            saved = until(lambda: call("cohort6", "customButtonSave"), "Custom Button save did not settle")
            require(saved == "saved", f"Custom Button settings edit was not persisted: {saved}")
            return fields

        receipt = profile / "control-center-custom-command.log"
        old_fields = edit("old")
        before = click_widget(call, "cohort6", "bar", BAR["control-center"],
                              lambda: (s := state()) and s["command"] == old_fields["onClicked"] and s,
                              "Control Center Custom Button did not mount with the inherited command")
        click_widget(call, "cohort6", "shortcut", key, receipt.is_file,
                     "initial Custom Button click did not execute its command")
        require(receipt.read_text().splitlines() == ["old"], "unexpected initial Custom Button command")

        fields = edit("new", icon="star", enableOnStateLogic=True,
                      stateChecksJson=json.dumps([{"command": "false", "icon": "minus"},
                                                 {"command": "true", "icon": "check"}]))
        after = until(lambda: (s := state()) and s["command"] == fields["onClicked"] and s,
                      "placed Custom Button API did not publish the saved command")
        require(after["samePlacement"], "edit replaced the mounted Custom Button or its settings object")
        commands = click_widget(call, "cohort6", "shortcut", key,
                                lambda: (lines := receipt.read_text().splitlines()) and len(lines) >= 2 and lines,
                                "post-edit Custom Button click did not execute a command")
        put_json(profile / "custom-button-live-edit.json", {"before": before, "after": after, "commands": commands})
        require(commands == ["old", "new"], f"mounted Custom Button executed stale command after edit: {commands}")
        require(after["tooltip"].startswith(fields["generalTooltipText"]), f"stale Custom Button tooltip: {after}")
        hot = until(lambda: (s := state()) and s["hot"] and s["icon"] == "check" and s,
                    "the edited state checks did not select the first successful check")
        require(read(call, "cohort6", "parseCustomButtonChecks", key, "null") == [],
                "state checks must be an array even when the configured JSON parses")
        edit("new", enableOnStateLogic=False)
        idle = until(lambda: (s := state()) and not s["hot"] and s["icon"] == "star" and s,
                     "disabling state checks did not restore the edited default icon")
        put_json(profile / "custom-button-live-edit.json", {"before": before, "after": after, "commands": commands,
                                                           "hot": hot, "idle": idle})
        close_with_escape(call, "control-center", "", lambda: read(call, "cohort6", "opened", "control-center", ""),
                          fixture_input, until, "Control Center stayed open")
        print("PASS native Custom Button uses the persisted command and tooltip without remounting", flush=True)

    def playground(self, profile, plugins, call, fullscreen_editor, capture):
        from cohort6_preview import settled_preview
        from editor import fixture_input, until
        from integration import put_json, require

        win = fullscreen_editor()

        def settled(key, roles, after=0):
            admission = read(call, "cohort6", "admission", key)
            return settled_preview(key, roles, admission, read(call, "m9Examples", "workspace"), after)

        for slug in (*[s for s in self.slugs if s != "settings"], "settings"):
            key, title, payload = plugins[slug]
            roles = set(json.loads((payload / "manifest.json").read_text())["entryPoints"]) - {"settings", "desktopWidgetSettings"}
            term = {"desktop-app-shortcut": "shortcut"}.get(slug, slug.split("-")[0])
            require(call("m9Editor", "openPicker") == "true", "real Playground picker did not open")
            until(lambda: call("m9Editor", "searchFocused") == "true", "picker search not focused")
            fixture_input("key", "ctrl-a")
            for char in term:
                fixture_input("key", char)
            until(lambda: call("m9Editor", "searchText") == term, f"search did not receive {term}")
            until(lambda: any(row[0] == title for row in read(call, "m9Editor", "rows") or []),
                  f"picker did not find {title}")
            require(call("m9Examples", "choose", title) == "true", f"picker did not add {title}")
            try:
                state = until(lambda: settled(key, roles), f"{title} previews did not settle")
            finally:
                put_json(profile / f"playground-{slug}-observed.json", {"admission": read(call, "cohort6", "admission", key),
                         "workspace": read(call, "m9Examples", "workspace")})
            put_json(profile / f"playground-{slug}-admission.json", state)
            capture(f"playground-{slug}", win)
            print(f"PASS Playground {title}: {state['admission']}", flush=True)

        if self.check_apply:
            self.apply(profile, key, payload, call, lambda after=0: settled(key, roles, after), win)

    def apply(self, profile, key, payload, call, settled, win):
        from editor import exact_draft_source, fixture_input, until
        from integration import put_json, require

        file = "BarWidget.qml"
        original = (payload / file).read_text()
        edited = "// z\n" + original
        before = settled()

        def exact(text):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, text)

        click_widget(call, "cohort6", "editor", f"{key}:top", lambda: exact(original),
                     "Settings island did not open exact installed source")
        focus_source(call, lambda: exact(original), lambda: refocus_playground(win), fixture_input, until,
                     "Settings source did not get focus")
        for code in ("ctrl-home", "slash", "slash", "spc", "z", "ret"):
            fixture_input("key", code)
        until(lambda: exact(edited), "Settings edit did not reach the source control")
        source_id, plugin_id = key.split(":", 1)
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"

        def saved():
            paths = list((profile / "config/plugins").glob(pattern))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        journal = until(saved, "Settings edit did not reach the draft journal")
        base = json.loads(journal.read_text())["base"]
        staged = until(lambda: settled(before["admission"]["generation"]), "edited Settings bars did not re-stage")
        until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"],
              "Settings Apply did not enable")
        click_widget(call, "cohort6", "editor", "playgroundApply", lambda: not journal.exists(),
                     "Apply did not clear the Settings draft")
        call("m9Editor", "applyFixtureHistory", key)
        history = until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Settings history did not settle")
        require(history["ok"] and len(history["value"]) >= 2 and history["value"][0]["current"] and
                history["value"][1]["commit"] == base, f"Apply did not persist on its exact base: {history}")
        directory = until(lambda: call("cohort6", "appliedDirectory", key), "applied directory did not publish")
        require((Path(directory) / file).read_text() == edited and (payload / file).read_text() == original,
                "Apply did not keep its revision separate from the installed source")
        put_json(profile / "settings-apply.json", {"base": base, "history": history, "staged": staged})
        print("PASS real Playground Settings edit and Apply with exact revision and unchanged installed source", flush=True)


def command_receipt(profile, marker):
    return f"echo {shlex.quote(marker)} >> {shlex.quote(str(profile / 'control-center-custom-command.log'))}"


PANEL_KEYBOARD_PROBE = r'''
    function panelKeyboardReady(slug: string, key: string): bool {
      // Visibility and SmartPanel.keyboardActive are not native activation.
      const names = {"session-menu": "sessionMenuPanel", "control-center": "controlCenterPanel"};
      const panel = PanelService.openedPanel;
      if (!names[slug] || !panel?.keyboardActive || !panel.Window.active) return false;
      return key ? panel.currentPluginId === key : panel === PanelService.getPanel(names[slug], Quickshell.screens[0], false);
    }
'''


PROBE = r'''
  QtObject {
    id: cohort6Fixture
    property var editedButton: null
    property var editedValues: null
    property string saveStatus: ""

    function point(item) {
      if (!item?.visible || item.width <= 0 || item.height <= 0) return null;
      const p = item.mapToGlobal(item.width / 2, item.height / 2);
      return [Math.round(p.x), Math.round(p.y)];
    }
    function targetAt(items, x, y) {
      const p = Qt.point(x, y);
      const hits = items.filter(([, item]) => {
        if (!item?.visible || item.width <= 0 || item.height <= 0 || !item.contains(item.mapFromGlobal(p))) return false;
        for (let ancestor = item.parent; ancestor; ancestor = ancestor.parent) {
          if (ancestor.clip && !ancestor.contains(ancestor.mapFromGlobal(p))) return false;
        }
        return true;
      }).map(([name]) => name);
      return hits.join(", ") || "<no control>";
    }
    function clickItems(role) {
      if (role === "shortcut") {
        const panel = PanelService.getPanel("controlCenterPanel", Quickshell.screens[0], false);
        if (!panel?.keyboardActive) return [];
        return examplesFixture.visibleItems(panel.panelFeedback.view,
          item => item.pluginApi?.pluginId && typeof item._buildTooltipText === "function")
          .map(item => [item.pluginApi.pluginId, customButtonControl(item)]);
      }
      if (role === "editor") {
        const win = editorFixture.window();
        const items = ["playgroundCodeViewport", "playgroundApply"].map(name => [name, editorFixture.find(win?.contentItem, name)]);
        for (const frames of win?.previewOwner.frames.values() ?? []) {
          for (const item of frames.values()) items.push([`${item.pluginKey}:${item.edge}`, item]);
        }
        return items;
      }
      return [];
    }
    function customButton(key) {
      const panel = PanelService.getPanel("controlCenterPanel", Quickshell.screens[0], false);
      if (!panel?.keyboardActive) return null;
      return examplesFixture.find(panel.panelFeedback.view, item => item.pluginApi?.pluginId === key
        && typeof item._buildTooltipText === "function");
    }
    function customButtonControl(item) {
      return item?.children.find(child => typeof child.clicked === "function" && child.tooltipText !== undefined);
    }
  }
  IpcHandler {
    target: "cohort6"
    function clickState(role: string, name: string, detail: string): string {
      if (role === "bar") return motionProbe.barState(name, detail);
      return motionProbe.state(cohort6Fixture.clickItems(role), name, null, role !== "editor");
    }
    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }
    function bar(id: string, path: string): string {
      const item = examplesFixture.configuredBarItem(id, id.startsWith("plugin:") ? "right" : "left");
      const point = cohort6Fixture.point(item);
      if (!point) return "null";
      if (path) item.grabToImage(result => result.saveToFile(path));
      return JSON.stringify({point, size: [item.width, item.height], settingsReady: item.pluginApi?.settingsReady === true});
    }
    function customButtonState(key: string): string {
      const item = cohort6Fixture.customButton(key);
      const button = cohort6Fixture.customButtonControl(item);
      const point = cohort6Fixture.point(button);
      if (!point) return "null";
      return JSON.stringify({point, command: item.pluginApi.pluginSettings.onClicked, tooltip: button.tooltipText,
        hot: button.hot, icon: button.icon,
        samePlacement: item === cohort6Fixture.editedButton && item.pluginApi.pluginSettings === cohort6Fixture.editedValues});
    }
    function editCustomButton(key: string, encodedFields: string): bool {
      const item = cohort6Fixture.customButton(key);
      const api = Service.getPluginAPI(key);
      if (!api?.settingsReady) return false;
      cohort6Fixture.editedButton = item;
      cohort6Fixture.editedValues = item?.pluginApi.pluginSettings ?? null;
      cohort6Fixture.saveStatus = "";
      const fields = JSON.parse(decodeURIComponent(encodedFields));
      for (const key in fields) api.pluginSettings[key] = fields[key];
      return api.saveSettings(result => cohort6Fixture.saveStatus = result.status);
    }
    function customButtonSave(): string { return cohort6Fixture.saveStatus; }
    function parseCustomButtonChecks(key: string, json: string): string {
      const item = cohort6Fixture.customButton(key);
      return JSON.stringify(item?._parseStateChecks(json) ?? null);
    }
''' + PANEL_KEYBOARD_PROBE + r'''
    function opened(slug: string, key: string): string {
      const screen = Quickshell.screens[0];
      if (slug === "settings")
        return JSON.stringify(!!(SettingsPanelService.isWindowOpen || PanelService.getPanel("settingsPanel", screen)?.isPanelOpen));
      if (slug === "launcher")
        return JSON.stringify(!!(PanelService.overlayLauncherOpen || PanelService.getPanel("launcherPanel", screen)?.keyboardActive));
      const names = {"session-menu": "sessionMenuPanel", "control-center": "controlCenterPanel"};
      const panel = key && examplesFixture.panelFor(key);
      const native = !key && PanelService.getPanel(names[slug], screen, false);
      return JSON.stringify(panel?.visible ? {texts: examplesFixture.values(panel, "text")} : !!native?.isPanelOpen);
    }
    function admission(key: string): string {
      const workspace = editorFixture.find(editorFixture.window()?.contentItem, "playgroundWorkspace");
      const staged = workspace?.tickets.get(key)?.staged;
      if (!staged) return "null";
      const roles = {};
      for (const role of Object.keys(staged.admissions)) {
        const a = staged.admissions[role];
        roles[role] = {admitted: a.admitted, reason: a.reason, file: a.file};
      }
      return JSON.stringify({generation: staged.generation, roles});
    }
    function appliedDirectory(key: string): string { return editorFixture.engine().appliedDirectory(key) || ""; }
  }
'''

DESKTOP = r'''
      function cohort6Shortcuts() {
        const items = [];
        for (let i = 0; i < widgetRepeater.count; ++i) {
          const loader = widgetRepeater.itemAt(i);
          if (loader?.item?.visible) items.push([loader.modelData.id, loader.item]);
        }
        return items;
      }
      IpcHandler {
        target: "cohort6Desktop"
        function clickState(role: string, name: string, detail: string): string {
          return motionProbe.state(window.cohort6Shortcuts(), name, null, true);
        }
        function shortcut(widget: string, path: string): string {
          const item = window.cohort6Shortcuts().find(([id]) => id === widget)?.[1];
          if (!item || item.width <= 0 || item.height <= 0) return "null";
          const p = item.mapToGlobal(item.width / 2, item.height / 2);
          if (path) item.grabToImage(result => result.saveToFile(path));
          return JSON.stringify({point: [Math.round(p.x), Math.round(p.y)], size: [item.width, item.height]});
        }
      }
'''
