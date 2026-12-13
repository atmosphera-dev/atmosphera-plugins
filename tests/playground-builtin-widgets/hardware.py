"""Cohort 3: observe the actual bar, desktop, Control Center, and panels."""

import json
import os
import re
import subprocess
from pathlib import Path

from editor import exact_draft_source, fixture_input, until
from examples import native_panel_instance
from fixture_ipc import click_and_wait
from hardware_desktop import DESKTOP_STATS, desktop_statistics_ready
from integration import put_json, require
from verify import read


SLUGS = {
    "battery": "Battery",
    "brightness": "Brightness",
    "input-method": "InputMethod",
    "keyboard-layout": "KeyboardLayout",
    "lock-keys": "LockKeys",
    "performance": "AtmospheraPerformance",
    "power-profile": "PowerProfile",
    "system-monitor": "SystemMonitor",
}
PANELS = {"battery": "batteryPanel", "brightness": "brightnessPanel", "system-monitor": "systemStatsPanel"}
SHORTCUTS = ("performance", "power-profile")
PREFIX = "playground-example-"
IPC = "builtinHardware"
LOCK_SETTINGS = {"showCapsLock": False, "showNumLock": True, "showScrollLock": False,
                 "capsLockIcon": "", "numLockIcon": "letter-a", "scrollLockIcon": "letter-z", "hideWhenOff": True}


def placement(identifier, *, plugin, fields=None, **geometry):
    fields = fields or {}
    return {"id": identifier, **geometry, **({"instanceSettings": fields} if plugin else fields)}


def setup_fixture(args):
    return Hardware(args.mode, args.check_apply)


