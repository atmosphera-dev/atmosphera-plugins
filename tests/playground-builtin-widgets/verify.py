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
from pathlib import Path
from types import SimpleNamespace

from m9_adapter import with_example_suite


class Calendar:
    TITLE = "Clock and Calendar"

    def __init__(self, mode):
        self.mode = mode

    def prepare(self, profile, shell, owner):
        if self.mode == "playground":
            return
        plugin = f"plugin:{owner.split(':', 1)[0]}:playground-example-clock"
        settings = profile / "config" / "settings"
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

    def check(self, profile, installed, call, fullscreen_editor, capture):
        (key, title, payload), = installed
        require(title == self.TITLE, f"unexpected installed plugin: {title}")
        self.installed_key = key
        if self.mode == "playground":
            self.playground(profile, key, payload, call, fullscreen_editor, capture)
        else:
            self.installed(profile, key, payload, call)

    def installed(self, profile, key, payload, call):
        entries = json.loads((payload / "manifest.json").read_text())["entryPoints"]
        results = {role: call("builtinCalendar", "compileEntry", key, file) for role, file in entries.items()}
        put_json(profile / "compiled-entries.json", results)
        require(all(result == "ready" for result in results.values()), f"entry compilation failed: {results}")
        self.mounted_clocks(profile, key, call)
        self.capture_desktop(profile, call)
        range_count = call("builtinCalendar", "rangeCount")
        require(call("m9Examples", "nativePanel", key, "open") == "true", "installed Calendar did not open")
        state = until(lambda: (data := read(call, "builtinCalendar", "panel", key)) and data["texts"] and data.get("range") and data,
                      "installed Calendar did not mount its month grid")
        put_json(profile / "calendar-installed.json", state)
        if self.mode == "native":
            require(call("builtinCalendar", "captureNative", key, str(profile / "calendar-panel.png")) == "true",
                    "could not capture the installed Calendar panel")
            until(lambda: call("m9Examples", "captureStatus") == "saved", "installed panel capture did not save")
            self.navigate(profile, key, call, state)
        require(call("m9Examples", "nativePanel", key, "close") == "true", "Calendar close failed")
        until(lambda: read(call, "builtinCalendar", "panel", key) is None, "closed Calendar remains mounted")
        until(lambda: call("builtinCalendar", "rangeCount") == range_count, "closed Calendar kept its event range")

    def navigate(self, profile, key, call, initial):
        year, month = initial["month"]
        boundary = (year + (month != 0)) * 12
        receipts = {"initial": initial}
        for button, serial in (("previous", year * 12 + month - 1), ("today", year * 12 + month),
                               *(("next", n) for n in range(year * 12 + month + 1, boundary + 1)),
                               ("previous", boundary - 1), ("today", year * 12 + month)):
            previous = receipts["last"] if "last" in receipts else initial
            require(call("builtinCalendar", "clickMonthButton", key, button) == "true", f"missing {button} control")
            expected = list(divmod(serial, 12))

            def moved():
                data = read(call, "builtinCalendar", "panel", key)
                return data if data and data["month"] == expected and data.get("range") != previous["range"] and data.get("range") else None

            receipts["last"] = until(moved, f"{button} did not render month {expected} and renew the requested range")
            receipts.setdefault("steps", []).append({"control": button, **receipts["last"]})
        put_json(profile / "calendar-navigation.json", receipts)
        print("PASS installed Calendar month controls, year crossing, Today reset, and event range updates")

    def mounted_clocks(self, profile, key, call):
        def ready():
            bar = read(call, "builtinCalendar", "barClocks", key)
            desktop = read(call, "builtinDesktop", "desktopClocks")
            if bar and all(row and row["texts"] and row["width"] > 0 for row in bar) and desktop and len(desktop) == 4:
                return bar, desktop
            return None

        bar, desktop = until(ready, "real bar and desktop hosts did not mount both Clock placements")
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
            if attempt["status"] != "static-refusal" or attempt["generation"] <= after:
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
        require(admission and admission["generation"] == panel["attempt"]["generation"]
                and admission["admitted"] is False and admission["reason"] in {"shell-write", "process"}
                and admission["file"] == "CalendarMonthCard.qml", f"unexpected panel admission: {admission}")
        print(f"PASS Calendar refused by the real workspace: {admission}")
        x, y, w, h = panel["box"]
        fixture_input("click", round(x + w / 2), round(y + h / 2))
        original = (payload / "Panel.qml").read_text()
        until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, "Panel.qml", original),
              "Calendar island did not open the exact installed source")
        capture("playground-calendar-plugin", win)
        self.apply_edit(profile, key, payload, original, call, settled, admission)

    def apply_edit(self, profile, key, payload, original, call, settled, admission):
        file = "Panel.qml"
        plugin_id, source_id = key.split(":")[1], key.split(":")[0]
        journal = next((profile / "config" / "plugins").glob(f"*/data/drafts/{plugin_id}-{source_id}/draft.json"), None)
        require(journal is None, "unexpected draft before the edit")

        def state():
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, original)

        def history():
            call("m9Editor", "applyFixtureHistory", key)
            return until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Calendar history did not settle")

        before = history()
        x, y, _, _ = state()["boxes"][-1]
        fixture_input("click", round(x + 8), round(y + 8))
        until(lambda: (value := state()) and value["sourceFocused"], "Calendar source did not take text focus")
        fixture_input("key", "ctrl-home")
        fixture_input("key", "spc")
        edited = " " + original
        until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, edited),
              "Calendar source did not receive the whitespace edit")

        def saved_draft():
            paths = list((profile / "config" / "plugins").glob(f"*/data/drafts/{plugin_id}-{source_id}/draft.json"))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        journal = until(saved_draft, "Calendar edit did not reach the draft journal")
        base = json.loads(journal.read_text())["base"]
        require((payload / file).read_text() == original, "draft changed the installed Calendar payload")
        until(lambda: settled(admission["generation"]), "draft did not re-stage six previews and the Calendar refusal")
        control = until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"] and row,
                        "Apply did not enable for the Calendar draft")
        fixture_input("click", *control["point"])
        until(lambda: not journal.exists(), "Apply did not clear the Calendar draft")
        after = history()
        require(before["ok"] and after["ok"] and len(after["value"]) == len(before["value"]) + 1
                and after["value"][0]["current"] and after["value"][1]["commit"] == base,
                f"Apply did not persist the Calendar revision on its exact base: {after}")
        require((payload / file).read_text() == original, "Apply overwrote immutable installed Calendar bytes")
        put_json(profile / "calendar-apply.json", {"before": before, "after": after})
        print("PASS Calendar editable while refused: durable whitespace draft and applied revision; installed bytes intact")


