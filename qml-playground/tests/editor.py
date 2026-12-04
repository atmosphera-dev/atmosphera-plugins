#!/usr/bin/env python3
"""Cold window and picker checks in an owned plugin-overlay guest."""

import argparse
import binascii
import json
import os
import shutil
import struct
import subprocess
import time
import zlib
from pathlib import Path

from integration import ROOT, NAMES, fixture, put_json, require, setup

PICK_A_PIECE = ("Click any piece on the left: something on a bar, the calendar, a desktop widget. "
                "Its code opens here, and the piece changes as you type.")
ADD_A_PLUGIN = "Add an installed plugin to set up your workspace."
REFUSED_CONSTRUCTION = "M9_PREVIEW_REFUSED_PANEL_CONSTRUCTED"


def preview_image():
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", binascii.crc32(kind + data))

    pixels = b"\0" + b"\x7f\xb4\xe1" * 96
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 96, 54, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(pixels * 54)) + chunk(b"IEND", b""))


def command(*args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, timeout=5, **kwargs)


def until(check, what):
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        result = check()
        if result:
            return result
        time.sleep(.1)
    raise AssertionError(what)


def seed(profile, catalog, keys, preview=False):
    settings = profile / "config" / "plugins.json"
    state = json.loads(settings.read_text())
    inventory = json.loads((catalog / "registry.json").read_text())
    # Only the engine leg needs upstream upgrades. Match the editor fixture
    # catalog to its installed payloads so an unrelated update toast cannot cover it.
    for index, manifest in enumerate(inventory["plugins"]):
        plugin = manifest["id"]
        root = profile / "config" / "plugins" / keys[plugin]
        version = json.loads((root / ".versions.json").read_text())["active"]
        if manifest["version"] != version:
            shutil.copytree(root / version, catalog / plugin, dirs_exist_ok=True)
            inventory["plugins"][index] = json.loads((catalog / plugin / "manifest.json").read_text())
    prefix = keys[NAMES[0]].split(":")[0]
    rows = [("playground-example-clock", "Zebra Clock", False),
            ("playground-test-renderer", "Amber Renderer", True),
            ("playground-direct", "Direct Renderer", True),
            ("playground-uninstalled", "Uninstalled Renderer", False)]
    for plugin, name, enabled in rows:
        direct = plugin == "playground-direct"
        key = plugin if direct else f"{prefix}:{plugin}"
        installed = plugin != "playground-uninstalled"
        if direct:
            folder = profile / "config" / "plugins" / key / "1.0.0"
            manifest = json.loads((folder / "manifest.json").read_text())
        else:
            folder = catalog / plugin
            manifest = fixture(folder, plugin, "1.0.0")
        manifest["entryPoints"]["panel"] = "SpecialPanel.qml"
        manifest["name"] = name
        put_json(folder / "manifest.json", manifest)
        panel = "import QtQuick\nItem { property var pluginApi }\n"
        if preview and plugin == "playground-test-renderer":
            panel = ("import QtQuick\nimport Quickshell.Io as IO\n"
                     "Item {\n  property var pluginApi\n  IO.Process { running: false }\n"
                     f'  Component.onCompleted: console.info("{REFUSED_CONSTRUCTION}")\n}}\n')
        (folder / "SpecialPanel.qml").write_text(panel)
        (folder / "preview.png").write_bytes(preview_image())
        if direct:
            continue
        inventory["plugins"].append(manifest)
        if installed:
            dest = profile / "config" / "plugins" / key
            shutil.copytree(folder, dest / "1.0.0")
            put_json(dest / ".versions.json", {"active": "1.0.0", "previous": None})
            state["states"][key] = {"enabled": enabled, "sourceUrl": catalog.as_uri()}
    put_json(settings, state)
    put_json(catalog / "registry.json", inventory)


def installed_state(profile):
    root = profile / "config"
    return (json.loads((root / "plugins.json").read_text())["states"],
             sorted(str(path.relative_to(root)) for path in (root / "plugins").glob("*/.versions.json")))


def seed_editor_preferences(profile):
    # The editor belongs to an existing shell session. A release changelog
    # takes exclusive keyboard input and is not part of this user's route.
    put_json(profile / "config" / "settings" / "general.json", {"showChangelogOnStartup": False})


