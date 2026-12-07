import unittest

from verify import calendar_reached


class CalendarNavigation(unittest.TestCase):
    def test_december_today_keeps_range(self):
        december = {"month": [2026, 11], "range": {"start": 1, "end": 2}}
        self.assertTrue(calendar_reached(december, dict(december), [2026, 11]))
        self.assertFalse(calendar_reached(december, {**december, "range": {"start": 2}}, [2026, 11]))

    def test_cross_year_replaces_range(self):
        december = {"month": [2026, 11], "range": {"start": 1, "end": 2}}
        january = {"month": [2027, 0], "range": {"start": 2, "end": 3}}
        self.assertTrue(calendar_reached(december, january, [2027, 0]))
        self.assertFalse(calendar_reached(december, {**january, "range": december["range"]}, [2027, 0]))
