"""Exercise example surfaces after a fixture or real Settings install."""

import json
import re
import shutil
import subprocess
import time
from pathlib import Path

from integration import put_json, require


def stable_download_point(target, until, name, clock=time.monotonic):
    # Fullscreen and delegate layout can settle in different event turns.
    previous = None
    since = 0

    def settled():
        nonlocal previous, since
        button = target()
        point = (round(button["x"]), round(button["y"])) if button else None
        now = clock()
        if point != previous:
            previous, since = point, now
        elif point is not None and now - since >= 0.3:
            return point
        return None

    return until(settled, f"native Download position did not settle for {name}")

def stage(profile, local_catalog, catalog):
    (profile / "shell" / "VERSION").write_text("0.14.0\n")
    print("FIXTURE examples: disposable profile VERSION set to 0.14.0")
    put_json(profile / "config" / "settings" / "ui.json", {"settingsPanelMode": "window"})
    inventory = json.loads((local_catalog / "registry.json").read_text())
    published = json.loads((catalog / "registry.json").read_text())["plugins"]
    # Examples exist only in the isolated catalog until Settings installs them.
    for row in published:
        name = row["id"]
        if name.startswith("playground-example-"):
            shutil.copytree(catalog / name, local_catalog / name)
            inventory["plugins"].append(row)
    put_json(local_catalog / "registry.json", inventory)


def seed(profile, local_catalog, owner, catalog, example):
    """Fixture install for paired controls; never a Settings proof."""
    prefix = owner.split(":", 1)[0]
    slugs = ("clock", "weather") if example == "both" else (example,)
    root = profile / "config"
    state = json.loads((root / "plugins.json").read_text())
    inventory = json.loads((local_catalog / "registry.json").read_text())
    rows = {row["id"]: row for row in json.loads((catalog / "registry.json").read_text())["plugins"]}
    installed, missing = [], []
    for slug in slugs:
        name = f"playground-example-{slug}"
        if name not in rows:
            missing.append(name)
            continue
        key = f"{prefix}:{name}"
        version = rows[name]["version"]
        folder = root / "plugins" / key
        shutil.copytree(catalog / name, local_catalog / name)
        shutil.copytree(catalog / name, folder / version)
        put_json(folder / ".versions.json", {"active": version, "previous": None})
        state["states"][key] = {"enabled": True, "sourceUrl": local_catalog.as_uri()}
        inventory["plugins"].append(rows[name])
        installed.append((key, rows[name]["name"], folder / version))
    put_json(root / "plugins.json", state)
    put_json(local_catalog / "registry.json", inventory)
    print("FIXTURE examples: direct fixture install; Settings not tested")
    return missing, installed


def probe():
    return Path(__file__).with_name("examples-probe.inc").read_text()


def install_settings_probe(shell):
    # Same disposable-shell marker and observer as the native catalog #50 test.
    available_path = shell / "Modules/Panels/Settings/Tabs/Plugins/AvailableSubTab.qml"
    available = available_path.read_text()
    old = '  id: root\n'
    require(available.count(old) == 1, "Available root marker must be unique")
    available = available.replace(old, old + '  objectName: "pm-available"\n  readonly property var pmRows: availablePluginsRepeater.model\n', 1)
    old = '              onClicked: installPlugin(modelData)'
    require(available.count(old) == 1, "Available Download handler marker must be unique")
    available_path.write_text(available.replace(old, '''              objectName: "pm-download"
              onClicked: {
                console.info("PM_NATIVE_HANDLER", modelData.key, modelData.source?.url);
                installPlugin(modelData);
              }''', 1))
    return Path(__file__).with_name("examples-settings.inc").read_text()


