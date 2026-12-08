import unittest
from datetime import date

from verify import calendar_reached, recorded_appointments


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
