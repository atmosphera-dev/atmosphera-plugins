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
from calendar import Calendar as MonthGrid
from datetime import date, datetime, timedelta
from pathlib import Path
from urllib.parse import quote

from fixture_ipc import click_current, focus_source, refocus_playground
from m9_adapter import with_example_slugs, with_example_suite, with_exit_receipt
from settings_metadata import check_editor_metadata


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
            section = shell / "Widgets" / "NSectionEditor.qml"
            source = section.read_text()
            labels = (("        id: comboBox\n", '        objectName: "fixtureBarPicker"\n'),
                      ("        icon: Icon.add\n", '        objectName: "fixtureBarAdd"\n'))
            for marker, label in labels:
                require(source.count(marker) == 1, f"bar picker fixture marker changed: {marker}")
                source = source.replace(marker, marker + label, 1)
            section.write_text(source)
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
                self.place_bar(profile, key, call, fullscreen_settings, capture)
            self.installed(profile, key, payload, call)

    def place_bar(self, profile, key, call, fullscreen_settings, capture):
        # Catalog #61: Bar -> Widgets -> section picker -> search -> row -> plus.
        call("settings", "openTab", "bar/1")
        win = fullscreen_settings()
        capture("settings-bar-widgets", win, "Atmosphera")
        # The previous Settings visit can leave a restored fullscreen state.
        # Niri's fullscreen action toggles; assert the actual content dimensions.
        if call("builtinCalendar", "settingsFullscreen") == "false":
            require(fullscreen_settings() == win, "bar Settings changed windows while entering fullscreen")
            until(lambda: call("builtinCalendar", "settingsFullscreen") == "true", "bar Settings did not go fullscreen")
        widget = f"plugin:{key}"

        def control(name):
            return read(call, "builtinCalendar", "barControl", widget, name)

        def click(name, effect, what):
            return click_current(call, "builtinCalendar", "placement", name, fixture_input, until, require,
                                 effect, what, detail=widget)

        click("picker", lambda: control("search"), "bar picker search did not take focus")
        for char in "calendar":
            fixture_input("key", char)
        click("row", lambda: control("add"), "choosing Calendar did not enable the plus button")

        def persisted():
            rows = json.loads((profile / "config/settings/bar.json").read_text())["widgets"]["right"]
            return rows if [row["id"] for row in rows] == [widget] else None

        put_json(profile / "bar-placement.json", click("add", persisted, "right bar placement was not persisted"))
        capture("settings-bar-placement", win, "Atmosphera")
        call("settings", "toggleTab", "bar/1")
        until(lambda: call("m9Examples", "settingsVisible") == "false", "bar Settings did not close")
        print("PASS native Clock added and persisted through Settings > Bar > Widgets")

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
        instance_id = native_panel_instance(call, key, "bar")
        require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", "installed Calendar did not open")
        state = until(lambda: (data := read(call, target, "panel", key)) and data["texts"]
                      and calendar_ready(data, data["month"]) and data, "installed Calendar did not mount its month grid or settle its request")
        put_json(profile / "calendar-installed.json", state)
        if self.mode == "native":
            plugin = self.navigate(profile, key, call, state)
        require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "Calendar close failed")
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
        instance_id = native_panel_instance(call, key, "bar")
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
            require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "Calendar did not close")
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
                effect_message = f"{button} did not render month {expected} with the expected event range"

                def hovered():
                    state = button_state()
                    if state and state["hovering"]:
                        step["hover"] = state
                        return True
                    return False

                def click(effect, message, **kwargs):
                    return click_current(call, "builtinCalendar", "month", button, fixture_input, until, require,
                                         effect, message, detail=key, confirm=hovered, **kwargs)

                if moved():
                    def pressed():
                        state = button_state()
                        return state["pressed"] if state else None

                    click(None, f"{button} did not release", pressed=pressed)
                    until(moved, effect_message)
                else:
                    click(moved, effect_message)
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
        desktop_before = read(call, "builtinCalendar", "desktopPreview", key)
        original = (payload / "Panel.qml").read_text()
        click_current(call, "cohortEditor", "panel", "panel", fixture_input, until, require,
                      lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, "Panel.qml", original),
                      "Calendar island did not open the exact installed source", detail=key)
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
        original_bytes = (payload / file).read_bytes()
        plugin_id, source_id = key.split(":")[1], key.split(":")[0]
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"
        require(not list((profile / "config/plugins").glob(pattern)), "unexpected draft before the edit")

        def history():
            call("m9Editor", "applyFixtureHistory", key)
            return until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Calendar history did not settle")

        def native_width(expected=None):
            instance_id = native_panel_instance(call, key, "unplaced")
            require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", "Calendar did not open natively")
            state = until(lambda: (row := read(call, "builtinCalendar", "panel", key)) and row["texts"] and row,
                          "native Calendar grid did not mount")
            if expected is not None:
                require(state["preferredWidth"] == expected, f"native Calendar did not read the selected width: {state}")
            require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "Calendar did not close natively")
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

        def refocus():
            refocus_playground(win)

        try:
            refocus()
            state = until(lambda: exact(original), "native probe did not return to the original source")
            x, y, width, height = state["boxes"][-1]
            require(width > 16 and height > 16, "Calendar source is too small for real input")
            focus_source(call, lambda: exact(original), refocus, fixture_input, until, "Calendar source did not get focus")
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
        click_current(call, "cohortEditor", "editor", "playgroundApply", fixture_input, until, require,
                      lambda: not journal.exists(), "Apply did not clear the Calendar draft")
        after = history()
        require(after["ok"] and len(after["value"]) >= 2
                 and after["value"][0]["current"] and after["value"][1]["commit"] == base,
                 f"Apply did not persist the Calendar revision on its exact base: {after}")
        native_applied = native_width(native_before["preferredWidth"] + 32)
        print("PASS Playground Apply changed the native Calendar width")

        library = restore_from_library(call, key, base, refocus, fixture_input, until)
        put_json(profile / "calendar-library-open.json", library)

        def restored_history():
            result = history()
            rows = result["value"] if result["ok"] else []
            return result if len(rows) == len(after["value"]) + 1 and rows[0]["current"] and rows[0]["kind"] == "restore" else None

        restored = until(restored_history, "Library did not append and select the restored revision")
        require(restored["value"][1]["commit"] == after["value"][0]["commit"], "Restore did not preserve the applied history")
        native_restored = native_width(native_before["preferredWidth"])
        until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, original),
              "Library Restore did not refresh the clean source tab")
        require((payload / file).read_bytes() == original_bytes, "Apply or Restore overwrote immutable installed Calendar bytes")
        put_json(profile / "calendar-apply.json", {"base": base, "applied": after, "restored": restored,
                 "nativeWidths": [row["preferredWidth"] for row in (native_before, native_applied, native_restored)]})
        print("PASS Library Restore recovered the original native Calendar width and editor source; installed bytes intact")


