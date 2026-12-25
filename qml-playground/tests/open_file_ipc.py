#!/usr/bin/env python3
"""Open files through the public IPC command, in the Vostop Studio guest only.

Starts the given shell on a private session bus with a disposable profile, then
checks the documents the editor shows. See README.md for the command.
"""

import argparse
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from editor import command, install_fixture_icons, seed_editor_preferences
from integration import NAMES, require, setup

HERE = Path(__file__).resolve().parent
ROOT = Path("/home/tester/work/studio")
IMPORTS = "import Quickshell.Io\nimport qs.Services.Plugins\nimport qs.Services.Session\nimport qs.Services.UI\n"


def source(label):
    return f'import QtQuick\nRectangle {{ width: 80; height: 40; property string label: "{label}" }}\n'


def install_probe(shell, owner):
    entry = shell / "shell.qml"
    text = entry.read_text()
    require(text.count("ShellRoot {") == 1 and text.count("import Quickshell\n") == 1, "unexpected shell.qml")
    probe = (HERE / "open-file-probe.inc").read_text().replace("@OWNER@", owner)
    entry.write_text(text.replace("import Quickshell\n", "import Quickshell\n" + IMPORTS)
                     .replace("ShellRoot {", "ShellRoot {\n" + probe))


def until(check, what):
    # A cold shell compiles its QML before it can answer, and reopening the
    # editor recovers all its drafts. Leave time for both on a busy guest.
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        result = check()
        if result:
            return result
        time.sleep(.2)
    raise AssertionError(what)


def wait_for_startup(process, state, log):
    # The shell answers IPC well before it loads plugins, so each stage has its
    # own wait. An exit or a startup error ends either one at once.
    def reached(done, what):
        def settled():
            if process.poll() is not None:
                raise AssertionError(f"shell exited with {process.returncode} during startup; see {log}")
            now = state()
            if now and now["error"]:
                raise AssertionError(f"Playground startup failed: {now['error']}; see {log}")
            return now and done(now)

        until(settled, f"{what}; see {log}")

    reached(lambda now: True, "shell IPC did not respond")
    reached(lambda now: now["ready"], "shell IPC responds, but the Playground backend did not become ready")


