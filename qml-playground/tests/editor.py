#!/usr/bin/env python3
"""Cold window and picker checks in an owned plugin-overlay guest."""

import argparse
import binascii
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zlib
from collections import Counter
from contextlib import contextmanager
from pathlib import Path
from urllib.parse import unquote, urlsplit

from integration import ROOT, NAMES, fixture, put_json, require, setup

PICK_A_PIECE = ("Click any piece on the left: something on a bar, the calendar, a desktop widget. "
                "Its code opens here, and the piece changes as you type.")
ADD_A_PLUGIN = "Add an installed plugin to set up your workspace."
REFUSED_CONSTRUCTION = "M9_PREVIEW_REFUSED_PANEL_CONSTRUCTED"
ADMITTED_CONSTRUCTION = "M9_PREVIEW_ADMITTED_PANEL_CONSTRUCTED"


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


def ensure_settings_fullscreen(win, action, call):
    def fullscreen():
        return call("m9Examples", "settingsFullscreen") == "true"

    if not fullscreen():
        action("fullscreen-window", win)
        until(fullscreen, "bar Settings did not go fullscreen")
    return win


def workspace_fixture(folder, manifest, clock):
    entries = manifest["entryPoints"]
    entries["barWidget"] = "EdgePiece.qml"
    entries["desktopWidget" if clock else "controlCenterWidget"] = "LoosePiece.qml"
    for path, text, width, height in (
        (entries["barWidget"], "09:41" if clock else "18 degrees", 76, 25),
        (entries["panel"], "Calendar" if clock else "Forecast", 246 if clock else 212, 166 if clock else 120),
        ("LoosePiece.qml", "09:41" if clock else "Weather", 176 if clock else 130, 84 if clock else 68),
    ):
        bar = path == entries["barWidget"]
        edge = ('readonly property bool vertical: pluginApi?.layoutFor(piece)?.barIsVertical ?? false'
                if bar else 'readonly property bool vertical: false')
        (folder / path).write_text(f'''import QtQuick
Rectangle {{
  id: piece
  objectName: "m9WorkspacePiece"
  property var pluginApi
  readonly property url sourceFile: Qt.resolvedUrl({json.dumps(path)})
  Component.onDestruction: console.info("m9-workspace-piece-destroyed " + sourceFile)
  {edge}
  implicitWidth: vertical ? {height} : {width}
  implicitHeight: vertical ? {width} : {height}
  radius: 8
  color: "{'#282d35' if clock else '#293341'}"
  Text {{
    anchors.centerIn: parent
    rotation: piece.vertical ? 90 : 0
    text: {json.dumps(text)}
    color: "#f5f5f7"
    font.pixelSize: 13
  }}
}}
''')


def seed(profile, catalog, keys, preview=False, live_preview=False, workspace=False):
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
        if live_preview and plugin == "playground-example-clock":
            panel = ("import QtQuick\nimport Quickshell.Io\nRectangle {\n  id: panel\n  property var pluginApi\n"
                     '  objectName: "m9AdmittedPanel"\n  implicitWidth: 184\n  implicitHeight: 112\n'
                     '  color: "#ba187c"\n  Text { anchors.centerIn: parent; text: "Fixture calendar"; color: "white" }\n'
                     '  readonly property string previewSource: Qt.resolvedUrl("SpecialPanel.qml").toString()\n'
                     '  FileView { id: probe; path: decodeURIComponent(panel.previewSource.slice("file://".length)); '
                     'preload: false; blockAllReads: true; printErrors: false }\n'
                     f'  Component.onCompleted: console.info("{ADMITTED_CONSTRUCTION} " + panel.previewSource)\n'
                     '  Component.onDestruction: console.info("m9-preview-content-destroyed " + panel.previewSource + " " + (probe.text().length > 0))\n}\n')
        (folder / "SpecialPanel.qml").write_text(panel)
        if workspace and plugin in ("playground-example-clock", "playground-test-renderer"):
            workspace_fixture(folder, manifest, plugin == "playground-example-clock")
            put_json(folder / "manifest.json", manifest)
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
    top, left, middle, right, bottom = (boxes[key] for key in ("TopBar", "LeftBar", "CenterColumn", "RightBar", "BottomBar"))
    strip, canvas = boxes["NoticeStrip"], boxes["Canvas"]
    x, y, width, height = range(4)
    require(all(box[width] > 0 and box[height] > 0 for box in boxes.values()), f"empty layout region: {boxes}")
    joins = [(top[x], left[x]), (top[x], bottom[x]), (top[width], bottom[width]),
             (left[x] + left[width], middle[x]), (middle[x] + middle[width], right[x]),
             (right[x] + right[width], top[x] + top[width]), (top[y] + top[height], middle[y]),
             (left[y], middle[y]), (right[y], middle[y]), (left[height], middle[height]),
             (right[height], middle[height]), (middle[y] + middle[height], bottom[y]),
             (strip[x], middle[x]), (canvas[x], middle[x]), (strip[width], middle[width]),
             (canvas[width], middle[width]), (strip[y], middle[y]), (strip[y] + strip[height], canvas[y]),
             (canvas[y] + canvas[height], middle[y] + middle[height]),
             (top[height], bottom[height]), (left[width], right[width])]
    require(all(abs(a - b) <= 1 for a, b in joins), f"frame edges do not meet or oppose evenly: {boxes}")


def check_installed_version_label(profile, probe_json, version, catalog_version):
    def measured_version():
        row = probe_json("installedVersionLabel")
        return row if row and row["title"] and row["label"] else None

    label = until(measured_version, "no visible installed version label")
    title, box = label["title"], label["label"]
    require(label["text"] == f"v{version}" and label["accessibleName"] == f"QML Playground version {version}",
            f"title bar did not use installed manifest version {version}: {label}")
    require(label["lineCount"] == 1 and abs(box[0] - title[0] - title[2] - label["gap"]) <= 1
            and abs(box[1] + box[3] / 2 - title[1] - title[3] / 2) <= 1,
            f"version label is not a single line centered beside the title: {label}")
    put_json(profile / "installed-version-label.json", label)
    print(f"PASS title bar: installed {version}, catalog {catalog_version}, title and version share a centerline")


