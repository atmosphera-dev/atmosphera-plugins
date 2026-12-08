#!/usr/bin/env python3
"""Verify the catalog builtin copies using the M9 guest fixture and input relay."""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import date, datetime, timedelta
from pathlib import Path
from types import SimpleNamespace
from urllib.parse import quote

from m9_adapter import with_example_slugs, with_example_suite, with_exit_receipt
from settings_metadata import check_editor_metadata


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

    fixture_input("click", *until(lambda: control("picker"), "right bar picker did not appear"))
    until(lambda: control("search"), "bar picker search did not take focus")
    for char in query:
        fixture_input("key", char)
    fixture_input("click", *until(lambda: control("row"), f"{query} search did not find the installed bar widget"))
    fixture_input("click", *until(lambda: control("add"), f"choosing {query} did not enable the plus button"))

    def persisted():
        rows = json.loads((profile / "config/settings/bar.json").read_text())["widgets"]["right"]
        return rows if tuple(row["id"] for row in rows) == (*previous, widget) else None

    receipt = f"bar-placement-{query}" if previous else "bar-placement"
    put_json(profile / f"{receipt}.json", until(persisted, "right bar placement was not persisted"))
    capture("settings-bar-placement", win, "Atmosphera")
    call("settings", "toggleTab", "bar/1")
    until(lambda: call("m9Examples", "settingsVisible") == "false", "bar Settings did not close")
    print(f"PASS {key} added and persisted through Settings > Bar > Widgets", flush=True)


