"""Cohort 6 through the existing M9 acceptance fixture."""

import json
import os
import shlex
import subprocess
from pathlib import Path
from urllib.parse import quote

SLUGS = ("custom-button", "desktop-app-shortcut", "session-menu", "launcher", "settings", "control-center",
         "wallpaper-selector")
BAR = dict(zip((slug for slug in SLUGS if slug != "desktop-app-shortcut"),
               ("CustomButton", "SessionMenu", "Launcher", "Settings", "ControlCenter", "WallpaperSelector")))
PREFIX = "playground-example-"


def extend_example_list(source):
    marker = '    slugs = ("clock", "weather") if example == "both" else (example,)\n'
    if source.count(marker) != 2:
        raise ValueError("M9 example seed/catalog list has drifted")
    return source.replace(marker, f'    slugs = {SLUGS!r} if example == "cohort-6" else '
                          + marker.split(" = ", 1)[1])


def read(call, target, name, *args):
    return json.loads(call(target, name, *args) or "null")


def center(box):
    x, y, w, h = box
    return round(x + w / 2), round(y + h / 2)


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
                           .replace(marker, marker + DESKTOP, 1))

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
        from editor import click_fixture_point, fixture_input, until
        from integration import put_json

        mounts = {}
        for slug in self.slugs:
            key = plugins[slug][0]
            desktop = slug == "desktop-app-shortcut"
            target, method = ("cohort6Desktop", "shortcut") if desktop else ("cohort6", "bar")
            mounts[slug] = {}
            for category, widget in (("core", "AppShortcut" if desktop else BAR[slug]), ("plugin", "plugin:" + key)):
                mounts[slug][category] = until(lambda: read(call, target, method, widget, ""), f"{widget} did not mount")
            put_json(profile / "mounted-widgets.json", mounts)
        print(f"PASS {self.mode}: all seven built-in and plugin placements mounted", flush=True)
        if self.mode == "cold":
            return

        self.custom_button_live_edit(profile, plugins["custom-button"][0], mounts["control-center"]["core"], call)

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
        for slug, pair in mounts.items():
            key = plugins[slug][0]
            receipts[slug] = {}
            for category, geometry in pair.items():
                prior = windows() if slug == "desktop-app-shortcut" else {}
                click_fixture_point(geometry["point"])
                if slug == "desktop-app-shortcut":
                    shown = until(lambda: next((w for id_, w in windows().items() if id_ not in prior), None),
                                  f"{category} app shortcut did not launch CMake")
                    subprocess.run(["niri", "msg", "action", "close-window", "--id", str(shown["id"])], env=env, check=True)
                    until(lambda: shown["id"] not in windows(), "CMake fixture window stayed open")
                elif slug == "custom-button":
                    shown = until(lambda: (profile / f"custom-{category}.log").exists(),
                                  f"{category} Custom Button command did not complete")
                else:
                    opened = lambda: read(call, "cohort6", "opened", slug, key if category == "plugin" else "")
                    shown = until(opened, f"{category} {slug} did not open its destination")
                    fixture_input("key", "esc")
                    until(lambda: not opened(), f"{category} {slug} stayed open after Escape")
                receipts[slug][category] = shown
                put_json(profile / "native-clicks.json", receipts)
            print(f"PASS native main click for built-in and plugin {slug}", flush=True)

    def custom_button_live_edit(self, profile, key, bar, call):
        from editor import click_fixture_point, fixture_input, until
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
        click_fixture_point(bar["point"])
        before = until(lambda: (s := state()) and s["command"] == old_fields["onClicked"] and s,
                       "Control Center Custom Button did not mount with the inherited command")
        click_fixture_point(before["point"])
        until(receipt.is_file, "initial Custom Button click did not execute its command")
        require(receipt.read_text().splitlines() == ["old"], "unexpected initial Custom Button command")

        fields = edit("new", icon="star", enableOnStateLogic=True,
                      stateChecksJson=json.dumps([{"command": "false", "icon": "minus"},
                                                 {"command": "true", "icon": "check"}]))
        after = until(lambda: (s := state()) and s["command"] == fields["onClicked"] and s,
                      "placed Custom Button API did not publish the saved command")
        require(after["samePlacement"], "edit replaced the mounted Custom Button or its settings object")
        click_fixture_point(after["point"])
        commands = until(lambda: (lines := receipt.read_text().splitlines()) and len(lines) >= 2 and lines,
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
        fixture_input("key", "esc")
        until(lambda: not read(call, "cohort6", "opened", "control-center", ""), "Control Center stayed open")
        print("PASS native Custom Button uses the persisted command and tooltip without remounting", flush=True)

    def playground(self, profile, plugins, call, fullscreen_editor, capture):
        from editor import click_fixture_point, fixture_input, until
        from integration import put_json, require

        win = fullscreen_editor()

        def settled(key, roles, after=0):
            workspace = read(call, "m9Examples", "workspace") or {}
            rows = [row for row in workspace.get("islands", []) if row["key"] == key]
            admission = read(call, "cohort6", "admission", key)
            expected = {(role, edge) for role in roles for edge in
                        (("top", "right", "bottom", "left") if role == "barWidget" else ("",))}
            if not admission or admission["generation"] <= after or {(r["role"], r["edge"]) for r in rows} != expected:
                return None
            for row in rows:
                result = admission["roles"].get(row["role"])
                if not result or row["attempt"]["generation"] != admission["generation"]:
                    return None
                status = "loaded" if result["admitted"] else "static-refusal"
                if row["attempt"]["status"] != status:
                    return None
                if not result["admitted"] and not (result.get("reason") and result.get("file")):
                    return None
            return {"admission": admission, "islands": rows}

        for slug in (*[s for s in self.slugs if s != "settings"], "settings"):
            key, title, payload = plugins[slug]
            roles = set(json.loads((payload / "manifest.json").read_text())["entryPoints"]) - {"settings", "desktopWidgetSettings"}
            term = {"desktop-app-shortcut": "shortcut", "wallpaper-selector": "wallpaper"}.get(slug, slug.split("-")[0])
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
            if slug == "custom-button":
                require(all(r["reason"] == "process" for r in state["admission"]["roles"].values()), str(state))
            put_json(profile / f"playground-{slug}-admission.json", state)
            capture(f"playground-{slug}", win)
            print(f"PASS Playground {title}: {state['admission']}", flush=True)

        if self.check_apply:
            self.apply(profile, key, payload, call, lambda after=0: settled(key, roles, after))

    def apply(self, profile, key, payload, call, settled):
        from editor import click_fixture_point, exact_draft_source, fixture_input, until
        from integration import put_json, require

        file = "BarWidget.qml"
        original = (payload / file).read_text()
        edited = "// z\n" + original
        before = settled()
        top = next(row for row in before["islands"] if row["edge"] == "top")
        click_fixture_point(center(top["box"]))

        def exact(text):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, text)

        source = until(lambda: exact(original), "Settings island did not open exact installed source")
        x, y, _, _ = source["boxes"][-1]
        click_fixture_point((round(x + 8), round(y + 8)))
        until(lambda: (s := exact(original)) and s["sourceFocused"], "Settings source did not get focus")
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
        control = until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"] and row,
                        "Settings Apply did not enable")
        click_fixture_point(control["point"])
        until(lambda: not journal.exists(), "Apply did not clear the Settings draft")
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
    function customButton(key) {
      const panel = PanelService.getPanel("controlCenterPanel", Quickshell.screens[0], false);
      if (!panel?.keyboardActive) return null;
      return examplesFixture.find(panel.panelFeedback.view, item => item.pluginApi?.pluginId === key
        && typeof item._buildTooltipText === "function");
    }
  }
  IpcHandler {
    target: "cohort6"
    function compileEntry(key: string, file: string): string {
      const api = Service.getPluginAPI(key);
      if (!api?.pluginDir) return "no installed API";
      const {component} = PluginLoader.compileNativeEntry(key, file, api.pluginDir);
      const result = component.status === Component.Ready ? "ready" : component.errorString();
      component.destroy();
      return result;
    }
    function bar(id: string, path: string): string {
      const item = BarService.getWidgetWithMetadata(id, Quickshell.screens[0]?.name)?.instance;
      const point = cohort6Fixture.point(item);
      if (!point) return "null";
      if (path) item.grabToImage(result => result.saveToFile(path));
      return JSON.stringify({point, size: [item.width, item.height]});
    }
    function customButtonState(key: string): string {
      const item = cohort6Fixture.customButton(key);
      const button = item?.children.find(child => typeof child.clicked === "function" && child.tooltipText !== undefined);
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
    function opened(slug: string, key: string): string {
      const screen = Quickshell.screens[0];
      if (slug === "settings")
        return JSON.stringify(!!(SettingsPanelService.isWindowOpen || PanelService.getPanel("settingsPanel", screen)?.isPanelOpen));
      if (slug === "launcher")
        return JSON.stringify(!!(PanelService.overlayLauncherOpen || PanelService.getPanel("launcherPanel", screen)?.keyboardActive));
      const names = {"session-menu": "sessionMenuPanel", "control-center": "controlCenterPanel",
                     "wallpaper-selector": "wallpaperPanel"};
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
      IpcHandler {
        target: "cohort6Desktop"
        function shortcut(widget: string, path: string): string {
          for (let i = 0; i < widgetRepeater.count; ++i) {
            const loader = widgetRepeater.itemAt(i);
            const item = loader?.item;
            if (loader?.modelData.id !== widget || !item?.visible || item.width <= 0 || item.height <= 0) continue;
            const p = item.mapToGlobal(item.width / 2, item.height / 2);
            if (path) item.grabToImage(result => result.saveToFile(path));
            return JSON.stringify({point: [Math.round(p.x), Math.round(p.y)], size: [item.width, item.height]});
          }
          return "null";
        }
      }
'''