def install_fixture_icons(profile, shell):
    pack = shell / "builtin" / "plugins" / "atmosphera-icons"
    manifest = json.loads((pack / "manifest.json").read_text())
    key, version = manifest["id"], manifest["version"]
    config = profile / "config"
    destination = config / "plugins" / key
    shutil.copytree(pack, destination / version)
    put_json(destination / ".versions.json", {"active": version, "previous": None})
    settings = config / "plugins.json"
    state = json.loads(settings.read_text())
    state["states"][key] = {"enabled": True, "sourceUrl": None}
    put_json(settings, state)
    return key


def has_rows(rows, expected):
    return (isinstance(rows, list) and len(rows) == len(expected)
            and all(row[:3] == [name, status, 1] and isinstance(row[3], (float, int)) and row[3] > 0
                    for row, (name, status) in zip(rows, expected)))  # Image.Ready


def require_no_picker_warnings(log):
    warnings = [line for line in log.read_text().splitlines() if "WARN" in line and "Widgets/NButton.qml" in line]
    require(not warnings, f"picker close/teardown warned: {warnings}")


def check_edges(boxes):
    top, left, canvas, right, bottom = (boxes[key] for key in ("TopBar", "LeftBar", "Canvas", "RightBar", "BottomBar"))
    x, y, width, height = range(4)
    require(all(box[width] > 0 and box[height] > 0 for box in boxes.values()), f"empty layout region: {boxes}")
    joins = [(top[x], left[x]), (top[x], bottom[x]), (top[width], bottom[width]),
             (left[x] + left[width], canvas[x]), (canvas[x] + canvas[width], right[x]),
             (right[x] + right[width], top[x] + top[width]), (top[y] + top[height], canvas[y]),
             (left[y], canvas[y]), (right[y], canvas[y]), (left[height], canvas[height]),
             (right[height], canvas[height]), (canvas[y] + canvas[height], bottom[y]),
             (top[height], bottom[height]), (left[width], right[width])]
    require(all(abs(a - b) <= 1 for a, b in joins), f"frame edges do not meet or oppose evenly: {boxes}")


