"""Cohort 2 fixture for Weather, Changelog, Active Window and Spacer."""

import json
import os
import subprocess
from pathlib import Path

from editor import exact_draft_source, fixture_input, until
from fixture_ipc import click_and_wait
from examples import native_panel_instance
from integration import put_json, require
from verify import read


def prepare_bar_picker(shell):
    section = shell / "Widgets" / "NSectionEditor.qml"
    source = section.read_text()
    labels = (("        id: comboBox\n", '        objectName: "fixtureBarPicker"\n'),
              ("        icon: Icon.add\n", '        objectName: "fixtureBarAdd"\n'))
    for marker, label in labels:
        require(source.count(marker) == 1, f"bar picker fixture marker changed: {marker}")
        source = source.replace(marker, marker + label, 1)
    section.write_text(source)


def place_bar(profile, key, query, call, fullscreen_settings, capture, previous=()):
    # Catalog #61: Bar -> Widgets -> section picker -> search -> row -> plus.
    call("settings", "openTab", "bar/1")
    win = fullscreen_settings()
    capture("settings-bar-widgets", win, "Atmosphera")
    if call("cohortBar", "settingsFullscreen") == "false":
        require(fullscreen_settings() == win, "bar Settings changed windows while entering fullscreen")
        until(lambda: call("cohortBar", "settingsFullscreen") == "true", "bar Settings did not go fullscreen")
    widget = f"plugin:{key}"

    def control(name):
        return read(call, "cohortBar", "barControl", widget, query, name)

    click_and_wait(fixture_input, until, until(lambda: control("picker"), "right bar picker did not appear"),
                   lambda: control("search"), "bar picker search did not take focus")
    for char in query:
        fixture_input("key", char)
    add = click_and_wait(fixture_input, until,
                         until(lambda: control("row"), f"{query} search did not find the installed bar widget"),
                         lambda: control("add"), f"choosing {query} did not enable the plus button")

    def persisted():
        rows = json.loads((profile / "config/settings/bar.json").read_text())["widgets"]["right"]
        return rows if tuple(row["id"] for row in rows) == (*previous, widget) else None

    receipt = f"bar-placement-{query}" if previous else "bar-placement"
    put_json(profile / f"{receipt}.json", click_and_wait(fixture_input, until, add, persisted,
                                                       "right bar placement was not persisted"))
    capture("settings-bar-placement", win, "Atmosphera")
    call("settings", "toggleTab", "bar/1")
    until(lambda: call("m9Examples", "settingsVisible") == "false", "bar Settings did not close")
    print(f"PASS {key} added and persisted through Settings > Bar > Widgets", flush=True)


BAR_EDGES = {"top", "right", "bottom", "left"}


def settled_islands(workspace, expected, generations):
    rows = {(row["key"], row["role"], row["edge"]): row for row in (workspace or {}).get("islands", [])}
    if rows.keys() != expected.keys():
        return None
    for index, status in expected.items():
        attempt = rows[index]["attempt"]
        if attempt["status"] != status or attempt["generation"] != generations[index[0]]:
            return None
        if bool(attempt.get("serving")) != (status == "loaded"):
            return None
    return rows


def rendered_bar_previews(rows, title=None):
    if rows.keys() != BAR_EDGES:
        return False
    for edge, row in rows.items():
        vertical = edge in ("left", "right")
        if not row or not row["visible"] or row["opacity"] <= 0 or row["vertical"] != vertical or min(row["size"]) <= 0:
            return False
        if title is None:
            if row["size"][int(vertical)] != 20:
                return False
        else:
            content, value = (row["names"], row["icon"]) if vertical else (row["texts"], title)
            if row["title"] != title or not value or value not in content:
                return False
    return True


def setup_fixture(args):
    return WeatherChangelog(args.mode, args.check_apply)