def check_catalog(profile, owner, catalog, example, call, until, fullscreen, capture, gesture):
    source = (profile / "catalog").as_uri()

    def rows(search):
        return [row for row in json.loads(call("pmNative", "rows", search) or "[]") if row["source"] == source]

    prefix = owner.split(":", 1)[0]
    slugs = ("clock", "weather") if example == "both" else (example,)
    names = [f"playground-example-{slug}" for slug in slugs]
    root = profile / "config"
    states = json.loads((root / "plugins.json").read_text())["states"]
    require(all(f"{prefix}:{key}" not in states and not (root / "plugins" / f"{prefix}:{key}").exists()
                for key in names), "example was preseeded")
    call("settings", "openTab", "plugins/1")
    win = fullscreen()
    loaded_rows = until(lambda: (data := rows("")) and any(row["id"] == "playground-conflict" for row in data) and data,
                        "Settings did not open with the local control row")
    put_json(profile / "settings-catalog.json", loaded_rows)
    print("PASS examples prerequisites: native Settings opened; local catalog control row; no installed examples")
    available = {row["id"] for row in loaded_rows if not row["downloaded"]}
    missing = [name for name in names if name not in available]
    expected = {row["id"]: row for row in json.loads((catalog / "registry.json").read_text())["plugins"]}
    installed = []
    receipts = []
    for name in (name for name in names if name not in missing):
        key = f"{prefix}:{name}"
        title = expected[name]["name"]
        until(lambda: any(row["id"] == name for row in rows(title)), f"native Available search did not find {name}")

        def target():
            row = json.loads(call("pmNative", "download", name) or "null")
            return row if row and (row["width"], row["height"]) == (1920, 1080) and row["key"] == key and row["source"] == source else None

        point = stable_download_point(target, until, name)
        gesture("move", *point)
        until(lambda: (row := target()) and row["hovering"] and (round(row["x"]), round(row["y"])) == point,
              f"pointer did not reach the settled native Download for {name}")
        capture(f"settings-download-{name}", win)
        gesture("click", *point)
        folder = root / "plugins" / key
        def enabled():
            states = json.loads((root / "plugins.json").read_text())["states"]
            return (states.get(key, {}).get("enabled") and (folder / ".versions.json").is_file()
                    and any(row["id"] == name and row["downloaded"] and row["enabled"] for row in rows(title)))
        until(enabled, f"Settings Download did not install and enable {name}")
        require(not call("pmNative", "download", name), f"Download still visible for {name}")
        require(f"PM_NATIVE_HANDLER {key} {source}" in (profile / "launch.log").read_text(),
                f"click did not invoke the real Download handler for {name}")
        version = json.loads((folder / ".versions.json").read_text())["active"]
        require(version == expected[name]["version"], f"Settings installed unexpected {name} version: {version}")
        def payload(path):
            return {file.relative_to(path): file.read_bytes() for file in path.rglob("*") if file.is_file()}

        actual = payload(folder / version)
        require(actual == payload(catalog / name), f"installed {name} bytes differ from the catalog")
        manifest = json.loads(actual[Path("manifest.json")])
        receipts.append({"key": key, "version": version, "files": len(actual), "enabled": True})
        installed.append((key, manifest["name"], folder / version))
    if installed:
        capture("settings-download-installed", win)
        put_json(profile / "settings-installs.json", receipts)
        print("PASS examples Settings: real Download installed and enabled byte-exact payloads")
    call("settings", "toggleTab", "plugins/1")
    until(lambda: call("m9Examples", "settingsVisible") == "false", "native Settings did not close")
    return missing, installed


def check_previews(profile, installed, call, until, *, record):
    def workspace():
        return json.loads(call("m9Examples", "workspace") or "null")

    require(call("m9Editor", "openPicker") == "true", "Clock and Weather picker did not open")
    rows = until(lambda: json.loads(call("m9Editor", "rows") or "null"), "picker did not display installed rows")
    require([row[0] for row in rows[:len(installed)]] == [name for _, name, _ in installed],
            f"examples are not first in the picker: {rows}")
    if not record:
        until(lambda: all(row[2] == 1 and row[3] > 0 for row in
                          (json.loads(call("m9Editor", "rows") or "null") or [[None, None, None, 0]])[:len(installed)]),
              "example catalog images were not rendered by the picker")
    for index, (key, name, _) in enumerate(installed):
        if index:
            require(call("m9Editor", "openPicker") == "true", "picker did not reopen to add the second example")
        until(lambda: call("m9Examples", "choose", name) == "true", f"could not choose {name}")

    def loaded():
        state = workspace()
        if not state:
            return None
        for key, _, path in installed:
            roles = json.loads((path / "manifest.json").read_text())["entryPoints"]
            expected = {(role, file, edge) for role, file in roles.items()
                        for edge in (("top", "right", "bottom", "left") if role == "barWidget" else ("",))}
            actual = {(row["role"], row["file"], row["edge"]) for row in state["islands"]
                      if row["key"] == key and row["loaded"] and (row["texts"] or row["icons"])}
            if actual != expected:
                return None
        return state

    try:
        state = until(loaded, "not all example roles reported loaded rendered text")
    finally:
        put_json(profile / "example-workspace.json", workspace())
    print("PASS examples preview: real entry files mounted in all workspace roles")
    if record:
        for key, _, _ in installed:
            path = profile / f"{key.split(':', 1)[1]}.png"
            require(call("m9Examples", "capturePanel", key, str(path)) == "true", f"could not capture {key} panel")
            until(lambda: call("m9Examples", "captureStatus") == "saved" and path.is_file(), f"panel did not save: {key}")
    return state


