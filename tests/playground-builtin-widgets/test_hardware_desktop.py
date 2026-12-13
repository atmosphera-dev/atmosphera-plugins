import unittest

from hardware_desktop import DESKTOP_STATS, desktop_statistics_ready


class DesktopStatisticsContract(unittest.TestCase):
    def test_requires_both_placements_of_each_statistic_with_live_data(self):
        rows = [dict(id=identifier, stat=stat, width=250, height=175, labels=["21%"], historySamples=3)
                for identifier in ("SystemStat", "copy") for stat, _ in DESKTOP_STATS]
        self.assertTrue(desktop_statistics_ready(rows, "copy"))
        self.assertFalse(desktop_statistics_ready(rows[:-1] + rows[:1], "copy"))
        for replacement in (dict(stat="GPU"), dict(labels=[]), dict(labels=["NaN%"]), dict(historySamples=0), dict(width=0)):
            with self.subTest(replacement=replacement):
                self.assertFalse(desktop_statistics_ready(rows[:-1] + [{**rows[-1], **replacement}], "copy"))
