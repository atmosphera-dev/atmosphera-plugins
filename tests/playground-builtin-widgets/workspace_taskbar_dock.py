"""Private cohort fixture. All UI mutations use the inherited input relay."""

import json
import os
import subprocess
from contextlib import ExitStack
from pathlib import Path

from dock_toplevels import fixture_probe, observe_toplevels
from fixture_ipc import bar_address, click_current, focus_source, preview_attempt_readiness, read, refocus_playground


PINS = ["qv4l2", "qvidcap"]
EDGES = {"top", "right", "bottom", "left"}
SLUGS = ("workspace", "taskbar", "dock")
TARGET = "cohortWidgets"


def setup_fixture(args):
    from editor import exact_draft_source as exact_source, fixture_input as send, until as wait
    from integration import put_json as write_json, require as check

    global exact_draft_source, fixture_input, until, put_json, require
    exact_draft_source, fixture_input, until, put_json, require = exact_source, send, wait, write_json, check
    return Widgets(args.mode, args.check_apply, SLUGS, args.check_dock_toplevels)


def click_widget(call, role, name, effect, what, **kwargs):
    return click_current(call, TARGET, role, name, fixture_input, until, require, effect, what, **kwargs)


def placements_ready(ids, rows):
    return all(row and row["point"] and (not name.startswith("plugin:") or row["pluginSettings"]["ready"] is True)
               for name, row in zip(ids, rows, strict=True))


def desktop_env():
    socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
    return dict(os.environ, NIRI_SOCKET=str(socket), XDG_RUNTIME_DIR=str(socket.parent),
                WAYLAND_DISPLAY=socket.name.split(".")[1], QT_QPA_PLATFORM="wayland")


def compositor(*args):
    return json.loads(subprocess.check_output(["niri", "msg", "-j", *args], env=desktop_env()))


def capture_output(path):
    subprocess.run(["grim", "-o", "Virtual-1", str(path)], env=desktop_env(), check=True, timeout=10)


