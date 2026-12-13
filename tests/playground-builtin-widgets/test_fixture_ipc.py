import json
import unittest

import fixture_ipc


class IpcReply(unittest.TestCase):
    def test_reads_json_reply(self):
        for raw, expected in (('{"hit":"picker"}', {"hit": "picker"}), ("null", None)):
            with self.subTest(raw=raw):
                self.assertEqual(fixture_ipc.read(lambda *args: raw, "cohortBar", "clickState"), expected)

    def test_reports_call_and_raw_output_for_non_json_reply(self):
        raw = ("Too many arguments provided (3 required but 4 were provided.)\n"
               "Function definition: function clickState(role: string, name: string, detail: string): string")
        with self.assertRaises(AssertionError) as error:
            fixture_ipc.read(lambda *args: raw, "cohortBar", "clickState")
        self.assertIn("cohortBar.clickState", str(error.exception))
        self.assertIn(repr(raw), str(error.exception))


class PreviewAttemptReadiness(unittest.TestCase):
    def test_waits_for_generation_and_settlement_before_checking_status(self):
        ready = fixture_ipc.preview_attempt_readiness
        self.assertIsNone(ready({'status': 'waiting'}, 2, 'loaded'))
        self.assertIsNone(ready({'status': 'loading', 'generation': 2}, 2, 'loaded'))
        self.assertIsNone(ready({'status': 'loaded', 'generation': 1}, 2, 'loaded'))
        self.assertIs(ready({'status': 'static-refusal', 'generation': 2}, 2, 'loaded'), False)
        self.assertIs(ready({'status': 'loaded', 'generation': 2}, 2, 'loaded'), True)


class SourceFocus(unittest.TestCase):
    def drive(self, focus_items, exact=True):
        events = self.events = []
        states = iter(focus_items)

        def call(target, method):
            self.assertEqual((target, method), ('cohortEditor', 'sourceTabFocus'))
            item = next(states)
            events.append(('observe', item))
            return json.dumps({'item': item, 'sourceFocused': item == 'source'}) if item else 'null'

        def until(check, what):
            # Two reads model one stale focus receipt without sending another key.
            result = check() or check()
            if not result:
                raise AssertionError(what)
            return result

        def current_source():
            events.append(('exact',))
            return {'sourceFocused': True} if exact else None

        fixture_ipc.focus_source(call, current_source, lambda: events.append(('refocus',)),
                                 lambda *key: events.append(key), until, 'exact source not focused')

    def test_waits_for_active_window_and_observes_each_tab_before_typing(self):
        self.drive([None, 'toolbar', 'toolbar', 'tab', 'source'])
        self.assertEqual(self.events, [('refocus',), ('observe', None), ('observe', 'toolbar'), ('key', 'tab'),
                                      ('observe', 'toolbar'), ('observe', 'tab'), ('key', 'tab'),
                                      ('observe', 'source'), ('exact',)])

    def test_rejects_a_focus_loop(self):
        with self.assertRaisesRegex(AssertionError, 'Tab returned to toolbar'):
            self.drive(['toolbar', 'tab', 'toolbar'])
        self.assertNotIn(('exact',), self.events)

    def test_requires_the_exact_source_even_if_a_source_has_focus(self):
        with self.assertRaisesRegex(AssertionError, 'exact source not focused'):
            self.drive(['source'], exact=False)
        self.assertNotIn(('key', 'tab'), self.events)


class ClickCompletion(unittest.TestCase):
    @staticmethod
    def resolve(events):
        motion = {'sequence': 1, 'point': (15, 20)} if ('move', 15, 20) in events else None
        return {'point': (15, 20), 'geometry': 1, 'hit': 'test', 'motion': motion}

    def click(self, send, wait, events, effect, message, **kwargs):
        def until(check, what):
            if what.startswith('fresh motion'):
                self.assertIsNone(check())
                return check()
            return wait(check, what)

        return fixture_ipc.click_and_wait(send, until, lambda: self.resolve(events), effect, message, **kwargs)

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

        self.assertEqual(self.click(send, wait, events, effect, 'effect missing'), 'effect')
        send('move', 30, 40)
        self.assertEqual(events, [('move', 15, 20), ('button', 'down'), ('button', 'up'), ('observed',), ('move', 30, 40)])

    def test_receipt_must_be_fresh_and_match_click_point(self):
        events = []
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

        self.assertEqual(self.click(lambda *args: events.append(args), wait, events, None, 'receipt missing',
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

        self.click(send, wait, events, None, 'release missing', pressed=observe)
        self.assertEqual(events, [('move', 15, 20), ('button', 'down'), ('pressed', False), ('pressed', True),
                                  ('button', 'up'), ('pressed', True), ('pressed', False)])