def check_compositor_reopen(installed, call, probe_json, windows, action, reopen, wait_fullscreen, gesture, click, win):
    from editor import exact_draft_source, until

    (key, _, directory), = installed
    file = "Panel.qml"
    original = (directory / file).read_text()
    edited = "//z\n" + original

    def workspace():
        rows = (json.loads(call("m9Examples", "workspace") or "null") or {}).get("islands", [])
        return rows if len(rows) == 7 and all(row["loaded"] and row["box"] for row in rows) else None

    def snapshot(rows):
        return {(row["key"], row["role"], row["edge"], row["file"]): row["box"] for row in rows}

    def center(box):
        x, y, w, h = box
        return round(x + w / 2), round(y + h / 2)

    def source(text):
        return exact_draft_source(probe_json, key, file, text)

    wait_fullscreen(win)
    before = until(workspace, "Clock workspace was not ready")
    panel = next(row for row in before if row["role"] == "panel")
    x, y = center(panel["box"])
    gesture("move", x, y)
    gesture("button", "down")
    try:
        gesture("move", x + 45, y + 25)
        gesture("move", x + 90, y + 50)
    finally:
        gesture("button", "up")
    until(lambda: (rows := workspace()) and next(row["box"] for row in rows if row["role"] == "panel") != panel["box"],
          "Clock panel did not move on pointer release")
    call("m9Editor", "applyFixtureOpen", key, file)
    state = until(lambda: source(original), "Clock source did not open")
    sx, sy, _, _ = state["boxes"][-1]
    click((round(sx + 8), round(sy + 8)))
    until(lambda: (row := source(original)) and row["sourceFocused"], "Clock source never received pointer focus")
    for code in ("ctrl-home", "slash", "slash", "z", "ret"):
        gesture("key", code)
    until(lambda: source(edited), "Clock draft did not match native keystrokes")
    saved = snapshot(until(workspace, "Clock workspace did not settle after the edit"))
    require(saved != snapshot(before), "draft edit lost the dragged position before close")

    for attempt in range(1, 4):
        action("close-window", win)
        until(lambda: not windows() and call("m9Editor", "editorVisible") == "false",
              "niri did not close the Clock workspace")
        new_win = reopen()
        require(new_win != win, "the compositor-closed toplevel was reused")
        win = new_win
        wait_fullscreen(win)
        until(lambda: (rows := workspace()) and snapshot(rows) == saved, "Clock selection or drag geometry changed")
        call("m9Editor", "applyFixtureOpen", key, file)
        until(lambda: source(edited), "Clock draft did not recover after compositor close")
        print(f"PASS niri reopen {attempt}: new window {win}, same Clock islands, position and draft")

    gesture("move", *center(probe_json("editorCloseControl")["box"]))
    until(lambda: probe_json("editorCloseControl")["hovered"], "pointer did not hover Playground Close")
    gesture("button", "down")
    gesture("button", "up")
    until(lambda: not windows() and call("m9Editor", "editorVisible") == "false", "Playground Close did not hide")
    require(call("m9Editor", "editorLoaded") == "true", "Playground Close discarded rather than hid the window")
    reopen()
    require(call("m9Editor", "editorVisible") == "true", "Playground Close did not allow reopening")
    print("PASS Playground Close: still hides the loaded window and allows reopening")

    call("plugin:qml-playground", "toggle")
    require(call("m9Editor", "editorLoaded") == "true", "hidden fixture window was not loaded")
    call("m9Editor", "emitFixtureClosed")
    until(lambda: call("m9Editor", "editorLoaded") == "false", "fake closed signal did not deactivate the loader")
    reopen()
    require(call("m9Editor", "editorLoaded") == call("m9Editor", "editorVisible") == "true",
            "toggle did not reactivate the loader with a visible window")
    print("PASS synthetic closed signal: loader deactivates and toggle remounts a visible editor")


def check_clock_geometry(profile, installed, call, until, exact_source):
    (key, _, directory), = installed
    log = profile / "launch.log"
    traces = {}
    movement = {}
    for file, tag in (("Panel.qml", "panel"), ("BarWidget.qml", "bar"), ("Panel.qml", "resize")):
        original = (directory / file).read_text()
        note = "\n// Clock geometry probe\n"
        baseline_text = original + note if tag == "resize" else original
        if tag == "resize":
            lead = "Math.min(340 * theme.uiScaleRatio,"
            offset = baseline_text.index(lead) + len("Math.min(340")
            insertion = " + 24"
        else:
            offset, insertion = len(original), note
        call("m9Editor", "applyFixtureOpen", key, file)
        until(lambda: exact_source(key, file, baseline_text), f"could not open Clock {file}")
        call("m9Examples", "recordGeometry", tag)

        def frames():
            result = [json.loads(line.split("CLOCK_FRAME ", 1)[1]) for line in log.read_text().splitlines()
                      if "CLOCK_FRAME " in line]
            return [frame for frame in result if frame["label"] == tag]

        try:
            baseline = until(lambda: (rows := frames()) and rows[-1]["islands"], f"no {file} frame")
            before = {row["id"]: row for row in baseline}
            require(call("m9Examples", "insertSource", str(offset), insertion) == "true", f"could not edit Clock {file}")
            edited = baseline_text[:offset] + insertion + baseline_text[offset:]
            until(lambda: exact_source(key, file, edited), f"Clock {file} edit did not reach the editor")

            def settled():
                current = frames()
                if len(current) < 2:
                    return None
                for row in current[-1]["islands"]:
                    if (row["attempt"] != "loaded" or not row["revision"]
                            or row["revision"] == before[row["id"]]["revision"]):
                        return None
                return current[-1] if current[-1]["islands"] == current[-2]["islands"] else None

            final = until(settled, f"Clock {file} draft did not serve a new laid-out revision")
        finally:
            call("m9Examples", "recordGeometry", "")
            traces[tag] = frames()
            put_json(profile / "clock-frames.json", traces)
        if tag == "resize":
            for row in final["islands"]:
                first = before[row["id"]]
                height = first["geometry"][3]
                pw, ph = first["preferred"]
                delta = 24 if row["role"] == "panel" else 0
                require([row["geometry"][2], row["geometry"][3]] == [first["geometry"][2] + delta, height]
                        and row["preferred"] == [pw + delta, ph], f"unexpected Clock resize: {first} -> {row}")
        else:
            require(all(row["preferred"] == before[row["id"]]["preferred"] for row in final["islands"]),
                    f"Clock {file} fixture changed the real size")
            movement[tag] = sorted({row["id"] for frame in traces[tag] for row in frame["islands"]
                                    if row["geometry"] != before[row["id"]]["geometry"]})
    print(f"CLOCK_GEOMETRY movement: {json.dumps(movement)}")
    require(not any(movement.values()), "Clock islands moved during an unchanged-size revision swap")
    for tag in traces:
        pending = [row for frame in traces[tag] for row in frame["islands"] if row["stale"]]
        require(pending and all(row["ring"] and row["ringColor"] == row["standout"] != row["primary"] for row in pending),
                f"Clock {tag} did not mark stale islands with the standout ring")
        require(all(row["ringColor"] == row["primary"] for row in traces[tag][-1]["islands"]),
                f"Clock {tag} retained a stale ring after loading")
    print("PASS Clock: steady unchanged-size swaps, panel-only resize, stale rings retire")


