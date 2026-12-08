import unittest

from examples import stable_download_point


class NativeDownloadTests(unittest.TestCase):
    def test_moving_disappearing_and_settled_target(self):
        early = {"x": 997.5, "y": 373.5}
        final = {"x": 1431.5, "y": 373.5}
        rows = iter([early, early, final, final, None, final, final, final])
        times = iter([0, .2, .4, .6, .7, .8, 1, 1.2])

        def until(settled, _message):
            for _ in range(7):
                self.assertIsNone(settled())
            return settled()

        self.assertEqual(stable_download_point(lambda: next(rows), until, "clock", lambda: next(times)), (1432, 374))


if __name__ == "__main__":
    unittest.main()
