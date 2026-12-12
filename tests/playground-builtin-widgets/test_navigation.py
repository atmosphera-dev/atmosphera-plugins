import unittest
from datetime import date
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace

from verify import COHORTS, FIXTURES, Calendar, calendar_reached, editor_options, recorded_appointments, restore_from_library, setup_cohort, setup_fixture, stage_shared_probe

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "qml-playground" / "tests"))
import editor


class RunnerOptions(unittest.TestCase):
    def test_fixture_namespace_inherits_every_stock_option(self):
        args = SimpleNamespace(shell=Path("shell").resolve(), catalog=Path("catalog").resolve(),
                               output=Path("output").resolve(), guest_uuid="guest", cohort="clock-calendar",
                               mode="cold", check_apply=False)
        stock = editor.build_parser().parse_args([
            "--shell", str(args.shell), "--catalog", str(args.catalog), "--output", str(args.output),
            "--guest-uuid", args.guest_uuid, "--expect", "green",
        ])
        for mode in ("cold", "native", "playground"):
            with self.subTest(mode=mode):
                args.mode = mode
                args.check_apply = mode == "playground"
                expected = dict(vars(stock), case="examples", example="clock", example_seed=mode == "cold",
                                capture=mode != "cold", cohort=args.cohort, mode=mode, check_apply=args.check_apply)
                self.assertEqual(vars(editor_options(editor, args)), expected)

    def test_fixture_lookup_keeps_the_calendar_and_names_missing_plugins(self):
        args = SimpleNamespace(mode="playground", check_apply=True)
        fixture = setup_fixture("playground-example-clock", args)
        self.assertIsInstance(fixture, Calendar)
        self.assertEqual((fixture.mode, fixture.check_apply), ("playground", True))
        with self.assertRaisesRegex(ValueError, "playground-example-missing"):
            setup_fixture("playground-example-missing", args)

    def test_every_admitted_plugin_has_a_fixture(self):
        self.assertEqual(set(FIXTURES), {f"playground-example-{slug}" for slugs in COHORTS.values() for slug in slugs})
        args = SimpleNamespace(cohort="weather-changelog", mode="native", check_apply=False)
        from weather_changelog import WeatherChangelog
        self.assertIsInstance(setup_cohort(args), WeatherChangelog)

    def test_hardware_keeps_direct_fixture_install_in_all_modes(self):
        from hardware import Hardware, SLUGS

        args = SimpleNamespace(shell=Path("shell"), catalog=Path("catalog"), output=Path("output"),
                               guest_uuid="guest", cohort="hardware-input-stats", check_apply=False)
        for mode in ("cold", "native", "playground"):
            with self.subTest(mode=mode):
                args.mode = mode
                options = editor_options(editor, args)
                self.assertTrue(options.example_seed)
                self.assertEqual(options.capture, mode != "cold")
                self.assertEqual(options.example, tuple(SLUGS))
                self.assertIsInstance(setup_cohort(args), Hardware)


class RunnerStaging(unittest.TestCase):
    def test_stages_every_shared_probe_file(self):
        catalog = Path(__file__).resolve().parents[2]
        probe = Path("tests/qml-playground")
        with TemporaryDirectory() as work:
            staged = Path(work)
            stage_shared_probe(catalog, staged)
            expected = {file.relative_to(catalog) for file in (catalog / probe).rglob("*") if file.is_file()}
            actual = {file.relative_to(staged) for file in (staged / probe).rglob("*") if file.is_file()}
            self.assertEqual(actual, expected)
            for file in expected:
                self.assertEqual((staged / file).read_bytes(), (catalog / file).read_bytes(), str(file))


class LibraryRestore(unittest.TestCase):
    def test_keyboard_waits_for_open_visible_drawer_before_focusing_exact_base(self):
        events = []
        states = iter(['{"open":true,"visible":false}', '{"open":false,"visible":true}', '{"open":true,"visible":true}'])

        def call(target, method, *args):
            events.append((target, method, *args))
            return next(states) if method == "libraryState" else "true"

        def wait(predicate, message):
            for _ in range(3):
                if value := predicate():
                    return value
            self.fail(message)

        drawer = restore_from_library(call, "source:clock", "exact-base", lambda: events.append(("refocus",)),
                                      lambda *args: events.append(args), wait)
        self.assertEqual(drawer, {"open": True, "visible": True})
        self.assertEqual(events, [
            ("refocus",), ("builtinCalendar", "focusLibraryControl", "source:clock", "exact-base", "button"),
            ("key", "spc"), *[("builtinCalendar", "libraryState")] * 3,
            ("builtinCalendar", "focusLibraryControl", "source:clock", "exact-base", "version"),
            ("builtinCalendar", "focusLibraryControl", "source:clock", "exact-base", "restore"), ("key", "spc"),
        ])


class CalendarNavigation(unittest.TestCase):
    def test_plugin_today_keeps_the_settled_month_receipts(self):
        december = {"month": [2026, 11], "receipts": [{"year": 2026, "month": 12, "status": "ready"}]}
        self.assertTrue(calendar_reached(december, dict(december), [2026, 11]))

    def test_plugin_navigation_requires_current_receipt(self):
        december = {"month": [2026, 11], "receipts": [{"year": 2026, "month": 12, "status": "ready"}]}
        stale = {**december, "month": [2027, 0]}
        january = {**stale, "receipts": [{"year": 2027, "month": 1, "status": "ready"}, *stale["receipts"]]}
        self.assertFalse(calendar_reached(december, stale, [2027, 0]))
        self.assertTrue(calendar_reached(december, january, [2027, 0]))
        self.assertFalse(calendar_reached(december, {**january, "receipts": [*january["receipts"], None]}, [2027, 0]))

    def test_recorded_navigation_days_include_spillover(self):
        for now, month, dates in (
            (date(2026, 12, 7), [2026, 10], [(2026, 11, 12), (2026, 12, 2)]),
            (date(2027, 1, 1), [2026, 11], [(2026, 12, 12), (2026, 11, 30)]),
            (date(2027, 2, 1), [2026, 11], [(2026, 12, 12), (2026, 11, 30)]),
            (date(2027, 3, 1), [2026, 11], [(2026, 12, 12), (2026, 11, 30)]),
        ):
            with self.subTest(now=now):
                actual_month, appointments = recorded_appointments(now)
                self.assertEqual((actual_month, list(appointments)), (month, dates))

    def test_recorded_dots_do_not_depend_on_cross_year_native_lookup(self):
        for now in (date(2027, 1, 1), date(2027, 2, 1), date(2027, 3, 1), date(2028, 1, 1)):
            with self.subTest(now=now):
                (year, index), appointments = recorded_appointments(now)
                main, spillover = map(lambda day: date(*day), appointments)
                self.assertEqual((main.year, main.month), (year, index + 1))
                self.assertLess(main, now.replace(day=1))
                self.assertEqual(spillover.year, year)
                self.assertNotEqual(spillover.month, main.month)

    def test_december_today_keeps_range(self):
        december = {"month": [2026, 11], "range": {"start": 1, "end": 2}}
        self.assertTrue(calendar_reached(december, dict(december), [2026, 11]))
        self.assertFalse(calendar_reached(december, {**december, "range": {"start": 2}}, [2026, 11]))

    def test_cross_year_replaces_range(self):
        december = {"month": [2026, 11], "range": {"start": 1, "end": 2}}
        january = {"month": [2027, 0], "range": {"start": 2, "end": 3}}
        self.assertTrue(calendar_reached(december, january, [2027, 0]))
        self.assertFalse(calendar_reached(december, {**january, "range": december["range"]}, [2027, 0]))