def check_clock_highlight(profile, installed, call, until, exact_source, capture, gesture, click):
    (key, _, directory), = installed
    file = "Panel.qml"
    original = (directory / file).read_bytes()
    text = original.decode()

    def observe(method, *parts):
        return json.loads(call(*method.split(), *parts) or "null")

    def state():
        return observe("m9Examples highlightState", key)

    def source_point(offset):
        return until(lambda: observe("m9Examples sourcePoint", str(offset)), f"source offset {offset} is not visible")

    def matching(target, count):
        row = state()
        if not row or len(row["outlines"]) != count or len(row[target]) != count:
            return None
        require(all(not item["enabled"] and item["border"] == 2 and item["color"] == row["primary"]
                    for item in row["outlines"]), f"wrong outline affordance: {row}")
        actual = sorted(item["box"] for item in row["outlines"])
        expected = sorted(row[target])
        return row if all(abs(a - b) < 0.01 for one, two in zip(actual, expected) for a, b in zip(one, two)) else None

    call("m9Editor", "applyFixtureOpen", key, file)
    until(lambda: exact_source(key, file, text), "Clock Panel.qml did not open")
    layout_offset = text.index("ColumnLayout {")
    weekday_offset = text.index("Text {", text.index("model: 7"))
    delegate_offset = text.index("Item {", text.index("model: Calendar.visibleDays"))
    gesture("move", 600, 260)
    until(lambda: not state()["outlines"], "outline visible before hovering source")
    capture("clock-highlight-rest")
    gesture("move", *source_point(layout_offset))
    layout = until(lambda: matching("layout", 1), "ColumnLayout hover did not outline the actual layout")
    put_json(profile / "clock-highlight-layout.json", layout)
    capture("clock-highlight-hover")
    gesture("move", 600, 260)
    until(lambda: not state()["outlines"], "outline persisted after leaving the unfocused editor")

    # Reveal the lower declarations without taking focus or setting the highlight.
    require(call("m9Examples", "revealSource", str(weekday_offset)) == "true", "could not scroll to weekday delegate")
    gesture("move", *source_point(weekday_offset))
    until(lambda: matching("weekdays", 7), "weekday delegate hover did not outline all seven weekday items")
    require(call("m9Examples", "revealSource", str(delegate_offset)) == "true", "could not scroll to delegate")
    point = source_point(delegate_offset)
    gesture("move", *point)
    try:
        until(lambda: matching("dayCells", 42), "day-cell delegate hover did not outline all 42 cells")
    finally:
        put_json(profile / "clock-highlight-delegates.json", state())
    capture("clock-highlight-delegates")
    click(point)
    delegate_line = text.count("\n", 0, delegate_offset)

    def caret_in_delegate():
        row = state()
        return row["sourceFocused"] and text.count("\n", 0, row["caret"]) == delegate_line

    until(caret_in_delegate, "click did not put the caret on the delegate line")
    gesture("move", 600, 260)
    until(lambda: caret_in_delegate() and not state()["outlines"], "delegate outline survived pointer exit with the caret on its line")
    put_json(profile / "clock-highlight-caret-exit.json", state())
    capture("clock-highlight-caret-exit")
    gesture("move", *source_point(delegate_offset))
    until(lambda: matching("dayCells", 42), "day-cell delegate did not highlight after re-entry")
    bar = "BarWidget.qml"
    call("m9Editor", "applyFixtureOpen", key, bar)
    until(lambda: exact_source(key, bar, (directory / bar).read_text()), "Clock BarWidget.qml did not open")
    until(lambda: not state()["outlines"], "highlight survived the file switch with a stationary pointer")
    tab = observe("m9Editor sourceTabPoint", "0")
    require(tab, "Clock Panel.qml tab was not available")
    click(tab)
    until(lambda: exact_source(key, file, text), "Clock Panel.qml did not reopen")
    until(lambda: not state()["outlines"], "highlight survived the tab switch")
    print("PASS Clock highlight: real pointer outlines ColumnLayout, seven weekday labels and 42 day cells; clears on leave, tab and file switch")

    offset = layout_offset + len("ColumnLayout {")
    line = text.count("\n", 0, offset) + 1
    column = offset - text.rfind("\n", 0, offset) + 1
    invalid = " unknownFixtureProperty: 1;"
    require(call("m9Examples", "insertSource", str(offset), invalid) == "true", "marked-line edit was not accepted")
    until(lambda: exact_source(key, file, text[:offset] + invalid + text[offset:]), "marked-line edit did not reach the buffer")
    def diagnostic():
        attempt = state()["attempt"]
        if attempt["status"] != "failed":
            return None
        raw = next((err for err in attempt["errors"] if err.get("relativeFile") == file and err.get("line") == line), None)
        shown = observe("m9Examples diagnosticGeometry")
        return (raw, shown) if raw and "unknownFixtureProperty" in shown["text"] else None

    raw, shown = until(diagnostic, "marked-line Qt diagnostic did not reach the editor")
    require(raw["column"] > column and f"{file}:{line}:{column}:" in shown["text"],
            f"diagnostic did not recover authored column {column}: {raw}, {shown}")
    put_json(profile / "clock-highlight-diagnostic.json", {"raw": raw, "shown": shown})
    require(call("m9Examples", "warningEdit", "-1") == "true", "invalid edit could not be undone")
    until(lambda: exact_source(key, file, text) and state()["attempt"]["status"] == "loaded", "Clock did not recover")

    start = text.index("    spacing: root.theme.marginS", offset)
    edit_offset = start + len("    spacing: root.theme.marginS")
    require(call("m9Examples", "insertSource", str(edit_offset), " + 1") == "true", "valid Clock edit was not accepted")
    authored = (text[:edit_offset] + " + 1" + text[edit_offset:]).encode()
    until(lambda: exact_source(key, file, authored.decode()), "valid edit did not reach the buffer")
    control = until(lambda: (row := observe("m9Editor applyFixtureControl")) and row["enabled"] and row,
                    "Apply did not become enabled")
    click(control["point"])
    applied = until(lambda: (path := Path(state()["applied"])) != directory and (path / file).is_file() and path,
                    "Apply did not publish a new Clock root")
    require((applied / file).read_bytes() == authored and (directory / file).read_bytes() == original,
            "Apply changed authored or installed bytes")
    call("m9Editor", "applyFixtureHistory", key)
    history = until(lambda: observe("m9Editor applyFixtureHistoryReceipt"), "Library did not return the Clock history")
    require(history["ok"] and len(history["value"]) == 2 and history["value"][0]["current"], f"unexpected Clock history: {history}")
    revision = history["value"][0]["commit"]
    blob = subprocess.run(["git", "-C", applied, "show", f"{revision}:{file}"], check=True, capture_output=True).stdout
    require(blob == authored and b"__pgLoc" not in blob, "Library revision did not store byte-exact unmarked Clock source")
    put_json(profile / "clock-highlight-apply.json", {"applied": str(applied), "history": history})
    print(f"PASS Clock highlight: Qt column {raw['column']} displayed as {column}; Apply and Library byte-exact")