def run(args):
    profile = args.output
    catalog, keys, _, _ = setup(profile, args.shell, args.catalog / "qml-playground")
    live = args.case in ("live-preview", "code-tabs", "files", "drafts", "apply", "syntax", "drawer-dismissal")
    preview = live or args.case == "preview"
    if args.case == "examples":
        import examples

        if args.example_seed:
            example_seed = examples.seed(profile, catalog, keys[NAMES[0]], args.catalog, args.example)
        else:
            examples.stage(profile, catalog, args.catalog)
    else:
        seed(profile, catalog, keys, preview=preview, live_preview=live, workspace=args.case in ("workspace", "focus"))
        if args.picker_previews:
            missing = picker_preview_path(profile, keys[NAMES[0]], "playground-test-renderer")
            missing.unlink()
    seed_editor_preferences(profile)
    owner = keys[NAMES[0]]
    if args.installed_version_label:
        installed = profile / "config" / "plugins" / owner
        active = json.loads((installed / ".versions.json").read_text())["active"]
        version = json.loads((installed / active / "manifest.json").read_text())["version"]
        registry = catalog / "registry.json"
        inventory = json.loads(registry.read_text())
        catalog_entry = next(row for row in inventory["plugins"] if row["id"] == NAMES[0])
        catalog_entry["version"] = "0.0.1"
        require(catalog_entry["version"] != version, "fixture needs a different registry version")
        put_json(registry, inventory)
    shell = profile / "shell"
    icon_key = install_fixture_icons(profile, shell)
    entry = shell / "shell.qml"
    src = entry.read_text()
    mains = " && ".join(f"main({json.dumps(keys[name])})" for name in NAMES[1:])
    probe = (Path(__file__).with_name("editor-probe.inc").read_text()
             .replace("@OWNER@", owner).replace("@ENGINE_MAINS@", mains))
    if args.case == "examples":
        probe += examples.probe()
        if not args.example_seed:
            probe += examples.install_settings_probe(shell)
    if live:
        preview_js = Path(__file__).with_name("Preview.js")
        if not preview_js.is_file():
            preview_js = Path(__file__).parents[1] / "Preview.js"
        shutil.copyfile(preview_js, shell / "M9Preview.js")
        markers = preview_js.parent / "editor" / "SourceMarkers.js"
        if markers.is_file():
            (shell / "editor").mkdir(exist_ok=True)
            shutil.copyfile(markers, shell / "editor" / markers.name)
    else:
        probe = probe[:probe.index("    function previewUnits():")] + probe[probe.index("    function livePreview():"):]
    require(src.count("ShellRoot {") == 1, "test needs one ShellRoot")
    imports = 'import "M9Preview.js" as M9Preview\n' if live else ""
    files_green = args.case == "files" and args.expect == "green"
    drafts_green = args.case == "drafts" and args.expect == "green"
    if drafts_green:
        units = Path(__file__).with_name("Drafts.js")
        if not units.is_file():
            units = Path(__file__).parents[1] / "editor" / "Drafts.js"
        shutil.copyfile(units, shell / "M9Drafts.js")
        imports += 'import "M9Drafts.js" as M9Drafts\n'
    else:
        probe = probe[:probe.index("    function draftUnits():")] + probe[probe.index("    function filesUnits():"):]
    if not files_green:
        probe = probe[:probe.index("    function filesUnits():")] + probe[probe.index("    function documentUnits():"):]
    if args.case == "code-tabs" or files_green or drafts_green:
        units = Path(__file__).with_name("Documents.js")
        if not units.is_file():
            units = Path(__file__).parents[1] / "editor" / "Documents.js"
        shutil.copyfile(units, shell / "M9Documents.js")
        imports += 'import "M9Documents.js" as M9Documents\n'
    else:
        probe = probe[:probe.index("    function documentUnits():")] + probe[probe.index("    function startupPreferences():"):]
    if files_green:
        units = Path(__file__).with_name("EditorFiles.js")
        if not units.is_file():
            units = Path(__file__).parents[1] / "EditorFiles.js"
        shutil.copyfile(units, shell / "M9EditorFiles.js")
        imports += 'import "M9EditorFiles.js" as M9EditorFiles\n'
    entry.write_text(src.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\nimport qs.Services.Plugins\nimport qs.Services.UI\n" + imports, 1)
                     .replace("ShellRoot {", "ShellRoot {\n" + probe, 1))
    (profile / "config" / "colorschemes").mkdir()
    socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
    env = dict(os.environ, HOME=str(profile / "home"), XDG_CONFIG_HOME=str(profile / "home" / ".config"),
                XDG_CACHE_HOME=str(profile / "cache"),
               XDG_DATA_HOME=str(profile / "data"),
               XDG_STATE_HOME=str(profile / "state"), NIRI_SOCKET=str(socket),
               WAYLAND_DISPLAY=str(socket.parent / socket.name.split(".")[1]), QT_QPA_PLATFORM="wayland",
               ATMOSPHERA_CONFIG_DIR=str(profile / "config"), ATMOSPHERA_CACHE_DIR=str(profile / "cache"),
               ATMOSPHERA_STATE_DIR=str(profile / "state"), ATMOSPHERA_UPGRADELOG_URL="http://127.0.0.1:9")
    qs = ["qs", "--no-color", "-p", str(shell)]
    launch_qs = qs
    if args.syntax_mask:
        # Keep the fixture's sudo identity check, input relay and compositor
        # queries outside the mount namespace. Preserve the guest's mounts,
        # including working device nodes; only the QML import is overlaid.
        launch_qs = ["bwrap", "--die-with-parent", "--dev-bind", "/", "/",
                      "--ro-bind", str(args.syntax_mask), "/usr/lib/qt6/qml/org/kde/syntaxhighlighting", "--", *qs]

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

    @contextmanager
    def launch(log):
        # Quickshell appends its instance path below XDG_RUNTIME_DIR; the
        # long evidence/profile name must not consume the UNIX socket budget.
        runtime = tempfile.mkdtemp(prefix="q.", dir=ROOT / "tmp")
        previous_runtime = env.get("XDG_RUNTIME_DIR")
        env["XDG_RUNTIME_DIR"] = runtime
        process = None
        print(f"FIXTURE IPC runtime: {runtime}")
        try:
            with log.open("w") as handle:
                process = subprocess.Popen([*launch_qs, "-n"], env=env, stdout=handle, stderr=subprocess.STDOUT)
                try:
                    yield process.pid
                finally:
                    try:
                        require(ipc("call", "m9Editor", "quit").returncode == 0, "fixture quit failed")
                    finally:
                        require(process.wait(timeout=20) == 0, "fixture shell did not join cleanly")
                        print("JOINED")
                        if preview:
                            require(REFUSED_CONSTRUCTION not in log.read_text(), "refused panel was constructed")
                            print("PASS preview: refused panel completion marker absent through joined quit")
        finally:
            if previous_runtime is None:
                del env["XDG_RUNTIME_DIR"]
            else:
                env["XDG_RUNTIME_DIR"] = previous_runtime
            if process is None or process.poll() is not None:
                shutil.rmtree(runtime)
                print(f"REMOVED fixture IPC runtime: {runtime}")

    def cold_ready(log):
        until(lambda: "Configuration Loaded" in log.read_text() and call("m9Editor", "readiness") == "ready",
              "cold shell/engine did not become ready")
        until(lambda: f"Registered icon set: {icon_key}\n" in log.read_text()
              and call("m9Editor", "iconsReady") == "true", "fixture icon pack was not registered by the shell")
        require(call("m9Editor", "startupPreferences") == "true", "editor fixture loaded startup prompt defaults")

    def wait_fullscreen_focus(win):
        last = None

        def committed_fullscreen():
            nonlocal last
            last = json.loads(command("niri", "msg", "-j", "focused-window", env=env, check=True).stdout)
            return last if last and last["id"] == win and last["title"] == "Playground" and last["is_focused"] \
                and last["layout"]["window_size"] == [1920, 1080] else None

        try:
            window = until(committed_fullscreen, "niri did not commit the focused 1920x1080 editor")
        except AssertionError:
            print(f"NIRI last focused window: {last}")
            raise
        print(f"NIRI focused window: id={win} size={window['layout']['window_size']}")

    def require_window_size_button(maximized):
        icon, label = ("copy", "Restore") if maximized else ("square", "Maximize")
        control = probe_json("editorMaximizeControl")
        require(control is not None, "Playground has no Maximize/Restore button")
        require(control["box"] and (control["icon"], control["label"]) == (icon, label),
                f"expected a visible {label} button with icon {icon}, got {control}")

    def compositor_width(win):
        return next((row["layout"]["window_size"][0] for row in windows() if row["id"] == win), 0)

    def width_matching(win, predicate):
        width = compositor_width(win)
        return width if width > 0 and predicate(width) else None

    def exercise_window_size_button(win):
        require_window_size_button(True)
        width = until(lambda: compositor_width(win), "compositor did not commit the opening width")
        require(call("m9Editor", "clickEditorMaximize") == "true", "Restore could not be clicked")
        until(lambda: call("m9Editor", "editorMaximized") == "false", "Restore did not un-maximize")
        restored = until(lambda: width_matching(win, lambda value: value < width),
                         "compositor did not commit the restored width")
        require_window_size_button(False)
        require(call("m9Editor", "clickEditorMaximize") == "true", "Maximize could not be clicked")
        until(lambda: call("m9Editor", "editorMaximized") == "true", "Maximize did not maximize")
        until(lambda: width_matching(win, lambda value: value > restored),
              "compositor did not commit the maximized width again")
        require_window_size_button(True)
        print("PASS window: Restore and Maximize each show the correct icon and label and toggle the window")

    def exercise_window_size_fullscreen(win):
        action("fullscreen-window", win)
        until(lambda: call("m9Editor", "fullscreen") == "true", "compositor fullscreen did not reach the window")
        control = probe_json("editorMaximizeControl")
        require(control is not None and control["box"] is None, "window size button is not hidden in fullscreen")
        action("fullscreen-window", win)
        until(lambda: call("m9Editor", "fullscreen") == "false" and call("m9Editor", "editorMaximized") == "true",
              "leaving fullscreen did not restore maximization")
        require_window_size_button(True)
        print("PASS window: fullscreen hides the size button and exiting fullscreen restores it")

    def fullscreen_editor():
        require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "editor toggle failed")
        win = until(windows, "no normal Playground toplevel appeared")[0]["id"]
        action("focus-window", win)
        if call("m9Editor", "fullscreen") != "true":
            action("fullscreen-window", win)
        until(lambda: call("m9Editor", "fullscreen") == "true", "preview capture window is not fullscreen")
        if args.case == "syntax" or args.example_diagnostics:
            wait_fullscreen_focus(win)
        return win

    def fullscreen_settings():
        win = until(lambda: next((row["id"] for row in windows("Atmosphera") if row["is_focused"]), None),
                    "no focused Settings window")
        return ensure_settings_fullscreen(win, action, call)

    def recover_after_join(first_pid, recovery):
        key, file, expected, journal, contents, originals, before = recovery
        require(not windows() and journal.read_bytes() == contents, "joined quit altered the unapplied journal")
        log = profile / "restart.log"
        with launch(log) as pid:
            require(pid != first_pid, "recovery did not launch a fresh shell process")
            cold_ready(log)
            win = fullscreen_editor()
            require(call("m9Editor", "addFixturePlugin", "Zebra Clock") == "true", "recovery could not add the plugin")
            current = until(lambda: probe_json("watchPreview"), "recovered draft did not mount a preview")
            restored = open_draft_source(call, probe_json, key, file, expected)
            require(not restored["readOnly"] and journal.read_bytes() == contents, "restart changed the durable draft")
            check_serving_panel(call, current, file, expected, "recovered preview came from stale text")
            require(installed_state(profile) == before and all(path.read_bytes() == body for path, body in originals.items())
                    and not probe_json("livePreview")["native"], "restart published the draft or changed installed bytes")
            capture("draft-recovered", win)
            require(not capture_failures, "; ".join(capture_failures))
            require(probe_json("releasePreview") == current, "restarted preview retirement lost its receipt")
            check_release([current], profile, log)
        print(f"PASS draft restart: journal and exact edited source through distinct joined processes {first_pid}, {pid}; native unchanged")

    log = profile / "launch.log"
    recovery = None
    missing_examples = None
    warning_failures = None
    diagnostic_failure = None
    workspace_failures = None
    workspace_saved = None
    library_failures = None
    with launch(log) as first_pid:
        cold_ready(log)
        if args.picker_previews:
            fullscreen_editor()
            check_picker_previews(call, probe_json, log, profile, owner)
        elif args.case == "window-controls":
            require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "could not open the editor")
            native = until(windows, "no Playground toplevel appeared")
            require(len(native) == 1 and call("m9Editor", "editorMaximized") == "true", "editor did not open maximized")
            exercise_window_size_button(native[0]["id"])
            exercise_window_size_fullscreen(native[0]["id"])
        elif args.case == "examples":
            missing_examples, installed = (example_seed if args.example_seed else
                                          examples.check_catalog(profile, owner, args.catalog, args.example, call, until,
                                              fullscreen_settings, lambda name, win: capture(name, win, "Atmosphera"), fixture_input))
            if not missing_examples:
                win = fullscreen_editor()
                examples.check_previews(profile, installed, call, until, record=args.example_record)
                if args.installed_version_label:
                    check_installed_version_label(profile, probe_json, version, catalog_entry["version"])
                if args.clock_geometry:
                    examples.check_clock_geometry(profile, installed, call, until,
                        lambda key, file, text: exact_draft_source(probe_json, key, file, text))
                if args.undo_redo:
                    check_undo_redo(installed, call, probe_json, lambda name: capture(name, win))
                if args.compositor_reopen:
                    examples.check_compositor_reopen(installed, call, probe_json, windows, action,
                                                     fullscreen_editor, wait_fullscreen_focus, fixture_input,
                                                     click_fixture_point, win)
                if args.clock_highlight:
                    examples.check_clock_highlight(profile, installed, call, until,
                        lambda key, file, text: exact_draft_source(probe_json, key, file, text),
                        lambda name: capture(name, win), fixture_input, click_fixture_point)
                if not args.example_record:
                    capture("examples-workspace", win)
                    if args.example_preview_warning or args.example_diagnostics:
                        warning_failures, diagnostic_failure = examples.check_preview_warning(profile, installed, call, until,
                            lambda key, file, text: exact_draft_source(probe_json, key, file, text),
                            lambda name: capture(name, win), fixture_input,
                            diagnostic_click=click_fixture_point if args.example_diagnostics else None)
                        if args.example_diagnostics and not diagnostic_failure:
                            examples.check_cross_file(profile, installed, call, until,
                                lambda key, file, text: exact_draft_source(probe_json, key, file, text),
                                lambda name: capture(name, win), fixture_input, lambda: wait_fullscreen_focus(win),
                                lambda: action("fullscreen-window", win), args.diagnostic_input)
                    elif args.example in ("both", "weather"):
                        examples.check_apply(profile, installed, call, until,
                            lambda key, file, text: exact_draft_source(probe_json, key, file, text),
                            click_fixture_point, fixture_input, lambda: action("focus-window", win))
        elif args.case == "divider-readiness":
            win = fullscreen_editor()
            wait_fullscreen_focus(win)
            check_divider_readiness(call, probe_json, profile / "state" / "plugins" / owner / "state.json")
        elif args.case == "drawer-dismissal":
            win = fullscreen_editor()
            wait_fullscreen_focus(win)
            check_drawer_dismissal(call, probe_json, profile, owner)
        elif args.case == "focus":
            win = fullscreen_editor()
            check_focus_pair(call, probe_json, windows, win)
        elif args.case == "workspace":
            win = fullscreen_editor()
            workspace_failures, workspace_saved = check_workspace(
                call, probe_json, win, capture, geometry, profile, action, fullscreen_editor)
        elif preview:
            win = fullscreen_editor()
            if live:
                recovery, files_mock = check_live_preview(args, call, probe_json, win, capture, log, profile, owner, action, geometry)
            else:
                check_preview(args, call, probe_json, win, capture)
            require(not capture_failures, "; ".join(capture_failures))
            if args.expect == "no-code-tab":
                raise AssertionError("M9_CODE_TAB_MISSING: exact source read for both islands but the hero still replaces the editor")
            if args.expect == "no-files":
                raise AssertionError("M9_FILES_CONTROL_MISSING: exact island source visible but no Files action in the editor tab band")
            if args.expect == "no-edit":
                raise AssertionError("M9_DRAFT_EDIT_MISSING: QMP input leaves the focused source unchanged")
        else:
            result = ipc("call", "plugin:qml-playground", "toggle")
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
            if args.expect == "green":
                require(call("m9Editor", "editorMaximized") == "true", "Playground did not request maximized on first show")
                print("PASS window: first show requests maximized, not fullscreen")
            win = first[0]["id"]
            before = installed_state(profile)
            normal = geometry("normal")
            capture("window-normal", win)
            action("fullscreen-window", win)
            until(lambda: call("m9Editor", "fullscreen") == "true", "compositor fullscreen did not reach the window")
            require([row["id"] for row in windows()] == [win], "fullscreen created a second window")
            if args.expect == "green":
                wait_fullscreen_focus(win)
                full = geometry("fullscreen")
            else:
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
            if args.expect == "green":
                require(call("m9Editor", "libraryHandoffUnit") == "true", "absent or refused source scheduled a Library handoff")
                print("PASS Library handoff unit: missing source or refused close leaves the editor closed")

            def saved_library():
                route = probe_json("libraryRoute")
                native = windows()
                if (route["editor"] and route["drawer"] and route["tool"] and not route["panelMounted"]
                        and route["tabs"] == 0 and route["pills"] == 1
                        and call("m9Editor", "sameEngine") == "true" and len(native) == 1):
                    return native[0], route

            def capture_library(name, native):
                print(f"NATIVE saved Library {name}: id={native['id']}, naturally focused={native['is_focused']}")
                if args.capture:
                    action("focus-window", native["id"])
                    capture(name, native["id"])

            def close_legacy_panel():
                require(ipc("call", "plugin", "togglePanel", owner).returncode == 0, "legacy saved toggle did not close")
                until(lambda: not probe_json("libraryRoute")["panelMounted"], "legacy panel remained mounted")

            require(ipc("call", "plugin", "togglePanel", owner).returncode == 0, "saved panel action failed")
            if args.expect in ("no-library", "legacy-panel"):
                until(lambda: call("m9Editor", "panelOpen") == "true", "saved panel route no longer opens the panel")
                require(not windows(), "legacy saved panel action opened an editor")
                until(lambda: (route := probe_json("libraryRoute"))["panelMounted"] and route["panelSurfaces"]
                      and any(all(slot.values()) for slot in route["nativePanel"]),
                      "legacy saved route did not mount visible content and own a native host")
            if args.expect != "no-library":
                # The baseline uses the ordinary controls to reach the same Library
                # states after proving the legacy route. Compare diagnostics under
                # the same window, workspace remount and capture workload.
                if args.expect == "legacy-panel":
                    close_legacy_panel()
                    require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "Main toggle did not open baseline editor")
                    until(lambda: windows() and call("m9Editor", "pressLibrary") == "true", "baseline Library button not reachable")
                opened, closed_route = until(saved_library, "action did not open one editor Library and release its panel")
                capture_library("library-saved-closed", opened)
                require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "Main toggle did not close Library editor")
                until(lambda: not windows(), "Main toggle did not close the editor opened by the saved action")
                require(ipc("call", "plugin:qml-playground", "toggle").returncode == 0, "Main toggle did not reopen editor")
                existing = until(lambda: (native := windows()) and len(native) == 1 and native[0], "Main toggle did not create one window")
                require(not probe_json("libraryRoute")["drawer"], "Main toggle unexpectedly opened Library")
                require(ipc("call", "plugin", "togglePanel", owner).returncode == 0, "saved action failed on an open editor")
                if args.expect == "legacy-panel":
                    until(lambda: call("m9Editor", "panelOpen") == "true", "legacy saved action missed source panel")
                    require(not probe_json("libraryRoute")["drawer"], "legacy saved action opened Library")
                    close_legacy_panel()
                    require(call("m9Editor", "pressLibrary") == "true", "baseline Library button unavailable on reopen")
                same, open_route = until(saved_library, "action did not open Library in the visible editor")
                require(existing["id"] == same["id"], "action replaced the native editor window")
                capture_library("library-saved-open", same)
                (profile / "library-route.json").write_text(json.dumps({"from_closed": closed_route, "from_open": open_route}, indent=2) + "\n")
                print(f"PASS {args.expect} Library: both editor states, same engine and open window, no mounted native panel; Main still toggles")
            print("PASS window: normal and fullscreen frame, rendered searchable picker, isolated Add and same owner on reopen")
            if args.expect == "no-library":
                route = probe_json("libraryRoute")
                require(route and route["pills"] == 1 and route["tabs"] == 0 and call("m9Editor", "sameEngine") == "true",
                        "legacy saved action or engine prerequisites were not observed")
                (profile / "library-route.json").write_text(json.dumps(route, indent=2) + "\n")
                library_failures = [name for name, value in (("saved-action", route["editor"] and route["drawer"]),
                    ("library-tool", route["tool"])) if not value]
                print("PASS Library prerequisites: real saved action opens legacy panel with the same engine and no source tabs")
    if missing_examples is not None:
        require(not missing_examples, "M9_EXAMPLE_CATALOG_MISSING: " + ", ".join(missing_examples))
        require(not capture_failures, "; ".join(capture_failures))
        if warning_failures is not None:
            require(not warning_failures, "M9_PREVIEW_WARNING_GEOMETRY: " + ", ".join(warning_failures))
            print("PASS preview warning: full notice outside every serving preview; Undo restored the clean state")
        if args.example_diagnostics:
            require(not diagnostic_failure, f"M9_DIAGNOSTICS_STRIP: {diagnostic_failure}")
            print("PASS diagnostics: footer strip, click focused and revealed corresponding line, one Undo restored the source")
        return
    if library_failures is not None:
        require(not capture_failures, "; ".join(capture_failures))
        require(not library_failures, f"M9_LIBRARY_CUTOVER: {', '.join(library_failures)}")
    if workspace_failures is not None:
        require(not capture_failures, "; ".join(capture_failures))
        require(not workspace_failures, f"M9_WORKSPACE_MOCK: {', '.join(workspace_failures)}")
        require(not windows(), "first Playground window survived the shell quit")
        with launch(profile / "restart.log") as pid:
            require(pid != first_pid, "expected a different shell process")
            cold_ready(profile / "restart.log")
            win = fullscreen_editor()
            wait_fullscreen_focus(win)
            restored = restored_workspace(probe_json, workspace_saved)
            (profile / "workspace-restart.json").write_text(json.dumps(restored, indent=2) + "\n")
            capture("workspace-restart", win)
            verify_workspace_reset(call, probe_json, win, capture, profile, profile / "restart.log", workspace_saved)
        require(not capture_failures, "; ".join(capture_failures))
        print("PASS workspace mock: header, canvas, four bars, central islands and pointer selection")
        print(f"PASS workspace persistence: ordered plugins and placed islands restored through joined shell PIDs {first_pid}, {pid}")
        return
    if args.case == "syntax":
        require("org.kde.syntaxhighlighting" not in log.read_text(), "optional import leaked into shell diagnostics")
        check_syntax_colors(args.syntax_reference, json.loads((profile / "syntax.json").read_text()))
    if recovery:
        recover_after_join(first_pid, recovery)
    if args.case in ("files", "apply") and args.expect == "green" and not args.files_raw:
        require(not files_mock, f"M9_FILES_MOCK: {', '.join(files_mock)}")
        print(f"PASS {args.case} mock: rendered geometry and interaction states")
    if args.expect == "green" and not preview:
        require_no_picker_warnings(log)
        print("PASS picker teardown: rows released on close and no NButton warnings through joined quit")
    if args.expect in ("green", "legacy-panel") and not preview:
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


