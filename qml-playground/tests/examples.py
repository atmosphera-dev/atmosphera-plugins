"""Exercise example surfaces after a fixture or real Settings install."""

import json
import re
import shutil
from pathlib import Path

from integration import put_json, require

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

        button = until(target, f"native Download control not found for {name}")
        point = round(button["x"]), round(button["y"])
        gesture("move", *point)
        until(lambda: (row := target()) and row["hovering"], f"pointer did not reach native Download for {name}")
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
        require(call("m9Examples", "nativePanel", key, "open") == "true", "native forecast did not open")
        until(lambda: label in json.loads(call("m9Examples", "nativeText", key) or "[]"),
              f"native forecast did not render {label}")
        require(call("m9Examples", "nativePanel", key, "close") == "true", "native forecast did not close")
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


def check_preview_warning(profile, installed, call, until, exact_source, capture, *, diagnostic_click=None):
    key, _, path = next(row for row in installed if row[1] == "Weather")
    file = "Forecast.js"
    original = (path / file).read_text()
    offset = original.index('"Sunny" };') + len('"Sunny" ')
    broken = original[:offset] + original[offset + 1:]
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
    until(lambda: exact_source(key, file, broken), "broken Forecast.js edit did not reach TextEdit")
    failed = until(lambda: state("failed"), "failed edit did not retain all five Weather previews")
    require([row["attempt"]["serving"] for row in failed] == [row["attempt"]["serving"] for row in before],
            "failed previews did not keep the same serving revisions")
    control = json.loads(call("m9Editor", "applyFixtureControl") or "null")
    require(control is not None and not control["enabled"], "Apply still enabled for a failed attempted preview")
    candidate = until(lambda: (row := measure()) and row["warnings"] and row, "failed preview did not show its warning")
    require(any("Sample forecast" in row["texts"] for row in candidate["surfaces"]), "forecast title was not displayed")
    put_json(profile / "preview-warning-geometry.json", {"healthy": healthy, "failed": candidate})
    capture("preview-warning-failed")
    diagnostic_failure = (check_diagnostic(profile, call, until, capture, diagnostic_click, broken)
                          if diagnostic_click else None)
    require(call("m9Examples", "warningEdit", "-1") == "true", "TextEdit had no Undo action for the brace removal")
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
