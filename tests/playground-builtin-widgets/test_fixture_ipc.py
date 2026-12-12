import unittest

import fixture_ipc


class ClickCompletion(unittest.TestCase):
    def test_late_effect_keeps_pointer_at_click(self):
        events = []

        def send(*args):
            events.append(args)

        def wait(check, _):
            self.assertFalse(check())
            self.assertEqual(events[-1], ('button', 'up'))
            events.append(('observed',))
            return check()

        def effect():
            return 'effect' if ('observed',) in events else None

        self.assertEqual(fixture_ipc.click_and_wait(send, wait, (15, 20), effect, 'effect missing'), 'effect')
        send('move', 30, 40)
        self.assertEqual(events, [('move', 15, 20), ('button', 'down'), ('button', 'up'), ('observed',), ('move', 30, 40)])

    def test_receipt_must_be_fresh_and_match_click_point(self):
        reads = iter([
            {'sequence': 7, 'point': [15, 20]},  # At click start.
            {'sequence': 7, 'point': [15, 20]},  # Same point but stale.
            {'sequence': 8, 'point': [30, 40]},  # New but not this click.
            {'sequence': 9, 'point': [15, 20]},
        ])

        def wait(check, _):
            self.assertFalse(check())
            self.assertFalse(check())
            return check()

        self.assertEqual(fixture_ipc.click_and_wait(lambda *args: None, wait, (15, 20), None, 'receipt missing',
                                                   receipt=lambda: next(reads)), {'sequence': 9, 'point': [15, 20]})

    def test_noop_waits_for_pressed_then_released(self):
        events = []

        def send(*args):
            events.append(args)

        states = iter([False, True, True, False])

        def observe():
            value = next(states)
            events.append(('pressed', value))
            return value

        def wait(check, _):
            self.assertFalse(check())
            self.assertTrue(check())

        fixture_ipc.click_and_wait(send, wait, (15, 20), None, 'release missing', pressed=observe)
        self.assertEqual(events, [('move', 15, 20), ('button', 'down'), ('pressed', False), ('pressed', True),
                                  ('button', 'up'), ('pressed', True), ('pressed', False)])