def run(args):
    profile = args.output
    catalog, keys, _, _ = setup(profile, args.shell, args.catalog / "qml-playground")
    seed(profile, catalog, keys, preview=args.case == "preview")
    seed_editor_preferences(profile)
    owner = keys[NAMES[0]]
    shell = profile / "shell"
    icon_key = install_fixture_icons(profile, shell)
    entry = shell / "shell.qml"
    src = entry.read_text()
    mains = " && ".join(f"main({json.dumps(keys[name])})" for name in NAMES[1:])
    probe = (Path(__file__).with_name("editor-probe.inc").read_text()
             .replace("@OWNER@", owner).replace("@ENGINE_MAINS@", mains))
    require(src.count("ShellRoot {") == 1, "test needs one ShellRoot")
    entry.write_text(src.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\nimport qs.Services.Plugins\nimport qs.Services.UI\n", 1)
                     .replace("ShellRoot {", "ShellRoot {\n" + probe, 1))
    (profile / "config" / "colorschemes").mkdir()
    socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
    env = dict(os.environ, HOME=str(profile / "home"), XDG_CONFIG_HOME=str(profile / "home" / ".config"),
               XDG_RUNTIME_DIR=str(profile / "r"), XDG_CACHE_HOME=str(profile / "cache"),
               XDG_DATA_HOME=str(profile / "data"),
               XDG_STATE_HOME=str(profile / "state"), NIRI_SOCKET=str(socket),
               WAYLAND_DISPLAY=str(socket.parent / socket.name.split(".")[1]), QT_QPA_PLATFORM="wayland",
               ATMOSPHERA_CONFIG_DIR=str(profile / "config"), ATMOSPHERA_CACHE_DIR=str(profile / "cache"),
               ATMOSPHERA_STATE_DIR=str(profile / "state"), ATMOSPHERA_UPGRADELOG_URL="http://127.0.0.1:9")
    qs = ["qs", "--no-color", "-p", str(shell)]

    def ipc(*parts):
        result = command(*qs, "ipc", *parts, env=env)
        with (profile / "ipc.log").open("a") as log:
            print(parts, result.returncode, repr(result.stdout), repr(result.stderr), file=log)
        return result

    def call(*parts):
        result = ipc("call", *parts)
        return result.stdout.strip() if result.returncode == 0 else None

    def windows(title="Playground"):
        return [row for row in json.loads(command("niri", "msg", "-j", "windows", env=env, check=True).stdout)
                if row["title"] == title]

    def action(name, win, *more):
        command("niri", "msg", "action", name, "--id", str(win), *more, env=env, check=True)

    def probe_json(name):
        return json.loads(call("m9Editor", name) or "null")

    capture_failures = []

    def capture(name, win, title="Playground"):
        if not args.capture:
            return
        previous = None
        unchanged_since = None
        saw_foreground = False

        def settled_frame():
            nonlocal previous, unchanged_since, saw_foreground
            if not any(row["id"] == win and row["is_focused"] for row in windows(title)):
                previous = unchanged_since = None
                return None
            saw_foreground = True
            png = subprocess.run(["grim", "-"], env=env, check=True, capture_output=True, timeout=5).stdout
            pixels = subprocess.run(["magick", "png:-", "ppm:-"], input=png, env=env, check=True,
                                    capture_output=True, timeout=5).stdout
            now = time.monotonic()
            if pixels != previous:
                previous, unchanged_since = pixels, now
            elif now - unchanged_since >= .3:
                return png
            return None

        try:
            png = until(settled_frame, name)
        except (AssertionError, subprocess.SubprocessError) as error:
            detail = ("foreground observed but no stable capture" if saw_foreground
                      else "no compositor foreground observed")
            message = f"{name}: {detail} ({error})"
            capture_failures.append(message)
            print(f"CAPTURE FAIL {message}")
            return
        (profile / f"{name}.png").write_bytes(png)
        print(f"CAPTURE {name}: stable foreground pixels for window {win}")

    def geometry(label, condition=lambda boxes: True):
        def measure():
            boxes = probe_json("geometry")
            return boxes if boxes and condition(boxes) else None

        boxes = until(measure, f"{label} geometry was not reported")
        print(f"GEOMETRY {label}: {json.dumps(boxes)}")
        check_edges(boxes)
        return boxes

    def pill_geometry(state, *, hovered=False, down=False, focused=False):
        def sample():
            data = probe_json("pillGeometry")
            if not data or (data["hovered"], data["down"], data["focused"]) != (hovered, down, focused):
                return None
            _, _, width, height = data["pill"]
            x, y, w, h = data["label"]
            icon = data["icon"]
            if bool(icon) != (hovered or down or focused) or min(w, h) <= 0:
                return None
            padding = data["padding"]
            vertical = abs(y + h / 2 - height / 2) <= 1 and min(y, height - y - h) > 0
            right = width - x - w
            if icon:
                ix, iy, iw, ih = icon
                vertical &= abs(iy + ih / 2 - height / 2) <= 1 and min(iy, height - iy - ih) > 0
                if min(iw, ih) <= 0 or ix - x - w < padding - 1:
                    return None
                right = width - ix - iw
            return data if (vertical and abs(x - padding) <= 1 and abs(right - padding) <= 1
                            and data["lineCount"] == 1) else None

        boxes = until(sample, f"pill not centered with one line and even padding in {state}")
        print(f"PILL {state}: {json.dumps(boxes)}")
        return boxes

    log = profile / "launch.log"
    with log.open("w") as handle:
        process = subprocess.Popen([*qs, "-n"], env=env, stdout=handle, stderr=subprocess.STDOUT)
        try:
            until(lambda: "Configuration Loaded" in log.read_text() and call("m9Editor", "readiness") == "ready",
                  "cold shell/engine did not become ready")
            until(lambda: f"Registered icon set: {icon_key}\n" in log.read_text()
                  and call("m9Editor", "iconsReady") == "true", "fixture icon pack was not registered by the shell")
            require(call("m9Editor", "startupPreferences") == "true", "editor fixture loaded startup prompt defaults")
            result = ipc("call", "plugin:qml-playground", "toggle")
            if args.case == "preview":
                require(result.returncode == 0, result.stderr)
                win = until(windows, "no normal Playground toplevel appeared")[0]["id"]
                action("focus-window", win)
                action("fullscreen-window", win)
                until(lambda: call("m9Editor", "fullscreen") == "true", "preview capture window is not fullscreen")
                check_preview(args, call, probe_json, win, capture)
                require(not capture_failures, "; ".join(capture_failures))
                return
            if args.expect == "red":
                targets = ipc("show")
                lines = targets.stdout.splitlines()
                require(targets.returncode == 0 and "target m9Editor" in lines, "IPC inventory unavailable")
                require(result.returncode == 0 and result.stdout.strip() == "Target not found."
                        and "target plugin:qml-playground" not in lines and not windows(),
                        "unchanged payload did not prove absence of the editor IPC target and window")
                print("PASS red: Main window action is missing")
                return
            require(result.returncode == 0, result.stderr)
            first = until(windows, "no normal Playground toplevel appeared")
            require(len(first) == 1 and call("m9Editor", "fullscreen") == "false", "expected one normal window")
            win = first[0]["id"]
            before = installed_state(profile)
            normal = geometry("normal")
            capture("window-normal", win)
            action("fullscreen-window", win)
            until(lambda: call("m9Editor", "fullscreen") == "true", "compositor fullscreen did not reach the window")
            require([row["id"] for row in windows()] == [win], "fullscreen created a second window")
            full = geometry("fullscreen", lambda boxes: boxes["TitleBand"][2] > normal["TitleBand"][2])
            capture("window-fullscreen", win)
            action("fullscreen-window", win)
            until(lambda: call("m9Editor", "fullscreen") == "false", "did not return to normal")
            if not windows()[0]["is_floating"]:
                action("toggle-window-floating", win)
            action("set-window-width", win, "900")
            action("set-window-height", win, "560")
            geometry("smaller normal", lambda boxes: boxes["TitleBand"][2] < full["TitleBand"][2]
                     and boxes["TitleBand"][2] < normal["TitleBand"][2]
                     and boxes["Workspace"][3] < normal["Workspace"][3])
            picker = call("m9Editor", "picker")
            require(picker == "PASS", f"picker model did not meet installed eligibility/order: {picker}")
            expected = [("Zebra Clock", "Example / Disabled"), ("Amber Renderer", "")]
            action("focus-window", win)
            until(lambda: any(row["is_focused"] for row in windows()), "editor did not take compositor focus")
            command("wtype", "-k", "Tab", env=env, check=True)
            until(lambda: call("m9Editor", "addFocused") == "true", "Tab did not reach the editor's Add button")
            # Open from real user input so the Wayland activation request has a seat serial.
            command("wtype", "-k", "space", env=env, check=True)
            shown = until(lambda: windows("Add a plugin"), "no Add a plugin toplevel")
            require(len(shown) == 1, "picker has more than one toplevel")
            until(lambda: has_rows(probe_json("rows"), expected), "real picker rows/previews not rendered in order")
            until(lambda: any(row["id"] == shown[0]["id"] and row["is_focused"] for row in windows("Add a plugin")),
                  "picker did not take compositor focus on open")
            until(lambda: call("m9Editor", "searchFocused") == "true", "picker search did not receive focus")
            capture("window-picker", shown[0]["id"], "Add a plugin")
            require(call("m9Editor", "searchText") == "", "picker search did not open empty")
            command("wtype", "zEbRa", env=env, check=True)
            until(lambda: call("m9Editor", "searchText") == "zEbRa", "keystrokes did not reach the native search field")
            until(lambda: has_rows(probe_json("rows"), expected[:1]), "typing did not filter the visible picker")
            print("PASS picker input: native zEbRa lands in the search field and filters the rendered rows")
            require(call("m9Editor", "choose") == "true", "no visible, enabled Add button")
            until(lambda: not windows("Add a plugin") and call("m9Editor", "pill") == "Zebra Clock",
                  "the picker closed without adding the Zebra Clock pill")
            until(lambda: call("m9Editor", "pickerReleased") == "true", "choosing retained picker rows")
            require(call("m9Editor", "targetUnchanged") == "true" and installed_state(profile) == before,
                    "adding a workspace pill changed installed/native state")
            require(call("m9Editor", "openPicker") == "true", "could not reopen picker")
            until(lambda: windows("Add a plugin") and has_rows(probe_json("rows"), expected[1:]),
                  "already-added plugin was not excluded")
            require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "toggle failed to close")
            until(lambda: not windows() and not windows("Add a plugin"), "editor or picker did not close")
            until(lambda: call("m9Editor", "pickerReleased") == "true", "closing the editor retained picker rows")
            require_no_picker_warnings(log)
            require(call("m9Editor", "sameEngine") == "true", "closing retired or duplicated the engine")
            require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "toggle failed to reopen")
            until(lambda: len(windows()) == 1 and call("m9Editor", "pill") == "Zebra Clock",
                  "reopening lost the workspace or added an editor")
            require(call("m9Editor", "sameEngine") == "true", "reopening replaced the engine")
            require(call("m9Editor", "openPicker") == "true", "could not reopen picker for releaseRows")
            until(lambda: has_rows(probe_json("rows"), expected[1:]), "releaseRows had no rendered delegates to test")
            require(call("m9Editor", "releasePickerRows") == "true", "releaseRows did not clear state idempotently")
            until(lambda: probe_json("rows") == [], "releaseRows did not drop delegates")
            print("PASS releaseRows: idempotent and removes rows without hiding the picker")
            require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "reopened editor did not toggle")
            until(lambda: not windows(), "editor remained open before the saved action")
            require(ipc("call", "plugin", "togglePanel", owner).returncode == 0, "saved panel action failed")
            until(lambda: call("m9Editor", "panelOpen") == "true", "saved panel route no longer opens the panel")
            require(not windows(), "saved panel action opened a second editor")
            print("PASS window: normal and fullscreen frame, rendered searchable picker, isolated Add, same owner on reopen and saved panel")
        finally:
            try:
                require(ipc("call", "m9Editor", "quit").returncode == 0, "fixture quit failed")
            finally:
                require(process.wait(timeout=20) == 0, "fixture shell did not join cleanly")
                print("JOINED")
                if args.case == "preview":
                    require(REFUSED_CONSTRUCTION not in log.read_text(), "refused panel was constructed")
                    print("PASS preview: refused panel completion marker absent through joined quit")
        if args.expect == "green":
            require_no_picker_warnings(log)
            print("PASS picker teardown: rows released on close and no NButton warnings through joined quit")
            require(not capture_failures, "; ".join(capture_failures))


