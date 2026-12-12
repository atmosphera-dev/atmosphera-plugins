#!/usr/bin/env python3
"""Run the playground cases in the identified plugin-overlay guest only."""

import argparse
import base64
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from xml.sax.saxutils import escape


ROOT = Path("/home/tester/Projects/plugin-overlay")
UUID = "411724f8-016e-4f2a-a16e-da408530afea"
HERE = Path(__file__).resolve().parent
NAMES = ("qml-playground", "playground-clean", "playground-conflict", "playground-other")
BINARY_CASES = ("editor-draft-binary", "overlap-binary")
BINARY_ASSET = "artwork.png"
# A self-contained 1x1 PNG, not a QML source file with invalid encoding.
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")
RECEIPTS = {"import-retry": 13, "clean-publication": 14, "conflict-publication": 15, "unfork-retry": 16,
            "capture-replay": 17}
CONFLICT_CASES = {"conflict-inspection": (26, "Conflict side inspection unavailable"),
                   "conflict-waiting": (27, "Cancel lost the exact waiting update"),
                   "conflict-resume": (29, "Explicit conflict resume unavailable"),
                   "conflict-regions": (34, "Conflict regions unavailable")}
LIBRARY_CASES = {
    "library-retry": (35, "Library Retry showed technical command output"),
    "library-restore": (36, "Library Restore left stale text in the open clean tab"),
    "editor-draft-resolve": (38, "Editor did not open the overlapping draft resolver"),
    "editor-draft-binary": (41, "Editor did not offer Take Incoming for the undecodable file"),
}
REVIEW_CASES = {
    "merge-file-read": (26, "Merge read did not return the editable conflict file"),
    "queued-admission": (27, "A refused queue head stranded the next request"),
    "accepted-draft-cleanup": (28, "An accepted journal blocked publication after HEAD advanced"),
    "carry-ancestor": (29, "Carrying a draft advanced HEAD past a non-directory ancestor"),
    "fork-capture": (30, "Fork served a capture not incorporated in the editable branch"),
    "overlap-selected-apply": (32, "M9_OVERLAP_SELECTED_APPLY"),
    "overlap-selected-edit": (33, "M9_OVERLAP_SELECTED_EDIT"),
    "overlap-local-apply": (34, "M9_OVERLAP_LOCAL_APPLY"),
    "overlap-original-text": (39, "Retyping the original bytes erased an overlapping edit"),
    "overlap-binary": (40, "Resolver could not offer whole-file incoming for an undecodable blob"),
}
DRAFT_CASES = ("version-names", "drafts", "draft-refusal", "draft-catch-up", *REVIEW_CASES)
REVIEW_UNITS = "review-units"
MAIN = """import QtQuick
Item {
  required property var pluginApi
  readonly property string value: sibling.label
  readonly property string upstream: shipped.label
  Value { id: sibling }
  Shipped { id: shipped }
}
"""
SETTINGS = """import QtQuick
Item {
  required property var pluginApi
  implicitHeight: 80
  function edit() { pluginApi.field("message").set("pending settings"); }
}
"""

# Block only replay reacquisition, before running the real store. Rollback and
# re-update must still use the normal shell and store while replay is delayed.
HOLD_BARRIER = """import os
from pathlib import Path
import sys
import time

work = Path(os.environ['PLAYGROUND_WORK'])
if sys.argv[1] == 'capture-hold' and sys.argv[3] == os.environ['PLAYGROUND_CLEAN']:
    (work / 'hold-started').touch()
    deadline = time.monotonic() + 15
    while not (work / 'release-hold').exists():
        if time.monotonic() > deadline:
            sys.exit('capture replay barrier timed out')
        time.sleep(.025)
os.execv(sys.executable, [sys.executable, str(Path(__file__).with_name('fixture-real-store.py')), *sys.argv[1:]])
"""


def require(check, message):
    if not check:
        raise AssertionError(message)


def put_json(path, value):
    path.write_text(json.dumps(value) + "\n", encoding="utf-8")


def qml(value):
    return 'import QtQuick\nQtObject { readonly property string label: ' + json.dumps(value) + ' }\n'