def native_panel_instance(call, key, placement):
    instance_id = call("m9Examples", "nativeInstance", key, placement)
    require(instance_id, f"no {placement} panel instance for {key}")
    return instance_id


def check_apply(profile, installed, call, until, exact_source, click, gesture, refocus):
    """Edit the shared fixture forecast and read it through a separate native host."""
    key, _, path = next(row for row in installed if row[1] == "Weather")
    file = "Forecast.js"
    original = (path / file).read_text()
    edited = original.replace("high: 18", "high: 28", 1)
    require(original != edited, "Weather no longer ships the 18 degree sample")
    config = profile / "config"
    kept = [file for _, _, folder in installed for file in folder.rglob("*") if file.is_file()]
    kept += list((config / "settings").glob("*.json")) + [config / "plugins.json"]
    originals = {file: file.read_bytes() for file in kept}

    def native(label):
        instance_id = native_panel_instance(call, key, "unplaced")
        require(call("m9Examples", "nativePanel", key, "open", instance_id) == "true", "native forecast did not open")
        until(lambda: label in json.loads(call("m9Examples", "nativeText", key) or "[]"),
              f"native forecast did not render {label}")
        require(call("m9Examples", "nativePanel", key, "close", instance_id) == "true", "native forecast did not close")
        until(lambda: call("m9Examples", "nativeText", key) == "[]", "native forecast was not retired")
        refocus()

    def workspace():
        return json.loads(call("m9Examples", "workspace") or "null")

    state = workspace()
    bar = next(row for row in state["islands"] if row["edge"] == "top" and row["key"] == key)
    x, y, w, h = bar["box"]
    click((round(x + w / 2), round(y + h / 2)))
    def selected_bar():
        state = workspace()
        opened = state["opened"] or {}
        return state if (opened.get("key"), opened.get("file")) == (key, "BarWidget.qml") else None

    selected = until(selected_bar, "pointer did not open the Weather bar source")
    rings = {(row["key"], row["edge"]) for row in selected["islands"] if row["selected"] and row["ring"]}
    require(rings == {(key, edge) for edge in ("top", "right", "bottom", "left")}, f"incorrect bar rings: {rings}")
    native("18°")
    call("m9Editor", "applyFixtureOpen", key, file)
    source = until(lambda: exact_source(key, file, original), "Weather sibling did not open in the editor")
    x, y, _, _ = source["boxes"][-1]
    click((round(x + 8), round(y + 8)))
    until(lambda: (source := exact_source(key, file, original)) and source["sourceFocused"], "Weather source did not focus")
    # QMP keystrokes target the exact installed source position, not a fixture setter.
    offset = original.index("high: 18") + len("high: ")
    before = original[:offset].split("\n")
    gesture("key", "ctrl-home")
    for _ in before[1:]:
        gesture("key", "down")
    gesture("key", "home")
    for _ in before[-1]:
        gesture("key", "right")
    gesture("key", "delete")
    gesture("key", "2")
    until(lambda: exact_source(key, file, edited), "Weather edit did not reach the native text field")

    def live():
        rows = [row for row in workspace()["islands"] if row["key"] == key]
        return len(rows) == 5 and all(row["loaded"] and "28°" in row["texts"] for row in rows)

    until(live, "edited forecast did not reach all four bars and forecast preview")
    native("18°")
    control = until(lambda: (row := json.loads(call("m9Editor", "applyFixtureControl") or "null")) and row["enabled"] and row,
                    "Apply did not become enabled for the edited forecast")
    click(control["point"])
    until(lambda: not (json.loads(call("m9Editor", "applyStyle") or "{}") or {}).get("footer"), "Apply did not clear the dirty footer")
    native("28°")
    require(all(file.read_bytes() == body for file, body in originals.items()), "preview or Apply rewrote installed bytes or settings")
    print("PASS examples Apply: preview 28°, native 18° before Apply, native 28° after Apply; installed payloads and settings unchanged")