def check(call, probe, state, windows, files, installed, env):
    first, second, third = files

    def shows(path):
        def shown():
            now = state()
            if not now or not now["visible"] or now["active"] != str(path):
                return False
            require(not now["failed"], f"reading {path} failed")
            return not now["loading"] and now["shown"] is not None and now["shown"] == now["text"] and now

        return until(shown, f"{path} is not the shown document")

    def toast(part):
        return until(lambda: any(part in row["description"] for row in state()["toasts"]), f"no notification: {part}")

    for bad in ("", "Gauge.qml", first.as_uri(), str(first.parent), str(first.with_suffix(".js")),
                f"{first.parent}/../{first.parent.name}/{first.name}"):
        require(call(bad) == "invalid", f"malformed path was not refused: {bad!r}")
    require(not state()["loaded"], "a refused path opened the editor")
    print("PASS refusal: malformed paths leave the editor closed")

    require(call(str(first)) == "accepted", "cold request was not accepted")
    require(shows(first)["shown"] == first.read_text(), "cold request shows the wrong text")
    window, = until(windows, "no editor window in the compositor")
    print("PASS cold: literal path with space, # and % opens")

    draft = source("draft")
    require(probe("edit", draft) == "true", "could not edit the open document")
    until(lambda: (now := state())["draft"] == draft and not now["writing"], "draft was not kept")
    require(call(str(second)) == "accepted", "second request was not accepted")
    now = shows(second)
    require(now["tabs"] == [str(first), str(second)], f"unexpected tabs: {now['tabs']}")
    require([row["id"] for row in windows()] == [window["id"]], "second request replaced the visible window")
    until(lambda: windows()[0]["is_focused"], "the compositor did not focus the editor")
    require(call(str(first)) == "accepted", "repeated request was not accepted")
    now = shows(first)
    require(now["shown"] == now["draft"] == draft and len(now["tabs"]) == 2, "reopening lost the dirty draft")
    require(first.read_text() == source("first"), "opening wrote the file without Apply")
    print("PASS visible: window stays, order is kept and reopening preserves the dirty draft")

    missing = first.with_name("Missing.qml")
    require(call(str(missing)) == call(str(installed)) == call(str(third)) == "accepted", "queued request was refused")
    now = shows(third)
    toast("Missing.qml")
    toast("Settings.qml is part of")
    require(now["tabs"] == [str(first), str(second), str(third)], f"a failed file got a tab: {now['tabs']}")
    print("PASS failures: missing and installed files are reported, later files still open")

    require(probe("close") == "true", "no Close button")
    until(lambda: not state()["visible"], "Close did not hide the editor")
    require(call(str(first)) == "accepted", "request after Close was not accepted")
    require(shows(first)["shown"] == draft, "the draft did not survive closing the editor")
    print("PASS reopen: a closed editor returns with the draft")

    command("niri", "msg", "action", "close-window", "--id", str(windows()[0]["id"]), env=env, check=True)
    until(lambda: not state()["loaded"], "a compositor close did not unload the editor")
    require(call(str(second)) == "accepted", "request after a compositor close was not accepted")
    shows(second)
    race = json.loads(probe("closedThenOpen", str(third)))
    require(race == {"receipt": "accepted", "replaced": True}, f"deferred close race: {race}")
    require(shows(third)["tabs"] == [str(third)], "the replacement window kept old tabs")
    print("PASS close race: a request before the deferred unload gets a new window")

    fourth = first.with_name("Late.qml")
    fourth.write_text(source("late"))
    require(probe("openThenClose", str(fourth)) == "accepted", "request before Close was not accepted")
    # The engine still records the file. The probe holds its result until the
    # editor is open again, where only the close count can reject it.
    until(lambda: state()["abandoned"] == "held", "the engine did not finish the abandoned open")
    now = state()
    require(str(fourth) in now["workspace"], "the abandoned open did not register its file")
    require(not now["visible"], "an abandoned request reopened the editor")
    require(call(str(first)) == "accepted", "request after an abandoned one was not accepted")
    require(shows(first)["tabs"] == [str(first)], "the reopened editor has unexpected tabs")
    require(probe("releaseAbandoned") == "true", "could not release the abandoned open")
    until(lambda: state()["abandoned"] == "settled", "the abandoned open did not settle")
    require(shows(first)["tabs"] == [str(first)], "an abandoned request showed its file")
    print("PASS stale: an open that settles after close and reopen stays hidden")

    def reset_during(path, start):
        # The engine is held before it can add the file, so Reset always comes
        # first. The next request must not wait for the held one.
        # On the first pass the draft is already shown. An extra open there
        # would make shows() return before the queue had reached our request.
        if state()["active"] != str(first):
            require(call(str(first)) == "accepted", "request before Reset was not accepted")
        require(shows(first)["shown"] == draft, "the draft did not survive")
        window, = windows()
        require(probe("hold", str(path)) == "true", "could not hold the engine queue")
        start()
        until(lambda: state()["queued"], "the open never reached the held engine queue")
        require(probe("reset") == "true", "no enabled Reset button")
        now = state()
        require(now["visible"] and not now["workspace"] and not now["tabs"], "Reset did not clear the visible editor")
        require(call(str(second)) == "accepted", "request after Reset was not accepted")
        shows(second)
        require(state()["hold"] == "held", "the old open was not held across Reset")
        require(probe("release") == "true", "could not release the held open")
        until(lambda: state()["hold"] == "settled", "the held open did not settle")
        now = shows(second)
        require(now["workspace"] == now["tabs"] == [str(second)], f"an open from before Reset came back: {now}")
        require([row["id"] for row in windows()] == [window["id"]], "Reset replaced the window")
        return now

    def request(*paths):
        for path in paths:
            require(call(str(path)) == "accepted", "request before Reset was not accepted")

    late = first.with_name("Reset request.qml")
    late.write_text(source("reset request"))
    now = reset_during(late, lambda: request(late, third))
    require(str(late) in now["known"], "the held open did not finish")
    print("PASS reset request: running and queued requests stay out of the workspace")

    chosen = first.with_name("Reset choice.qml")
    chosen.write_text(source("reset choice"))
    now = reset_during(chosen, lambda: require(probe("choose", str(chosen)) == "true", "the picker took no file"))
    require(str(chosen) in now["known"], "the held choice did not finish")
    print("PASS reset choice: a file chosen before Reset stays out of the workspace")

    stale, reported = first.with_name("Stale failure.qml"), first.with_name("Reported failure.qml")
    reset_during(stale, lambda: request(stale))
    # A later failure is reported, so an earlier one would be listed by now.
    request(reported)
    toast(reported.name)
    require(not any(stale.name in row["description"] for row in state()["toasts"]),
            "a failure from before Reset was reported")
    print("PASS reset failure: a request dropped by Reset reports nothing")