def fixture(folder, plugin_id, version, text="shipped", upstream="old", *, panel=False):
    folder.mkdir(parents=True)
    manifest = {
        "id": plugin_id, "name": plugin_id, "version": version, "description": "Playground fixture",
        "author": "Atmosphera", "minAtmospheraVersion": "0.0.0",
        "entryPoints": {"main": "Main.qml", "settings": "Settings.qml"},
        "metadata": {"settingsSchema": {"version": 1, "fields": {
            "message": {"editorUsage": "configuration", "type": "String"}}}, "defaultSettings": {"message": "original"}},
    }
    if panel:
        manifest["entryPoints"]["panel"] = "Panel.qml"
        (folder / "Panel.qml").write_text("import QtQuick\nItem {}\n")
    put_json(folder / "manifest.json", manifest)
    (folder / "Main.qml").write_text(MAIN)
    (folder / "Value.qml").write_text(qml(text))
    # Keep the value legible in the narrow editor of the Restore captures.
    shipped = ('import QtQuick\nQtObject {\n  property string label: ' + json.dumps(upstream) + '\n}\n'
               if panel else qml(upstream))
    (folder / "Shipped.qml").write_text(shipped)
    (folder / "Settings.qml").write_text(SETTINGS)
    return manifest


def setup(work, shell_src, payload, case=None):
    catalog = work / "catalog"
    catalog.mkdir()
    source = catalog.as_uri()
    prefix = hashlib.sha256(source.encode()).hexdigest()[:6]
    keys = {name: f"{prefix}:{name}" for name in NAMES}
    config = work / "config"
    states, entries = {}, []
    for name, key in keys.items():
        folder = config / "plugins" / key
        if name == NAMES[0]:
            shutil.copytree(payload, catalog / name, ignore=shutil.ignore_patterns("tests", "__pycache__"))
            manifest = json.loads((catalog / name / "manifest.json").read_text())
            installed_version = manifest["version"]
            shutil.copytree(catalog / name, folder / installed_version)
            entries.append(manifest)
        else:
            installed_version = "1.0.0"
            panel = (case == "library-restore" and name == NAMES[1]) or (
                case in ("editor-draft-resolve", "editor-draft-binary") and name == NAMES[2])
            fixture(folder / installed_version, name, installed_version, panel=panel)
            entries.append(fixture(catalog / name, name, "1.1.0",
                                   text="shipped conflict" if name == NAMES[2] else "shipped", upstream="new",
                                   panel=panel))
        put_json(folder / ".versions.json", {"active": installed_version, "previous": None})
        states[key] = {"enabled": True, "sourceUrl": source}
    fixture(config / "plugins" / "playground-direct" / "1.0.0", "playground-direct", "1.0.0")
    put_json(config / "plugins" / "playground-direct" / ".versions.json", {"active": "1.0.0", "previous": None})
    states["playground-direct"] = {"enabled": True, "sourceUrl": None}
    put_json(catalog / "registry.json", {"plugins": entries})
    put_json(config / "plugins.json", {"version": 6, "states": states,
                                         "sources": [{"name": "Playground fixture", "url": source, "enabled": True}]})
    # Match the shell's owner-teardown probe: the plugin-only root omits bar
    # initialization, but the shell still removes bar placements on disable.
    settings = config / "settings"
    settings.mkdir()
    put_json(settings / "bar.json", {"widgets": {section: [] for section in ("left", "center", "right")}})
    if case in ("editor-draft-resolve", "editor-draft-binary"):
        put_json(settings / "general.json", {"showChangelogOnStartup": False})

    shell = work / "shell"
    shutil.copytree(shell_src, shell, ignore=shutil.ignore_patterns(".git"))
    probe = HERE.parents[1] / "tests/qml-playground"
    shutil.copyfile(probe / "probe.qml", shell / "playground-probe.qml")
    shutil.copyfile(probe / "LibraryRenameTrace.js", shell / "LibraryRenameTrace.js")
    for name in ("cache", "state", "home", "hooks"):
        (work / name).mkdir(mode=0o700)
    runtime = work / "r"
    runtime.mkdir(mode=0o700)
    bus = work / "session.conf"
    bus.write_text(f"""<busconfig>
  <type>session</type><auth>EXTERNAL</auth>
  <listen>unix:path={escape(str(runtime / 'bus'))}</listen>
  <policy context="default">
    <allow send_destination="*"/><allow receive_sender="*"/><allow own="*"/>
  </policy>
</busconfig>
""")
    # Positive canary below proves the fixture really breaks ordinary Git.
    marker = work / "hook-ran"
    hook = work / "hooks" / "pre-commit"
    hook.write_text(f'#!/bin/sh\n: > "{marker}"\nexit 17\n')
    hook.chmod(0o700)
    poison = work / "home" / ".gitconfig"
    poison.write_text(f'[user]\n name = Wrong author\n email = wrong@localhost\n'
                      f'[commit]\n gpgsign = true\n[core]\n hooksPath = {hook.parent}\n')
    return catalog, keys, poison, marker