def warning_source(original):
    # Keep the delimiters balanced so admission reaches Qt's JS parser.
    marker = 'const now = { high: 18, condition: "Sunny" };\n'
    require(original.count(marker) == 1, "Weather forecast declaration changed")
    offset = original.index(marker) + len(marker)
    insertion = "const fixture = ;\n"
    return offset, insertion, original[:offset] + insertion + original[offset:]


def check_preview_warning(profile, installed, call, until, exact_source, capture, gesture, *, diagnostic_click=None):
    key, _, path = next(row for row in installed if row[1] == "Weather")
    file = "Forecast.js"
    original = (path / file).read_text()
    offset = original.index('"Sunny" };') + len('"Sunny" ')
    refused = original[:offset] + original[offset + 1:]
    message = "Showing the previous preview. This edit could not load."

    def measure():
        return json.loads(call("m9Examples", "warningGeometry", key, message) or "null")

    def state(status):
        data = json.loads(call("m9Examples", "workspace") or "null")
        rows = [row for row in data["islands"] if row["key"] == key]
        return rows if len(rows) == 5 and all(row["attempt"]["status"] == status and row["attempt"]["serving"]
                                               and "18°" in row["texts"] for row in rows) else None

    before = until(lambda: state("loaded"), "valid previews did not settle before the warning test")
    healthy = measure()
    require(not healthy["warnings"], "failed-preview notice on a valid revision")
    call("m9Editor", "applyFixtureOpen", key, file)
    until(lambda: exact_source(key, file, original), "Weather source was not visible")
    capture("preview-warning-healthy")
    require(call("m9Examples", "warningEdit", str(offset)) == "true", "TextEdit did not remove the Forecast.js brace")
    until(lambda: exact_source(key, file, refused), "malformed Forecast.js edit did not reach TextEdit")
    until(lambda: state("static-refusal"), "malformed Forecast.js was not refused before loading")
    require(call("m9Examples", "warningEdit", "-1") == "true", "malformed edit had no Undo")
    until(lambda: exact_source(key, file, original) and state("loaded"), "malformed edit did not recover")
    before = state("loaded")
    offset, insertion, broken = warning_source(original)
    require(call("m9Examples", "insertSource", str(offset), insertion) == "true", "TextEdit did not insert the invalid declaration")
    until(lambda: exact_source(key, file, broken), "invalid declaration did not reach TextEdit")
    failed = until(lambda: state("failed"), "failed edit did not retain all five Weather previews")
    require([row["attempt"]["serving"] for row in failed] == [row["attempt"]["serving"] for row in before],
            "failed previews did not keep the same serving revisions")
    put_json(profile / "preview-warning-attempts.json", [row["attempt"] for row in failed])
    control = json.loads(call("m9Editor", "applyFixtureControl") or "null")
    require(control is not None and not control["enabled"], "Apply still enabled for a failed attempted preview")
    candidate = until(lambda: (row := measure()) and row["warnings"] and row, "failed preview did not show its warning")
    require(candidate["strip"] and candidate["strip"] == healthy["strip"], "notice changed the strip geometry")
    require(len(candidate["warnings"]) == 1 and candidate["warnings"][0]["text"].startswith("Weather (")
            and ".qml): " in candidate["warnings"][0]["text"], "notice did not name its preview part")
    require(any("Sample forecast" in row["texts"] for row in candidate["surfaces"]), "forecast title was not displayed")
    put_json(profile / "preview-warning-geometry.json", {"healthy": healthy, "failed": candidate})
    capture("preview-warning-failed")
    x, y, w, h = candidate["strip"]
    gesture("move", round(x + w / 2), round(y + h / 2))
    hovered = until(lambda: (row := measure()) and row["tooltip"] and row, "notice hover did not show the full tooltip")
    put_json(profile / "preview-warning-hover.json", hovered)
    capture("preview-warning-hover")
    tooltip = hovered["tooltip"]
    require(tooltip["text"] == candidate["warnings"][0]["text"] and not tooltip["truncated"]
            and all(size <= limit + .5 for size, limit in zip(tooltip["content"], tooltip["contentBox"][2:])),
            "notice tooltip lost or clipped text")
    gesture("move", 900, 850)
    diagnostic_failure = (check_diagnostic(profile, call, until, capture, diagnostic_click, broken)
                          if diagnostic_click else None)
    require(call("m9Examples", "warningEdit", "-1") == "true", "TextEdit had no Undo action for the invalid declaration")
    until(lambda: exact_source(key, file, original), "Undo did not return to the valid Forecast.js")
    until(lambda: state("loaded") and not measure()["warnings"], "warning did not retire on the recovered preview")
    capture("preview-warning-recovered")
    if diagnostic_click:
        recovered = json.loads(call("m9Examples", "diagnosticGeometry"))
        require(not recovered["diagnostic"] and not recovered["highlight"] and not recovered["undo"],
                f"diagnostics touched Undo or did not clear after undo: {recovered}")

    def intersects(a, b):
        return all(min(a[i] + a[i + 2], b[i] + b[i + 2]) - max(a[i], b[i]) > .5 for i in (0, 1))

    failures = []
    tip = tooltip["box"]
    if tip[1] < 0 or tip[1] + tip[3] > candidate["strip"][1] or any(
            intersects(tip, item[rect]) for item in hovered["surfaces"] for rect in ("box", "host")):
        failures.append("tooltip is not fully visible above the strip and serving previews")
    for warning in candidate["warnings"]:
        box = warning["box"]
        if any(intersects(box, item[rect]) for item in candidate["surfaces"] for rect in ("box", "host")):
            failures.append("overlaps serving preview")
        if warning.get("truncated") is not False or any(size > limit + .5 for size, limit in zip(warning["content"], box[2:])):
            failures.append("warning text elided or clipped")
    return list(dict.fromkeys(failures)), diagnostic_failure