def restore_from_library(call, key, base, refocus, send_input, wait):
    target = "builtinCalendar"

    def focus(name):
        return call(target, "focusLibraryControl", key, base, name) == "true"

    def visible_library():
        state = read(call, target, "libraryState")
        return state if state and state["open"] and state["visible"] else None

    refocus()
    wait(lambda: focus("button"), "Library button did not take focus")
    send_input("key", "spc")
    drawer = wait(visible_library, "Library drawer did not open and become visible")
    wait(lambda: focus("version"), "Library did not show the exact draft base")
    wait(lambda: focus("restore"), "Library Restore did not take focus")
    send_input("key", "spc")
    return drawer


def read(call, target, name, *args):
    result = call(target, name, *args)
    try:
        return json.loads(result or "null")
    except json.JSONDecodeError as error:
        raise AssertionError(f"{target}.{name} failed: {result[:240]!r}") from error


def recorded_appointments(today):
    current = today.replace(day=1)
    grid = MonthGrid()  # Monday start, matching the fixture's shell setting.
    while True:
        previous = current - timedelta(days=1)
        main = previous.replace(day=12)
        # Cross-year navigation is checked separately. Compare dot geometry
        # only where native spillover lookup does not normalize the year twice.
        spillovers = [day for day in grid.itermonthdates(main.year, main.month)
                      if day.year == main.year and day.month != main.month]
        if spillovers:
            trailing = [day for day in spillovers if day > main]
            spillover = trailing[min(1, len(trailing) - 1)] if trailing else spillovers[-1]
            return [main.year, main.month - 1], {
                (main.year, main.month, main.day): f"Recorded {main:%B} appointment",
                (spillover.year, spillover.month, spillover.day): "Recorded spillover appointment",
            }
        current = previous.replace(day=1)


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
            receipt = ("known-shell-install-warning.json" if plugin_id == "playground-example-clock"
                       else f"known-shell-install-warning-{plugin_id}.json")
            put_json(profile / receipt, {"line": expected[0][1], "handler": handler[0] + 1,
                     "warning": expected[0][0] + 1, "enable": enabled[0] + 1, "load": loaded[0] + 1})
    require(not errors, f"candidate runtime diagnostics: {errors}")