class WeatherChangelog:
    TITLES = ("Weather", "Weather Forecast", "Changelog", "Active Window", "Spacer")
    COLD_BAR_SLUGS = ("weather", "active-window", "spacer")
    TARGET = "cohortWeatherChangelog"

    def __init__(self, mode, check_apply):
        self.mode = mode
        self.check_apply = check_apply

    def prepare(self, profile, shell, owner):
        (shell / "VERSION").write_text("0.14.1\n")
        source_id = owner.split(":", 1)[0]
        plugin = f"plugin:{source_id}:playground-example-weather"
        settings = profile / "config" / "settings"
        location_settings = {"name": "Recorded", "autoLocate": False, "weatherEnabled": True}
        if self.mode == "playground":
            # The stock screenshot oracle compares full foreground frames.
            # Keep the real forecast active without its looping shader there.
            location_settings["weatherShowEffects"] = False
        put_json(settings / "location.json", location_settings)
        put_json(settings / "controlCenter.json", {"cards": [{"id": "weather-card", "enabled": True}]})
        location = shell / "Services/Location/LocationService.qml"
        source = location.read_text()
        for name in ("geocodeLocation(locationName, callback, errorCallback)",
                     "fetchWeatherData(latitude, longitude, errorCallback)"):
            marker = f"  function {name} {{\n"
            require(source.count(marker) == 1, f"location fixture marker changed: {name}")
            source = source.replace(marker, marker + "    if (Settings.data.location.name === \"Recorded\") return;\n", 1)
        location.write_text(source)
        if self.mode == "native":
            prepare_bar_picker(shell)
        if self.mode != "playground":
            forecast = plugin + "-forecast"
            right = [f"plugin:{source_id}:playground-example-{slug}" for slug in self.COLD_BAR_SLUGS]
            put_json(settings / "bar.json", {"position": "top", "widgets": {
                "left": [{"id": widget} for widget in ("ActiveWindow", "Spacer", "Clock")], "center": [],
                "right": [{"id": widget} for widget in right] if self.mode == "cold" else [],
            }})
            put_json(settings / "desktopWidgets.json", {"enabled": True, "gridSnap": False, "monitorWidgets": [{
                "name": "Virtual-1", "widgets": [{"id": widget, "x": x, "y": 160}
                    for widget, x in (("Weather", 120), (forecast, 460))],
            }]})
            desktop = shell / "Modules/DesktopWidgets/DesktopWidgets.qml"
            source = desktop.read_text()
            marker = "      id: window\n"
            require(source.count(marker) == 1, "desktop host fixture marker changed")
            desktop.write_text(source.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
                               .replace(marker, marker + Path(__file__).with_name("weather-desktop-probe.inc").read_text(), 1))

    def fixture(self):
        probe = Path(__file__).with_name("weather-changelog-probe.inc").read_text()
        if self.mode == "native":
            probe += Path(__file__).with_name("bar-probe.inc").read_text()
        return ("import QtQuick.Window as CohortWindow\nimport qs.Commons as CohortCommons\nimport qs.Services as CohortServices\n"
                "import qs.Services.Location as CohortLocation\n", probe)

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        require(tuple(title for _, title, _ in installed) == self.TITLES, f"unexpected installed rows: {installed}")
        self.installed_keys = tuple(key for key, _, _ in installed)
        require(call(self.TARGET, "recordWeather") == "true", "recorded weather was not injected")
        compiled = {title: {role: call(self.TARGET, "compileEntry", key, file) for role, file in
                            json.loads((payload / "manifest.json").read_text())["entryPoints"].items()}
                    for key, title, payload in installed}
        put_json(profile / "compiled-entries.json", compiled)
        require(all(status == "ready" for entries in compiled.values() for status in entries.values()),
                f"entry compilation failed: {compiled}")
        print(f"PASS {', '.join(self.TITLES)} entries compiled", flush=True)
        if self.mode == "playground":
            self.playground(profile, installed, call, fullscreen_editor, capture)
        else:
            if self.mode == "native":
                previous = ()
                for index, query in ((0, "weather"), (3, "active"), (4, "spacer")):
                    key = self.installed_keys[index]
                    place_bar(profile, key, query, call, fullscreen_settings, capture, previous)
                    previous += (f"plugin:{key}",)
            # The focus witnesses resize the right bar while their windows
            # open and close. Exercise the sample before introducing them.
            self.sample_weather(profile, call, self.installed_keys[0])
            self.native_bar(profile, call)
            self.native(profile, call)

    def native_bar(self, profile, call):
        active, spacer = (f"plugin:{key}" for key in self.installed_keys[-2:])
        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        env = dict(os.environ, XDG_RUNTIME_DIR=str(socket.parent), NIRI_SOCKET=str(socket),
                   WAYLAND_DISPLAY=socket.name.split(".")[1])

        def niri(*args):
            return subprocess.check_output(["niri", "msg", *args], env=env, text=True, timeout=10)

        def bar_row(id):
            return read(call, self.TARGET, "barWidget", id)

        require(call(self.TARGET, "focusWindows", "true") == "true", "cannot create focus witness windows")
        try:
            states = []
            for title in ("Fixture Alpha", "Fixture Beta"):
                window = until(lambda: next((row for row in json.loads(niri("--json", "windows"))
                                            if row["title"] == title), None), f"niri did not show {title}")
                niri("action", "focus-window", "--id", str(window["id"]))

                previous = None

                def mounted():
                    nonlocal previous
                    rows = [bar_row(id) for id in ("ActiveWindow", active, "Spacer", spacer)]
                    settled = rows == previous
                    previous = rows
                    return rows if settled and all(rows) and all(title in row["texts"] for row in rows[:2]) else None

                rows = until(mounted, f"native and installed Active Window did not render {title}")
                require(rows[2]["box"][2:] == rows[3]["box"][2:] and rows[3]["box"][2] == 20,
                        f"mounted Spacer geometry differs: {rows[2:]}")
                require(rows[0]["box"][1] == rows[1]["box"][1] and rows[0]["box"][0] < rows[1]["box"][0],
                        f"bar widgets are not side by side on the same bar: {rows[:2]}")
                states.append({"window": window["id"], "title": title, "widgets": rows})
            put_json(profile / "native-bar-parity.json", states)
            subprocess.run(["grim", "-o", "Virtual-1", str(profile / "native-bar-parity.png")],
                           env=env, check=True, timeout=10)
            if self.mode == "native":
                for index, name in ((1, "active-window"), (3, "spacer")):
                    x, y, w, h = map(round, rows[index]["box"])
                    if name == "spacer":
                        # An isolated empty item would be a blank preview. Include
                        # its actual neighbor to show the gap in the mounted bar.
                        left = round(rows[1]["box"][0])
                        w += x - left
                        x = left
                    subprocess.run(["grim", "-g", f"{x},{y} {w}x{h}", str(profile / f"{name}-preview.png")],
                                   env=env, check=True, timeout=10)
        finally:
            require(call(self.TARGET, "focusWindows", "false") == "true", "focus witness windows did not close")
        print("PASS both bar pairs mounted; two real niri focus changes reached visible titles; Spacer 20 px", flush=True)

    def sample_weather(self, profile, call, key):
        def inspect():
            return read(call, self.TARGET, "sampleWeatherTarget", key)

        def text():
            return read(call, "m9Examples", "nativeText", key)

        receipt = {}
        for verb in ("open", "close"):
            attempts = receipt[verb] = []
            last_point = None

            def hover():
                nonlocal last_point
                target = inspect()
                if not target:
                    last_point = None
                    return None
                attempts.append(target)
                if target["point"] != last_point:
                    last_point = target["point"]
                    fixture_input("move", *last_point)
                    return None
                return target["hovered"]

            try:
                until(hover, f"pointer did not reach the live sample Weather {verb} target")
                if verb == "open":
                    sample = click_and_wait(fixture_input, until, None, text, "sample Weather panel did not open from the old bar")
                    receipt["texts"] = sample
                    require("Sample forecast" in sample and "18\u00b0" in sample, f"old forecast changed: {sample}")
                else:
                    click_and_wait(fixture_input, until, None, lambda: not text(), "second bar click did not close sample")
            finally:
                put_json(profile / "sample-weather-click.json", receipt)
        print("PASS unchanged sample Weather opened and toggled closed by real bar clicks", flush=True)

    def native(self, profile, call):
        forecast, changelog = self.installed_keys[1:3]
        state = until(lambda: (rows := read(call, "cohortWeatherDesktop", "weatherWidgets")) and
                      len(rows) == 2 and rows, "native and installed Weather desktop did not mount")
        put_json(profile / "desktop-weather.json", state)
        require([row["id"] for row in state] == ["Weather", f"plugin:{forecast}"], f"unexpected desktop widgets: {state}")
        require(state[0]["texts"] == state[1]["texts"] and any("23" in s for s in state[0]["texts"]),
                 f"Weather desktop text mismatch: {state}")
        require(state[0]["box"][1:] == state[1]["box"][1:] and state[0]["box"][0] < state[1]["box"][0],
                 f"Weather desktops are not side by side with equal geometry: {state}")
        for key, kind in ((forecast, "weather"), (changelog, "changelog")):
            if key == forecast:
                placement = state[1]["placement"]
                instance_id = call("m9Examples", "nativeDesktopInstance", key, placement["screenName"], str(placement["index"]))
                require(instance_id, f"no mounted desktop panel instance for {key} at {placement}")
            else:
                instance_id = native_panel_instance(call, key, "unplaced")
            require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", f"cannot open {kind}")
            row = until(lambda: read(call, self.TARGET, "presentation", key, kind), f"{kind} did not render")
            require(row["texts"], f"{kind} mounted without rendered text")
            put_json(profile / f"{kind}-panel.json", row)
            path = str(profile / f"{kind}-preview.png")
            require(call(self.TARGET, "captureNative", key, kind, path) == "true", f"cannot capture {kind}")
            until(lambda: call("m9Examples", "captureStatus") == "saved", f"{kind} grab did not save")
            def closed():
                return not read(call, self.TARGET, "presentation", key, kind)

            if kind == "changelog":
                point = until(lambda: read(call, self.TARGET, "dismissPoint", key), "Dismiss is not visible")
                click_and_wait(fixture_input, until, point, closed, f"{kind} did not close")
            else:
                require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", f"cannot close {kind}")
                until(closed, f"{kind} did not close")
        print("PASS desktop Weather text and live plugin panels", flush=True)

    def playground(self, profile, installed, call, fullscreen_editor, capture):
        win = fullscreen_editor()
        for title, query in zip(self.TITLES, ("weather", "weather", "changelog", "active", "spacer")):
            require(call("m9Editor", "openPicker") == "true", "real Playground picker did not open")
            until(lambda: call("m9Editor", "searchFocused") == "true", "picker field did not take focus")
            for char in query:
                fixture_input("key", char)
            wanted = {"Weather", "Weather Forecast"} if title == "Weather" else {title}
            until(lambda: wanted <= {row[0] for row in read(call, "m9Editor", "rows") or []},
                  f"picker did not find {sorted(wanted)}")
            require(call("m9Examples", "choose", title) == "true", f"picker could not add {title}")
        weather, forecast, changelog, active, spacer = self.installed_keys
        forecast_payload, changelog_payload = (installed[index][2] for index in (1, 2))

        expected = {(key, "barWidget", edge): "loaded" for key in (weather, active, spacer) for edge in BAR_EDGES}
        expected.update({(weather, "panel", ""): "loaded", (forecast, "desktopWidget", ""): "loaded",
                         (forecast, "panel", ""): "loaded", (changelog, "panel", ""): "static-refusal"})

        def settled(after=0):
            forecast_admission = read(call, self.TARGET, "admission", forecast)
            if not forecast_admission or forecast_admission["generation"] <= after:
                return None
            current = {**generations, forecast: forecast_admission["generation"]}
            require(forecast_admission["receipts"]["panel"]["admitted"], f"forecast was refused: {forecast_admission}")
            return settled_islands(read(call, "m9Examples", "workspace"), expected, current)

        def bar_receipt():
            socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
            focused = json.loads(subprocess.check_output(["niri", "msg", "--json", "focused-window"],
                                 env=dict(os.environ, NIRI_SOCKET=str(socket)), text=True, timeout=10))
            return {"focused": focused, "active": read(call, self.TARGET, "barPreviews", active),
                    "spacer": read(call, self.TARGET, "barPreviews", spacer)}

        def rendered():
            bar = bar_receipt()
            put_json(profile / "playground-bar-previews.json", bar)
            focused = bar["focused"]
            return (focused and focused["id"] == win and focused["title"] and
                    rendered_bar_previews(bar["active"], focused["title"]) and rendered_bar_previews(bar["spacer"]))

        def open_source(row, key, payload):
            original = (payload / row["file"]).read_text()
            x, y, w, h = row["box"]
            return click_and_wait(fixture_input, until, (round(x + w / 2), round(y + h / 2)),
                                  lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, row["file"], original),
                                  f"{key} island did not open exact installed source")

        try:
            admissions = {key: until(lambda: read(call, self.TARGET, "admission", key), f"{key} admission missing")
                          for key in self.installed_keys}
            generations = {key: row["generation"] for key, row in admissions.items()}
            put_json(profile / "cohort2-admissions.json", admissions)
            denial = admissions[changelog]["receipts"]["panel"]
            require(denial == {"admitted": False, "reason": "shell-write", "file": "Panel.qml"},
                    f"unexpected Changelog admission: {denial}")
            rows = until(settled, "preview roles did not reach their final statuses for the staged generations")
            until(rendered, "settled Active Window and Spacer islands did not render the expected content and geometry")
            require(all("18\u00b0" in row["texts"] for (key, _, _), row in rows.items() if key == weather),
                    "settled Weather islands did not display the sample temperature")
            require(all("23\u00b0C" in row["texts"] for (key, _, _), row in rows.items() if key == forecast),
                    "settled Weather Forecast islands did not display the recorded temperature")
            open_source(rows[changelog, "panel", ""], changelog, changelog_payload)
            require(read(call, self.TARGET, "documentToken", changelog)["editable"], "Changelog source is read-only")
            capture("playground-changelog-refusal", win)
            open_source(rows[forecast, "panel", ""], forecast, forecast_payload)
            capture("playground-weather-forecast", win)
            if self.check_apply:
                self.apply_forecast(profile, forecast, forecast_payload, call, win, settled, admissions[forecast]["generation"])
        finally:
            put_json(profile / "weather-changelog-workspace.json", read(call, "m9Examples", "workspace"))

    def apply_forecast(self, profile, key, payload, call, win, settled, generation):
        file = "Panel.qml"
        original = (payload / file).read_text()
        snapshot = {path: path.read_bytes() for path in payload.rglob("*") if path.is_file()}
        source_id, plugin_id = key.split(":", 1)
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"
        require(not list((profile / "config/plugins").glob(pattern)), "unexpected Weather Forecast draft before edit")
        marker = "* theme.uiScaleRatio"
        require(original.count(marker) == 1, "Weather Forecast width binding changed")
        offset = original.index(marker) + len(marker)
        require(original[offset:offset + 2] == ")\n", "width binding is not one character before line end")
        edited = original[:offset] + " + 32" + original[offset:]

        def token():
            return read(call, self.TARGET, "documentToken", key)

        def exact(text):
            state = exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, text)
            result = token()
            return state if state and result["control"] == result["tab"] == text and result["activeMatches"] \
                and result["requestMatches"] else None

        def saved_draft():
            paths = list((profile / "config/plugins").glob(pattern))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        def native_width():
            instance_id = native_panel_instance(call, key, "unplaced")
            require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", "cannot open native Weather Forecast")
            row = until(lambda: (row := read(call, self.TARGET, "presentation", key, "weather")) and row["texts"] and row,
                        "native Weather Forecast did not render")
            require(any("23" in text for text in row["texts"]), f"native Weather Forecast lost recorded data: {row}")
            require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "cannot close native Weather Forecast")
            until(lambda: not read(call, self.TARGET, "presentation", key, "weather"), "native Weather Forecast did not close")
            return row["preferredWidth"]

        def refocus():
            socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
            subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(win)], check=True,
                           env=dict(os.environ, NIRI_SOCKET=str(socket)), timeout=10)

        phases = {}
        apply_receipt = profile / "forecast-apply.json"

        def record_native(phase):
            row = phases[phase] = {"directory": token()["appliedDirectory"]}
            put_json(apply_receipt, phases)
            row["width"] = native_width()
            put_json(apply_receipt, phases)
            return row

        before = record_native("before")
        require(before["directory"] == str(payload), f"Weather Forecast did not start from installed bytes: {before}")
        refocus()
        try:
            x, y, width, height = until(lambda: exact(original), "Weather Forecast original token did not settle")["boxes"][-1]
            require(width > 16 and height > 16, "Weather Forecast source is too small for input")
            click_and_wait(fixture_input, until, (round(x + 8), round(y + 8)),
                           lambda: (state := exact(original)) and state["sourceFocused"], "Weather Forecast source did not take focus")
            fixture_input("key", "ctrl-home")
            for _ in range(original.count("\n", 0, offset)):
                fixture_input("key", "down")
            for keycode in ("end", "left"):
                fixture_input("key", keycode)
            until(lambda: token()["cursor"] == offset, "real keys missed the Weather Forecast width binding")
            for keycode in ("spc", "shift-equal", "spc", "3", "2"):
                fixture_input("key", keycode)
            until(lambda: exact(edited), "Weather Forecast edit did not reach the active document")
            journal = until(saved_draft, "Weather Forecast edit was not saved to its draft journal")
        finally:
            put_json(profile / "forecast-edit-token.json", token())
        draft = json.loads(journal.read_text())
        put_json(profile / "forecast-draft.json", draft)
        updated = until(lambda: settled(after=generation), "Weather Forecast edit did not settle a new preview generation")
        require("23\u00b0C" in updated[key, "panel", ""]["texts"], "edited Weather Forecast preview lost the recorded temperature")
        pending = record_native("pending")
        require(pending == before, f"draft modified the running native panel before Apply: {before} -> {pending}")
        refocus()
        control = until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"] and row,
                        "Weather Forecast Apply did not enable")
        def promoted():
            directory = token()["appliedDirectory"]
            phases["promotion"] = {"directory": directory, "journalExists": journal.exists()}
            put_json(apply_receipt, phases)
            return directory and directory != before["directory"] and not phases["promotion"]["journalExists"]

        click_and_wait(fixture_input, until, control["point"], promoted, "Weather Forecast Apply did not promote the draft")
        call("m9Editor", "applyFixtureHistory", key)
        history = until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Weather Forecast history did not settle")
        phases["history"] = history
        after = record_native("after")
        require(history["ok"] and len(history["value"]) >= 2 and history["value"][0]["current"]
                 and history["value"][1]["commit"] == draft["base"], f"Weather Forecast Apply used wrong base: {history}")
        require(after["directory"] == phases["promotion"]["directory"] and after["width"] == before["width"] + 32,
                f"incorrect Weather Forecast native readback after Apply: {before} -> {after}")
        require(snapshot == {path: path.read_bytes() for path in payload.rglob("*") if path.is_file()},
                "Weather Forecast Apply modified immutable installed bytes")
        print(f"PASS Weather Forecast real edit and Apply; native width {before['width']} -> {pending['width']}"
              f" -> {after['width']}; installed bytes intact", flush=True)