def check_diagnostic(profile, call, until, capture, click, source):
    def state():
        return json.loads(call("m9Examples", "diagnosticGeometry"))

    row = until(lambda: (row := state()) and row["diagnostic"] and row, "preview failure reported no source diagnostic")
    put_json(profile / "diagnostic-before-click.json", row)
    x, y, w, h = row["diagnostic"]
    if abs(row["viewport"][1] + row["viewport"][3] - y) > 1 or not 0 <= row["footer"][1] - (y + h) <= 1:
        return "source diagnostic is not between the code viewport and its footer"
    location = re.search(r"Forecast\.js:(\d+):", row["text"])
    require(location is not None and row["clickable"], f"no clickable Forecast.js location: {row}")
    line = int(location.group(1))
    line_offset = len("\n".join(source.split("\n")[:line - 1])) + (1 if line > 1 else 0)
    require(row["cursor"] != line_offset and row["undo"], f"no cursor movement or Undo to observe: {row}")
    click((round(x + w / 2), round(y + h / 2)))
    after = until(lambda: (item := state()) and item["focused"] and item["cursor"] == line_offset and item,
                  "click did not focus the source and move to the bad line")
    highlight = after["highlight"]
    left, top, width, height = after["viewport"]
    require(highlight and highlight[2] > 0 and top <= highlight[1] <= top + height - highlight[3] + 1
            and abs(highlight[1] - after["caretY"]) <= 1 and after["undo"], f"bad line not visibly highlighted or Undo changed: {after}")
    put_json(profile / "diagnostic-after-click.json", after)
    capture("diagnostic-jump")
    return None


