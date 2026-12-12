"""Cohort 5: observe native connections/toggles and Playground staging."""

import json
import os
import re
import subprocess
from pathlib import Path

from fixture_ipc import click_and_wait, read


SLUGS = {
    "network": "Network",
    "bluetooth": "Bluetooth",
    "airplane-mode": "AirplaneMode",
    "vpn": "VPN",
    "notifications": "NotificationHistory",
    "dark-mode": "DarkMode",
    "night-light": "NightLight",
    "keep-awake": "KeepAwake",
}
BARS = tuple(slug for slug in SLUGS if slug != "airplane-mode")
PANELS = {"network": "networkPanel", "bluetooth": "bluetoothPanel", "notifications": "notificationHistoryPanel"}
SHORTCUTS = tuple(slug for slug in SLUGS if slug != "vpn")
# The native bar and Control Center registries use different notification IDs.
SHORTCUT_IDS = {**SLUGS, "notifications": "Notifications"}
PREFIX = "playground-example-"
IPC = "builtinConnections"


def placement(identifier, *, plugin, fields=None, **geometry):
    fields = fields or {}
    return {"id": identifier, **geometry, **({"instanceSettings": fields} if plugin else fields)}


def vpn_rows_match(menu):
    expected = [f"disconnect:{uuid}" for uuid in menu["active"]]
    expected += [f"connect:{uuid}" for uuid in menu["inactive"]]
    actions = [row for row in menu["rows"] if "pluginId" in row]
    return (sorted(row["pluginId"] for row in actions) == sorted(expected) and
            all(row.get("enabled") for row in actions) and
            any(row.get("action") == "widget-settings" for row in menu["rows"]))


def airplane_available(radios):
    return radios["wifiAvailable"] and radios["bluetoothAvailable"]


def setup_fixture(args, *, driver):
    return Connections(args.mode, args.check_apply, driver=driver)


def observe_background_clicks(shell):
    # Only the disposable shell copy is instrumented. Do not add another input target.
    panel = shell / "Modules/MainScreen/SmartPanel.qml"
    source = panel.read_text()
    handler = "          mouse.accepted = true; // Accept and ignore - prevents propagation to background\n"
    marker = "  id: root\n"
    if source.count(handler) != 1 or source.count(marker) != 1:
        raise ValueError("SmartPanel background click handler changed")
    source = source.replace(marker, marker + '  property var fixtureBackgroundClickReceipt: null\n', 1)
    panel.write_text(source.replace(handler, handler + '''          if (root.objectName.startsWith("controlCenterPanel")) {
            const point = panelBackground.mapToGlobal(mouse.x, mouse.y);
            root.fixtureBackgroundClickReceipt = {
              sequence: (root.fixtureBackgroundClickReceipt?.sequence ?? 0) + 1,
              point: [Math.round(point.x), Math.round(point.y)]
            };
          }
''', 1))