def setup_calendar(args):
    return Calendar(args.mode, args.check_apply)


def setup_weather_changelog(args):
    # Resolve the cohort module only after the disposable M9 drivers are on the path.
    from weather_changelog import setup_fixture

    return setup_fixture(args)


def setup_hardware(args):
    from hardware import setup_fixture

    return setup_fixture(args)


def setup_audio_media(args):
    from audio_media import bind_helpers, setup_fixture

    bind_helpers(require, put_json, until, fixture_input)
    return setup_fixture(args)


def setup_connections(args):
    import editor
    from connections import setup_fixture

    return setup_fixture(args, driver=editor)


def setup_cohort6(args):
    from cohort6 import setup_fixture

    return setup_fixture(args)


def setup_workspace_taskbar_dock(args):
    from workspace_taskbar_dock import setup_fixture

    return setup_fixture(args)


FIXTURES = {
    "playground-example-clock": setup_calendar,
    "playground-example-weather": setup_weather_changelog,
    "playground-example-weather-forecast": setup_weather_changelog,
    "playground-example-changelog": setup_weather_changelog,
    "playground-example-active-window": setup_weather_changelog,
    "playground-example-spacer": setup_weather_changelog,
    "playground-example-battery": setup_hardware,
    "playground-example-brightness": setup_hardware,
    "playground-example-input-method": setup_hardware,
    "playground-example-keyboard-layout": setup_hardware,
    "playground-example-lock-keys": setup_hardware,
    "playground-example-performance": setup_hardware,
    "playground-example-power-profile": setup_hardware,
    "playground-example-system-monitor": setup_hardware,
    "playground-example-audio-visualizer": setup_audio_media,
    "playground-example-media": setup_audio_media,
    "playground-example-microphone": setup_audio_media,
    "playground-example-volume": setup_audio_media,
    "playground-example-network": setup_connections,
    "playground-example-bluetooth": setup_connections,
    "playground-example-airplane-mode": setup_connections,
    "playground-example-vpn": setup_connections,
    "playground-example-notifications": setup_connections,
    "playground-example-dark-mode": setup_connections,
    "playground-example-night-light": setup_connections,
    "playground-example-keep-awake": setup_connections,
    "playground-example-custom-button": setup_cohort6,
    "playground-example-desktop-app-shortcut": setup_cohort6,
    "playground-example-session-menu": setup_cohort6,
    "playground-example-launcher": setup_cohort6,
    "playground-example-settings": setup_cohort6,
    "playground-example-control-center": setup_cohort6,
    "playground-example-workspace": setup_workspace_taskbar_dock,
    "playground-example-taskbar": setup_workspace_taskbar_dock,
    "playground-example-dock": setup_workspace_taskbar_dock,
}