class Calendar:
    TITLE = "Clock and Calendar"

    def __init__(self, mode, check_apply=False):
        self.mode = mode
        self.check_apply = check_apply

    def prepare(self, profile, shell, owner):
        # VERSION belongs to the private fixture copy, not to the release tree.
        version = shell / "VERSION"
        if version.read_text().strip() == "0.14.0":
            version.write_text("0.14.1\n")
        if self.mode == "cold":
            # Exercise the installed bar in a keyboard-capable layer shell.
            # niri does not report layer-shell focus in focused-window.
            # Observe Qt activation on the window that actually hosts the bar.
            bar_window = shell / "Modules/MainScreen/BarContentWindow.qml"
            source = bar_window.read_text()
            marker = "  WlrLayershell.layer: WlrLayer.Top\n"
            require(source.count(marker) == 1, "BarContentWindow keyboard fixture marker changed")
            bar_window.write_text(source.replace(marker, marker + "  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive\n", 1))
        if self.mode == "native":
            prepare_bar_picker(shell)
            card = shell / "Modules/Cards/CalendarMonthCard.qml"
            source = card.read_text()
            marker = "          model: grid.daysModel\n\n          Item {\n"
            require(source.count(marker) == 1, "built-in day delegate fixture marker changed")
            card.write_text(source.replace(marker, marker + "            readonly property var fixtureDay: modelData\n", 1))
        if self.mode == "playground":
            return
        plugin = f"plugin:{owner.split(':', 1)[0]}:playground-example-clock"
        settings = profile / "config" / "settings"
        put_json(settings / "location.json", {"showCalendarEvents": True, "firstDayOfWeek": 1, "weatherEnabled": False})
        put_json(settings / "bar.json", {"position": "top", "widgets": {
            "left": [{"id": "Clock"}], "center": [], "right": [{"id": plugin}] if self.mode == "cold" else [],
        }})
        put_json(settings / "desktopWidgets.json", {"enabled": True, "gridSnap": False, "monitorWidgets": [{
            "name": "Virtual-1", "widgets": [
                {"id": widget, "x": x, "y": y, "clockStyle": style}
                for widget, x in (("Clock", 120), (plugin, 460))
                for style, y in (("digital", 160), ("analog", 460))
            ],
        }]})
        # Observe the actual shell-owned delegate items, not separate Loader instances.
        desktop = shell / "Modules" / "DesktopWidgets" / "DesktopWidgets.qml"
        source = desktop.read_text()
        marker = "      id: window\n"
        require(source.count(marker) == 1, "desktop host fixture marker changed")
        desktop.write_text(source.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
                           .replace(marker, marker + Path(__file__).with_name("desktop-probe.inc").read_text(), 1))

    def fixture(self):
        imports = "import qs.Commons as CalendarCommons\nimport qs.Services.Location as CalendarLocation\n"
        return imports, Path(__file__).with_name("calendar-probe.inc").read_text()

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        (key, title, payload), = installed
        require(title == self.TITLE, f"unexpected installed plugin: {title}")
        self.installed_key = key
        if self.mode == "playground":
            self.playground(profile, key, payload, call, fullscreen_editor, capture)
        else:
            if self.mode == "native":
                place_bar(profile, key, "calendar", call, fullscreen_settings, capture)
            self.installed(profile, key, payload, call)

    def installed(self, profile, key, payload, call):
        entries = json.loads((payload / "manifest.json").read_text())["entryPoints"]
        results = {role: call("builtinCalendar", "compileEntry", key, file) for role, file in entries.items()}
        put_json(profile / "compiled-entries.json", results)
        require(all(result == "ready" for result in results.values()), f"entry compilation failed: {results}")
        self.mounted_clocks(profile, key, call)
        self.capture_desktop(profile, call)
        target = "builtinCalendar"
        if self.mode == "native":
            self.navigated_month, self.appointments = recorded_appointments(date.today())
            dataset = []
            for index, (day, summary) in enumerate(self.appointments.items()):
                start = int(datetime(*day, 12).timestamp())
                dataset.append(dict(uid=f"fixture-{index}", calendar="recorded-test", summary=summary, start=start, end=start + 3600))
            put_json(profile / "calendar-provider-dataset.json", dataset)
            require(call(target, "recordedProvider", quote(json.dumps(dataset), safe="")) == "true", "recorded provider did not start")
            until(lambda: read(call, target, "providerQueries"), "base provider query did not run")
            require("fixture-0" not in read(call, target, "providerQueries")[0]["returned"],
                    "recorded navigation event is inside the starting provider window")
        if self.mode == "cold":
            self.keyboard(profile, key, call)
        range_count = call("builtinCalendar", "rangeCount")
        require(call("m9Examples", "nativePanel", key, "open") == "true", "installed Calendar did not open")
        state = until(lambda: (data := read(call, target, "panel", key)) and data["texts"]
                      and calendar_ready(data, data["month"]) and data, "installed Calendar did not mount its month grid or settle its request")
        put_json(profile / "calendar-installed.json", state)
        if self.mode == "native":
            plugin = self.navigate(profile, key, call, state)
        require(call("m9Examples", "nativePanel", key, "close") == "true", "Calendar close failed")
        until(lambda: read(call, "builtinCalendar", "panel", key) is None, "closed Calendar remains mounted")
        until(lambda: call("builtinCalendar", "rangeCount") == range_count, "closed Calendar kept its event range")
        until(lambda: call(target, "pendingMonths") == "0", "closed Calendar left pending month requests")
        if self.mode == "native":
            require(call("builtinCalendar", "corePanel", "true") == "true", "built-in Calendar did not open")
            core = until(lambda: (row := read(call, "builtinCalendar", "panel", "core")) and row.get("range") and row,
                         "built-in Calendar did not request its range")
            baseline = self.navigate(profile, "core", call, core)
            put_json(profile / "calendar-native-parity.json", {"core": baseline, "plugin": plugin})
            require(baseline["dots"] and baseline["dots"] == plugin["dots"], "actual appointment dot geometry differs from built-in")
            require(call("builtinCalendar", "corePanel", "false") == "true", "built-in Calendar did not close")
            until(lambda: call("builtinCalendar", "rangeCount") == range_count, "built-in Calendar kept its event range")
            put_json(profile / "calendar-provider-queries.json", read(call, target, "providerQueries"))

    def keyboard(self, profile, key, call):
        target = "builtinCalendar"
        state = until(lambda: read(call, target, "barKeyboard", key), "bar surface did not mount")
        fixture_input("move", *state["point"])
        require(call(target, "focusBarClock", key) == "true", "cannot focus mounted Clock for keyboard proof")
        try:
            before = until(lambda: (state := read(call, target, "barKeyboard", key)) and state["focus"]
                           and state["windowActive"] and state["windowSize"] == [1904, 31] and state,
                           "Clock or its mounted bar layer did not receive active focus at the expected size")
        except AssertionError:
            put_json(profile / "bar-keyboard.json", {"unfocused": read(call, target, "barKeyboard", key)})
            raise
        receipt = {"before": before, "opened": []}
        path = profile / "bar-keyboard.json"
        fixture_input("key", "spc")
        if not before["tab"] or not before["border"]:
            receipt["openAfterSpace"] = read(call, target, "panel", key) is not None
            put_json(path, receipt)
            raise AssertionError("bar keyboard regression: missing tab stop or focus outline")
        for activation in ("spc", "ret", "accessibility"):
            if activation == "ret":
                fixture_input("key", "ret")
            elif activation == "accessibility":
                require(call(target, "pressBarClock", key) == "true", "missing Clock AT press action")
            try:
                until(lambda: read(call, target, "panel", key), f"{activation} did not open Calendar from Clock")
                receipt["opened"].append(activation)
            finally:
                put_json(path, receipt)
            require(call("m9Examples", "nativePanel", key, "close") == "true", "Calendar did not close")
            until(lambda: read(call, target, "panel", key) is None, "closed Calendar remains mounted")
            require(call(target, "focusBarClock", key) == "true", "cannot refocus mounted Clock")
            until(lambda: read(call, target, "barKeyboard", key)["focus"], "Clock did not regain focus")
        print("PASS Clock tab stop, focus outline and Space/Return/Accessible press activation")

    def navigate(self, profile, key, call, initial):
        year, month = initial["month"]
        boundary = (year + (month != 0)) * 12
        path = profile / ("calendar-navigation-core.json" if key == "core" else "calendar-navigation.json")
        receipts = {"initial": initial, "steps": []}
        navigated = None
        current = year * 12 + month
        target = self.navigated_month[0] * 12 + self.navigated_month[1]
        for button, serial in (("today", current), *(("previous", n) for n in range(current - 1, target - 1, -1)),
                               ("today", current), *(("next", n) for n in range(current + 1, boundary + 1)),
                               ("previous", boundary - 1), ("today", current)):
            previous = read(call, "builtinCalendar", "panel", key)
            expected = list(divmod(serial, 12))
            step = {"control": button, "expected": expected, "before": previous}
            receipts["steps"].append(step)

            def button_state():
                return read(call, "builtinCalendar", "monthButton", key, button)

            def moved():
                data = read(call, "builtinCalendar", "panel", key)
                return data if calendar_reached(previous, data, expected) else None

            try:
                step["button"] = until(button_state, f"missing {button} control")
                fixture_input("move", *step["button"]["point"])
                step["hover"] = until(lambda: (state := button_state()) and state["hovering"] and state,
                                      f"pointer did not hover {button}")
                fixture_input("button", "down")
                fixture_input("button", "up")
                until(moved, f"{button} did not render month {expected} with the expected event range")
                if button == "previous" and expected == self.navigated_month:
                    navigated = until(lambda: self.appointment_state(call, key), "recorded month and spillover dots did not render")
                    asset = profile / ("calendar-core-navigated.png" if key == "core" else "calendar-plugin-navigated.png")
                    require(call("builtinCalendar", "captureNative", key, str(asset)) == "true", "could not capture navigated Calendar")
                    until(lambda: call("m9Examples", "captureStatus") == "saved", "navigated Calendar capture was not saved")
            finally:
                step["after"] = read(call, "builtinCalendar", "panel", key)
                put_json(path, receipts)
        print(f"PASS {key} Calendar real pointer navigation, year crossing, Today reset and same-month range stability")
        require(navigated, "the fixture never navigated to the recorded month")
        return navigated

    def appointment_state(self, call, key):
        state = read(call, "builtinCalendar", "panel", key)
        rows = {tuple(row["date"]): row for row in state["dots"]} if state else {}
        if all(date in rows and rows[date]["summaries"] == [summary] and len(rows[date]["dots"]) == 1
               for date, summary in self.appointments.items()):
            return state
        return None

    def mounted_clocks(self, profile, key, call):
        def desktop_ready():
            desktop = read(call, "builtinDesktop", "desktopClocks")
            return desktop if desktop and len(desktop) == 4 else None

        def bar_ready():
            bar = read(call, "builtinCalendar", "barClocks", key)
            return bar if bar and all(row and row["texts"] and row["width"] > 0 for row in bar) else None

        desktop = until(desktop_ready, "real desktop host did not mount both Clock placements")
        put_json(profile / "mounted-desktop-clocks.json", desktop)
        bar = until(bar_ready, "real bar did not mount both Clock placements")
        put_json(profile / "mounted-clocks.json", {"bar": bar, "desktop": desktop})
        require(bar[0] == bar[1], f"mounted bar Clock differs from the built-in: {bar}")
        for index, style in enumerate(("digital", "analog")):
            core, plugin = desktop[index], desktop[index + 2]
            require(core["id"] == "Clock" and plugin["id"] == f"plugin:{key}", f"unexpected desktop owners: {desktop}")
            for row in (core, plugin):
                require(row["style"] == style and row["width"] > 0 and row["height"] > 0,
                        f"desktop {style} did not lay out: {row}")
            require({**core, "id": plugin["id"]} == plugin, f"mounted desktop {style} differs: {core} / {plugin}")
        print("PASS mounted Clock parity: bar text/size and desktop digital/analog style, content and size")

    def capture_desktop(self, profile, call):
        boxes = read(call, "builtinDesktop", "desktopBoxes")
        require(len(boxes) == 4 and all(min(box[2:]) > 0 for box in boxes), f"desktop capture boxes: {boxes}")
        require(boxes[1][1:] == boxes[3][1:] and boxes[1][0] < boxes[3][0],
                f"analog clocks not side by side on the same row: {boxes}")
        put_json(profile / "desktop-boxes.json", boxes)
        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        display = socket.parent / socket.name.split(".")[1]
        subprocess.run(["grim", "-o", "Virtual-1", str(profile / "desktop-clocks.png")], check=True,
                       env=dict(os.environ, XDG_RUNTIME_DIR=str(socket.parent), WAYLAND_DISPLAY=str(display)), timeout=10)

    def playground(self, profile, key, payload, call, fullscreen_editor, capture):
        win = fullscreen_editor()
        require(call("m9Editor", "openPicker") == "true", "real Playground + picker did not open")
        until(lambda: call("m9Editor", "searchFocused") == "true", "picker field did not take focus")
        for char in "calendar":
            fixture_input("key", char)
        until(lambda: call("m9Editor", "searchText") == "calendar", "picker did not receive search input")
        until(lambda: [row[0] for row in read(call, "m9Editor", "rows") or []] == [self.TITLE],
              "calendar search did not find Clock and Calendar")
        require(call("m9Examples", "choose", self.TITLE) == "true", "picker could not add Clock and Calendar")

        def settled(after=0):
            state = read(call, "m9Examples", "workspace")
            rows = {(row["role"], row["edge"]): row for row in (state or {}).get("islands", []) if row["key"] == key}
            positive = {(role, "") for role in ("desktopWidget", "controlCenterWidget")}
            positive |= {("barWidget", edge) for edge in ("top", "right", "bottom", "left")}
            if set(rows) != positive | {("panel", "")}:
                return None
            attempt = rows["panel", ""]["attempt"]
            if attempt.get("generation", 0) <= after or not (attempt["status"] == "static-refusal"
                                                     or rows["panel", ""]["loaded"] and rows["panel", ""]["texts"]):
                return None
            return state if all(rows[role]["loaded"] and rows[role]["attempt"]["generation"] == attempt["generation"]
                                and (rows[role]["texts"] or rows[role]["icons"]) for role in positive) else None

        try:
            state = until(settled, "expected six loaded clock islands and a statically refused Calendar")
        finally:
            put_json(profile / "calendar-workspace.json", read(call, "m9Examples", "workspace"))
        panel = next(row for row in state["islands"] if row["key"] == key and row["role"] == "panel")
        admission = read(call, "builtinCalendar", "admission", key)
        put_json(profile / "calendar-admission.json", admission)
        require(admission and admission["generation"] == panel["attempt"]["generation"] and (
            (admission["admitted"] and panel["loaded"] and panel["texts"]) or
            (panel["attempt"]["status"] == "static-refusal" and admission["reason"] == "process"
             and admission["file"] == "CalendarMonthCard.qml")), f"unexpected panel admission: {admission}")
        print(f"PASS Calendar workspace panel admission: {admission}")
        x, y, w, h = panel["box"]
        desktop_before = read(call, "builtinCalendar", "desktopPreview", key)
        click_fixture_point((round(x + w / 2), round(y + h / 2)))
        original = (payload / "Panel.qml").read_text()
        until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, "Panel.qml", original),
              "Calendar island did not open the exact installed source")
        desktop_after = read(call, "builtinCalendar", "desktopPreview", key)
        put_json(profile / "calendar-desktop-preview.json", {"before": desktop_before, "after": desktop_after})
        for geometry in (desktop_before, desktop_after):
            require(geometry, "serving desktop clock geometry is unavailable")
            x, y, w, h = geometry["rect"]
            host_w, host_h = geometry["host"]
            require(x >= 0 and y >= 0 and w > 0 and h > 0 and x + w <= host_w and y + h <= host_h,
                    f"desktop clock is clipped: {geometry}")
        capture("playground-calendar-plugin", win)
        if self.check_apply:
            self.apply_edit(profile, key, payload, original, call, settled, admission, win)

    def apply_edit(self, profile, key, payload, original, call, settled, admission, win):
        file = "Panel.qml"
        plugin_id, source_id = key.split(":")[1], key.split(":")[0]
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"
        require(not list((profile / "config/plugins").glob(pattern)), "unexpected draft before the edit")

        def history():
            call("m9Editor", "applyFixtureHistory", key)
            return until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Calendar history did not settle")

        def native_width(expected=None):
            require(call("m9Examples", "nativePanel", key, "open") == "true", "Calendar did not open natively")
            state = until(lambda: (row := read(call, "builtinCalendar", "panel", key)) and row["texts"] and row,
                          "native Calendar grid did not mount")
            if expected is not None:
                require(state["preferredWidth"] == expected, f"native Calendar did not read the selected width: {state}")
            require(call("m9Examples", "nativePanel", key, "close") == "true", "Calendar did not close natively")
            until(lambda: read(call, "builtinCalendar", "panel", key) is None, "native Calendar stayed mounted")
            return state

        native_before = native_width()
        marker = "* theme.uiScaleRatio"
        require(original.count(marker) == 1, "Calendar width binding changed")
        offset = original.index(marker) + len(marker)
        addition = " + 32"
        edited = original[:offset] + addition + original[offset:]
        def exact(source):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, source)

        def saved_draft():
            paths = list((profile / "config/plugins").glob(pattern))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        try:
            socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
            subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(win)], check=True,
                           env=dict(os.environ, NIRI_SOCKET=str(socket)))
            state = until(lambda: exact(original), "native probe did not return to the original source")
            x, y, width, height = state["boxes"][-1]
            require(width > 16 and height > 16, "Calendar source is too small for real input")
            click_fixture_point((round(x + 8), round(y + 8)))
            until(lambda: (state := exact(original)) and state["sourceFocused"],
                  "real source click did not focus the editor")
            fixture_input("key", "ctrl-home")
            for _ in range(original.count("\n", 0, offset)):
                fixture_input("key", "down")
            fixture_input("key", "end")
            require(original[offset:offset + 2] == ")\n", "width edit is not one character before line end")
            fixture_input("key", "left")
            until(lambda: read(call, "builtinCalendar", "editState", key)["cursor"] == offset,
                  "real keys did not position the cursor at the preferred width binding")
            for keycode in ("spc", "shift-equal", "spc", "3", "2"):
                fixture_input("key", keycode)
            until(lambda: exact(edited), "real keys did not change the rendered source")
            until(lambda: (state := exact(edited)) and state["opened"].get("text") == edited,
                  "QMP edit reached the control but not the document tab")
            journal = until(saved_draft, "Calendar edit did not reach the draft journal")
        finally:
            put_json(profile / "calendar-edit-state.json", read(call, "builtinCalendar", "editState", key))
        base = json.loads(journal.read_text())["base"]
        require((payload / file).read_text() == original, "draft changed the installed Calendar payload")
        until(lambda: settled(admission["generation"]), "draft did not re-stage six previews and the Calendar refusal")
        put_json(profile / "calendar-draft.json", {"base": base, "generation": json.loads(journal.read_text())["generation"]})
        native_width(native_before["preferredWidth"])
        control = until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"] and row,
                        "Apply did not enable for the Calendar draft")
        fixture_input("click", *control["point"])
        until(lambda: not journal.exists(), "Apply did not clear the Calendar draft")
        after = history()
        require(after["ok"] and len(after["value"]) >= 2
                 and after["value"][0]["current"] and after["value"][1]["commit"] == base,
                 f"Apply did not persist the Calendar revision on its exact base: {after}")
        native_applied = native_width(native_before["preferredWidth"] + 32)
        print("PASS Playground Apply changed the native Calendar width")

        def library_control(name):
            return read(call, "builtinCalendar", "libraryControl", key, base, name)

        fixture_input("click", *until(lambda: library_control("button"), "Library button is not visible"))
        fixture_input("move", *until(lambda: library_control("version"), "Library did not show the draft base"))
        fixture_input("click", *until(lambda: library_control("restore"), "Library Restore did not appear"))

        def restored_history():
            result = history()
            rows = result["value"] if result["ok"] else []
            return result if len(rows) == len(after["value"]) + 1 and rows[0]["current"] and rows[0]["kind"] == "restore" else None

        restored = until(restored_history, "Library did not append and select the restored revision")
        require(restored["value"][1]["commit"] == after["value"][0]["commit"], "Restore did not preserve the applied history")
        native_restored = native_width(native_before["preferredWidth"])
        until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, original),
              "Library Restore did not refresh the clean source tab")
        require((payload / file).read_text() == original, "Apply overwrote immutable installed Calendar bytes")
        put_json(profile / "calendar-apply.json", {"base": base, "applied": after, "restored": restored,
                 "nativeWidths": [row["preferredWidth"] for row in (native_before, native_applied, native_restored)]})
        print("PASS Library Restore recovered the original native Calendar width and editor source; installed bytes intact")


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