def fixture_input(gesture, *args):
    print("INPUT", gesture, *args, flush=True)
    require(sys.stdin.readline().strip() == "OK", f"leased QMP relay rejected {gesture} {args}")


def click_fixture_point(point):
    fixture_input("move", *point)
    fixture_input("button", "down")
    fixture_input("button", "up")


def check_divider_readiness(call, probe_json, state_path):
    # Hold the same backend ready flag the window sees during async startup.
    call("m9Editor", "setDividerFixtureReady", "false")
    try:
        before = probe_json("dividerState")
        require(not before["ready"] and before["hit"] and before["live"] is None,
                f"divider fixture did not reach the unready state: {before}")
        saved_before = state_path.read_bytes() if state_path.exists() else None
        hit_x, hit_y, hit_w, hit_h = before["hit"]
        x, y = round(hit_x + hit_w / 2), round(hit_y + hit_h / 2)
        fixture_input("move", x, y)
        fixture_input("button", "down")
        try:
            fixture_input("move", x - 20, y)
            fixture_input("move", x - 80, y)
            during = probe_json("dividerState")
        finally:
            fixture_input("button", "up")
        after = probe_json("dividerState")
        saved_after = state_path.read_bytes() if state_path.exists() else None
        require(before == during == after and saved_before == saved_after,
                f"unready drag altered the rendered or saved split: {before}, {during}, {after}")
    finally:
        call("m9Editor", "setDividerFixtureReady", "true")
    print("PASS divider readiness: unready pointer drag did not change the visible split or write state")


def check_drawer_dismissal(call, probe_json, profile, owner):
    key, file = f"{owner.split(':', 1)[0]}:playground-example-clock", "SpecialPanel.qml"
    source = (profile / "config" / "plugins" / key / "1.0.0" / file).read_text()
    require(call("m9Editor", "addFixturePlugin", "Zebra Clock") == "true", "could not add drawer fixture")
    call("m9Editor", "applyFixtureOpen", key, file)
    until(lambda: exact_draft_source(probe_json, key, file, source), "drawer fixture source not rendered")

    def state():
        return probe_json("drawerPressState")

    for view, under in (("details", ""), ("library", ""), ("details", "library")):
        label = f"{view}-over-{under}" if under else view
        if view == "library" or under:
            require(call("m9Editor", "pressLibrary") == "true", "could not open Library")
            until(lambda: (row := state()) and row["view"] == "library" and row["library"], "Library not visible")
        if view == "details":
            require(call("m9Editor", "openFixtureDetails") == "true", "could not open fixture Details")
        opened = until(lambda: (row := state()) and row["view"] == view and row[view] and row,
                       f"{label} not visible")
        require(opened["returnTo"] == under, f"{label} has the wrong return view: {opened}")
        x, y, w, h = opened[view]
        fixture_input("move", round(x + w / 2), round(y + h / 2))
        fixture_input("button", "down")
        try:
            require(state()["view"] == view, f"press inside closed {label}")
        finally:
            fixture_input("button", "up")
        before = state()
        require(before["view"] == view, f"click inside closed {label}")
        x, y = before["point"]
        vx, vy, vw, vh = before["viewport"]
        require(vx < x < min(vx + vw, before[view][0]) and vy < y < vy + vh and before["offset"] == 7,
                f"press target is not the expected visible code position: {before}")
        require(before["cursor"] != before["offset"], f"cursor already at the press target: {before}")
        fixture_input("move", x, y)
        fixture_input("button", "down")
        try:
            closed = until(lambda: (row := state()) and row["view"] == "" and row,
                           f"press in visible code did not close {label}")
        finally:
            fixture_input("button", "up")
        require(not any(closed[k] for k in ("details", "library", "returnTo")), f"{label} not fully closed: {closed}")
        after = until(lambda: (row := state())["cursor"] == before["offset"] and row["focused"] and row,
                      f"code did not get focus and cursor at the press that dismissed {label}")
        print(f"PASS {label}: inside press keeps drawer, code press closes drawer, cursor {before['cursor']} -> {after['cursor']}")
        # Move the cursor off the next press target without opening another drawer.
        fixture_input("key", "home")
        until(lambda: state()["cursor"] == 0, "could not move the cursor away from the next press target")


def focus_pill_from_pointer(probe_json):
    # Start from the pressed pill's mouse focus. Forward traversal round the
    # whole window is not a test of this control; the source editor accepts Tab.
    until(lambda: (pill := probe_json("focusTrace"))["pillFocus"] and not pill["pillVisual"],
          "mouse press did not leave the first pill focused")
    fixture_input("key", "tab")
    until(lambda: not probe_json("focusTrace")["pillFocus"], "Tab did not advance from the first pill")
    fixture_input("key", "shift-tab")
    return until(lambda: (data := probe_json("focusTrace")) and data["pillFocus"] and data["pillVisual"]
                 and data["pillIcon"] and not data["pillHover"] and data,
                 "Shift+Tab did not expose the first pill's remove action")


def picker_preview_path(profile, owner, plugin):
    prefix = owner.split(":", 1)[0]
    return profile / "config" / "plugins" / f"{prefix}:{plugin}" / "1.0.0" / "preview.png"


def check_picker_previews(call, probe_json, log, profile, owner):
    require(call("m9Editor", "openPicker") == "true", "could not open + picker")
    rows = until(lambda: (rows := probe_json("pickerPreviews")) and len(rows) == 2
                 and rows[0].get("status") == 1 and rows, "real picker preview never reached Image.Ready")
    print(f"PICKER PREVIEWS {json.dumps(rows)}")
    clock, missing = rows
    expected = picker_preview_path(profile, owner, "playground-example-clock")
    require(clock["name"] == "Zebra Clock" and "%3A" in clock["source"]
            and Path(unquote(urlsplit(clock["source"]).path)) == expected and not clock["placeholder"],
            f"present preview did not reach Image.Ready from a source-qualified path: {clock}")
    require(missing == {"name": "Amber Renderer", "source": "", "status": 0, "placeholder": True},
            f"missing preview bound an image source or didn't show the placeholder: {missing}")
    require(not any("AddPluginWindow.qml" in line and "Cannot open" in line for line in log.read_text().splitlines()),
            "picker attempted to open a missing preview")
    print("PASS picker previews: real PNG on a colon path; visible placeholder and no image request for missing preview")