def test(shell, work, output, socket, case, payload, expect, capture):
    catalog, keys, poison, marker = setup(work, shell, payload, case)
    if case in CONFLICT_CASES:
        installed = work / "config" / "plugins" / keys[NAMES[2]] / "1.0.0"
        (installed / "[Literal].qml").write_text(qml("before deletion"))
    if case in BINARY_CASES:
        installed = work / "config" / "plugins" / keys[NAMES[2]] / "1.0.0"
        # The installed placeholder must be readable so the editor can draft it.
        (installed / BINARY_ASSET).write_text("old artwork\n", encoding="utf-8")
        (catalog / NAMES[2] / BINARY_ASSET).write_bytes(PNG)
    elif case and case.startswith("overlap-"):
        installed = work / "config" / "plugins" / keys[NAMES[2]] / "1.0.0"
        (installed / "Options.qml").write_text(qml("old options"))
        (catalog / NAMES[2] / "Options.qml").write_text(qml("incoming options"))
    if case == "carry-ancestor":
        (catalog / NAMES[1] / "Group").write_text("upstream now owns this path as a file\n")
    shell_version = (shell / "VERSION").read_text().strip()
    if case == "capture-replay":
        # This development shell still advertises the previous release. Live
        # reload checks the floor, unlike loading a preselected install at startup.
        manifest_file = catalog / NAMES[0] / "manifest.json"
        owner_manifest = json.loads(manifest_file.read_text())
        floor = owner_manifest["minAtmospheraVersion"]
        shell_version = max((shell_version, floor), key=lambda version: tuple(map(int, version.split("."))))
        # An unchanged local reload intentionally leaves the owner running.
        # Select a second, otherwise byte-identical owner version on reload.
        major, minor, patch = map(int, owner_manifest["version"].split("."))
        owner_manifest["version"] = f"{major}.{minor}.{patch + 1}"
        put_json(manifest_file, owner_manifest)
        registry = catalog / "registry.json"
        entries = json.loads(registry.read_text())
        entries["plugins"][0] = owner_manifest
        put_json(registry, entries)
        store = work / "shell" / "Scripts" / "python" / "plugin-install-store.py"
        store.rename(store.with_name("fixture-real-store.py"))
        store.write_text(HOLD_BARRIER)
    config = work / "config"
    data = config / "plugins" / keys[NAMES[0]] / "data"
    repo = data / "repo.git"
    slot = lambda name: name + "-" + keys[name].split(":")[0]
    witness_env = {"PATH": os.environ["PATH"], "HOME": str(work / "home"), "TMPDIR": os.environ["TMPDIR"],
                   "GIT_CONFIG_NOSYSTEM": "1", "LANG": "C.UTF-8"}
    witness = work / "git-canary"
    subprocess.run(["git", "init", "--quiet", str(witness)], env=witness_env, check=True)
    sign = subprocess.check_output(["git", "-C", str(witness), "config", "--bool", "commit.gpgsign"], env=witness_env, text=True)
    hook_check = subprocess.run(["git", "-C", str(witness), "-c", "commit.gpgsign=false", "commit", "--allow-empty", "-m", "canary"],
                                env=witness_env, capture_output=True)
    require(sign.strip() == "true" and hook_check.returncode and marker.is_file(), "poisoned Git config canary did not fire")
    marker.unlink()

    def git(*args):
        env = dict(witness_env, GIT_CONFIG_GLOBAL="/dev/null")
        return subprocess.check_output(["git", "--git-dir=" + str(repo), *args], env=env, text=True).strip()

    def run(phase, cases, expected_merge="", missing=""):
        env = dict(os.environ, HOME=str(work / "home"), XDG_CONFIG_HOME=str(work / "home" / ".config"),
                   XDG_RUNTIME_DIR=str(work / "r"), WAYLAND_DISPLAY="/run/user/1000/wayland-1", NIRI_SOCKET=socket,
                   ATMOSPHERA_CONFIG_DIR=str(config) + "/", ATMOSPHERA_CACHE_DIR=str(work / "cache") + "/",
                   ATMOSPHERA_STATE_DIR=str(work / "state") + "/", ATMOSPHERA_SETTINGS_FILE=str(config / "settings.json"),
                   ATMOSPHERA_UPGRADELOG_URL="http://127.0.0.1:9", ATMOSPHERA_DEBUG="0", QT_FORCE_STDERR_LOGGING="1",
                    PLAYGROUND_PHASE=phase, PLAYGROUND_CATALOG=catalog.as_uri(), PLAYGROUND_EXPECTED_MERGE=expected_merge,
                    PLAYGROUND_BINARY_ASSET=BINARY_ASSET,
                    PLAYGROUND_WORK=str(work), PLAYGROUND_CLEAN=keys[NAMES[1]],
                    PLAYGROUND_CAPTURE=str(output) if capture else "",
                   PLAYGROUND_SHELL_VERSION=shell_version,
                   GIT_CONFIG_GLOBAL=str(poison), GIT_AUTHOR_NAME="Wrong environment author")
        log_path = output / (phase + ".log")
        with log_path.open("w") as log:
            process = subprocess.run(["timeout", "--kill-after=5s", "60s", "dbus-run-session",
                                      "--config-file=" + str(work / "session.conf"), "--", "qs", "--no-color", "-n", "-p",
                                      str(work / "shell" / "playground-probe.qml")],
                                     env=env, stdout=log, stderr=subprocess.STDOUT, timeout=70)
        text = log_path.read_text(errors="replace")
        observed = [int(case) for case in re.findall(r"PLAYGROUND_PASS: (\d+)", text)]
        if missing:
            require(process.returncode == 2 and not observed and f"PLAYGROUND_FAIL: {missing}\n" in text,
                    f"{phase}: did not reach the expected missing behavior; see {log_path}")
            print(f"RED: {missing}")
            return text
        require(process.returncode == 0 and observed == cases, f"{phase}: exit {process.returncode}, observed {observed}; see {log_path}")
        return text

    if case:
        if case in LIBRARY_CASES:
            number, missing = LIBRARY_CASES[case]
            trace = run(case, [number], missing=missing if expect == "red" else "")
            if expect == "green" and case == "library-retry":
                require(len(re.findall(r"QML Playground: playground-clean: .*\.lock", trace)) == 2,
                        "Git lock diagnostics were not logged for both attempts")
            if expect == "green" and case == "library-restore":
                run("library-clear-reopen", [37])
            return
        if case in CONFLICT_CASES:
            number, missing = CONFLICT_CASES[case]
            run(case, [number], missing=missing if expect == "red" else "")
            if case == "conflict-waiting" and expect == "green":
                entries = json.loads((catalog / "registry.json").read_text())
                replacement = work / "later"
                newer = fixture(replacement, NAMES[2], "1.2.0", text="shipped conflict", upstream="later")
                previous = catalog / NAMES[2]
                previous.rename(work / "previous")
                replacement.rename(previous)
                entries["plugins"] = [newer if item["id"] == NAMES[2] else item for item in entries["plugins"]]
                put_json(catalog / "registry.json", entries)
                run("conflict-waiting-reopen", [28])
            return
        if case == REVIEW_UNITS:
            run(case, [31])
            return
        if case in REVIEW_CASES:
            number, failure = REVIEW_CASES[case]
            run(case, [number], missing=failure if expect == "red" else "")
            return
        if case == "drafts":
            run(case, [20], missing="Draft editing unavailable" if expect == "red" else "")
            if expect == "green":
                run(case + "-resume", [21])
                run(case + "-applied", [22])
            return
        if case == "draft-refusal":
            trace = run(case, [23])
            witness = re.search(r"PLAYGROUND_BOUNDARY: refused draft ([0-9a-f]{40})", trace)
            require(witness, "no refused draft commit witness")
            run(case + "-resume", [24], expected_merge=witness[1],
                missing="Accepted draft reported as failed after journal clear refusal" if expect == "red" else "")
            return
        if case == "draft-catch-up":
            run(case, [25], missing="Disjoint installed update blocked first Apply" if expect == "red" else "")
            return
        if case == "version-names":
            run(case, [18], missing="Version naming unavailable" if expect == "red" else "")
            if expect == "green":
                run(case + "-resume", [19])
            return
        if case.endswith("-publication"):
            trace = run(case, [])
            witness = re.search(r"PLAYGROUND_BOUNDARY: Git merge ([0-9a-f]{40}) committed", trace)
            require(witness, f"{case}: no Git merge witness before restart")
            run(case + "-resume", [RECEIPTS[case]], expected_merge=witness[1])
        else:
            run(case, [RECEIPTS[case]])
        return

    clean, conflict = map(slot, NAMES[1:3])
    run("prepare", [1, 2, 3])
    require(git("rev-parse", "--is-bare-repository") == "true", "repository isn't bare")
    require(git("for-each-ref", "--format=%(refname)", "refs/heads") == f"refs/heads/plugin/{clean}", "fork created wrong branches")
    require(git("tag", "--list") == f"upstream/{clean}/1.0.0", "fork created wrong upstream tag")
    require(git("show", f"upstream/{clean}/1.0.0:Value.qml") == qml("shipped").strip(), "fork didn't snapshot installed tree")
    require({path.name.split("-")[0] for path in (data / "rev" / clean).iterdir()} == {"3", "4"}, "only previous and served revisions must remain")
    require((config / "plugins" / keys[NAMES[1]] / "1.0.0" / "Value.qml").read_text() == qml("shipped"), "save edited installed payload")
    require(not marker.exists(), "playground ran user hooks")
    for commit in git("rev-list", f"plugin/{clean}").splitlines():
        require(git("show", "-s", "--format=%an <%ae>|%G?", commit) == "QML Playground <playground@localhost>|N",
                "playground used user identity or signing config")

    run("exercise", [4, 5, 6, 7, 8, 11, 12])
    require(not (data / "rev" / clean).exists() and not (data / "edit" / clean).exists()
            and not git("for-each-ref", "--format=%(refname)", f"refs/heads/plugin/{clean}")
            and not git("tag", "--list", f"upstream/{clean}/*"), "unfork retained refs or worktrees")
    require((data / "edit" / conflict / "Value.qml").read_text() == qml("resolved"), "cancelled owner removals lost fork data")
    merge = git("rev-list", "--parents", "-n1", f"plugin/{conflict}").split()
    upstream1 = git("rev-parse", f"upstream/{conflict}/1.0.0")
    upstream2 = git("rev-parse", f"upstream/{conflict}/1.1.0")
    require(len(merge) == 3 and merge[2] == upstream2 and git("rev-parse", upstream2 + "^") == upstream1,
            "conflict result isn't a two-parent merge of chained shipped versions")
    require(not marker.exists(), "playground ran user hooks during merge")
    run("remove", [9])
    require(not data.exists(), "removing playground did not delete its data directory")
    require((config / "plugins" / keys[NAMES[2]] / "1.1.0" / "Value.qml").read_text() == qml("shipped conflict"),
            "installed target did not survive owner removal")
    print("PASS: playground cases 1-12 (including disk and hostile Git configuration assertions)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--case", choices=[*RECEIPTS, *CONFLICT_CASES, *LIBRARY_CASES, *DRAFT_CASES, REVIEW_UNITS],
                        help="run just one test case")
    parser.add_argument("--payload", type=Path, default=HERE.parent, help="exact Playground payload for the fixture")
    parser.add_argument("--expect", choices=("red", "green"), default="green")
    parser.add_argument("--capture", action="store_true", help="save guest Library frames under --output")
    parser.add_argument("--guest-uuid", default=UUID, help="UUID read from the acquired pool domain")
    args = parser.parse_args()
    shell, output, tmp = args.shell.resolve(), args.output.resolve(), Path(os.environ.get("TMPDIR", "/")).resolve()
    payload = args.payload.resolve()
    if args.expect == "red" and args.case not in (*CONFLICT_CASES, *LIBRARY_CASES, *DRAFT_CASES):
        parser.error("Red mode requires a named failing-first case")
    if args.capture and args.case not in LIBRARY_CASES:
        parser.error("Capture requires a named Library case")
    if (Path.home() != Path("/home/tester") or os.getuid() != 1000 or not HERE.is_relative_to(ROOT)
            or not shell.is_relative_to(ROOT) or not (shell / "shell.qml").is_file()
            or not payload.is_relative_to(ROOT) or not (payload / "manifest.json").is_file()
            or not output.is_relative_to(ROOT) or output.is_relative_to(shell) or output.exists()
            or not tmp.is_relative_to(ROOT / "tmp") or not tmp.is_dir()):
        parser.error("Use the tester guest workspace, a fresh output path, and its disk-backed TMPDIR")
    identity = subprocess.check_output(["sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid"], text=True).strip().lower()
    if identity != args.guest_uuid:
        parser.error("This is not the identified plugin-overlay guest")
    sockets = list(Path("/run/user/1000").glob("niri.*.sock"))
    if len(sockets) != 1 or not Path("/run/user/1000/wayland-1").is_socket():
        parser.error("Expected one guest Niri socket and wayland-1")
    output.mkdir(parents=True)
    cases = [args.case] if args.case else [None, *RECEIPTS, *CONFLICT_CASES, *LIBRARY_CASES, *DRAFT_CASES, REVIEW_UNITS]
    failures = []
    for case in cases:
        with tempfile.TemporaryDirectory(prefix="playground-", dir=tmp) as sandbox:
            try:
                test(shell, Path(sandbox), output, str(sockets[0]), case, payload, args.expect, args.capture)
            except AssertionError as error:
                failures.append(str(error))
            else:
                if case and args.expect == "green":
                    print(f"PASS: {case}")
    if failures:
        parser.exit(1, "\n".join(failures) + "\n")


if __name__ == "__main__":
    main()