class WeatherChangelog:
    SLUGS = ("weather", "weather-forecast", "changelog", "active-window", "spacer")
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
        return ("import QtQuick.Window as CohortWindow\nimport qs.Commons as CohortCommons\nimport qs.Services as CohortServices\n"
                "import qs.Services.Location as CohortLocation\n",
                Path(__file__).with_name("weather-changelog-probe.inc").read_text())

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
                fixture_input("button", "down")
                fixture_input("button", "up")
                if verb == "open":
                    sample = until(text, "sample Weather panel did not open from the old bar")
                    receipt["texts"] = sample
                    require("Sample forecast" in sample and "18\u00b0" in sample, f"old forecast changed: {sample}")
                else:
                    until(lambda: not text(), "second bar click did not close sample")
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
            require(call("m9Examples", "nativePanel", key, "open") == "true", f"cannot open {kind}")
            row = until(lambda: read(call, self.TARGET, "presentation", key, kind), f"{kind} did not render")
            require(row["texts"], f"{kind} mounted without rendered text")
            put_json(profile / f"{kind}-panel.json", row)
            path = str(profile / f"{kind}-preview.png")
            require(call(self.TARGET, "captureNative", key, kind, path) == "true", f"cannot capture {kind}")
            until(lambda: call("m9Examples", "captureStatus") == "saved", f"{kind} grab did not save")
            if kind == "changelog":
                point = until(lambda: read(call, self.TARGET, "dismissPoint", key), "Dismiss is not visible")
                click_fixture_point(point)
            else:
                require(call("m9Examples", "nativePanel", key, "close") == "true", f"cannot close {kind}")
            until(lambda: not read(call, self.TARGET, "presentation", key, kind), f"{kind} did not close")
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
            click_fixture_point((round(x + w / 2), round(y + h / 2)))
            return until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, row["file"], original),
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
            require(call("m9Examples", "nativePanel", key, "open") == "true", "cannot open native Weather Forecast")
            row = until(lambda: (row := read(call, self.TARGET, "presentation", key, "weather")) and row["texts"] and row,
                        "native Weather Forecast did not render")
            require(any("23" in text for text in row["texts"]), f"native Weather Forecast lost recorded data: {row}")
            require(call("m9Examples", "nativePanel", key, "close") == "true", "cannot close native Weather Forecast")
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
            click_fixture_point((round(x + 8), round(y + 8)))
            until(lambda: (state := exact(original)) and state["sourceFocused"], "Weather Forecast source did not take focus")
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
        click_fixture_point(control["point"])

        def promoted():
            directory = token()["appliedDirectory"]
            phases["promotion"] = {"directory": directory, "journalExists": journal.exists()}
            put_json(apply_receipt, phases)
            return directory and directory != before["directory"] and not phases["promotion"]["journalExists"]

        until(promoted, "Weather Forecast Apply did not promote the draft")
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