def check_focus_pair(call, probe_json, windows, win):
    def center(box):
        x, y, w, h = box
        return round(x + w / 2), round(y + h / 2)

    require(any(row["id"] == win and row["is_focused"] for row in windows()), "focus fixture window inactive")
    for name in ("Zebra Clock", "Amber Renderer"):
        require(call("m9Editor", "addFixturePlugin", name) == "true", f"could not add {name}")

    def ready():
        state = probe_json("workspaceMock")
        return state if len(state["islands"]) == 12 and all(row["loaded"] for row in state["islands"]) else None

    state = until(ready, "focus fixture previews not loaded")
    top = next(row for row in state["islands"] if row["edge"] == "top" and row["index"] == 0)
    click_fixture_point(center(top["box"]))
    until(lambda: probe_json("workspaceMock")["opened"] == "EdgePiece.qml", "focus fixture source not opened")
    fixture_input("move", *center(state["pill"]))
    fixture_input("button", "down")
    try:
        until(lambda: probe_json("pillGeometry")["down"], "focus fixture pill did not press")
        fixture_input("move", *center(state["canvas"]))
    finally:
        fixture_input("button", "up")
    trace = focus_pill_from_pointer(probe_json)
    print(f"PASS focus: non-hover keyboard remove affordance {json.dumps(trace)}")


def restored_workspace(probe_json, expected):
    def snapshot(state):
        return sorted((row["id"], row["index"], row["box"], row["saved"]) for row in state["islands"])

    return until(lambda: (current := probe_json("workspaceMock")) and current["plugins"] == expected["plugins"]
                 and all(row["loaded"] for row in current["islands"])
                 and snapshot(current) == snapshot(expected) and current,
                 "ordered selection and preview geometry did not restore")


def check_bar_seat_order(state):
    for edge in ("top", "left", "right", "bottom"):
        along = 1 if edge in ("left", "right") else 0
        seats = sorted((row for row in state["islands"] if row["edge"] == edge), key=lambda row: row["box"][along])
        require([(row["id"].split("/", 1)[0], row["index"]) for row in seats] ==
                list(zip(state["plugins"], range(len(seats)))), f"{edge} seats do not follow the workspace selection")