def read(call, target, name, *args):
    return json.loads(call(target, name, *args) or "null")


def check_diagnostics(profile, key, mode):
    lines = [re.sub(r"\x1b\[[0-9;]*m", "", line) for line in (profile / "launch.log").read_text().splitlines()]
    errors = [(i, line) for i, line in enumerate(lines) if "playground-example-clock" in line
              and re.search(r"\b(?:WARN|ERROR|CRITICAL)\b", line)]
    if mode != "cold":
        handler = [i for i, line in enumerate(lines) if f"PM_NATIVE_HANDLER {key} " in line]
        enabled = [i for i, line in enumerate(lines) if line.endswith(f"Plugin {key} enabled")]
        loaded = [i for i, line in enumerate(lines) if line.endswith(f"Loading plugin: {key}")]
        expected = [(i, line) for i, line in errors if re.fullmatch(
            r"\s*WARN qml: .*\bPluginService\s+Plugin not loaded: " + re.escape(key), line)]
        if len(expected) == len(handler) == 1 and enabled and loaded and handler[0] < expected[0][0] < enabled[0] < loaded[0]:
            errors.remove(expected[0])
            put_json(profile / "known-shell-install-warning.json", {"line": expected[0][1], "handler": handler[0] + 1,
                     "warning": expected[0][0] + 1, "enable": enabled[0] + 1, "load": loaded[0] + 1})
    require(not errors, f"candidate runtime diagnostics: {errors}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("shell", "catalog", "output"):
        parser.add_argument(f"--{name}", type=lambda path: Path(path).resolve(), required=True)
    parser.add_argument("--guest-uuid", required=True)
    parser.add_argument("--cohort", required=True)
    parser.add_argument("--mode", choices=("cold", "native", "playground"), required=True)
    args = parser.parse_args()

    root = Path("/home/tester/Projects/plugin-overlay")
    if Path.cwd() != root or any(os.environ.get(name) != str(root / "tmp") for name in ("TMPDIR", "TMP", "TEMP")):
        parser.error("use the plugin-overlay guest workspace and its disk-backed tmp")
    if subprocess.check_output(["id", "-un"], text=True).strip() != "tester":
        parser.error("wrong guest account")
    actual = subprocess.check_output(["sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid"], text=True).strip()
    if actual != args.guest_uuid or not args.output.is_relative_to(root / "runs"):
        parser.error("wrong guest identity or evidence root")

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
        driver.write_text(with_example_suite(driver.read_text()))
        sys.path.insert(0, str(helpers))
        global require, put_json, until, fixture_input, exact_draft_source
        from editor import exact_draft_source, fixture_input, run, until
        from integration import put_json, require

        suite = Calendar(args.mode)
        run(SimpleNamespace(**options), example_suite=suite)
    check_diagnostics(args.output, suite.installed_key, args.mode)


if __name__ == "__main__":
    main()
