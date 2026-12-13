"""Integrate the cohort suite into a disposable copy of the M9 test driver."""

import subprocess
from pathlib import Path


STOCK_SLUG_SELECTOR = 'slugs = ("clock", "weather") if example == "both" else (example,)'
FIXTURE_SLUG_SELECTOR = ('slugs = example if isinstance(example, tuple) '
                         'else (("clock", "weather") if example == "both" else (example,))')
MOVING_DOWNLOAD = '''        gesture("move", *point)
        until(lambda: (row := target()) and row["hovering"], f"pointer did not reach native Download for {name}")
'''
SETTLED_DOWNLOAD = '''        point = stable_download_point(target, until, name)
        gesture("move", *point)
        until(lambda: (row := target()) and row["hovering"] and (round(row["x"]), round(row["y"])) == point,
              f"pointer did not reach the settled native Download for {name}")
'''
STOCK_FULLSCREEN_SETTINGS = '''    def fullscreen_settings():
        win = until(lambda: next((row["id"] for row in windows("Atmosphera") if row["is_focused"]), None),
                    "no focused Settings window")
        return ensure_settings_fullscreen(win, action, call)
'''


def ensure_settings_fullscreen(windows, action, until):
    """Ensure, rather than toggle, fullscreen for the fixture's 1920x1080 output."""
    def focused():
        return next((row for row in windows("Atmosphera") if row["is_focused"]), None)

    def fullscreen(row):
        return row["layout"]["window_size"] == [1920, 1080]

    initial = until(focused, "no focused Settings window")
    win = initial["id"]
    already_fullscreen = fullscreen(initial)
    if not already_fullscreen:
        action("fullscreen-window", win)
    until(lambda: (row := focused()) and row["id"] == win and fullscreen(row),
          "niri did not commit the focused fullscreen Settings window")
    print(f"NIRI fullscreen Settings: id={win} toggled={not already_fullscreen}", flush=True)
    return win


def parse_fixture_entry(entry, log):
    """Check the assembled entry with the guest Qt parser, without launching a shell."""
    result = subprocess.run(['/usr/lib/qt6/bin/qmlformat', str(entry)], capture_output=True,
                            text=True, timeout=15, check=False)
    with log.open('w') as handle:
        handle.write(result.stderr)
        if result.returncode:
            handle.write(result.stdout)
            print(f'qmlformat exited with status {result.returncode}', file=handle)
        else:
            print('PASS: assembled shell.qml parsed', file=handle)
    if result.returncode != 0:
        raise AssertionError(f'assembled fixture has QML parse errors:\n{log.read_text()}')


HOOKS = (
    ("def run(args):\n", "def run(args, *, example_suite=None):\n"),
    (
        "            example_seed = examples.seed(profile, catalog, keys[NAMES[0]], args.catalog, args.example)\n",
        "            if hasattr(example_suite, 'seed'):\n"
        "                example_seed = example_suite.seed(examples.seed, profile, catalog, keys[NAMES[0]], args.catalog)\n"
        "            else:\n"
        "                example_seed = examples.seed(profile, catalog, keys[NAMES[0]], args.catalog, args.example)\n",
    ),
    (
        "            probe += examples.install_settings_probe(shell)\n",
        "            probe += examples.install_settings_probe(shell)\n"
        "        if example_suite is not None:\n"
        "            from fixture_ipc import load_motion_probe\n"
        "            example_suite.prepare(profile, shell, owner)\n"
        "            imports_for_suite, suite_probe = example_suite.fixture()\n"
        "            probe += load_motion_probe() + suite_probe\n",
    ),
    (
        "    files_green = args.case == \"files\" and args.expect == \"green\"\n",
        "    if example_suite is not None:\n"
        "        imports += imports_for_suite\n"
        "    files_green = args.case == \"files\" and args.expect == \"green\"\n",
    ),
    (
        '                     .replace("ShellRoot {", "ShellRoot {\\n" + probe, 1))\n',
        '                     .replace("ShellRoot {", "ShellRoot {\\n" + probe, 1))\n'
        '    if example_suite is not None:\n'
        '        from m9_adapter import parse_fixture_entry\n'
        '        parse_fixture_entry(entry, profile / "fixture-parse.log")\n',
    ),
    (
        "            if not missing_examples:\n                win = fullscreen_editor()\n",
        "            if not missing_examples:\n"
        "                if example_suite is not None:\n"
        "                    example_suite.check(profile, installed, call, fullscreen_editor, fullscreen_settings, capture)\n"
        "                    require(not capture_failures, \"; \".join(capture_failures))\n"
        "                    return\n"
        "                win = fullscreen_editor()\n",
    ),
    (
        STOCK_FULLSCREEN_SETTINGS,
        "    def fullscreen_settings():\n"
        "        from m9_adapter import ensure_settings_fullscreen\n"
        "        return ensure_settings_fullscreen(windows, action, until)\n",
    ),
    (
        '    require(sys.stdin.readline().strip() == "OK", f"leased QMP relay rejected {gesture} {args}")\n',
        '    require(sys.stdin.readline().strip() == "OK", f"leased QMP relay rejected {gesture} {args}")\n'
        '    if gesture in ("move", "click"):\n'
        '        fixture_input.last_point = args\n',
    ),
)