def check_workspace(call, probe_json, win, capture, geometry, profile, action, reopen):
    failures = []
    before = installed_state(profile)
    boxes = geometry("workspace fullscreen")
    capture("workspace-empty", win)
    for name in ("Zebra Clock", "Amber Renderer"):
        require(call("m9Editor", "addFixturePlugin", name) == "true", f"could not add {name}")

    def loaded():
        state = probe_json("workspaceMock")
        require(state is not None, "workspace probe did not return a state; check the shell log")
        return state if len(state["islands"]) == 12 and all(row["loaded"] for row in state["islands"]) else None

    state = until(loaded, "workspace did not mount two complete fixture plugins")
    check_bar_seat_order(state)
    print(f"WORKSPACE {json.dumps(state)}")
    islands = state["islands"]
    require(installed_state(profile) == before, "workspace fixture changed native state")
    if abs(boxes["TitleBand"][0] - 24) > 1:
        failures.append("title-inset")
    if abs(boxes["TopBar"][0] - boxes["Workspace"][0] - 24) > 1:
        failures.append("workspace-inset")
    if state["reset"][3] != 32 or state["resetColor"] == state["textColor"]:
        failures.append("quiet-reset")
    if not state["radial"]:
        failures.append("canvas-light")
    for edge in ("top", "left", "right", "bottom"):
        a, b = sorted((row for row in islands if row["edge"] == edge), key=lambda row: row["index"])
        along = 1 if edge in ("left", "right") else 0
        cross = 1 - along
        u, v = a["box"], b["box"]
        gap = v[along] - u[along] - u[2 + along]
        require(abs(u[cross] + u[2 + cross] / 2 - v[cross] - v[2 + cross] / 2) <= 1,
                f"{edge} bar widgets do not share a centerline: {u}, {v}")
        if abs(gap - 6) > 1:
            failures.append(f"{edge}-bar-gap")

    central = [row for row in islands if not row["edge"]]
    require(len(central) == 4, "workspace did not expose all four central instances")
    for i, row in enumerate(central):
        x, y, width, height = row["box"]
        cx, cy, cw, ch = state["canvas"]
        require(cx <= x and cy <= y and x + width <= cx + cw and y + height <= cy + ch,
                f"initial island outside canvas: {row['id']}")
        for other in central[:i]:
            ox, oy, ow, oh = other["box"]
            require(x >= ox + ow or ox >= x + width or y >= oy + oh or oy >= y + height,
                    f"initial islands overlap: {row['id']} and {other['id']}")

    def center(box):
        a, b, c, d = box
        return round(a + c / 2), round(b + d / 2)

    fixture_input("move", *center(state["pill"]))
    pill = until(lambda: (p if (p := probe_json("pillGeometry"))["hovered"] and p["icon"] else None),
                 "pill remove icon did not appear on real hover")
    _, _, width, _ = pill["pill"]
    label_left = pill["label"][0]
    icon_right = width - pill["icon"][0] - pill["icon"][2]
    icon_left = pill["icon"][0] - (label_left + pill["label"][2])
    print(f"WORKSPACE PILL hover: {json.dumps(pill)}; gaps={[label_left, icon_left, icon_right]}")
    if (max(label_left, icon_left, icon_right) - min(label_left, icon_left, icon_right) > 1
            or label_left < 13 or pill["background"] != pill["restTone"]):
        failures.append("pill-seat")
    capture("workspace-hover", win)

    top = next(row for row in islands if row["edge"] == "top" and row["index"] == 0)
    fixture_input("move", *center(top["box"]))
    fixture_input("button", "down")
    fixture_input("button", "up")

    def selected():
        current = loaded()
        return current if current and current["opened"] == "EdgePiece.qml" else None

    state = until(selected, "clicking the bar did not open the nonstandard source path")
    require({row["edge"] for row in state["islands"] if row["selected"] and row["ring"]}
            == {"top", "left", "right", "bottom"}, "the selected source did not ring all four copies")
    capture("workspace-selected", win)

    # Spread these fixtures the same way a user would, not with a product
    # auto-layout that would conflict with free placement (E16).
    x, y, w, h = state["canvas"]
    destinations = ((.29, .28), (.75, .62), (.70, .29), (.26, .72))
    for row, (u, v) in zip(reversed(central), destinations):
        drag_x, drag_y = center(row["box"])
        end = round(x + u * w), round(y + v * h)
        fixture_input("move", drag_x, drag_y)
        fixture_input("button", "down")
        fixture_input("move", (drag_x + end[0]) // 2, (drag_y + end[1]) // 2)
        fixture_input("move", *end)
        fixture_input("button", "up")
        after = until(lambda: (current := loaded()) and any(piece["id"] == row["id"] and piece["saved"]
                      for piece in current["islands"]) and current, "drag release did not save the position")
        by_id = {piece["id"]: piece["box"] for piece in after["islands"]}
        if by_id[row["id"]] == row["box"]:
            failures.append("central-drag")
            break
        require(all(by_id[piece["id"]] == piece["box"] for piece in state["islands"] if piece["id"] != row["id"]),
                "drag moved a different island")
        require(after["opened"] == state["opened"] and installed_state(profile) == before,
                "drag changed the selected document or native state")
        require(all(abs(a - b) <= 2 for a, b in zip(center(by_id[row["id"]]), end)),
                f"island did not land at the released point: {by_id[row['id']]} vs {end}")
        state = after
    capture("workspace-spread", win)
    print("PASS workspace prerequisites: loaded 12 islands, distinct central seats; actual bar click opens source and rings all 4 copies")
    if failures:
        return failures, None
    state = check_workspace_retention(call, probe_json, win, capture, geometry, profile, action, state, before, center)
    for attempt in range(1, 4):
        # A reopened surface needs a new pointer entry; moving to the same
        # physical pixel used to close it need not generate a motion event.
        fixture_input("move", *center(state["canvas"]))
        fixture_input("move", *center(state["close"]))
        until(lambda: probe_json("workspaceMock")["closeHovered"], "pointer did not reach Playground Close")
        fixture_input("button", "down")
        fixture_input("button", "up")
        until(lambda: call("m9Editor", "editorVisible") == "false", "Playground Close did not hide the editor")
        win = reopen()
        restored = restored_workspace(probe_json, state)
        (profile / f"workspace-reopen-{attempt}.json").write_text(json.dumps(restored, indent=2) + "\n")
    capture("workspace-reopen", win)
    print("PASS workspace persistence: three reopens restored the ordered selection and exact geometry")

    first = state["plugins"][0]
    fixture_input("move", *center(state["pill"]))
    until(lambda: probe_json("pillGeometry").get("hovered"), "pointer did not reach the first pill")
    fixture_input("button", "down")
    fixture_input("button", "up")
    until(lambda: (current := probe_json("workspaceMock"))["plugins"] == state["plugins"][1:]
          and all(not row["id"].startswith(first + "/") for row in current["islands"]), "plugin removal did not retire its islands")
    require(call("m9Editor", "addFixturePlugin", "Zebra Clock") == "true", "could not re-add removed plugin")
    readded = until(loaded, "re-added plugin did not mount")
    require(readded["plugins"] == state["plugins"][1:] + [first], "re-add did not append to the selection")
    check_bar_seat_order(readded)
    for row in readded["islands"]:
        old = next(piece for piece in state["islands"] if piece["id"] == row["id"])
        require(row["saved"] == (None if row["id"].startswith(first + "/") else old["saved"]),
                "remove/re-add forgot another plugin's position or resurrected its own")
    (profile / "workspace-reopened.json").write_text(json.dumps(readded, indent=2) + "\n")
    print("PASS workspace persistence: remove/re-add returns that plugin to its automatic seats")
    return failures, readded


def check_workspace_retention(call, probe_json, win, capture, geometry, profile, action, state, before, center):
    require(call("m9Editor", "workspaceBoundsUnits") == "PASS", "boundedPosition unit cases failed")

    def pill_in_state(hovered, down, focused):
        data = probe_json("pillGeometry")
        if (data["hovered"], data["down"], data["focused"]) != (hovered, down, focused):
            return None
        _, _, width, height = data["pill"]
        lx, ly, lw, lh = data["label"]
        ix, iy, iw, ih = data["icon"]
        gaps = (lx, ix - lx - lw, width - ix - iw)
        require(data["lineCount"] == 1 and min(gaps) >= data["padding"] - 1 and max(gaps) - min(gaps) <= 1,
                f"uneven pill state padding: {data}")
        require(min(ly, iy, height - ly - lh, height - iy - ih) > 0, f"pill content touches edge: {data}")
        print(f"WORKSPACE PILL focused={focused} down={down}: {json.dumps(data)}")
        return data

    fixture_input("move", *center(state["pill"]))
    fixture_input("button", "down")
    try:
        until(lambda: pill_in_state(True, True, False), "actual pill press did not render")
        capture("workspace-pressed", win)
        fixture_input("move", *center(state["canvas"]))
    finally:
        fixture_input("button", "up")

    focus_pill_from_pointer(probe_json)
    until(lambda: pill_in_state(False, False, True), "keyboard focus geometry missing")
    capture("workspace-keyboard", win)

    central = {row["id"]: row for row in state["islands"] if not row["edge"]}
    require(all(row["manual"] for row in central.values()), "drag did not save positions")

    def layout_matches(*, restored):
        current = probe_json("workspaceMock")
        x, y, width, height = current["canvas"]
        clamped = False
        for row in current["islands"]:
            old = central.get(row["id"])
            if not old:
                continue
            require(row["saved"] == old["saved"], "viewport resize overwrote the remembered drag position")
            px, py = row["saved"]["x"] * width, row["saved"]["y"] * height
            bx, by, bw, bh = row["box"]
            cx, cy = min(px, max(0, width - bw)), min(py, max(0, height - bh))
            if abs(bx - x - cx) > 1 or abs(by - y - cy) > 1:
                return None
            clamped |= abs(px - cx) > 1 or abs(py - cy) > 1
            if restored and row["box"] != old["box"]:
                return None
        return current if clamped != restored else None

    action("fullscreen-window", win)
    until(lambda: call("m9Editor", "fullscreen") == "false", "did not leave fullscreen")
    action("set-window-width", win, "1000")
    action("set-window-height", win, "500")
    geometry("workspace shrunk", lambda data: data["Canvas"][2] < state["canvas"][2])
    until(lambda: layout_matches(restored=False), "an island did not visibly clamp on viewport shrink")
    capture("workspace-shrunk", win)
    action("fullscreen-window", win)
    until(lambda: call("m9Editor", "fullscreen") == "true", "did not return to fullscreen")
    restored = until(lambda: layout_matches(restored=True), "resizing back did not restore drawn island positions")
    require(installed_state(profile) == before, "workspace resize changed installed/native state")
    print("PASS workspace states: bounds units, real press and Tab, shrink/restore")
    return restored


def verify_workspace_reset(call, probe_json, win, capture, profile, log, state):
    before = installed_state(profile)
    restored = restored_workspace(probe_json, state)
    def center(box):
        x, y, width, height = box
        return round(x + width / 2), round(y + height / 2)

    sources = [row["source"] for row in restored["islands"]]
    paths = [Path(unquote(urlsplit(source).path)) for source in sources]
    roots = {path.parent for path in paths}
    print(f"WORKSPACE serving profile={profile}, roots={roots}, absent={[path for path in paths if not path.is_file()]}")
    require(len(roots) == 2 and all(path.is_file() and path.is_relative_to(profile) and
                path.parent.parent.parent.name == "preview" for path in paths), "missing exact serving preview roots")
    fixture_input("move", *center(restored["reset"]))
    until(lambda: probe_json("workspaceMock")["resetHovered"], "pointer did not reach Reset after restoring fullscreen")
    fixture_input("button", "down")
    fixture_input("button", "up")

    def reset_finished():
        current = probe_json("workspaceMock")
        return current and not (current["pill"] or current["islands"] or current["opened"] or any(root.exists() for root in roots))

    until(reset_finished, "Reset left workspace state or serving preview roots behind")
    require(all(log.read_text().count("m9-workspace-piece-destroyed " + source) == sources.count(source)
                for source in set(sources)), "Reset did not destroy every mounted fixture instance")
    require(installed_state(profile) == before and call("m9Editor", "targetUnchanged") == "true",
            "Reset changed installed/native state")
    capture("workspace-reset", win)
    for name in ("Zebra Clock", "Amber Renderer"):
        require(call("m9Editor", "addFixturePlugin", name) == "true", f"could not add {name} after Reset")
    fresh = until(lambda: (current := probe_json("workspaceMock")) and len(current["islands"]) == 12
                  and all(row["loaded"] for row in current["islands"]) and current, "could not remount both plugins after Reset")
    require(all(row["saved"] is None and row["manual"] is None for row in fresh["islands"]), "Reset did not forget placement")
    print("PASS workspace Reset: exact preview roots pruned; all islands remount in default seats")


def check_code_geometry(state):
    pane, tabs, gutter, code = state["boxes"]
    require(abs(pane[0] - tabs[0]) <= 1 and abs(pane[1] - tabs[1]) <= 1 and abs(pane[2] - tabs[2]) <= 1,
            f"tab band does not fill the editor top: {state['boxes']}")
    require(tabs[1] + tabs[3] < gutter[1] and abs(gutter[1] - code[1]) <= 1
            and gutter[0] + gutter[2] < code[0], f"code and line gutter do not share an inset row: {state['boxes']}")


def check_code_tabs(args, call, win, capture, profile, owner, action, geometry):
    if args.expect == "green":
        require(call("m9Editor", "documentUnits") == "PASS", "document JS units failed")
        print("PASS document units: identity, stale reads, errors, retry, removal, reset, labels, gutter")
    prefix = owner.split(":", 1)[0]
    targets = (("Zebra Clock", "playground-example-clock", 1),
               ("Amber Renderer", "playground-test-renderer", 2),
               ("Zebra Clock", "playground-example-clock", 2))
    for number, (name, plugin, count) in enumerate(targets, 1):
        key, file = f"{prefix}:{plugin}", "SpecialPanel.qml"
        source = (profile / "config" / "plugins" / key / "1.0.0" / file).read_text()
        point = until(lambda: json.loads(call("m9Editor", "codeIslandPoint", name) or "null"),
                      f"no visible click target for {name}")
        click_fixture_point(point)

        def exact_read():
            state = json.loads(call("m9Editor", "sourceTabState") or "null")
            opened = (state or {}).get("opened") or {}
            return state if (opened.get("key"), opened.get("file"), opened.get("text")) == (key, file, source) else None

        state = until(exact_read, f"{name}: click did not settle with its exact installed source")
        require(state["selected"] == [key], f"selection ring did not follow the exact document: {state}")
        print(f"PASS exact read: {name} {file} ({len(source)} characters)")
        if args.expect == "green":
            label = file if count == 1 else f"{name} / {file}"
            lines = "\n".join(str(i) for i in range(1, source.count("\n") + 2))
            require(not state["hero"] and state["visibleSource"] == source and state["tabs"] == count
                    and state["tabLabel"] == label and state["readOnly"] and state["gutter"] == lines,
                    f"{name}: incorrect visible source or tab count: {state}")
            check_code_geometry(state)
        else:
            require(state["hero"] and state["visibleSource"] is None and state["tabs"] == 0,
                    f"{name}: missing-editor baseline changed: {state}")
        if number in (1, 2, 3):
            capture(f"code-tabs-{number}", win)
    if args.expect == "no-code-tab":
        return
    full = geometry("code tabs full")
    action("fullscreen-window", win)
    until(lambda: call("m9Editor", "fullscreen") == "false", "code view did not return to a normal window")
    geometry("code tabs normal", lambda boxes: boxes["TitleBand"][2] < full["TitleBand"][2])
    check_code_geometry(json.loads(call("m9Editor", "sourceTabState")))
    capture("code-tabs-normal", win)
    print("PASS code tabs: exact rendered text; same names from separate installs; repeated click selects")


def release_events(messages):
    markers = {ADMITTED_CONSTRUCTION: "constructed", "m9-preview-ack-mounted": "ack",
               "m9-preview-content-destroyed": "destroyed"}
    events = {}
    for line in messages.splitlines():
        if "INFO qml: " not in line:
            continue
        marker, _, payload = line.split("INFO qml: ", 1)[1].partition(" ")
        if marker not in markers:
            continue
        source, _, detail = payload.partition(" ")
        require(source, f"preview lifecycle marker omitted its source: {line}")
        event = markers[marker] if not detail else f"{markers[marker]}:{detail}"
        events.setdefault(source, []).append(event)
    return events


def check_release_event_units():
    initial, draft, current = [f"file:///preview/{revision}/SpecialPanel.qml"
                               for revision in ("applied-1", "draft-2", "applied-3")]
    receipts = [{"source": source, "viewId": view} for source, view in
                ((initial, "first"), (draft, "first"), (current, "second"))]
    lines = (f"{ADMITTED_CONSTRUCTION} {initial}", f"{ADMITTED_CONSTRUCTION} {draft}",
             f"m9-preview-content-destroyed {initial} true", f"m9-preview-ack-mounted {draft}",
             f"m9-preview-content-destroyed {draft} true", f"{ADMITTED_CONSTRUCTION} {current}",
             f"m9-preview-ack-mounted {current}", f"m9-preview-content-destroyed {current} true")
    observed = release_events("\n".join(f"  INFO qml: {line}" for line in lines))
    expected = {initial: ["constructed", "destroyed:true"], draft: ["constructed", "ack", "destroyed:true"],
                current: ["constructed", "ack", "destroyed:true"]}
    require(list(observed.items()) == list(expected.items()) == list(expected_releases(receipts).items()),
            "interleaved releases must stay in promotion order with mounted ack on host release")
    require(expected_releases(receipts[:1]) == {initial: ["constructed", "ack", "destroyed:true"]},
            "removing the sole serving revision requires mounted ack")


def expected_releases(receipts):
    expected = {}
    for index, receipt in enumerate(receipts):
        events = ["constructed"]
        # A new generation in the same host retires its predecessor directly.
        # Removing a host, including the last one, requires a mounted ack first.
        if index + 1 == len(receipts) or receipts[index + 1]["viewId"] != receipt["viewId"]:
            events.append("ack")
        expected[receipt["source"]] = events + ["destroyed:true"]
    return expected


def check_release(receipts, profile, log):
    for field in ("requestId", "revision", "source"):
        require(len({receipt[field] for receipt in receipts}) == len(receipts),
                f"replacement reused preview {field}: {receipts}")
    require(len({receipt["pluginKey"] for receipt in receipts}) == 1, f"wrong preview owner: {receipts}")
    roots = []
    for receipt in receipts:
        url = urlsplit(receipt["source"])
        source = Path(unquote(url.path))
        root = source.parent
        require(url.scheme == "file" and not url.netloc and source.is_relative_to(profile)
                and root.parent.parent.name == "preview" and root.name == receipt["revision"],
                f"receipt did not identify the fixture's exact preview root: {receipt}")
        roots.append(root)
    until(lambda: not any(root.exists() for root in roots), "released preview roots were not pruned")
    events = release_events(log.read_text())
    require(list(events.items()) == list(expected_releases(receipts).items()),
            f"unexpected release order by preview identity: {events}; receipts: {receipts}")
    for receipt in receipts:
        print(f"PASS release: {receipt['viewId']} {receipt['requestId']} {receipt['revision']}: "
               f"{events[receipt['source']]} then exact root absent")


def check_repeated_tab_switches(call, exact_source, *targets):
    points = [json.loads(call("m9Editor", "sourceTabPoint", str(index))) for index in range(len(targets))]
    require(all(points), f"source tab buttons are not reachable: {points}")
    for _ in range(6):
        for point, (file, text) in zip(points, targets):
            fixture_input("move", *point)
            fixture_input("button", "down")
            fixture_input("button", "up")
            until(lambda: exact_source(file, text), f"tab click did not display the exact {file}")
    print("PASS 12 consecutive source tab clicks: exact text on every selection")


def check_files(args, call, probe_json, profile, owner, win, capture, action, geometry, observe_promotion):
    key = f"{owner.split(':', 1)[0]}:playground-example-clock"
    file = "SpecialPanel.qml"
    install = profile / "config" / "plugins" / key / "1.0.0"
    originals = {path: path.read_bytes() for path in install.rglob("*") if path.is_file()}
    witnesses = {}

    def settled(title):
        previous = None

        def ready():
            nonlocal previous
            state = probe_json("filesState")
            if not state or state["title"]["text"] != title or state["busy"]:
                previous = None
                return None
            rows = state["rows"]
            boxes = [(row["read"]["box"], row["remove"]["box"]) for row in rows]
            aligned = all(read and (not remove or
                          (abs(read[1] + read[3] / 2 - (remove[1] + remove[3] / 2)) <= 1
                           and read[0] + read[2] <= remove[0])) for read, remove in boxes)
            ordered = aligned and all(a[0][1] < b[0][1] for a, b in zip(boxes, boxes[1:]))
            current = (state["listViewport"], boxes) if ordered else None
            stable = current is not None and current == previous
            previous = current
            return state if stable else None

        state = until(ready, f"did not render the settled {title} list")
        require(not state["error"] and all(row["read"]["box"] for row in state["rows"]),
                f"missing Files rows: {state}")
        return state, {row["read"]["text"]: row for row in state["rows"]}

    def open_list(title):
        target = until(lambda: probe_json("filesTarget"), "no Files target")
        require(target["button"] and not target["popup"], f"Files button not reachable: {target}")
        action("focus-window", win)
        fixture_input("move", *target["point"])
        until(lambda: (hit := probe_json("filesTarget")) and hit["hovered"] and hit["point"] == target["point"],
              f"pointer did not reach the Files button: {target}")
        if "tool-hover" not in witnesses:
            witnesses["tool-idle"] = target["appearance"]
            witnesses["tool-hover"] = probe_json("filesTarget")["appearance"]
            capture("files-tool-hover", win)
        fixture_input("button", "down")
        fixture_input("button", "up")
        return settled(title)

    def dismiss():
        fixture_input("key", "esc")
        until(lambda: (target := probe_json("filesTarget")) and not target["popup"] and target["focused"],
              "Escape did not dismiss Files and restore focus to its visible button")

    def exact_source(path, text):
        state = probe_json("sourceTabState") or {}
        opened = state.get("opened") or {}
        if (opened.get("key"), opened.get("file"), opened.get("text"), state.get("visibleSource")) == (key, path, text, text):
            return state

    def click(control):
        require(control["enabled"] and control["box"], f"no clickable control: {control}")
        x, y, w, h = control["box"]
        click_fixture_point((round(x + w / 2), round(y + h / 2)))

    def use_row(path, seat):
        def row_state():
            return next((row for row in (probe_json("filesState") or {}).get("rows", [])
                         if row["read"]["text"] == path), None)

        current = row_state()[seat]
        x, y, w, h = current["box"]
        fixture_input("move", round(x + w / 2), round(y + h / 2))
        witnesses[f"{seat}-hover"] = until(lambda: (row := row_state()) and row[seat]["hovered"] and row,
                                          f"pointer did not reach {path} {seat}")
        capture(f"files-{seat}-hover", win)
        fixture_input("button", "down")
        try:
            witnesses[f"{seat}-pressed"] = until(lambda: (row := row_state()) and row[seat]["down"] and row,
                                                 f"press did not reach {path} {seat}")
            capture(f"files-{seat}-pressed", win)
        finally:
            fixture_input("button", "up")

    def popup_fit(state, *, showing_source=False):
        x, y, w, h = state["popup"]
        px, py, pw, ph = state["pane"]
        _, by, _, bh = state["band"]
        _, ty, _, th = state["tool"]
        band_height = (state["buttonNaturalHeight"] if args.files_legacy_band
                       else max(44 * state["scale"], state["buttonNaturalHeight"]))
        require(abs(bh - band_height) <= 1 and abs(ty + th / 2 - (by + bh / 2)) <= 1,
                f"Files tool did not sit centered in its tab band: {state}")
        require(x >= px - 1 and x + w <= px + pw + 1 and 0 <= y - (by + bh) <= 2
                and y + h <= py + ph and w > 0 and h > 0, f"Files popup left its pane or tool band: {state}")
        if showing_source:
            require(state["viewport"], "Files did not leave a visible source viewport")
            vx, vy, vw, vh = state["viewport"]
            bottom = state["footer"][1] if state["footer"] else py + ph
            require(abs(vx - px) <= 1 and abs(vx + vw - (px + pw)) <= 1 and 0 <= vy - (by + bh) <= 2
                    and 0 <= bottom - (vy + vh) <= 1, f"code viewport did not fill below the band: {state}")
        lx, ly, lw, lh = state["listViewport"]
        for row in state["rows"]:
            for control in (row["read"], row["remove"]):
                if control["box"]:
                    rx, ry, rw, rh = control["box"]
                    require(lx - 1 <= rx and ly - 1 <= ry and rx + rw <= lx + lw + 1
                            and ry + rh <= ly + lh + 1, f"Files fixture target clipped by list viewport: {control}; {state}")

    if args.expect == "green":
        for suite in ("documentUnits", "filesUnits"):
            result = call("m9Editor", suite)
            require(result == "PASS", f"{suite}: {result}")
        print("PASS Files units: roles, shipped provenance, stale membership/request and exact tab deletion")
        require(probe_json("sourceTabState")["tabs"] == 0, "no-tab Files case opened with a tab")
        popup, rows = open_list("Amber Renderer files")
        popup_fit(popup)
        require("Settings.qml" in rows and not any(row["remove"]["box"] for row in rows.values()),
                "no-tab Files did not project the latest workspace install")
        dismiss()
        capture("files-no-tab", win)

    source = (install / file).read_text()
    point = until(lambda: json.loads(call("m9Editor", "codeIslandPoint", "Zebra Clock") or "null"),
                  "no visible click target for Zebra Clock")
    click_fixture_point(point)
    state = until(lambda: exact_source(file, source), "Files prerequisite did not render exact island source")
    require(state["tabs"] == 1 and state["selected"] == [key], "Files prerequisite chose the wrong document")
    if args.expect == "no-files":
        slot = probe_json("filesTarget")
        require(slot and not slot["button"] and not slot["popup"], f"Files action already exists: {slot}")
        click_fixture_point(slot["point"])
        require(probe_json("filesTarget") == slot and exact_source(file, source) == state,
                "blank Files seat changed the editor")
        capture("files-island", win)
        print(f"PASS Files prerequisites: {file} renders {len(source)} exact characters; tab-band click leaves it open")
        return

    check_code_geometry(state)
    capture("files-island", win)
    title, file_only = "Zebra Clock files", "Settings.qml"
    popup, rows = open_list(title)
    witnesses["wide"] = popup
    popup_fit(popup, showing_source=True)
    require(rows[file_only]["description"] == "The settings page"
            and rows[file]["description"] == "Draws the panel"
            and not any(row["remove"]["box"] for row in rows.values()), f"incorrect Files descriptions/actions: {rows}")
    capture("files-list", win)
    use_row(file_only, "read")
    settings_source = (install / file_only).read_text()
    state = until(lambda: exact_source(file_only, settings_source), "file-only source did not render")
    require(state["tabs"] == 2 and not probe_json("filesTarget")["popup"], "file-only row did not use the same tab flow")
    check_repeated_tab_switches(call, exact_source, (file, source), (file_only, settings_source))

    popup, _ = open_list(title)
    if not args.files_legacy_band:
        for _ in range(len(popup["rows"]) + 2):
            fixture_input("key", "tab")
            popup = probe_json("filesState")
            focused = next((row for row in popup["rows"] if row["read"]["visualFocus"]), None)
            if focused:
                witnesses["read-keyboard"] = focused
                break
        require("read-keyboard" in witnesses, "Tab never reached a visible Files row")
        require(focused["read"]["paint"]["border"] > 0, "keyboard focus has no visible row outline")
        capture("files-read-keyboard", win)
    click(popup["add"])
    until(lambda: (state := probe_json("filesState")) and state["input"]["focus"], "New file did not focus the name")
    capture("files-name", win)
    for code in ("shift-s", "u", "n", "dot", "q", "m", "l"):
        fixture_input("key", code)
    popup = until(lambda: (state := probe_json("filesState")) and state["input"]["text"] == "Sun.qml" and state,
                  "typed name did not reach the displayed field")
    click(popup["submit"])
    sun = "Sun.qml"
    text = "import QtQuick\n\nItem {}\n"
    source_id, plugin_id = key.split(":", 1)
    journal = profile / "config" / "plugins" / owner / "data" / "drafts" / f"{plugin_id}-{source_id}" / "draft.json"
    state = until(lambda: exact_source(sun, text), "new draft did not open with its exact source")
    require(state["tabs"] == 3 and journal.is_file() and json.loads(journal.read_text())["changes"] == {sun: text},
            f"Sun tab did not follow a durable draft: {journal}")
    popup, rows = settled(title)
    popup_fit(popup, showing_source=True)
    require(rows[sun]["description"] == "Your file" and [path for path, row in rows.items() if row["remove"]["box"]] == [sun],
            "only the added file may be deleted")
    observe_promotion("New file")
    capture("files-sun", win)
    use_row(sun, "remove")
    popup, rows = settled(title)
    require(sun not in rows and file in rows and file_only in rows and not journal.exists()
            and probe_json("sourceTabState")["tabs"] == 2, "acknowledged deletion did not remove the draft and its exact tab")
    observe_promotion("Delete file")
    require({path: path.read_bytes() for path in install.rglob("*") if path.is_file()} == originals,
            "Files changed the installed payload")
    full = geometry("Files full")
    action("fullscreen-window", win)
    until(lambda: call("m9Editor", "fullscreen") == "false", "Files window did not return to normal")
    action("set-window-width", win, "900")
    geometry("Files narrow", lambda boxes: boxes["TitleBand"][2] < full["TitleBand"][2])
    witnesses["narrow"] = settled(title)[0]
    popup_fit(witnesses["narrow"], showing_source=True)
    capture("files-narrow", win)
    dismiss()
    witnesses["focus"] = probe_json("filesTarget")["appearance"]
    capture("files-focus", win)
    print("PASS Files: no-tab owner, file-only source, durable New/Delete, original payload, narrow popup and Escape focus")
    (profile / "files-style.json").write_text(json.dumps(witnesses, indent=2) + "\n")
    return files_mock_failures(witnesses)


def right(box):
    return box[0] + box[2]


def files_mock_failures(witnesses):
    idle = witnesses["tool-idle"]
    hover = witnesses["tool-hover"]
    wide = witnesses["wide"]
    read = witnesses["read-hover"]
    remove = witnesses["remove-hover"]
    pressed_read = witnesses["read-pressed"]
    pressed_remove = witnesses["remove-pressed"]
    checks = {
        "quiet-tool": (not idle["outlined"] and idle["paint"]["border"] == 0 and hover["paint"]["border"] == 0
            and witnesses["focus"]["focus"] and witnesses["focus"]["visualFocus"]
            and witnesses["focus"]["paint"]["border"] > 0),
        "files-seat": right(wide["pane"]) - right(wide["tool"]) > 2 and all(
            abs(right(state["popup"]) - right(state["tool"])) <= 1 for state in (wide, witnesses["narrow"])),
        "row-height": all(abs(row["read"]["box"][3] - 44 * wide["scale"]) <= 1 for row in wide["rows"]),
        "row-wide-hover": bool(read["paint"]["box"] and remove["paint"]["box"]
            and read["paint"]["fill"] == remove["paint"]["fill"] != wide["rows"][0]["paint"]["fill"]
            and (not witnesses.get("read-keyboard") or witnesses["read-keyboard"]["paint"]["fill"] == read["paint"]["fill"])
            and remove["paint"]["box"][0] == remove["read"]["box"][0]
            and right(remove["paint"]["box"]) >= right(remove["remove"]["box"])),
        "separate-press": (pressed_read["paint"]["fill"] != read["paint"]["fill"]
            and pressed_remove["remove"]["paint"]["fill"] != remove["remove"]["paint"]["fill"]
            and pressed_remove["paint"]["fill"] == remove["paint"]["fill"]),
        "popup-radius": bool(wide["surface"]["box"] and wide["surface"]["radius"] == wide["mediumRadius"]),
        "quiet-new": not wide["add"]["outlined"] and wide["add"]["paint"]["border"] == 0,
    }
    return [name for name, ok in checks.items() if not ok]


def exact_draft_source(probe_json, key, file, text):
    state = probe_json("sourceTabState") or {}
    opened = state.get("opened") or {}
    return state if (opened.get("key"), opened.get("file"), state.get("visibleSource")) == (key, file, text) else None


def open_draft_source(call, probe_json, key, file, text):
    point = until(lambda: json.loads(call("m9Editor", "codeIslandPoint", "Zebra Clock") or "null"),
                  "no visible click target for Zebra Clock")
    click_fixture_point(point)
    return until(lambda: exact_draft_source(probe_json, key, file, text), "draft did not render the exact island source")


def check_serving_panel(call, current, file, draft, message):
    marked = call("m9Editor", "markedDraft", file, draft)
    require(marked is not None, "preview marking probe did not return source")
    staged = Path(unquote(urlsplit(current["source"]).path)).read_bytes()
    require(staged == json.loads(marked).encode("utf-8"), message)


def check_draft_input(args, call, probe_json, profile, owner, win, capture, observe_promotion, before):
    if args.expect == "green":
        for units in ("draftUnits", "documentUnits"):
            result = call("m9Editor", units)
            require(result == "PASS", f"{units}: {result}")
        print("PASS draft and document units")
    source_id = owner.split(":", 1)[0]
    plugin_id, file = "playground-example-clock", "SpecialPanel.qml"
    key = f"{source_id}:{plugin_id}"
    install = profile / "config" / "plugins" / key / "1.0.0"
    source = (install / file).read_text()
    originals = {path: path.read_bytes() for path in install.rglob("*") if path.is_file()}
    state = open_draft_source(call, probe_json, key, file, source)
    check_code_geometry(state)
    x, y, width, height = state["boxes"][-1]
    require(width > 16 and height > 16, f"source was too small for the input probe: {state['boxes']}")
    click_fixture_point((round(x + 8), round(y + 8)))
    until(lambda: (state := exact_draft_source(probe_json, key, file, source)) and state["sourceFocused"],
          "real source click did not focus the editor")
    fixture_input("key", "ctrl-home")
    fixture_input("key", "spc")
    if args.expect == "no-edit":
        state = probe_json("sourceTabState")
        require(state["visibleSource"] == source and state["sourceFocused"] and state["readOnly"],
                "draft baseline did not observe the focused, unchanged read-only source")
        print(f"PASS draft input prerequisites: focused real source and delivered QMP edit; {len(source)} characters unchanged")
        capture("draft-input", win)
        return None
    edited = " " + source
    until(lambda: exact_draft_source(probe_json, key, file, edited), "QMP edit did not change the rendered source")
    journal = profile / "config" / "plugins" / owner / "data" / "drafts" / f"{plugin_id}-{source_id}" / "draft.json"

    def saved():
        if not journal.is_file():
            return None
        contents = journal.read_bytes()
        return contents if json.loads(contents)["changes"] == {file: edited} else None

    contents = until(saved, "no durable journal with the exact edited text")
    current = observe_promotion("draft edit")
    check_serving_panel(call, current, file, edited, "serving preview came from stale text")
    require(installed_state(profile) == before and all(path.read_bytes() == body for path, body in originals.items())
            and not probe_json("livePreview")["native"], "typing changed native selection or installed files")
    print("PASS draft edit: real source input, exact durable journal and serving revision; native unchanged")
    capture("draft-input", win)
    return key, file, edited, journal, contents, originals, before


def check_apply_readback(call, probe_json, profile, owner, observe_promotion, before, win, capture):
    source_id = owner.split(":", 1)[0]
    plugin_id, file = "playground-example-clock", "Value.qml"
    key = f"{source_id}:{plugin_id}"
    install = profile / "config" / "plugins" / key / "1.0.0"
    original = (install / file).read_text()
    # Edit the actual installed fixture's value through Qt's TextEdit.
    require('"shipped"' in original, "native reader fixture has no shipped marker")
    call("m9Editor", "applyFixtureOpen", key, file)
    state = until(lambda: exact_draft_source(probe_json, key, file, original), "could not read native sibling in the editor")
    clean = probe_json("applyStyle")
    require(clean and not clean["footer"] and not clean["apply"]["box"], "a clean document presented Apply")
    capture("apply-clean", win)
    x, y, _, _ = state["boxes"][-1]
    click_fixture_point((round(x + 8), round(y + 8)))
    until(lambda: (state := exact_draft_source(probe_json, key, file, original)) and state["sourceFocused"],
          "native sibling did not take text focus")
    # From end of document: skip the final newline, space, brace and quote.
    fixture_input("key", "ctrl-end")
    for _ in range(4):
        fixture_input("key", "left")
    fixture_input("key", "shift-1")
    edited = original.replace('"shipped"', '"shipped!"')
    until(lambda: exact_draft_source(probe_json, key, file, edited), "native sibling edit did not reach the source")
    journal = profile / "config" / "plugins" / owner / "data" / "drafts" / f"{plugin_id}-{source_id}" / "draft.json"
    until(lambda: journal.is_file() and json.loads(journal.read_text())["changes"] == {file: edited},
          "native sibling edit was not durable")
    draft_base = json.loads(journal.read_text())["base"]
    observe_promotion("native sibling draft")
    require(installed_state(profile) == before and probe_json_for_key(call, "applyFixtureNative", key) is None,
            "the disabled plugin loaded or changed during preview")

    def history():
        call("m9Editor", "applyFixtureHistory", key)
        return until(lambda: probe_json("applyFixtureHistoryReceipt"), "history read did not settle")

    control = until(lambda: (row := probe_json("applyFixtureControl")) and row["enabled"] and row, "Apply never enabled")
    dirty = probe_json("applyStyle")
    capture("apply-dirty", win)
    click_fixture_point(control["point"])
    until(lambda: not journal.exists(), "Apply did not clear the applied generation")
    require(installed_state(profile) == before and probe_json_for_key(call, "applyFixtureNative", key) is None,
            "Apply enabled or loaded the disabled plugin")
    after = history()
    require(after["ok"] and len(after["value"]) == 2 and after["value"][0]["current"]
            and after["value"][1]["commit"] == draft_base and after["value"][1]["kind"] == "original",
            f"Apply did not append one current row above the draft's original base: {after}")
    observe_promotion("native Apply")
    applied = until(lambda: (style := probe_json("applyStyle")) and not style["footer"] and style,
                    "successful Apply left the dirty footer visible")
    call("m9Editor", "applyFixtureEnable", key)
    native = until(lambda: (row := probe_json_for_key(call, "applyFixtureNative", key)) and row.get("value") == "shipped!" and row,
                   "first native Main did not read the sibling from Apply")
    native_root = Path(unquote(urlsplit(native["path"]).path))
    require(native_root != install and native_root.name.endswith(after["value"][0]["commit"][:12])
            and (native_root / file).read_text() == edited and (install / file).read_text() == original,
            f"native Main loaded the wrong path or overwrote installed bytes: {native}")
    print("PASS native Apply: real button, one history row, still disabled until normal enable, first native Main reads edited sibling")
    (profile / "apply-style.json").write_text(json.dumps({"clean": clean, "dirty": dirty, "applied": applied}, indent=2) + "\n")
    button = dirty["apply"]
    checks = {
        "status-segments": (dirty["lead"]["text"] == "Changes not applied to disk yet."
            and dirty["lead"]["color"] == dirty["standout"] and dirty["detail"]["box"]
            and dirty["detail"]["color"] == dirty["neutral"]
            and right(dirty["lead"]["box"]) <= dirty["detail"]["box"][0]),
        "apply-shape": (abs(button["box"][3] - 36 * dirty["scale"]) <= 1
            and 0 < button["paint"]["radius"] < button["box"][3] / 2),
    }
    return [name for name, ok in checks.items() if not ok]


def probe_json_for_key(call, method, key):
    return json.loads(call("m9Editor", method, key) or "null")


def check_live_preview(args, call, probe_json, win, capture, log, profile, owner, action, geometry):
    before = installed_state(profile)
    check_release_event_units()
    require(call("m9Editor", "previewUnits") == "PASS", "preview JS units failed")
    require(call("m9Editor", "inspectFixtures") == "true", "could not start fixture inspections")
    receipts = until(lambda: probe_json("inspectionResults"), "inspections did not settle")
    require([row[:3] for row in receipts] == [[True, "", ""], [False, "process", "SpecialPanel.qml"], [True, "", ""]],
            f"static admission prerequisites not reached: {receipts}")
    for name in ("Zebra Clock", "Amber Renderer"):
        require(call("m9Editor", "addFixturePlugin", name) == "true", f"could not add {name}")
    if args.expect == "red":
        state = probe_json("livePreview")
        require(state == {"pills": 2, "admitted": [], "refused": [], "native": [], "content": False}
                and ADMITTED_CONSTRUCTION not in log.read_text(), f"missing admitted view assertion not reached: {state}")
        capture("live-preview", win)
        print("PASS red: both installed rows added and static receipts settled; admitted M8 view is missing")
        return None, []

    def admitted_visible():
        state = probe_json("livePreview")
        if (state and state["content"] and len(state["admitted"]) == 1
                and state["admitted"][0][:3] == ["panel", "instantiated", True]):
            return state
        return None

    state = until(admitted_visible, "admitted M8 view did not render in the editor owner")
    initial = until(lambda: probe_json("watchPreview"), "admitted content did not match a serving receipt")
    require(initial["revision"] == state["admitted"][0][3], f"serving receipt and registry differ: {initial}, {state}")
    promoted = [initial]

    def observe_promotion(operation):
        previous = promoted[-1]
        receipt = until(lambda: (current := probe_json("watchPreview")) and current["revision"] != previous["revision"] and current,
                         f"{operation} did not promote a new serving preview revision")
        promoted.append(receipt)
        return receipt

    require(not state["refused"] and not state["native"] and ADMITTED_CONSTRUCTION in log.read_text(),
            f"missing completion marker or an out-of-owner/refused view appeared: {state}")
    require(installed_state(profile) == before and call("m9Editor", "targetUnchanged") == "true",
            "preview changed installed/native state")
    if args.case != "syntax":
        # The preview regressions own the caption and its geometry. The syntax
        # case proves its render in the source pane, not the refusal placeholder.
        boxes = until(lambda: probe_json("refusalGeometry"), "refused pane has no laid-out caption")
        _, _, pane_width, pane_height = boxes["pane"]
        x, y, width, height = boxes["caption"]
        delta = (x + width / 2 - pane_width / 2, y + height / 2 - pane_height / 2)
        require(abs(delta[0]) <= 0.5, f"refusal caption is not horizontally centered: {boxes}")
        require(delta[1] > 0.5 if args.expect == "old-caption" else abs(delta[1]) <= 0.5,
                f"unexpected refusal caption vertical offset {delta[1]}: {boxes}")
        (profile / "refusal-geometry.json").write_text(json.dumps(boxes) + "\n")
        print(f"PASS refusal caption ({args.expect}): center offset {delta}")
        capture("live-preview", win)
        if args.capture:
            pixels = command("magick", str(profile / "live-preview.png"), "-fill", "black", "+opaque", "#ba187c",
                             "-fill", "white", "-opaque", "#ba187c", "-format", "%[fx:mean*w*h]", "info:", check=True)
            require(float(pixels.stdout) > 1000, "admitted panel pixels missing from output")
    if args.case == "code-tabs":
        check_code_tabs(args, call, win, capture, profile, owner, action, geometry)
    files_mock = []
    if args.case == "files":
        files_mock = check_files(args, call, probe_json, profile, owner, win, capture, action, geometry, observe_promotion)
    recovery = None
    if args.case == "drafts":
        recovery = check_draft_input(args, call, probe_json, profile, owner, win, capture, observe_promotion, before)
    if args.case == "apply":
        files_mock = check_apply_readback(call, probe_json, profile, owner, observe_promotion, before, win, capture)
    if args.case == "syntax":
        check_syntax(call, probe_json, win, capture, profile, owner)
    if args.case in ("code-tabs", "files"):
        require(installed_state(profile) == before and call("m9Editor", "targetUnchanged") == "true",
                "opening source changed installed/native state")
    # Sample and remove in the same IPC turn. A queued preview request can
    # invalidate a separate read between two IPC calls (notably after Delete).
    final = until(lambda: probe_json("releasePreview"), "no serving preview at removal")
    if final != promoted[-1]:
        promoted.append(final)
    check_release(promoted, profile, log)
    if recovery:
        action("close-window", win)
        until(lambda: call("m9Editor", "editorVisible") == "false", "compositor close did not hide the editor")
    print(f"PASS live-preview: owner-scoped panel rendered; no refused/native view: {state}")
    return recovery, files_mock


def glyph_colors(frame, box):
    x, y, width, height = box
    require(x >= 0 and y >= 0 and width > 0 and height > 0, f"invalid glyph box: {box}")
    pixels = subprocess.run(["magick", str(frame), "-crop", f"{width}x{height}+{x}+{y}",
                             "-depth", "8", "rgb:-"], check=True, capture_output=True, timeout=5).stdout
    require(len(pixels) == width * height * 3, f"clipped glyph box: {box}")
    colors = Counter(zip(pixels[::3], pixels[1::3], pixels[2::3]))
    return strongest_glyph_color(colors)


def strongest_glyph_color(colors):
    background = colors.most_common(1)[0][0]
    # With LCD antialiasing, the red, green and blue glyph coverages can
    # peak at different pixels. Estimate the ink one channel at a time;
    # require support beyond isolated pixels rather than choosing a fringe.
    support = max(2, sum(colors.values()) // 100)
    ink = []
    for channel, backdrop in enumerate(background):
        histogram = Counter()
        for rgb, count in colors.items():
            histogram[rgb[channel]] += count
        count = 0
        for value in sorted(histogram, key=lambda v: abs(v - backdrop), reverse=True):
            count += histogram[value]
            if count >= support:
                ink.append(value)
                break
    require(sum(abs(a - b) for a, b in zip(ink, background)) >= 48, "glyph box contains no readable text")
    return tuple(ink)


def check_undo_redo(installed, call, probe_json, capture):
    (key, _, directory), = installed
    panel, bar = "Panel.qml", "BarWidget.qml"
    originals = {file: (directory / file).read_text() for file in (panel, bar)}
    width_anchor = "Math.min(340 * theme.uiScaleRatio,"
    offset = originals[panel].index(width_anchor) + len("Math.min(340")
    insertion = " + 24"
    edited = originals[panel][:offset] + insertion + originals[panel][offset:]
    def buttons(undo, redo):
        a, b, files = probe_json("historyButtons")
        return [a, b] if (a["visible"] and b["visible"] and a["enabled"] == undo and b["enabled"] == redo
                          and a["x"] < b["x"] < files["x"] and a["y"] == b["y"] == files["y"]
                          and a["height"] == b["height"] == files["height"]) else None

    def served(width, new_revision=None):
        rows = json.loads(call("m9Examples", "clockIslands"))
        return next((row for row in rows if row["role"] == "panel" and row["attempt"] == "loaded"
                     and row["preferred"][0] == width and row["revision"] != new_revision), None)

    def exact(file, text):
        return exact_draft_source(probe_json, key, file, text)

    def open_clock_source(file):
        call("m9Editor", "applyFixtureOpen", key, file)
        return until(lambda: exact(file, originals[file]), f"did not display Clock's {file}")

    def history(undo, redo):
        return until(lambda: buttons(undo, redo), f"wrong toolbar state for undo={undo}, redo={redo}")

    open_clock_source(panel)
    baseline = until(lambda: served(340), "Clock panel did not load at its initial width")
    history(False, False)
    capture("history-empty")
    require(call("m9Examples", "insertSource", str(offset), insertion) == "true", "could not edit panel")
    changed = until(lambda: served(364, baseline["revision"]), "preview did not display the wider panel")
    history(True, False)
    capture("history-undo")
    state = open_clock_source(bar)
    history(False, False)
    x, y, _, _ = state["boxes"][-1]
    click_fixture_point((round(x + 8), round(y + 8)))
    until(lambda: probe_json("sourceTabState")["sourceFocused"], "native click did not focus the bar source")
    fixture_input("key", "ctrl-home")
    fixture_input("key", "spc")
    until(lambda: exact(bar, " " + originals[bar]), "native key did not edit the bar")
    check_repeated_tab_switches(call, exact, (panel, edited), (bar, " " + originals[bar]))
    # A click on the code focuses the active TextEdit regardless of tab order.
    x, y, _, _ = exact(bar, " " + originals[bar])["boxes"][-1]
    click_fixture_point((round(x + 8), round(y + 8)))
    until(lambda: probe_json("sourceTabState")["sourceFocused"], "native click did not refocus the bar source")
    fixture_input("key", "ctrl-z")
    until(lambda: exact(bar, originals[bar]), "Ctrl+Z did not restore the bar")
    history(False, True)

    click_fixture_point(json.loads(call("m9Editor", "sourceTabPoint", "0")))
    until(lambda: exact(panel, edited), "returning to the panel lost its edit")
    undo, _ = history(True, False)
    # Set a known starting point: pointer selection need not move tab focus.
    require(call("m9Editor", "focusFirstSourceTab") == "true", "could not focus the first source tab")
    fixture_input("key", "shift-tab")
    until(lambda: (button := probe_json("historyButtons")[0])["focus"] and button["ring"] > 0,
          "keyboard navigation did not show an Undo focus ring")
    capture("history-focus")
    click_fixture_point((undo["x"], undo["y"]))
    until(lambda: (state := exact(panel, originals[panel])) and state["sourceFocused"], "Undo did not restore and focus the panel code")
    narrow = until(lambda: served(340, changed["revision"]), "Undo did not restore the preview width")
    _, redo = history(False, True)
    capture("history-redo")
    click_fixture_point((redo["x"], redo["y"]))
    until(lambda: (state := exact(panel, edited)) and state["sourceFocused"], "Redo did not restore and focus the edited code")
    until(lambda: served(364, narrow["revision"]), "Redo did not reapply the preview width")
    history(True, False)
    print("PASS Undo/Redo: separate tabs, native Ctrl+Z, focus ring, pointer clicks and preview width 340 -> 364 -> 340 -> 364")


def check_syntax(call, probe_json, win, capture, profile, owner):
    plugin = "playground-example-clock"
    key = f"{owner.split(':', 1)[0]}:{plugin}"
    file = "SpecialPanel.qml"
    installed = profile / "config" / "plugins" / key / "1.0.0" / file
    source = installed.read_text()
    open_draft_source(call, probe_json, key, file, source)

    def laid_out_source():
        exact = exact_draft_source(probe_json, key, file, source) or {}
        boxes = exact.get("boxes")
        return exact if boxes and all(width > 0 and height > 0 for _, _, width, height in boxes) else None

    state = until(laid_out_source, "syntax source pane did not acquire positive geometry after niri committed fullscreen")
    print(f"GEOMETRY syntax editor: {state['boxes']}")
    check_code_geometry(state)
    lines = "\n".join(str(i) for i in range(1, source.count("\n") + 2))
    require(not state["readOnly"] and state["gutter"] == lines and state["tabs"] == 1,
            "syntax fixture did not render editable source and its exact gutter")
    point = probe_json("syntaxState")
    require(point and all(point["tokens"]),
            f"unexpected source before edit: {point}")
    capture("syntax-source", win)
    result = {"boxes": state["boxes"], "tokens": point["tokens"],
              "colors": [glyph_colors(profile / "syntax-source.png", box) for box in point["tokens"]]}
    (profile / "syntax.json").write_text(json.dumps(result) + "\n")
    print(f"PASS syntax prerequisites: exact installed text, editable control, gutter and rendered glyph samples {result['colors']}")

    x, y, _, _ = state["boxes"][-1]
    click_fixture_point((round(x + 8), round(y + 8)))
    until(lambda: probe_json("sourceTabState")["sourceFocused"], "native click did not focus source")
    fixture_input("key", "ctrl-home")
    fixture_input("key", "spc")
    edited = until(lambda: exact_draft_source(probe_json, key, file, " " + source), "native edit did not reach the document")
    require(edited["gutter"] == lines, "native edit changed the gutter")
    capture("syntax-edited", win)
    fixture_input("key", "ctrl-z")
    restored = until(lambda: exact_draft_source(probe_json, key, file, source), "native undo did not restore the document")
    require(restored["gutter"] == lines, "native undo changed the gutter")
    require(installed.read_text() == source, "syntax edit changed installed source")
    print("PASS syntax editing: native edit and undo, gutter and installed source unchanged")


def check_syntax_colors(reference_path, result):
    def separated(first, second):
        return max(abs(a - b) for a, b in zip(first, second)) > 20

    colors = result["colors"]
    require(separated(*colors), f"M9_SYNTAX_COLORS_MISSING: keyword and string have similar ink: {colors}")
    print(f"PASS built-in syntax colors: keyword and string differ: {colors}")
    if reference_path is not None:
        reference = json.loads(reference_path.read_text())
        require(reference == result, f"mask changed rendered ink or geometry: unmasked={reference}, masked={result}")
        print("PASS masked syntax colors: same ink and geometry with the KDE module hidden")


def require_separate_clock_profiles(parser, args):
    flags = [flag for flag, enabled in (
        ("--clock-geometry", args.clock_geometry),
        ("--clock-highlight", args.clock_highlight),
        ("--undo-redo", args.undo_redo),
        ("--compositor-reopen", args.compositor_reopen),
    ) if enabled]
    if len(flags) > 1:
        parser.error("These Clock checks change the draft and need a clean profile each; "
                     "run them as separate invocations: " + " ".join(flags))


def build_parser():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("shell", "catalog", "output"):
        parser.add_argument(f"--{name}", type=lambda path: Path(path).resolve(), required=True)
    parser.add_argument("--guest-uuid", required=True)
    parser.add_argument("--case", choices=("window", "window-controls", "preview", "live-preview", "code-tabs", "files", "drafts", "apply", "workspace", "focus", "drawer-dismissal", "syntax", "examples", "divider-readiness"), default="window")
    parser.add_argument("--example", choices=("clock", "weather", "both"), default="both")
    parser.add_argument("--example-record", action="store_true", help="record the running example panels as catalog assets")
    parser.add_argument("--example-seed", action="store_true", help="fixture-install examples without exercising Settings")
    parser.add_argument("--installed-version-label", action="store_true", help="verify the title shows the installed version, not the catalog version")
    parser.add_argument("--clock-geometry", action="store_true", help="record Clock island geometry across draft swaps")
    parser.add_argument("--clock-highlight", action="store_true", help="verify real Clock source hover, diagnostics and unmarked Apply")
    parser.add_argument("--undo-redo", action="store_true", help="verify Clock Undo and Redo with real toolbar input")
    parser.add_argument("--compositor-reopen", action="store_true", help="close and reopen the Clock workspace through niri")
    parser.add_argument("--picker-previews", action="store_true", help="verify a real preview and a missing preview in the picker")
    parser.add_argument("--example-preview-warning", action="store_true", help="measure last-good preview notice geometry after a broken Weather edit")
    parser.add_argument("--example-diagnostics", action="store_true", help="click a source diagnostic and observe TextEdit navigation and Undo")
    parser.add_argument("--expect", choices=("red", "green", "old-caption", "no-code-tab", "no-files", "no-edit", "no-library", "legacy-panel"), required=True)
    parser.add_argument("--capture", action="store_true", help="capture guest frames under --output")
    parser.add_argument("--files-legacy-band", action="store_true", help="assert the archived pre-drafts Files tool band")
    parser.add_argument("--files-raw", action="store_true", help="measure Files/Apply visuals but gate only existing functional behavior")
    parser.add_argument("--diagnostic-input", choices=("both", "keyboard", "pointer"), default="both",
                        help="isolate cross-file diagnostics input without skipping the same-file pointer check")
    parser.add_argument("--syntax-reference", type=Path, help="syntax.json from the unmasked built-in renderer run")
    parser.add_argument("--syntax-mask", type=Path, help="empty guest workspace directory to mask the optional QML module")
    return parser


def main():
    parser = build_parser()
    args = parser.parse_args()
    require_separate_clock_profiles(parser, args)
    if args.case == "window-controls" and args.expect != "green":
        parser.error("--case window-controls requires --expect green")
    if args.clock_geometry and (args.case != "examples" or args.example != "clock" or args.example_record):
        parser.error("--clock-geometry requires an examples run with Clock and no --example-record")
    if args.clock_highlight and (args.case != "examples" or args.example != "clock" or args.example_record):
        parser.error("--clock-highlight requires an examples run with Clock and no --example-record")
    if args.undo_redo and (args.case != "examples" or args.example != "clock" or args.example_record):
        parser.error("--undo-redo requires an examples run with Clock and no --example-record")
    if args.compositor_reopen and (args.case != "examples" or args.example != "clock" or args.example_record or args.capture):
        parser.error("--compositor-reopen requires an examples run with Clock, no --example-record and no --capture")
    if args.picker_previews and (args.case != "window" or args.expect != "green" or args.capture):
        parser.error("--picker-previews requires a green window run without --capture")
    if args.installed_version_label and (args.case != "examples" or not args.example_seed):
        parser.error("--installed-version-label requires an examples run with --example-seed")
    if (args.example_preview_warning or args.example_diagnostics) and (args.case != "examples" or args.example == "clock" or args.example_record):
        parser.error("warning and diagnostics checks require an examples run with Weather and no --example-record")
    if args.case == "syntax" and (not args.capture or args.expect != "green"):
        parser.error("--case syntax requires --capture and --expect green")
    if args.syntax_reference is not None and (args.case != "syntax" or args.syntax_mask is None):
        parser.error("--syntax-reference requires a masked syntax run")
    if args.expect == "no-library" and args.case != "window":
        parser.error("no-library requires --case window")
    if (args.expect == "no-files" and args.case != "files") or (args.case == "files" and args.expect not in ("no-files", "green")):
        parser.error("--case files requires --expect no-files or green; no-files requires --case files")
    if (args.expect == "no-edit" and args.case != "drafts") or (args.case == "drafts" and args.expect not in ("no-edit", "green")):
        parser.error("--case drafts requires --expect no-edit or green; no-edit requires --case drafts")
    require(Path.cwd() == ROOT and Path(os.environ["TMPDIR"]) == ROOT / "tmp", "wrong guest workspace")
    require(command("id", "-un", check=True).stdout.strip() == "tester", "wrong guest account")
    dmi = command("sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid", check=True).stdout.strip()
    require(dmi == args.guest_uuid, "wrong guest identity")
    require(args.output.is_relative_to(ROOT / "runs"), "output must be in the guest runs directory")
    if args.syntax_mask is not None:
        args.syntax_mask = args.syntax_mask.resolve(strict=True)
        require((args.case == "syntax" or (args.case == "examples" and (args.example_diagnostics or
                (args.example == "clock" and args.example_seed and args.expect == "green"))))
                and args.syntax_mask.is_relative_to(ROOT / "tmp")
                and args.syntax_mask.is_dir() and not any(args.syntax_mask.iterdir()), "invalid syntax module mask")
    args.output.mkdir(mode=0o700)
    run(args)


if __name__ == "__main__":
    main()