def check_preview(args, call, probe_json, win, capture):
    require(call("m9Editor", "heroSubtitle") == ADD_A_PLUGIN, "empty workspace did not invite Add")
    capture("preview-no-plugin", win)
    require(call("m9Editor", "addFixturePlugin", "Zebra Clock") == "true", "could not add installed fixture")
    subtitle = call("m9Editor", "heroSubtitle")
    capture("preview-plugin-added", win)
    require(call("m9Editor", "inspectFixtures") == "true", "could not start fixture inspections")
    receipts = until(lambda: probe_json("inspectionResults"), "inspections did not settle")
    if args.expect == "red":
        require(subtitle == ADD_A_PLUGIN and receipts == ["missing"],
                f"unchanged payload did not reach missing admission and wrong-copy assertions: {subtitle}, {receipts}")
        print("PASS red: added plugin still gets no-plugin copy and Backend exposes no admission")
        return
    require(subtitle == PICK_A_PIECE, f"wrong subtitle when a plugin is added: {subtitle}")
    decisions = [(admitted, reason, file) for admitted, reason, file, _ in receipts]
    require(decisions == [(True, "", ""), (False, "process", "SpecialPanel.qml"), (True, "", "")],
            f"unexpected admission receipts: {receipts}")
    generations = [row[3] for row in receipts]
    require(all(type(value) is int and value > 0 for value in generations)
            and len(set(generations)) == len(generations) and generations[0] < generations[2],
            f"inspections did not produce fresh Command generations: {generations}")
    print(f"PASS preview receipts: {receipts}")
    print("PASS preview: actual Backend/Command inspects applied bytes before any preview; hero follows workspace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("shell", "catalog", "output"):
        parser.add_argument(f"--{name}", type=lambda path: Path(path).resolve(), required=True)
    parser.add_argument("--guest-uuid", required=True)
    parser.add_argument("--case", choices=("window", "preview"), default="window")
    parser.add_argument("--expect", choices=("red", "green"), required=True)
    parser.add_argument("--capture", action="store_true", help="capture guest frames under --output")
    args = parser.parse_args()
    require(Path.cwd() == ROOT and Path(os.environ["TMPDIR"]) == ROOT / "tmp", "wrong guest workspace")
    require(command("id", "-un", check=True).stdout.strip() == "tester", "wrong guest account")
    dmi = command("sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid", check=True).stdout.strip()
    require(dmi == args.guest_uuid, "wrong guest identity")
    require(args.output.is_relative_to(ROOT / "runs"), "output must be in the guest runs directory")
    args.output.mkdir(mode=0o700)
    run(args)


if __name__ == "__main__":
    main()