def read(call, target, name, *args):
    result = call(target, name, *args)
    try:
        return json.loads(result or "null")
    except json.JSONDecodeError as error:
        raise AssertionError(f"{target}.{name} failed: {result[:240]!r}") from error


def recorded_appointments(today):
    current = today.replace(day=1)
    previous_end = current - timedelta(days=1)
    previous_start = previous_end.replace(day=1)
    # The fixture uses a Monday-start grid. Prefer trailing dates, but a
    # Sunday-ending month has none, so use its first week's leading dates.
    trailing = 6 - previous_end.weekday()
    spillover = current + timedelta(days=min(trailing, 2) - 1) if trailing else previous_start - timedelta(days=1)
    if not trailing and previous_start.weekday() == 0:
        # A whole four-week February has no spillover; pick the month before it.
        return recorded_appointments(previous_start)
    main = previous_start.replace(day=12)
    return [main.year, main.month - 1], {
        (main.year, main.month, main.day): f"Recorded {main:%B} appointment",
        (spillover.year, spillover.month, spillover.day): "Recorded spillover appointment",
    }


def calendar_ready(state, month):
    if not month or month != state["month"]:
        return False
    if state.get("range"):
        return True
    year, index = month
    receipts = state.get("receipts", [])
    return (bool(receipts) and all(r and r["status"] in {"ready", "unavailable"} for r in receipts)
            and any((r["year"], r["month"]) == (year, index + 1) for r in receipts))