COHORTS = {
    "clock-calendar": ("clock",),
    "weather-changelog": ("weather", "weather-forecast", "changelog", "active-window", "spacer"),
    "hardware-input-stats": ("battery", "brightness", "input-method", "keyboard-layout", "lock-keys",
                             "performance", "power-profile", "system-monitor"),
    "audio-media": ("volume", "microphone", "audio-visualizer", "media"),
    "connections-toggles": ("network", "bluetooth", "airplane-mode", "vpn", "notifications", "dark-mode",
                            "night-light", "keep-awake"),
    "cohort-6": ("custom-button", "desktop-app-shortcut", "session-menu", "launcher", "settings", "control-center"),
    "workspace-taskbar-dock": ("workspace", "taskbar", "dock"),
}


def setup_fixture(plugin_id, args):
    try:
        setup = FIXTURES[plugin_id]
    except KeyError:
        raise ValueError(f"No fixture for plugin {plugin_id}") from None
    return setup(args)


def setup_cohort(args):
    plugin_ids = [f"playground-example-{slug}" for slug in COHORTS[args.cohort]]
    for plugin_id in plugin_ids:
        if plugin_id not in FIXTURES:
            raise ValueError(f"No fixture for plugin {plugin_id}")
    return setup_fixture(plugin_ids[0], args)


def editor_options(editor, args):
    flags = ["--shell", str(args.shell), "--catalog", str(args.catalog), "--output", str(args.output),
             "--guest-uuid", args.guest_uuid, "--case", "examples", "--expect", "green", "--example", "clock"]
    if (args.mode == "cold" or args.cohort in ("hardware-input-stats", "connections-toggles")
            or args.cohort == "cohort-6" and args.mode == "native"):
        flags.append("--example-seed")
    if args.mode != "cold":
        flags.append("--capture")
    options = editor.build_parser().parse_args(flags)
    options.cohort = args.cohort
    options.mode = args.mode
    options.check_apply = args.check_apply
    if len(COHORTS[args.cohort]) > 1:
        options.example = COHORTS[args.cohort]
    return options


def stage_shared_probe(catalog, work):
    common_probe = Path("tests/qml-playground")
    shutil.copytree(catalog / common_probe, work / common_probe)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("shell", "catalog", "output"):
        parser.add_argument(f"--{name}", type=lambda path: Path(path).resolve(), required=True)
    parser.add_argument("--guest-uuid", required=True)
    parser.add_argument("--cohort", choices=COHORTS, required=True)
    parser.add_argument("--mode", choices=("cold", "native", "playground"), required=True)
    parser.add_argument("--check-apply", action="store_true", help="also verify the Playground editor with the fixed document token")
    parser.add_argument("--check-dock-toplevels", action="store_true", help="check the always-visible Dock on a fresh cold profile")
    args = parser.parse_args()
    if args.check_dock_toplevels and (args.cohort != "workspace-taskbar-dock" or args.mode != "cold"):
        parser.error("--check-dock-toplevels requires workspace-taskbar-dock cold")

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
    # Keep the opt-in fixture hook in a private test copy. Settings installs
    # the exact catalog payload; stock M9 runs continue to use the original.
    with tempfile.TemporaryDirectory(prefix="builtin-m9-") as work:
        helpers = Path(work) / "qml-playground" / "tests"
        shutil.copytree(args.catalog / "qml-playground" / "tests", helpers)
        stage_shared_probe(args.catalog, Path(work))
        driver = helpers / "editor.py"
        driver.write_text(with_exit_receipt(with_example_suite(driver.read_text())))
        driver = helpers / "examples.py"
        driver.write_text(with_example_slugs(driver.read_text()))
        sys.path.insert(0, str(helpers))
        global require, put_json, until, fixture_input, exact_draft_source, native_panel_instance
        import editor
        from editor import exact_draft_source, fixture_input, until
        from examples import native_panel_instance
        from integration import put_json, require

        suite = setup_cohort(args)
        editor.run(editor_options(editor, args), example_suite=suite)
    if hasattr(suite, "check_diagnostics"):
        suite.check_diagnostics(args.output)
    else:
        for key in (suite.installed_key,) if isinstance(suite, Calendar) else suite.installed_keys:
            check_diagnostics(args.output, key, args.mode)


if __name__ == "__main__":
    main()