def check_cross_file(profile, installed, call, until, exact_source, capture, gesture, wait_focus, toggle_fullscreen, input_kind):
    key, _, path = next(row for row in installed if row[1] == "Weather")
    sibling, origin = "Forecast.js", "Panel.qml"
    original = (path / sibling).read_text()
    offset, insertion, broken = warning_source(original)
    require(call("m9Examples", "insertSource", str(offset), insertion) == "true", "could not break the restored forecast")
    until(lambda: exact_source(key, sibling, broken), "broken forecast did not reach TextEdit")
    call("m9Editor", "applyFixtureOpen", key, origin)
    panel = (path / origin).read_text()
    until(lambda: exact_source(key, origin, panel), "Weather Panel tab did not open")
    require(call("m9Examples", "closeSourceTab", sibling) == "true", "could not close forecast source tab")

    def state():
        return json.loads(call("m9Examples", "diagnosticGeometry") or "null")

    def receipt_chain():
        workspace = json.loads(call("m9Examples", "workspace") or "null")
        for island in workspace["islands"]:
            attempt = island["attempt"]
            if island["key"] == key and island["file"] == origin and attempt["status"] == "failed":
                return attempt["errors"]
        return None

    def layout(row):
        x, y, w, h = row["diagnostic"]
        lx, ly, lw, lh = row["label"]
        require(row["lineCount"] == 1 and min(lx - x, x + w - lx - lw, ly - y, y + h - ly - lh) > 0
                and abs(lx - x - (x + w - lx - lw)) <= 1 and lh >= row["labelHeight"],
                f"diagnostic label wraps, clips or lacks balanced padding: {row}")
        require(abs(row["viewport"][1] + row["viewport"][3] - y) <= 1
                and 0 <= row["footer"][1] - (y + h) <= 1, f"strip not between viewport and footer: {row}")
        return round(x + w / 2), round(y + h / 2)

    gesture("move", 900, 850)
    chain = until(receipt_chain, "Weather Panel did not report the failed Forecast.js attempt")
    put_json(profile / "diagnostic-receipt-chain.json", chain)
    require(len(chain) == 2 and (chain[0]["relativeFile"], chain[0]["line"], chain[0]["column"]) == (origin, 6, 1)
             and (chain[1]["relativeFile"], chain[1]["line"], chain[1]["column"]) == (sibling, 6, 17),
            f"Weather Panel did not report importer and syntax error locations: {chain}")
    before = until(lambda: (row := state()) and row["clickable"] and row["text"].startswith(f"{sibling}:6:17:")
                   and f"(imported from {origin}:6:1)" in row["text"] and row,
                   "M9_DIAGNOSTIC_ROOT: the Panel strip did not show the Forecast.js location with importer context")
    tabs = exact_source(key, origin, panel)["tabs"]
    require(tabs == 1 and not before["highlight"], "expected one unhighlighted Panel tab before jump")
    wait_focus()
    point = layout(before)
    capture("diagnostic-cross-file-rest")
    gesture("move", *point)
    hover = until(lambda: (row := state()) and row["hovered"] and row, "strip did not receive pointer hover")
    layout(hover)
    capture("diagnostic-cross-file-hover")

    line = int(re.match(r"Forecast\.js:(\d+):", before["text"]).group(1))
    line_offset = sum(map(len, broken.splitlines(keepends=True)[:line - 1]))

    def jumped():
        row = state()
        tab = exact_source(key, sibling, broken)
        return row if tab and tab["tabs"] == tabs + 1 and row and row["focused"] and row["cursor"] == line_offset else None

    def revealed(row):
        highlight, (_, top, _, height) = row["highlight"], row["viewport"]
        require(highlight and highlight[2] > 0 and top <= highlight[1] <= top + height - highlight[3] + 1
                and abs(highlight[1] - row["caretY"]) <= 1, f"other file's offending line is not visibly highlighted: {row}")

    def keyboard_jump():
        focused = focus_diagnostic_from_source(profile, origin, panel, key, before, state, until, exact_source, gesture, wait_focus)
        layout(focused)
        capture("diagnostic-cross-file-focus")
        gesture("key", "ret")
        keyboard = until(jumped, "Enter did not open a new Forecast.js tab and focus its bad line")
        revealed(keyboard)
        capture("diagnostic-cross-file-enter")
        print(f"PASS keyboard diagnostic: Tab focus ring and Enter opened {origin} -> {sibling}:{line}")
        return focused, keyboard

    focused, keyboard = keyboard_jump() if input_kind != "pointer" else (None, None)
    if input_kind == "both":
        require(call("m9Examples", "closeSourceTab", sibling) == "true", "could not close keyboard-opened Forecast tab")
        until(lambda: (tab := exact_source(key, origin, panel)) and tab["tabs"] == tabs,
              "the importer was not restored with a single tab before the pointer jump")
    after = keyboard
    if input_kind != "keyboard":
        pointer = until(lambda: (row := state()) and row["clickable"] and row["text"] == before["text"] and row,
                        "the importer diagnostic was not restored before the pointer jump")
        wait_focus()
        gesture("move", *layout(pointer))
        until(lambda: (row := state()) and row["hovered"], "restored diagnostic did not receive pointer hover")
        gesture("button", "down")
        gesture("button", "up")
        after = until(jumped, "diagnostic click did not open a new Forecast.js tab and focus its bad line")
        revealed(after)
        capture("diagnostic-cross-file-jump")
        print(f"PASS cross-file diagnostics: real click opened {origin} -> {sibling}:{line}, focused and highlighted it")
    toggle_fullscreen()
    until(lambda: call("m9Editor", "fullscreen") == "false", "editor did not return to normal size")
    normal = until(lambda: (row := state()) and row["diagnostic"] and row["diagnostic"][2] < after["diagnostic"][2] and row,
                   "normal diagnostic strip did not settle")
    layout(normal)
    capture("diagnostic-cross-file-normal")
    put_json(profile / "diagnostic-cross-file.json", {"before": before, "hover": hover, "focus": focused,
                                                      "keyboard": keyboard, "after": after, "normal": normal,
                                                      "tabs": [tabs, tabs + 1]})


def focus_diagnostic_from_source(profile, origin, panel, key, before, state, until, exact_source, gesture, wait_focus):
    gesture("move", 900, 850)
    sx, sy, _, _ = before["source"]
    _, vy, _, _ = before["viewport"]
    gesture("move", round(sx + 4), round(max(sy, vy) + 6))
    gesture("button", "down")
    gesture("button", "up")
    try:
        source_focus = until(lambda: (row := state()) and row["windowActive"] and row["focused"] and row,
                             "pointer did not establish focus in the importer TextEdit")
    finally:
        put_json(profile / "diagnostic-source-focus.json", state())
    wait_focus()
    gesture("key", "tab")
    focused = state()
    put_json(profile / "diagnostic-tab-state.json", {"before": source_focus, "after": focused})
    require(focused and focused["visualFocus"] and focused["outline"] > 0,
            f"M9_DIAGNOSTIC_KEYBOARD: Tab from the source did not focus and outline the diagnostic: {focused}")
    require(exact_source(key, origin, panel), "Tab edited the importer")
    return focused