def calendar_reached(before, after, expected):
    if not after or not calendar_ready(after, expected):
        return False
    changed = before["month"] != expected
    if after.get("range"):
        return (before.get("range") != after["range"]) == changed
    return changed or before["receipts"] == after["receipts"]


def check_diagnostics(profile, key, mode):
    plugin_id = key.split(":", 1)[1]
    lines = [re.sub(r"\x1b\[[0-9;]*m", "", line) for line in (profile / "launch.log").read_text().splitlines()]
    errors = [(i, line) for i, line in enumerate(lines) if plugin_id in line
              and re.search(r"\b(?:WARN|ERROR|CRITICAL)\b", line)]
    if mode != "cold":
        handler = [i for i, line in enumerate(lines) if f"PM_NATIVE_HANDLER {key} " in line]
        enabled = [i for i, line in enumerate(lines) if line.endswith(f"Plugin {key} enabled")]
        loaded = [i for i, line in enumerate(lines) if line.endswith(f"Loading plugin: {key}")]
        expected = [(i, line) for i, line in errors if re.fullmatch(
            r"\s*WARN qml: .*\bPluginService\s+Plugin not loaded: " + re.escape(key), line)]
        if len(expected) == len(handler) == 1 and enabled and loaded and handler[0] < expected[0][0] < enabled[0] < loaded[0]:
            errors.remove(expected[0])
            put_json(profile / f"known-shell-install-warning-{plugin_id}.json", {"line": expected[0][1], "handler": handler[0] + 1,
                     "warning": expected[0][0] + 1, "enable": enabled[0] + 1, "load": loaded[0] + 1})
    require(not errors, f"candidate runtime diagnostics: {errors}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("shell", "catalog", "output"):
        parser.add_argument(f"--{name}", type=lambda path: Path(path).resolve(), required=True)
    parser.add_argument("--guest-uuid", required=True)
    parser.add_argument("--cohort", choices=("clock-calendar", "weather-changelog"), required=True)
    parser.add_argument("--mode", choices=("cold", "native", "playground"), required=True)
    parser.add_argument("--check-apply", action="store_true", help="also verify the Playground editor with the fixed document token")
    args = parser.parse_args()

    root = Path("/home/tester/Projects/plugin-overlay")
    if Path.cwd() != root or any(os.environ.get(name) != str(root / "tmp") for name in ("TMPDIR", "TMP", "TEMP")):
        parser.error("use the plugin-overlay guest workspace and its disk-backed tmp")
    if subprocess.check_output(["id", "-un"], text=True).strip() != "tester":
        parser.error("wrong guest account")
    actual = subprocess.check_output(["sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid"], text=True).strip()
    if actual != args.guest_uuid or not args.output.is_relative_to(root / "runs"):
        parser.error("wrong guest identity or evidence root")

    check_editor_metadata(args.shell, args.catalog)
    args.output.mkdir(mode=0o700)
    print(f"FIXTURE {args.cohort} {args.mode}: shell={args.shell} catalog={args.catalog}", flush=True)
    options = dict(vars(args), case="examples", expect="green", example="clock", example_seed=args.mode == "cold",
                   example_record=False, example_preview_warning=False, example_diagnostics=False, syntax_mask=None,
                   capture=args.mode != "cold")
    # Keep the opt-in fixture hook in a private test copy. Settings installs
    # the exact catalog payload; stock M9 runs continue to use the original.
    with tempfile.TemporaryDirectory(prefix="builtin-m9-") as work:
        helpers = Path(work) / "qml-playground" / "tests"
        shutil.copytree(args.catalog / "qml-playground" / "tests", helpers)
        common_probe = Path("tests/qml-playground/probe.qml")
        (Path(work) / common_probe).parent.mkdir(parents=True)
        shutil.copyfile(args.catalog / common_probe, Path(work) / common_probe)
        driver = helpers / "editor.py"
        source = with_exit_receipt(with_example_suite(driver.read_text()))
        driver.write_text(source)
        if args.cohort == "weather-changelog":
            driver = helpers / "examples.py"
            driver.write_text(with_example_slugs(driver.read_text()))
            options["example"] = WeatherChangelog.SLUGS
        sys.path.insert(0, str(helpers))
        global require, put_json, until, fixture_input, exact_draft_source, click_fixture_point
        from editor import click_fixture_point, exact_draft_source, fixture_input, run, until
        from integration import put_json, require

        if args.cohort == "clock-calendar":
            suite = Calendar(args.mode, args.check_apply)
        else:
            suite = WeatherChangelog(args.mode, args.check_apply)
        suite.bar_probe = Path(__file__).with_name("bar-probe.inc").read_text()
        run(SimpleNamespace(**options), example_suite=suite)
    for key in (suite.installed_key,) if args.cohort == "clock-calendar" else suite.installed_keys:
        check_diagnostics(args.output, key, args.mode)


if __name__ == "__main__":
    main()