def with_example_suite(source: str) -> str:
    """Fail closed if the stock test's integration points have drifted."""
    for marker, replacement in HOOKS:
        if source.count(marker) != 1:
            raise ValueError(f"M9 fixture integration point changed: {marker.strip()}")
        source = source.replace(marker, replacement, 1)
    return source


def with_example_slugs(source: str) -> str:
    """Allow an explicit fixture-only tuple without changing the stock CLI."""
    if source.count(STOCK_SLUG_SELECTOR) != 2:
        raise ValueError("M9 seed and Settings slug selectors changed")
    source = source.replace(STOCK_SLUG_SELECTOR, FIXTURE_SLUG_SELECTOR)
    if (source.count(MOVING_DOWNLOAD), source.count(SETTLED_DOWNLOAD)) == (0, 1):
        return source
    if (source.count(MOVING_DOWNLOAD), source.count(SETTLED_DOWNLOAD)) != (1, 0):
        raise ValueError("M9 Settings Download hover selector changed")
    return source.replace(MOVING_DOWNLOAD, '''        def hover_download():
            nonlocal point
            row = target()
            if not row:
                return False
            current = round(row["x"]), round(row["y"])
            if current != point:
                point = current
                gesture("move", *point)
                return False
            return row["hovering"]

        gesture("move", *point)
        until(hover_download, f"pointer did not reach native Download for {name}")
''')


def with_exit_receipt(source: str) -> str:
    marker = '                        require(ipc("call", "m9Editor", "quit").returncode == 0, "fixture quit failed")\n'
    if source.count(marker) != 1:
        raise ValueError("M9 fixture quit marker changed")
    return source.replace(marker, '''                        prior_rc = process.poll()
                        print(f"FIXTURE quit: pid={process.pid} prequit_rc={prior_rc}")
                        quit_result = ipc("call", "m9Editor", "quit")
                        require(prior_rc is None and quit_result.returncode == 0
                                and "ERROR quickshell.ipc" not in quit_result.stdout + quit_result.stderr,
                                "fixture shell exited before quit or did not answer quit")
''', 1)


if __name__ == "__main__":
    # Fast contract check against the current stock driver, not a fabricated driver.
    import sys

    path = Path(sys.argv[1])
    source = path.read_text()
    patched = with_example_suite(source)
    compile(patched, str(path), "exec")
    for marker, replacement in reversed(HOOKS):
        assert patched.count(replacement) == 1
        patched = patched.replace(replacement, marker, 1)
    assert patched == source, "adapter altered the stock test path"
    for marker, _replacement in HOOKS:
        try:
            with_example_suite(source.replace(marker, "", 1))
        except ValueError:
            continue
        raise AssertionError(f"adapter accepted a missing integration point: {marker.strip()}")
    print(f"M9 fixture adapter: stock bytes recover exactly; all {len(HOOKS)} drift cases rejected")
    if len(sys.argv) > 2:
        examples_path = Path(sys.argv[2])
        original = examples_path.read_text()
        result = with_example_slugs(original)
        compile(result, str(examples_path), "exec")
        assert result.count(FIXTURE_SLUG_SELECTOR) == 2
        for example, expected in (("both", ("clock", "weather")), ("weather", ("weather",)),
                                  (("active-window", "spacer"), ("active-window", "spacer"))):
            namespace = {"example": example}
            exec(FIXTURE_SLUG_SELECTOR, namespace)
            assert namespace["slugs"] == expected
        hover = MOVING_DOWNLOAD if MOVING_DOWNLOAD in original else SETTLED_DOWNLOAD
        if hover == SETTLED_DOWNLOAD:
            assert result.replace(FIXTURE_SLUG_SELECTOR, STOCK_SLUG_SELECTOR) == original
        else:
            assert result.count("def hover_download():") == 1 and MOVING_DOWNLOAD not in result
        for drift in (STOCK_SLUG_SELECTOR, hover):
            try:
                with_example_slugs(original.replace(drift, "", 1))
            except ValueError:
                continue
            raise AssertionError("adapter accepted changed example selector or hover contract")
        print("M9 example adapter: string/tuple selection, real hover variant and both drift cases verified")