def run(shell, profile, log):
    _, keys, _, _ = setup(profile, shell, HERE.parent)
    seed_editor_preferences(profile)
    shell = profile / "shell"
    install_fixture_icons(profile, shell)
    install_probe(shell, keys[NAMES[0]])
    (profile / "config" / "colorschemes").mkdir()
    folder = profile / "my widgets"
    folder.mkdir()
    files = [folder / name for name in ("Gauge #1 50%20.qml", "Rain.qml", "Clock.qml")]
    for path, label in zip(files, ("first", "second", "third")):
        path.write_text(source(label))
    installed = profile / "config" / "plugins" / keys[NAMES[1]] / "1.0.0" / "Settings.qml"

    socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
    runtime = profile / "r"
    env = dict(os.environ, HOME=str(profile / "home"), XDG_CONFIG_HOME=str(profile / "home" / ".config"),
               XDG_CACHE_HOME=str(profile / "cache"), XDG_DATA_HOME=str(profile / "data"),
               XDG_STATE_HOME=str(profile / "state"), XDG_RUNTIME_DIR=str(runtime),
               DBUS_SESSION_BUS_ADDRESS=f"unix:path={runtime / 'bus'}", NIRI_SOCKET=str(socket),
               WAYLAND_DISPLAY=str(socket.parent / socket.name.split(".")[1]), QT_QPA_PLATFORM="wayland",
               ATMOSPHERA_CONFIG_DIR=str(profile / "config"), ATMOSPHERA_CACHE_DIR=str(profile / "cache"),
               ATMOSPHERA_STATE_DIR=str(profile / "state"),
               ATMOSPHERA_SETTINGS_FILE=str(profile / "config" / "settings.json"),
               ATMOSPHERA_UPGRADELOG_URL="http://127.0.0.1:9")

    def ipc(*parts):
        # The public command, as another program would run it. It has its own
        # five second limit, so allow it to report that itself.
        result = subprocess.run([str(shell / "Scripts/bash/atmosphera"), "ipc", *parts],
                                env=env, text=True, capture_output=True, timeout=15)
        with log.with_name("ipc.log").open("a") as trace:
            print(parts, result.returncode, repr(result.stdout), repr(result.stderr), file=trace)
        lines = result.stdout.splitlines()
        return lines[-1] if result.returncode == 0 and lines else None

    def state():
        return json.loads(ipc("openFileProbe", "state") or "null")

    def windows():
        rows = json.loads(command("niri", "msg", "-j", "windows", env=env, check=True).stdout)
        return [row for row in rows if row["title"] == "Playground"]

    require(not windows(), "another Playground window is already open in this guest")
    bus = subprocess.Popen(["dbus-daemon", f"--config-file={profile / 'session.conf'}", "--nofork"], env=env)
    process = None
    try:
        until((runtime / "bus").is_socket, "private session bus did not start")
        with log.open("w") as handle:
            process = subprocess.Popen(["qs", "--no-color", "-n", "-p", str(shell)], env=env,
                                       stdout=handle, stderr=subprocess.STDOUT)
        wait_for_startup(process, state, log)
        check(lambda path: ipc("plugin:qml-playground", "openFile", path), lambda *parts: ipc("openFileProbe", *parts),
              state, windows, files, installed, env)
        ipc("openFileProbe", "quit")
        require(process.wait(timeout=20) == 0, "fixture shell did not exit cleanly")
    finally:
        # Only the two processes started above.
        for child in (process, bus):
            if child and child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


def terminate(signum, _frame):
    # timeout signals this process and then its group; a second signal must not
    # interrupt the cleanup that this exit starts.
    signal.signal(signum, signal.SIG_IGN)
    sys.exit(128 + signum)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell", type=Path, required=True, help="matching shell source, copied before use")
    parser.add_argument("--output", type=Path, required=True, help="new folder for logs")
    parser.add_argument("--guest-uuid", required=True, help="product UUID of the verified guest")
    args = parser.parse_args()
    shell, output, tmp = args.shell.resolve(), args.output.resolve(), Path(os.environ.get("TMPDIR", "/")).resolve()
    if (os.getuid() != 1000 or not HERE.is_relative_to(ROOT) or not shell.is_relative_to(ROOT)
            or not (shell / "shell.qml").is_file() or not output.is_relative_to(ROOT) or output.is_relative_to(shell)
            or output.exists() or not tmp.is_relative_to(ROOT / "tmp") or not tmp.is_dir()):
        parser.error("Use the Studio guest workspace, a new output folder and its disk-backed TMPDIR")
    identity = command("sudo", "-n", "cat", "/sys/class/dmi/id/product_uuid", check=True).stdout.strip().lower()
    if identity != args.guest_uuid.lower():
        parser.error("This is not the identified guest")
    output.mkdir(parents=True)
    signal.signal(signal.SIGTERM, terminate)
    # Short on purpose: Quickshell puts its socket below this path.
    profile = Path(tempfile.mkdtemp(prefix="of.", dir=tmp))
    try:
        run(shell, profile, output / "shell.log")
    except AssertionError as error:
        parser.exit(1, f"FAIL: {error}\nLogs: {output}\n")
    finally:
        shutil.rmtree(profile)
    print("PASS: openFile IPC")


if __name__ == "__main__":
    main()