class Connections:
    def __init__(self, mode, check_apply, *, driver):
        self.mode = mode
        self.check_apply = check_apply
        self.driver = driver

    def seed(self, seed, profile, catalog, owner, source):
        # Stock seed copies exact payload and records enabled/version state. This
        # is not a real Settings download; the native placements are real.
        missing, installed = [], []
        for slug in SLUGS:
            absent, rows = seed(profile, catalog, owner, source, slug)
            missing.extend(absent)
            installed.extend(rows)
        self.driver.require(not missing, f"cohort examples absent: {missing}")
        return missing, installed

    def prepare(self, profile, shell, owner):
        put_json = self.driver.put_json
        version = shell / "VERSION"
        if version.read_text().strip() == "0.14.0":
            version.write_text("0.14.1\n")
        if self.mode == "playground":
            return
        observe_background_clicks(shell)
        namespace = owner.split(":", 1)[0]

        def placed(slug, plugin):
            return f"plugin:{namespace}:{PREFIX}{slug}" if plugin else SLUGS[slug]

        settings = profile / "config/settings"
        put_json(settings / "bar.json", {"position": "top", "widgets": {
            "left": [placement(placed(slug, False), plugin=False) for slug in BARS] + [{"id": "ControlCenter"}],
            "center": [],
            "right": [placement(placed(slug, True), plugin=True) for slug in BARS],
        }})
        put_json(settings / "controlCenter.json", {"cards": [{"id": "shortcuts-card", "enabled": True}],
                 "shortcuts": {side: [placement(placed(slug, True) if plugin else SHORTCUT_IDS[slug], plugin=plugin)
                                      for slug in SHORTCUTS]
                                for side, plugin in (("left", False), ("right", True))}})

    def fixture(self):
        imports = ("import qs.Services.System as ConnectionStats\n"
                   "import qs.Services.System as ConnectionSystem\n"
                   "import qs.Services.Networking as ConnectionNetworking\n"
                   "import qs.Services.Power as ConnectionPower\n")
        return imports, Path(__file__).with_name("connections-probe.inc").read_text()

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        put_json, require = self.driver.put_json, self.driver.require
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

    @staticmethod
    def manifest(folder):
        return json.loads((folder / "manifest.json").read_text())

    def click_control(self, call, role, identifier, effect, what, *, button="button", pressed=None, receipt=None):
        point = read(call, IPC, "clickPoint", role, identifier)
        require, gesture = self.driver.require, self.driver.fixture_input
        require(point, f"{role}: no visible click target for {identifier}")

        def aim(point):
            gesture("move", *point)
            actual = call(IPC, "clickTarget", role, identifier, *map(str, point))
            require(actual == identifier, f"{role}: expected {identifier} at {point}, found {actual}")

        return click_and_wait(gesture, self.driver.until, point, effect, what,
                              button=button, aim=aim, pressed=pressed, receipt=receipt)

    def native(self, profile, call):
        fixture_input, until = self.driver.fixture_input, self.driver.until
        put_json, require = self.driver.put_json, self.driver.require
        pairs = {slug: [SLUGS[slug], f"plugin:{self.entries[slug][0]}"] for slug in SLUGS}
        bars = {slug: pairs[slug] for slug in BARS}
        rows = until(lambda: self.mounted_bars(call, bars), "native bars did not mount with settled placement APIs")
        put_json(profile / "mounted-bars.json", rows)
        fixture_input("move", 960, 700)
        for slug, pair in rows.items():
            require(all(row["visible"] and row["width"] > 0 for row in pair), f"{slug} has no real bar mount: {pair}")
            self.capture_pair(profile, call, slug, "bar", pairs[slug], pair)
        self.grab_screen(profile, "native-bar")
        panel_rows = {}
        for slug, name in PANELS.items():
            panel_rows[slug] = []
            for side, placed_id in zip(("core", "plugin"), pairs[slug], strict=True):
                identifier = placed_id if side == "plugin" else name
                row = self.click_control(call, "bar", placed_id,
                                         lambda: (row := read(call, IPC, "geometry", "panel", identifier)) and row["height"] > 80 and row,
                                         f"{slug} {side} click did not open its own panel")
                panel_rows[slug].append(row)
                put_json(profile / "mounted-panels.json", panel_rows)
                self.capture_item(profile, call, "panel", identifier, f"{slug}-panel-{side}")
                self.grab_screen(profile, f"{slug}-panel-{side}-screen")
                close = "closePlacedPanel" if side == "plugin" else "closeCorePanel"
                require(call(IPC, close, identifier) == "true", f"cannot close {identifier}")
                until(lambda: read(call, IPC, "geometry", "panel", identifier) is None, f"{identifier} did not retire")
                print(f"PASS {slug} {side} panel opened and closed", flush=True)
        toggles = {}
        for slug in ("keep-awake", "dark-mode", "night-light"):
            changes = []
            def state():
                return read(call, IPC, "toggleState", slug)
            initial = state()
            for identifier in pairs[slug]:
                count = 3 if isinstance(initial, dict) and initial["available"] else 1 if isinstance(initial, dict) else 2
                for _ in range(count):
                    before = state()
                    if isinstance(before, dict) and not before["available"]:
                        self.click_control(call, "bar", identifier, None, f"{identifier}: release not observed",
                                           pressed=lambda: read(call, IPC, "barPressed", identifier))
                        require(state() == before, "Night Light changed without wlsunset")
                        after = state()
                    else:
                        self.click_control(call, "bar", identifier, lambda: state() != before,
                                           f"{identifier}: click had no backend effect")
                        after = state()
                    changes.append({"id": identifier, "before": before, "after": after})
                require(state() == initial, f"{identifier} did not restore the starting state")
            toggles[slug] = changes
            put_json(profile / "native-toggles.json", toggles)
        self.vpn_menu(profile, call, pairs["vpn"])
        until(lambda: read(call, IPC, "geometry", "bar", "ControlCenter"), "Control Center anchor missing")
        self.click_control(call, "bar", "ControlCenter", lambda: call(IPC, "controlCenterActive") == "true",
                           "Control Center did not open")
        fixture_input("move", 960, 700)
        cc_rows = {}
        for slug in SHORTCUTS:
            identifiers = [SHORTCUT_IDS[slug], pairs[slug][1]]
            pair = [until(lambda: (row := read(call, IPC, "geometry", "shortcut", identifier)) and row["visible"]
                          and row["width"] > 0 and row, f"missing shortcut {identifier}")
                    for identifier in identifiers]
            cc_rows[slug] = pair
            self.capture_pair(profile, call, slug, "shortcut", identifiers, pair)
        put_json(profile / "mounted-shortcuts.json", cc_rows)
        self.grab_screen(profile, "native-control-center")
        self.shortcut_controls(profile, call, pairs, cc_rows)
        require(call(IPC, "closeCorePanel", "controlCenterPanel") == "true", "Control Center did not close")
        put_json(profile / "sampling.json", read(call, IPC, "sampling"))

    def vpn_menu(self, profile, call, identifiers):
        put_json, require = self.driver.put_json, self.driver.require
        receipts = []
        for identifier in identifiers:
            menu = self.click_control(call, "bar", identifier, lambda: read(call, IPC, "vpnMenu", identifier),
                                      f"no owned VPN popup for {identifier}", button="right-button")
            receipts.append({"id": identifier, **menu})
            put_json(profile / "vpn-menu.json", receipts)
            require(vpn_rows_match(menu), f"VPN popup did not reflect live profiles and Settings: {menu}")
            self.grab_screen(profile, "vpn-menu-" + ("plugin" if identifier.startswith("plugin:") else "core"))
            self.click_control(call, "vpn-dismiss", identifier, lambda: read(call, IPC, "vpnMenu", identifier) is None,
                               f"VPN popup stayed open for {identifier}")
        print("PASS VPN right-click showed an owned menu with rows matching real profile availability", flush=True)

    def shortcut_controls(self, profile, call, pairs, rows):
        put_json, require = self.driver.put_json, self.driver.require
        state = read(call, IPC, "radios")
        airplane = rows["airplane-mode"]
        available = airplane_available(state)
        require(all(row["enabled"] == available for row in airplane), f"Airplane Mode availability: {state}, {airplane}")
        radio_receipt = {"before": state, "airplaneButtons": airplane, "afterDisabledClicks": [], "disabledClickReceipts": []}
        if not available:
            for identifier in (SHORTCUT_IDS["airplane-mode"], pairs["airplane-mode"][1]):
                receipt = self.click_control(call, "shortcut", identifier, None, f"No background click receipt for {identifier}",
                                             receipt=lambda: read(call, IPC, "controlCenterClickReceipt"))
                radio_receipt["disabledClickReceipts"].append({"id": identifier, **receipt})
                require(call(IPC, "controlCenterActive") == "true", f"Disabled {identifier} click closed Control Center")
                after = read(call, IPC, "radios")
                radio_receipt["afterDisabledClicks"].append(after)
                require(after == state, f"Disabled Airplane Mode click changed radio state: {state} -> {after}")
        put_json(profile / "radio-availability.json", radio_receipt)
        initial = read(call, IPC, "toggleState", "notifications")
        changes = []
        for identifier in (SHORTCUT_IDS["notifications"], pairs["notifications"][1]):
            for before in (initial, not initial):
                self.click_control(call, "shortcut", identifier,
                                   lambda: read(call, IPC, "toggleState", "notifications") is (not before),
                                   f"{identifier} right-click did not change Do Not Disturb", button="right-button")
                changes.append({"id": identifier, "before": before, "after": not before})
        put_json(profile / "notification-shortcuts.json", changes)
        print("PASS all seven shortcut pairs mounted; Notifications right-click changed and restored Do Not Disturb", flush=True)

    @staticmethod
    def mounted_bars(call, pairs):
        rows = {slug: [read(call, IPC, "geometry", "bar", identifier) for identifier in pair]
                for slug, pair in pairs.items()}
        return rows if all(all(pair) and pair[1].get("settingsReady") is True for pair in rows.values()) else None

    def capture_pair(self, profile, call, slug, role, identifiers, pair):
        for side, identifier, row in zip(("core", "plugin"), identifiers, pair, strict=True):
            if row["visible"] and row["width"] > 0:
                self.capture_item(profile, call, role, identifier, f"{slug}-{role}-{side}")

    def capture_item(self, profile, call, role, identifier, label):
        require, until = self.driver.require, self.driver.until
        require(call(IPC, "capture", role, identifier, str(profile / (label + ".png"))) == "true", f"cannot grab {label}")
        until(lambda: call("m9Examples", "captureStatus") == "saved", f"capture not saved: {label}")

    def grab_screen(self, profile, label):
        socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
        display = socket.name.split(".")[1]
        subprocess.run(["grim", "-o", "Virtual-1", str(profile / (label + ".png"))], check=True,
                       env=dict(os.environ, XDG_RUNTIME_DIR=str(socket.parent), WAYLAND_DISPLAY=display), timeout=10)

    def playground(self, profile, call, fullscreen_editor, capture):
        fixture_input, until = self.driver.fixture_input, self.driver.until
        put_json, require = self.driver.put_json, self.driver.require
        exact_draft_source = self.driver.exact_draft_source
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
            self.apply_network(profile, call, win)

    def native_width(self, call, key):
        from examples import native_panel_instance

        until, require = self.driver.until, self.driver.require
        instance = native_panel_instance(call, key, "unplaced")
        require(call("m9Examples", "nativePanel", key, "open", instance) == "true", "Network panel refused native open")
        row = until(lambda: read(call, IPC, "geometry", "panel", key), "Network native panel did not mount")
        require(call("m9Examples", "nativePanel", key, "close", instance) == "true", "Network panel refused native close")
        until(lambda: read(call, IPC, "geometry", "panel", key) is None, "Network panel stayed mounted")
        return row["preferredWidth"]

    def apply_network(self, profile, call, win):
        fixture_input, until = self.driver.fixture_input, self.driver.until
        put_json, require = self.driver.put_json, self.driver.require
        exact_draft_source = self.driver.exact_draft_source
        key, _, payload = self.entries["network"]
        file = "Panel.qml"
        source_id, plugin_id = key.split(":", 1)
        pattern = f"*/data/drafts/{plugin_id}-{source_id}/draft.json"
        require(not list((profile / "config/plugins").glob(pattern)), "unexpected Network draft before edit")

        def history():
            call("m9Editor", "applyFixtureHistory", key)
            return until(lambda: read(call, "m9Editor", "applyFixtureHistoryReceipt"), "Network history did not settle")

        def exact(source):
            return exact_draft_source(lambda name: read(call, "m9Editor", name), key, file, source)

        before = self.native_width(call, key)
        original = (payload / file).read_text()
        marker = "Math.round(440 * root.theme.uiScaleRatio)"
        require(original.count(marker) == 1, "Network preferred-width marker changed")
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
        require(call(IPC, "openSource", key, file) == "true", "could not select Network panel source")
        _, _, width, height = until(lambda: exact(original), "Network original source was not displayed")["boxes"][-1]
        require(width > 16 and height > 16, "Network source is too small for real input")
        self.click_control(call, "editor", "playgroundCodeViewport", lambda: (state := exact(original)) and state["sourceFocused"],
                           "source click did not focus Network editor")
        fixture_input("key", "ctrl-home")
        for _ in range(original.count("\n", 0, offset)):
            fixture_input("key", "down")
        fixture_input("key", "end")
        until(lambda: read(call, "m9Examples", "diagnosticGeometry")["cursor"] == offset,
              "QMP cursor did not reach the Network binding")
        for code in ("spc", "shift-equal", "spc", "3", "2"):
            fixture_input("key", code)
        until(lambda: (state := exact(edited)) and state["opened"].get("text") == edited,
              "Network QMP edit did not reach both the editor and document tab")
        journal = until(saved_draft, "Network edit did not reach the draft journal")
        draft = json.loads(journal.read_text())
        base = draft["base"]
        put_json(profile / "network-draft.json", draft)
        until(lambda: (rows := self.settled(call, key, self.manifest(payload)["entryPoints"])) and
              all(row["attempt"]["generation"] > generation for row in rows), "Network draft previews did not settle")
        require(self.native_width(call, key) == before, "unapplied Network draft changed the native width")
        until(lambda: (row := read(call, "m9Editor", "applyFixtureControl")) and row["enabled"],
              "Apply did not enable for the Network draft")
        self.click_control(call, "editor", "playgroundApply", lambda: not journal.exists(), "Apply did not clear the Network draft")
        applied = history()
        require(applied["ok"] and len(applied["value"]) >= 2 and applied["value"][0]["current"]
                and applied["value"][1]["commit"] == base, f"invalid Network Apply history: {applied}")
        after = self.native_width(call, key)
        require(after == before + 32, f"native Network width after Apply: {before} -> {after}")

        require((payload / file).read_text() == original, "Apply overwrote immutable installed Network bytes")
        put_json(profile / "network-apply.json", {"base": base, "applied": applied, "nativeWidths": [before, after]})
        print("PASS Network Playground Apply changed native width without changing installed bytes", flush=True)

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
        if "barWidget" in entries:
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
            if not (admission and row["file"] == entries[row["role"]] and
                    attempt["status"] == ("loaded" if admission["admitted"] else "static-refusal")):
                raise AssertionError(
                    f"{key} {row['role']} had an inconsistent or unsuccessful final attempt: {admission}, {attempt}")
        return islands

    def check_diagnostics(self, profile):
        errors = [line for line in (profile / "launch.log").read_text().splitlines()
                  if any(PREFIX + slug in line for slug in SLUGS) and re.search(r"\b(?:WARN|ERROR|CRITICAL)\b", line)]
        self.driver.require(not errors, f"cohort runtime diagnostics: {errors}")