class Hardware:
    def __init__(self, mode, check_apply):
        self.mode = mode
        self.check_apply = check_apply

    def seed(self, seed, profile, catalog, owner, source):
        # Stock seed copies exact payload and records enabled/version state. This
        # is not a real Settings download; the native placements are real.
        missing, installed = [], []
        for slug in SLUGS:
            absent, rows = seed(profile, catalog, owner, source, slug)
            missing.extend(absent)
            installed.extend(rows)
        require(not missing, f"cohort examples absent: {missing}")
        return missing, installed

    def prepare(self, profile, shell, owner):
        if self.mode == "playground":
            return
        namespace = owner.split(":", 1)[0]

        def placed(slug, plugin):
            return f"plugin:{namespace}:{PREFIX}{slug}" if plugin else SLUGS[slug]

        def bar(slug, plugin):
            options = {"battery": {"hideIfNotDetected": False, "showPowerProfiles": True,
                                    "showAtmospheraPerformance": True},
                       "keyboard-layout": {"displayMode": "forceOpen"}, "lock-keys": LOCK_SETTINGS}
            return placement(placed(slug, plugin), plugin=plugin, fields=options.get(slug))

        settings = profile / "config/settings"
        put_json(settings / "bar.json", {"position": "top", "widgets": {
            "left": [bar(slug, False) for slug in SLUGS] + [{"id": "ControlCenter"}],
            "center": [placement(placed("battery", plugin), plugin=plugin) for plugin in (False, True)],
            "right": [bar(slug, True) for slug in SLUGS],
        }})
        put_json(settings / "controlCenter.json", {"cards": [{"id": "shortcuts-card", "enabled": True}],
                 "shortcuts": {side: [placement(placed(slug, plugin), plugin=plugin) for slug in SHORTCUTS]
                               for side, plugin in (("left", False), ("right", True))}})
        put_json(settings / "desktopWidgets.json", {"enabled": True, "gridSnap": False, "monitorWidgets": [{
            "name": "Virtual-1", "widgets": [
                 # Desktop fields belong to widgetData, not the placed bar/CC API.
                 {"id": placed("system-monitor", True) if plugin else "SystemStat",
                  "statType": stat, "x": x, "y": y}
                 for plugin, x in ((False, 300), (True, 850))
                 for stat, y in DESKTOP_STATS],
        }]})
        desktop = shell / "Modules/DesktopWidgets/DesktopWidgets.qml"
        source = desktop.read_text()
        marker = "      id: window\n"
        require(source.count(marker) == 1, "desktop host fixture marker changed")
        desktop.write_text(source.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
                           .replace(marker, marker + Path(__file__).with_name("hardware-desktop-probe.inc").read_text(), 1))
        if self.mode == "native":
            put_json(settings / "ui.json", {"settingsPanelMode": "window"})
            settings_page = shell / "Modules/Panels/Settings/Tabs/Bar/BarTab.qml"
            source = settings_page.read_text()
            marker = "  id: root\n"
            require(source.count(marker) == 1, "Lock Keys Settings fixture marker changed")
            settings_page.write_text(source.replace(marker, marker + "  readonly property var fixtureLockPopup: pluginSettingsDialog\n", 1))

    def fixture(self):
        imports = "import qs.Services.System as HardwareStats\nimport qs.Services.Keyboard as HardwareKeys\nimport qs.Commons as HardwareCommons\n"
        return imports, Path(__file__).with_name("hardware-probe.inc").read_text()

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        self.entries = {}
        for key, title, folder in installed:
            slug = key.split(":", 1)[1].removeprefix(PREFIX)
            require(slug in SLUGS and slug not in self.entries, f"unexpected installed plugin {key}")
            self.entries[slug] = key, title, folder
        require(set(self.entries) == set(SLUGS), "some cohort payloads were not installed")
        compiled = {slug: {role: call(IPC, "compileEntry", key, file)
                          for role, file in self.manifest(folder)["entryPoints"].items()}
                    for slug, (key, _, folder) in self.entries.items()}
        put_json(profile / "compiled-entries.json", compiled)
        failed = {slug: {role: value for role, value in roles.items() if value != "ready"}
                  for slug, roles in compiled.items() if any(value != "ready" for value in roles.values())}
        require(not failed, f"cohort entry compilation failed: {failed}")
        print(f"PASS {sum(map(len, compiled.values()))} declared cohort entries compiled", flush=True)
        if self.mode == "playground":
            self.playground(profile, call, fullscreen_editor, capture)
        else:
            self.native(profile, call)
            if self.mode == "native":
                self.lock_keys_settings(profile, call, fullscreen_settings)

    @staticmethod
    def manifest(folder):
        return json.loads((folder / "manifest.json").read_text())

    def native(self, profile, call):
        pairs = {slug: [SLUGS[slug], f"plugin:{self.entries[slug][0]}"] for slug in SLUGS}
        def bar_state():
            return read(call, IPC, "barState", pairs["battery"][1], "right")

        try:
            rows = until(lambda: self.mounted_bars(call, pairs), "native bars did not mount with settled placement APIs")
        finally:
            put_json(profile / "battery-defaults.json", [read(call, IPC, "barState", identifier, "center")
                                                         for identifier in pairs["battery"]])
            put_json(profile / "battery-placement.json", bar_state())
        put_json(profile / "mounted-bars.json", rows)
        defaults = json.loads((profile / "battery-defaults.json").read_text())
        require(len(defaults) == 2 and all(row and row["hideIfNotDetected"] for row in defaults)
                and all(row["ready"] == defaults[0]["ready"] and row["visible"] == row["ready"] for row in defaults)
                and defaults[0]["percent"] == defaults[1]["percent"],
                f"copy did not follow the built-in Battery device/visibility: {defaults}")
        print(f"PASS Battery default-device visibility: {self.mode}", flush=True)
        for slug, pair in rows.items():
            self.capture_pair(profile, call, slug, "bar", pairs[slug], pair)
        self.grab_screen(profile, "native-bar-and-desktop")
        self.check_desktop(profile, call, pairs["system-monitor"][1])
        panel_rows = {}
        for slug, name in PANELS.items():
            base = read(call, IPC, "sampling")
            panel_rows[slug] = []
            for side, identifier in zip(("core", "plugin"), (name, pairs[slug][1]), strict=True):
                placed_id = pairs[slug][side == "plugin"]
                bar = read(call, IPC, "geometry", "bar", placed_id)
                require(bar["width"] > 0 and bar["visible"], f"{slug} {side} has no clickable bar")
                fixture_input("move", *bar["point"])
                if slug == "battery" and side == "plugin":
                    require(call(IPC, "watchBattery", placed_id) == "true", "could not observe Battery MouseArea")
                try:
                    point = click_and_wait(fixture_input, until, None, lambda: read(call, IPC, "geometry", "panel", identifier),
                                           f"{slug} {side} click did not open its panel")
                finally:
                    if slug == "battery" and side == "plugin":
                        put_json(profile / "battery-click.json", read(call, IPC, "batteryClick", placed_id))
                if slug == "battery" and side == "plugin":
                    receipt = json.loads((profile / "battery-click.json").read_text())
                    require(receipt["clicks"] == 1 and receipt["ownsPanel"] and point["showAtmospheraPerformance"],
                            f"Battery click did not open the exact placed instance's own panel with its options: {receipt}, {point}")
                panel_rows[slug].append(point)
                put_json(profile / "mounted-panels.json", panel_rows)
                self.capture_item(profile, call, "panel", identifier, f"{slug}-panel-{side}")
                self.grab_screen(profile, f"{slug}-panel-{side}-screen")
                if side == "plugin":
                    require(call(IPC, "closePlacedPanel", placed_id) == "true", f"cannot close {placed_id}")
                else:
                    require(call(IPC, "closeCorePanel", name) == "true", f"cannot close {name}")
                until(lambda: read(call, IPC, "geometry", "panel", identifier) is None,
                      f"{identifier} panel did not retire")
                until(lambda: read(call, IPC, "sampling") == base, f"{identifier} leaked a sampling lease")
                print(f"PASS {slug} {side} panel opened, closed, and returned to its sampling baseline", flush=True)
        cc = until(lambda: read(call, IPC, "geometry", "bar", "ControlCenter"), "Control Center anchor missing")
        click_and_wait(fixture_input, until, cc["point"], lambda: read(call, IPC, "geometry", "panel", "controlCenterPanel"),
                       "Control Center did not open")
        cc_rows = {}
        for slug in SHORTCUTS:
            pair = [until(lambda: read(call, IPC, "geometry", "shortcut", identifier), f"missing shortcut {identifier}")
                    for identifier in pairs[slug]]
            cc_rows[slug] = pair
            self.capture_pair(profile, call, slug, "shortcut", pairs[slug], pair)
        put_json(profile / "mounted-shortcuts.json", cc_rows)
        self.grab_screen(profile, "native-control-center")
        require(call(IPC, "closeCorePanel", "controlCenterPanel") == "true", "Control Center did not close")
        put_json(profile / "sampling.json", read(call, IPC, "sampling"))

    def lock_keys_settings(self, profile, call, fullscreen_settings):
        key = self.entries["lock-keys"][0]
        call("settings", "openTab", "bar/1")
        fullscreen_settings()
        receipts = {}

        def state():
            return read(call, IPC, "lockSettings")

        def open_page():
            until(lambda: call(IPC, "openLockSettings", key) == "opened", "cannot open placed Lock Keys Settings")
            return until(lambda: (row := state()) and row["opened"] and row["page"] and row["toggle"] and row,
                         "Lock Keys Settings page did not mount")

        def click(name):
            fixture_input("click", *until(lambda: read(call, IPC, "lockButton", name), f"Lock Keys {name} missing"))

        def close_page():
            click("close")
            closed = until(lambda: (row := state()) and (not row["visible"] or row["discardPending"]) and row,
                           "Lock Keys Settings did not close or offer to discard")
            if closed["discardPending"]:
                click("discard")
            until(lambda: (row := state()) and not row["visible"], "Lock Keys Settings stayed open")

        try:
            receipts["initial"] = before = open_page()
            require(before["page"] == before["fields"] == LOCK_SETTINGS, f"Lock Keys did not show placed field values: {before}")
            fixture_input("move", *before["toggle"])
            receipts["hover"] = hovered = until(lambda: (row := state()) and row["toggleHovered"] and row,
                                                 "Lock Keys switch did not receive pointer motion")
            fixture_input("click", *hovered["toggle"])
            expected = {**LOCK_SETTINGS, "hideWhenOff": False}
            receipts["pending"] = pending = until(lambda: (row := state()) and row["page"] == expected and row,
                                                   "Lock Keys toggle did not update its page")
            require(pending["fields"] == expected and pending["applied"] == LOCK_SETTINGS,
                    f"Lock Keys did not buffer the changed field: {pending}")
            click("apply")
            receipts["applied"] = applied = until(lambda: (row := state()) and row["completion"] and not row["busy"] and row,
                                                    "Lock Keys Apply did not complete")
            require(applied["completion"] == ["saved", "current"] and applied["applied"] == expected,
                    f"Lock Keys Apply did not persist the changed field: {applied}")
            close_page()
            receipts["reopened"] = after = open_page()
            require(after["page"] == after["fields"] == expected, f"Lock Keys did not reopen with saved fields: {after}")
            close_page()
        finally:
            put_json(profile / "lock-keys-settings.json", {**receipts, "last": state()})
        print("PASS Lock Keys field values, buffered Apply and reopened placed Settings", flush=True)

    @staticmethod
    def check_desktop(profile, call, plugin_id):
        def settled():
            rows = read(call, "builtinHardwareDesktop", "placements") or []
            put_json(profile / "mounted-desktop.json", rows)
            return rows if desktop_statistics_ready(rows, plugin_id) else None

        return until(settled, "paired CPU and memory tiles did not render a live legend and history")

    @staticmethod
    def mounted_bars(call, pairs):
        rows = {slug: [read(call, IPC, "geometry", "bar", identifier) for identifier in pair]
                for slug, pair in pairs.items()}
        return rows if all(all(pair) and pair[1]["settingsReady"] is True for pair in rows.values()) else None

    def capture_pair(self, profile, call, slug, role, identifiers, pair):
        for side, identifier, row in zip(("core", "plugin"), identifiers, pair, strict=True):
            if row["visible"] and row["width"] > 0:
                self.capture_item(profile, call, role, identifier, f"{slug}-{role}-{side}")

    def capture_item(self, profile, call, role, identifier, label):
        require(call(IPC, "capture", role, identifier, str(profile / (label + ".png"))) == "true", f"cannot grab {label}")
        until(lambda: call("m9Examples", "captureStatus") == "saved", f"capture not saved: {label}")

    def grab_screen(self, profile, label):
        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        display = socket.name.split(".")[1]
        subprocess.run(["grim", "-o", "Virtual-1", str(profile / (label + ".png"))], check=True,
                       env=dict(os.environ, XDG_RUNTIME_DIR=str(socket.parent), WAYLAND_DISPLAY=display), timeout=10)

    def playground(self, profile, call, fullscreen_editor, capture):
        win = fullscreen_editor()
        for slug, (key, title, folder) in self.entries.items():
            require(call("m9Editor", "openPicker") == "true", "Playground + picker did not open")
            until(lambda: call("m9Editor", "searchFocused") == "true", "picker search did not take focus")
            word = title.lower().split()[-1]
            fixture_input("key", "ctrl-a")
            for char in word:
                fixture_input("key", char)
            picker = until(lambda: self.found(call, title, word), f"picker did not find {title}")
            put_json(profile / f"{slug}-picker.json", picker)
            require(call("m9Examples", "choose", title) == "true", f"picker could not add {title}")
            entries = self.manifest(folder)["entryPoints"]
            try:
                islands = until(lambda: self.settled(call, key, entries), f"{title} previews did not finish")
            finally:
                put_json(profile / f"{slug}-admission.json", read(call, IPC, "admissions", key))
                put_json(profile / f"{slug}-workspace.json", read(call, "m9Examples", "workspace"))
            for file in {row["file"] for row in islands}:
                require(call(IPC, "openSource", key, file) == "true", f"cannot open {title}: {file}")
                original = (folder / file).read_text()
                until(lambda: exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, original),
                      f"{title}: {file} did not open its exact source")
            capture(f"playground-{slug}", win)
        if self.check_apply:
            self.apply_brightness(profile, call, win)

    @staticmethod
    def native_width(call, key):
        instance_id = native_panel_instance(call, key, "unplaced")
        require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", "Brightness panel refused native open")
        row = until(lambda: read(call, IPC, "geometry", "panel", key), "Brightness native panel did not mount")
        require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "Brightness panel refused native close")
        until(lambda: read(call, IPC, "geometry", "panel", key) is None, "Brightness panel stayed mounted")
        return row["preferredWidth"]

    def apply_brightness(self, profile, call, win):
        key, _, payload = self.entries["brightness"]
        file = "Panel.qml"
        source_id, plugin_id = key.split(":", 1)
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"
        require(not list((profile / "config/plugins").glob(pattern)), "unexpected Brightness draft before edit")

        def history():
            call("m9Editor", "applyFixtureHistory", key)
            return until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Brightness history did not settle")

        def exact(source):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, source)

        before = self.native_width(call, key)
        original = (payload / file).read_text()
        marker = "Math.round(440 * root.theme.uiScaleRatio)"
        require(original.count(marker) == 1, "Brightness preferred-width marker changed")
        offset = original.index(marker) + len(marker)
        addition = " + 32"
        edited = original[:offset] + addition + original[offset:]
        generation = read(call, IPC, "admissions", key)["generation"]

        def saved_draft():
            paths = list((profile / "config/plugins").glob(pattern))
            return paths[0] if len(paths) == 1 and json.loads(paths[0].read_text())["changes"] == {file: edited} else None

        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(win)], check=True,
                       env=dict(os.environ, NIRI_SOCKET=str(socket)))
        require(call(IPC, "openSource", key, file) == "true", "could not select Brightness panel source")
        x, y, width, height = until(lambda: exact(original), "Brightness original source was not displayed")["boxes"][-1]
        require(width > 16 and height > 16, "Brightness source is too small for real input")
        click_and_wait(fixture_input, until, (round(x + 8), round(y + 8)),
                       lambda: (state := exact(original)) and state["sourceFocused"], "source click did not focus Brightness editor")
        fixture_input("key", "ctrl-home")
        for _ in range(original.count("\n", 0, offset)):
            fixture_input("key", "down")
        fixture_input("key", "end")
        until(lambda: read(call, "m9Examples", "diagnosticGeometry")["cursor"] == offset,
              "QMP cursor did not reach the Brightness binding")
        for code in ("spc", "shift-equal", "spc", "3", "2"):
            fixture_input("key", code)
        until(lambda: (state := exact(edited)) and state["opened"].get("text") == edited,
              "Brightness QMP edit did not reach both the editor and document tab")
        journal = until(saved_draft, "Brightness edit did not reach the draft journal")
        draft = json.loads(journal.read_text())
        base = draft["base"]
        put_json(profile / "brightness-draft.json", draft)
        until(lambda: (rows := self.settled(call, key, self.manifest(payload)["entryPoints"])) and
              all(row["attempt"]["generation"] > generation for row in rows), "Brightness draft previews did not settle")
        require(self.native_width(call, key) == before, "unapplied Brightness draft changed the native width")
        control = until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"] and row,
                        "Apply did not enable for the Brightness draft")
        click_and_wait(fixture_input, until, control["point"], lambda: not journal.exists(), "Apply did not clear the Brightness draft")
        applied = history()
        require(applied["ok"] and len(applied["value"]) >= 2 and applied["value"][0]["current"]
                and applied["value"][1]["commit"] == base, f"invalid Brightness Apply history: {applied}")
        after = self.native_width(call, key)
        require(after == before + 32, f"native Brightness width after Apply: {before} -> {after}")

        require((payload / file).read_text() == original, "Apply overwrote immutable installed Brightness bytes")
        put_json(profile / "brightness-apply.json", {"base": base, "applied": applied, "nativeWidths": [before, after]})
        print("PASS Brightness Playground Apply changed native width without changing installed bytes", flush=True)

    @staticmethod
    def found(call, title, search):
        if call("m9Editor", "searchText") != search:
            return None
        rows = read(call, "m9Editor", "rows") or []
        return rows if any(row[0] == title for row in rows) else None

    @staticmethod
    def settled(call, key, entries):
        state = read(call, "m9Examples", "workspace") or {}
        islands = [row for row in state.get("islands", []) if row["key"] == key]
        expected = {(role, "") for role in ("panel", "controlCenterWidget", "desktopWidget") if role in entries}
        expected |= {("barWidget", edge) for edge in ("top", "right", "bottom", "left")}
        if len(islands) != len(expected) or {(row["role"], row["edge"]) for row in islands} != expected:
            return None
        staged = read(call, IPC, "admissions", key)
        if not staged or not staged.get("generation", 0):
            return None
        for row in islands:
            attempt = row["attempt"]
            if attempt.get("generation", 0) != staged["generation"] or attempt["status"] in ("waiting", "loading"):
                return None
            admission = staged["entries"].get(row["role"])
            require(admission and row["file"] == entries[row["role"]] and
                    attempt["status"] == ("loaded" if admission["admitted"] else "static-refusal"),
                    f"{key} {row['role']} had an inconsistent or unsuccessful final attempt: {admission}, {attempt}")
        return islands

    @staticmethod
    def check_diagnostics(profile):
        errors = [line for line in (profile / "launch.log").read_text().splitlines()
                  if any(PREFIX + slug in line for slug in SLUGS) and re.search(r"\b(?:WARN|ERROR|CRITICAL)\b", line)]
        require(not errors, f"cohort runtime diagnostics: {errors}")
