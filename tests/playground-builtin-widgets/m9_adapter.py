"""Integrate the cohort suite into a disposable copy of the M9 test driver."""

from pathlib import Path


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
        "            example_suite.prepare(profile, shell, owner)\n"
        "            imports_for_suite, suite_probe = example_suite.fixture()\n"
        "            probe += suite_probe\n",
    ),
    (
        "    files_green = args.case == \"files\" and args.expect == \"green\"\n",
        "    if example_suite is not None:\n"
        "        imports += imports_for_suite\n"
        "    files_green = args.case == \"files\" and args.expect == \"green\"\n",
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
)


def with_example_suite(source: str) -> str:
    """Fail closed if the stock test's integration points have drifted."""
    for marker, replacement in HOOKS:
        if source.count(marker) != 1:
            raise ValueError(f"M9 fixture integration point changed: {marker.strip()}")
        source = source.replace(marker, replacement, 1)
    return source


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