class Widgets:
    def __init__(self, mode, check_apply, slugs, check_dock_toplevels):
        self.mode, self.check_apply, self.slugs = mode, check_apply, slugs
        self.check_dock_toplevels = check_dock_toplevels
        self.installed_keys = []

    def prepare(self, profile, shell, owner):
        version = shell / "VERSION"
        if version.read_text().strip() == "0.14.0":
            version.write_text("0.14.1\n")  # Match the inherited private fixture.
        settings = profile / "config/settings"
        prefix = owner.split(":", 1)[0]
        workspace = {"showApplications": True, "showApplicationsHover": False}
        right = [{"id": f"plugin:{prefix}:playground-example-workspace",
                  "instanceSettings": {**workspace, "labelMode": "name"}}]
        put_json(settings / "bar.json", {"position": "top", "widgets": {
            "left": [{"id": "Workspace", **workspace}, {"id": "Taskbar"}],
            "center": [{"id": f"plugin:{prefix}:playground-example-taskbar"}] if self.mode == "cold" else [],
            "right": right,
        }})
        put_json(settings / "dock.json", {"enabled": False, "position": "bottom", "dockType": "floating",
                 "displayMode": "always_visible" if self.check_dock_toplevels else "auto_hide",
                 "showDockIndicator": True, "pinnedApps": PINS})
        # For mounted Dock receipts expose read-only state from the actual windows.
        source = shell / "Modules/Dock/Dock.qml"
        text = source.read_text()
        marker = "      id: root\n"
        require(text.count(marker) == 1, "native Dock delegate marker changed")
        source.write_text(text.replace(marker, marker + '''      onHiddenChanged: console.info("COHORT_CORE_DOCK", hidden)
''', 1))
        if self.mode == "native":
            for path, marker, prop in (
                ("Widgets/NSectionEditor.qml", '        id: comboBox\n', '        objectName: "cohort-picker"\n'),
                ("Widgets/NSectionEditor.qml", '        icon: Icon.add\n', '        objectName: "cohort-add"\n'),
                ("Widgets/NSearchableComboBox.qml", '          id: searchInput\n', '          objectName: "cohort-search"\n'),
                ("Widgets/NSearchableComboBox.qml", '                id: delegateRoot\n', '                objectName: "cohort-choice"\n'),
                ("Widgets/NSectionEditor.qml", '                    tooltipText: I18n.tr("actions.widget-settings")\n',
                 '                    objectName: "cohort-gear:" + modelData.id\n'),
                ("Modules/Bar/Bar.qml", "    var validWidgets = filterValidWidgets(newWidgets);\n",
                 '    console.info("COHORT_BAR_MODEL", JSON.stringify(newWidgets.map(row => row.id)), JSON.stringify(validWidgets.map(row => row.id)));\n'),
                ("Modules/Bar/Extras/BarWidgetLoader.qml", "      root._regIndex = sectionIndex;\n",
                 '      console.info("COHORT_BAR_PLACEMENT", widgetId, section, sectionIndex, item.width, item.height);\n'),
                ("Widgets/NSpinBox.qml", "          id: valueInput\n",
                 '          objectName: "cohort-spin-input"\n'),
                ("Modules/Panels/Settings/Tabs/Bar/BarTab.qml", "  id: root\n",
                 '  readonly property var cohortBarPopup: pluginSettingsDialog\n'),
                ("Widgets/NPluginSettingsPopup.qml", '          text: I18n.tr("common.apply")\n',
                 '          objectName: "cohort-apply"\n'),
                ("Widgets/NPopupContextMenu.qml", '              id: mouseArea\n',
                 '              objectName: "cohort-menu:" + (modelData.label || modelData.text || "")\n'),
            ):
                qml = shell / path
                text = qml.read_text()
                require(text.count(marker) == 1, f"native settings observer marker changed in {path}")
                qml.write_text(text.replace(marker, marker + prop, 1))

    def fixture(self):
        imports, probe = fixture_probe()
        return ("import qs.Commons as CohortCommons\n" + imports,
                Path(__file__).with_name("workspace-taskbar-dock-probe.inc").read_text() + "\n" + probe)

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        plugins = {key.rsplit("-", 1)[1]: (key, title, payload) for key, title, payload in installed}
        require(set(plugins) == set(self.slugs), f"unexpected candidate install: {plugins}")
        self.installed_keys = [key for key, _, _ in installed]
        if self.mode == "playground":
            self.playground(profile, plugins, call, fullscreen_editor, capture)
            return
        entries = {key: {file: call("cohortWidgets", "compileEntry", key, file)
                         for file in json.loads((payload / "manifest.json").read_text())["entryPoints"].values()}
                   for key, _, payload in installed}
        put_json(profile / "compiled-entries.json", entries)
        require(all(status == "ready" for files in entries.values() for status in files.values()), str(entries))
        ids = ["Workspace", "Taskbar", *["plugin:" + plugins[slug][0] for slug in ("workspace", "taskbar")]]
        sections = dict(zip(ids, ("left", "left", "right", "center" if self.mode == "cold" else "right"), strict=True))

        def rows_for(name):
            return read(call, TARGET, "bar", name, sections[name])

        def mounted():
            rows = [rows_for(name) for name in ids]
            return dict(zip(ids, rows)) if placements_ready(ids, rows) else None

        if self.mode == "cold":
            put_json(profile / "mounted-bars.json", until(mounted, "cold installed bars did not mount"))
            if self.check_dock_toplevels:
                put_json(profile / "dock-cold-layers.json", until(lambda: self.layers("atmosphera-plugin-dock-"),
                        "always-visible plugin Dock layer did not map"))
                observe_toplevels(profile, plugins["dock"][0], call, compositor, until, put_json, require, desktop_env())
            else:
                put_json(profile / "dock-cold-layers.json", until(lambda: self.layers("atmosphera-plugin-dock-peek-"),
                        "cold Dock peek layer not mapped"))
                print("PASS cold entry compilation, four real bar placements and plugin Dock peek layer")
            return

        def stop(app):
            if app.poll() is None:
                app.terminate()
            app.wait(timeout=5)

        with ExitStack() as stack:
            apps = {}
            for command in (["cmake-gui"], ["mpv", "--no-config", "--idle=yes", "--force-window=immediate"]):
                name = command[0]
                require(Path(f"/usr/share/applications/{name}.desktop").is_file(), f"missing desktop entry for {name}")
                log = stack.enter_context((profile / f"{name}-app.log").open("w"))
                app = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                       env=desktop_env())
                stack.callback(stop, app)
                apps[name] = app.pid
            self.native(profile, call, ids, mounted, rows_for, apps, plugins["dock"][0])

    def native(self, profile, call, ids, mounted, rows_for, apps, dock_key):
        def witnesses():
            rows = [w for w in compositor("windows") if w["pid"] in apps.values()]
            return rows if {w["pid"] for w in rows} == set(apps.values()) and all(w["app_id"] for w in rows) else None

        witness = until(witnesses, "two native Wayland fixture apps did not open")
        put_json(profile / "native-witness-window.json", witness)
        app_ids = {w["app_id"].lower() for w in witness}
        require(len(app_ids) == 2 and not app_ids.intersection(PINS), f"unexpected fixture app IDs: {app_ids}")
        app = next(w["app_id"] for w in witness if w["pid"] == apps["cmake-gui"])

        def point(name, app_id):
            return next((row[1] for row in (rows_for(name) or {}).get("apps", [])
                         if row[0].lower() == app_id.lower()), None)

        def observe():
            put_json(profile / "native-observations.json", {
                "bars": {name: rows_for(name) for name in ids}, "layers": compositor("layers"),
            })

        failures = []
        try:
            self.place_taskbar(profile, call, ids[-1], ids[2])
            until(mounted, "persisted Taskbar did not mount in the live bar")
            print("PASS Taskbar mounted from the real Settings placement")
        except AssertionError as failure:
            failures.append(str(failure))
            capture_output(profile / "native-placement-failure.png")
        try:
            until(lambda: all(point(name, app_id) for name in ids[:2] for app_id in app_ids),
                  "two real apps not present in both built-in bar widgets")
            print(f"PASS both built-ins mounted real windows: {sorted(app_ids)}")
            for name in ids[2:]:
                try:
                    row = until(lambda: all(point(name, app_id) for app_id in app_ids) and rows_for(name),
                                f"two real windows not present in {name}")
                    capture = profile / "native-bars.png"
                    capture_output(capture)
                    crop(profile, capture, name.rsplit("-", 1)[1], row["box"])
                except AssertionError as failure:
                    failures.append(str(failure))
        finally:
            observe()
        self.bar_actions(profile, call, ids, mounted, app, rows_for, point, failures)

        try:
            plugin = self.reveal(profile, "atmosphera-plugin-dock-", "plugin")
            require(call("cohortWidgets", "useCoreDock", dock_key) == "true", "could not select native Dock leg")
            until(lambda: not self.layers("atmosphera-plugin-dock-peek-"), "plugin Dock remained after disable")
            core = self.reveal(profile, "atmosphera-dock-", "core")
            require(plugin["shown"]["layer"] == core["shown"]["layer"], f"Dock layers differ: {plugin} / {core}")
            print("PASS matched native and plugin bottom Dock reveal/hide; auto-hide did not reserve space")
        except AssertionError as failure:
            failures.append(str(failure))
            capture_output(profile / "native-dock-failure.png")
        try:
            self.settings(profile, call, ids[2])
        except AssertionError as failure:
            failures.append(str(failure))
            capture_output(profile / "native-settings-failure.png")
        require(not failures, "; ".join(failures))

    @staticmethod
    def open_bar_settings(call):
        call("settings", "openTab", "bar/1")
        current = until(lambda: (row := compositor("focused-window")) and row["title"] == "Atmosphera" and row,
                        "real Settings did not receive focus")
        if current["layout"]["window_size"] != [1920, 1080]:
            subprocess.run(["niri", "msg", "action", "fullscreen-window", "--id", str(current["id"])],
                           env=desktop_env(), check=True)
        until(lambda: (row := compositor("focused-window")) and row["id"] == current["id"]
              and row["layout"]["window_size"] == [1920, 1080]
              and call("cohortWidgets", "settingsFullscreen") == "true", "bar Settings did not reach fullscreen")

    def place_taskbar(self, profile, call, widget, workspace):
        self.open_bar_settings(call)

        def control(name):
            return read(call, "cohortWidgets", "placementControl", widget, name)

        def click(name, effect, message):
            until(lambda: control(name)["point"], f"{name} is not currently visible")
            return click_widget(call, f"placement:{widget}", name, effect, message)

        before = read(call, "cohortWidgets", "barIds")
        require(widget not in sum(before.values(), []), f"Taskbar already placed before picker: {before}")
        capture_output(profile / "native-placement-before.png")
        try:
            click("picker", lambda: control("search")["point"], "right bar widget picker did not open")
            search = until(lambda: (row := control("search")) and row["point"] and row, "right bar picker did not open")
            if not search["focus"]:
                click("search", lambda: control("search")["focus"], "right bar picker search did not take focus")
            until(lambda: (row := control("search")) and row["focus"], "right bar picker search did not take focus")
            for char in "taskbar":
                fixture_input("key", char)
            def persisted():
                disk = json.loads((profile / "config/settings/bar.json").read_text())["widgets"]
                live = read(call, "cohortWidgets", "barIds")
                expected = [*before["right"], widget]
                if [row["id"] for row in disk["right"]] == live["right"] == expected and workspace in expected:
                    return {"before": before, "live": live, "persisted": disk["right"]}

            click("row", lambda: control("add")["point"], "choosing Taskbar did not enable the add button")
            put_json(profile / "native-taskbar-placement.json", click("add", persisted, "Taskbar placement was not persisted"))
            capture_output(profile / "native-placement-after.png")
        except AssertionError:
            capture_output(profile / "native-placement-active-failure.png")
            raise
        finally:
            put_json(profile / "native-placement-controls.json", {name: control(name) for name in ("picker", "search", "row", "add")})
            call("settings", "toggleTab", "bar/1")
            until(lambda: call("m9Examples", "settingsVisible") == "false", "bar Settings did not close")
        print("PASS real Settings > Bar > Widgets added Taskbar; exact placement persisted")

    def settings(self, profile, call, workspace):
        target = "cohortWidgets"

        def control(name):
            return read(call, target, "settingsControl", name)

        self.open_bar_settings(call)
        gear = "cohort-gear:" + workspace
        until(lambda: control(gear)["point"], "placed Workspace gear did not appear")
        try:
            spin = click_widget(call, "settings", gear,
                                lambda: (row := control("cohort-spin-input"))["point"] and row,
                                "Workspace character count editor did not appear")
        finally:
            put_json(profile / "native-workspace-settings-controls.json", {name: control(name)
                     for name in (gear, "cohort-spin-input", "cohort-apply")})
        require(spin["text"] == "2", f"unexpected initial character count: {spin}")
        click_widget(call, "settings", "cohort-spin-input", lambda: control("cohort-spin-input")["focus"],
                     "Workspace character count editor did not take focus")
        fixture_input("key", "ctrl-a")
        fixture_input("key", "4")
        buffered = until(lambda: (row := control("cohort-spin-input")) and row["text"] == "4" and row["focus"] and row,
                         "real spin input did not retain the buffered digit")
        config = profile / "config/settings/bar.json"

        def persisted():
            return next(row for row in json.loads(config.read_text())["widgets"]["right"] if row["id"] == workspace)["instanceSettings"]

        before = persisted()
        require("characterCount" not in before, "the buffered edit persisted before Apply")
        until(lambda: control("cohort-apply")["point"], "Workspace Settings Apply not enabled")
        after = click_widget(call, "settings", "cohort-apply",
                             lambda: (state := persisted()).get("characterCount") == 4 and state,
                             "Workspace Settings Apply did not persist the exact instance override")
        mounted = until(lambda: (row := read(call, target, "bar", workspace, "right")) and row.get("characterCount") == 4 and row,
                        "mounted Workspace did not read back the applied character count")
        put_json(profile / "native-workspace-settings-apply.json", {
            "before": before, "buffered": buffered, "persisted": after, "mounted": mounted["characterCount"],
        })
        print("PASS real placed Workspace Settings buffered edit and Apply; exact persisted and mounted readback")

    def bar_actions(self, profile, call, ids, mounted, app, rows_for, point, failures):
        rows = mounted()
        put_json(profile / "mounted-bars.json", rows)
        if rows:
            for core, plugin in zip(ids[:2], ids[2:]):
                if {a[0] for a in rows[core]["apps"]} != {a[0] for a in rows[plugin]["apps"]}:
                    failures.append(f"native/plugin app identities differ: {rows[core]} / {rows[plugin]}")
        capture_output(profile / "native-bars.png")
        dockfile = profile / "config/settings/dock.json"
        receipt = []

        def pins(expected):
            actual = json.loads(dockfile.read_text())["pinnedApps"]
            memory = read(call, "cohortWidgets", "pins")
            norm = lambda rows: [entry.lower().removesuffix(".desktop") for entry in rows]
            return actual if norm(actual) == norm(memory) == norm(expected) else None

        for name in ids:
            if not point(name, app):
                failures.append(f"{name} pin/unpin not run: no actual app delegate")
                continue
            try:
                label = "Pin"
                require(pins(PINS), f"{name} cannot start: shared pins not at baseline")
                for label, expected in (("Pin", PINS + [app]), ("Unpin", PINS)):
                    address = bar_address(call, name, "right" if name.startswith("plugin:") else "left")
                    click_widget(call, f"app:{address}", app,
                                 lambda: read(call, TARGET, "menu", label)["point"],
                                 f"{name} did not show {label}", button="right-button", detail=name)
                    receipt.append({"widget": name, "action": label,
                                    "persisted": click_widget(call, "menu", label, lambda: pins(expected),
                                                              f"{name} did not persist {label}")})
                    put_json(profile / "native-pins.json", receipt)
            except AssertionError as failure:
                failures.append(str(failure))
                put_json(profile / f"native-pin-failure-{name.rsplit(':', 1)[-1]}.json", {
                    "bar": rows_for(name), "menu": read(call, "cohortWidgets", "menu", label), "layers": compositor("layers"),
                })
                capture_output(profile / f"native-pin-failure-{name.rsplit(':', 1)[-1]}.png")
                fixture_input("key", "esc")
        name = ids[-1]
        try:
            role = f"app:{bar_address(call, name, 'right')}"
            require(pins(PINS), "Taskbar reorder lacks its pin baseline")
            start = read(call, TARGET, "clickPoint", role, PINS[0])
            require(start, "Taskbar reorder lacks its source delegate")
            fixture_input("move", *start)
            actual = call(TARGET, "clickTarget", role, PINS[0], *map(str, start))
            require(actual == PINS[0], f"expected drag source {PINS[0]}, found {actual}")
            fixture_input("button", "down")
            try:
                end = read(call, TARGET, "clickPoint", role, PINS[1])
                require(end, "Taskbar reorder lacks its destination delegate")
                fixture_input("move", (start[0] + end[0]) // 2, start[1])
                fixture_input("move", *end)
                drag = until(lambda: (row := rows_for(name)) and min(row["drag"]) >= 0 and row["drag"][0] != row["drag"][1] and row,
                             "real Taskbar drag did not enter a different delegate")
                put_json(profile / "native-drag.json", drag)
            finally:
                fixture_input("button", "up")
            put_json(profile / "native-reorder.json", until(lambda: pins(PINS[::-1]), "Taskbar reorder did not persist"))
            print("PASS plugin Taskbar drag order persisted")
        except AssertionError as failure:
            failures.append(str(failure))
        if len(receipt) == len(ids) * 2:
            print("PASS native and plugin Workspace/Taskbar pin/unpin persisted")

    @staticmethod
    def layers(namespace):
        return [layer for layer in compositor("layers") if layer["namespace"] == namespace + "Virtual-1"]

    def reveal(self, profile, namespace, label):
        fixture_input("move", 960, 500)
        peek, = until(lambda: self.layers(namespace + "peek-"), f"{label} peek absent")
        until(lambda: not self.layers(namespace), f"{label} never hid before reveal")
        windows = compositor("windows")
        before = profile / f"native-dock-{label}-hidden.png"
        capture_output(before)
        fixture_input("move", 960, 1079)
        shown, = until(lambda: self.layers(namespace), f"{label} did not reveal at the bottom edge")
        after = profile / f"native-dock-{label}.png"
        box = until(lambda: self.dock_capture(after, before), f"{label} layer did not render a visible dock at the edge")
        require(compositor("windows") == windows, f"{label} overlay changed toplevel allocation")
        if label == "plugin":
            crop(profile, after, "dock", box)
        fixture_input("move", 960, 500)
        until(lambda: not self.layers(namespace), f"{label} did not hide after pointer left")
        state = {"peek": peek, "shown": shown, "hidden": True, "windows": windows, "pixels": box}
        put_json(profile / f"native-dock-{label}.json", state)
        return state

    @staticmethod
    def dock_capture(after, before):
        from PIL import Image, ImageChops

        capture_output(after)
        region = (720, 965, 1200, 1080)
        with Image.open(before) as a, Image.open(after) as b:
            box = ImageChops.difference(a.convert("RGB").crop(region), b.convert("RGB").crop(region)).getbbox()
        if box and box[2] - box[0] >= 70 and box[3] - box[1] >= 32:
            return [region[0] + box[0], region[1] + box[1], box[2] - box[0], box[3] - box[1]]

    def playground(self, profile, plugins, call, fullscreen_editor, capture):
        win = fullscreen_editor()
        until(lambda: (win_state := compositor("focused-window")) and win_state["id"] == win and
              win_state["layout"]["window_size"] == [1920, 1080], "Playground compositor fullscreen did not settle")

        def search(term):
            require(call("m9Editor", "openPicker") == "true", "+ picker did not open")
            until(lambda: call("m9Editor", "searchFocused") == "true", "picker search not focused")
            fixture_input("key", "ctrl-a")
            for char in term:
                fixture_input("key", char)
            until(lambda: call("m9Editor", "searchText") == term, f"search did not receive {term}")

        def settled(key, after=0):
            workspace = read(call, "m9Examples", "workspace") or {}
            rows = [row for row in workspace.get("islands", []) if row["key"] == key and row["role"] == "barWidget"]
            admission = read(call, "cohortWidgets", "admission", key)
            if not admission or admission["generation"] <= after or {row["edge"] for row in rows} != EDGES:
                return None
            status = "loaded" if admission["admitted"] else "static-refusal"
            if not all(preview_attempt_readiness(row["attempt"], admission["generation"], status) for row in rows):
                return None
            return {"admission": admission, "islands": rows}

        for name in ("workspace", "taskbar"):
            key, title, _ = plugins[name]
            search(name)
            until(lambda: any(row[0] == title for row in read(call, "m9Editor", "rows") or []), f"picker did not find {title}")
            require(call("m9Examples", "choose", title) == "true", f"picker could not choose {title}")
            try:
                state = until(lambda: settled(key), f"{title} did not settle all four bar previews")
            finally:
                put_json(profile / f"playground-{name}-observations.json", {
                    "workspace": read(call, "m9Examples", "workspace"),
                    "admission": read(call, "cohortWidgets", "admission", key),
                })
            put_json(profile / f"playground-{name}-admission.json", state)
            capture(f"playground-{name}", win)
            print(f"PASS Playground {title} picker and four bar islands: {state['admission']}")

        search("dock")
        rows = read(call, "m9Editor", "rows")
        require(not any(row[0] == plugins["dock"][1] for row in rows or []), "Main-only Dock entered picker")
        put_json(profile / "playground-dock-picker.json", {"query": "dock", "rows": rows, "omitted": True})
        fixture_input("key", "esc")
        if self.check_apply:
            key, _, payload = plugins["workspace"]
            self.apply(profile, key, payload, call, lambda after=0: settled(key, after), win)

    def apply(self, profile, key, payload, call, settled, win):
        file = "BarWidget.qml"
        original = (payload / file).read_text()
        edited = "// z\n" + original
        before = settled()
        def exact(text):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, text)

        click_widget(call, "editor", f"{key}:top", lambda: exact(original),
                     "Workspace island did not open exact installed source")
        focus_source(call, lambda: exact(original), lambda: refocus_playground(win), fixture_input, until,
                     "Workspace source did not get focus")
        for code in ("ctrl-home", "slash", "slash", "spc", "z", "ret"):
            fixture_input("key", code)
        try:
            until(lambda: (state := exact(edited)) and state["opened"]["text"] == edited,
                  "Workspace edit did not reach the source control and backing document")
        finally:
            state = read(call, "m9Editor", "sourceTabState") or {}
            opened = state.get("opened") or {}
            put_json(profile / "playground-workspace-edit.json", {
                "key": opened.get("key"), "file": opened.get("file"), "token": opened.get("token"),
                "editorMatches": state.get("visibleSource") == edited, "documentMatches": opened.get("text") == edited,
            })
        source_id, plugin_id = key.split(":", 1)
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"

        def saved():
            paths = list((profile / "config/plugins").glob(pattern))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        journal = until(saved, "Workspace edit did not reach the draft journal")
        base = json.loads(journal.read_text())["base"]
        staged = until(lambda: settled(before["admission"]["generation"]), "edited Workspace bars did not re-stage")
        until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"],
              "Workspace Apply did not enable")
        click_widget(call, "editor", "playgroundApply", lambda: not journal.exists(),
                     "Apply did not clear the Workspace draft")
        call("m9Editor", "applyFixtureHistory", key)
        history = until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Workspace history did not settle")
        require(history["ok"] and len(history["value"]) >= 2 and history["value"][0]["current"] and
                history["value"][1]["commit"] == base, f"Apply did not persist on its exact base: {history}")
        directory = call("cohortWidgets", "appliedDirectory", key)
        require(directory and (Path(directory) / file).read_text() == edited, "applied payload not the edited revision")
        require((payload / file).read_text() == original, "Apply overwrote immutable installed bytes")
        put_json(profile / "playground-workspace-apply.json", {"base": base, "history": history, "staged": staged})
        print("PASS real Playground Workspace edit and Apply; exact applied revision, base and installed bytes checked")


def crop(profile, source, slug, box):
    from PIL import Image

    with Image.open(source) as image:
        x, y, w, h = map(round, box)
        image.crop((max(0, x - 4), max(0, y - 4), min(image.width, x + w + 4),
                    min(image.height, y + h + 4))).save(profile / f"preview-{slug}.png", optimize=True)
