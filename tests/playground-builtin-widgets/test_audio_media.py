import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

import audio_media
from m9_adapter import ensure_settings_fullscreen, parse_fixture_entry


class FixtureParseContract(unittest.TestCase):
    def test_guest_qt_rejects_spread_and_accepts_field_assignment(self):
        with tempfile.TemporaryDirectory() as work:
            entry = Path(work) / 'shell.qml'
            log = Path(work) / 'fixture-parse.log'
            template = 'import QtQml\nQtObject { function f() { const state = {}; %s } }\n'
            entry.write_text(template % 'return {...state, point: 1};')
            with self.assertRaisesRegex(AssertionError, 'assembled fixture has QML parse errors'):
                parse_fixture_entry(entry, log)
            self.assertIn('qmlformat exited with status', log.read_text())
            entry.write_text(template % 'state.point = 1; return state;')
            parse_fixture_entry(entry, log)
            self.assertIn('PASS: assembled shell.qml parsed', log.read_text())


class SettingsFullscreenContract(unittest.TestCase):
    def test_only_toggles_windowed_settings_and_waits_for_same_window(self):
        def candidate(win, size):
            return [{"id": win, "is_focused": True, "layout": {"window_size": size}}]

        full = candidate(5, [1920, 1080])
        windowed = candidate(5, [900, 560])
        other = candidate(9, [1920, 1080])
        for states, expected_calls in (([full, full], 0), ([windowed, other, windowed, full], 1)):
            with self.subTest(toggles=expected_calls):
                windows = Mock(side_effect=states)
                action = Mock()

                def until(check, message):
                    return next(row for _ in states if (row := check()))

                self.assertEqual(ensure_settings_fullscreen(windows, action, until), 5)
                self.assertEqual(windows.call_count, len(states))
                self.assertEqual(action.call_count, expected_calls)
                if expected_calls:
                    action.assert_called_once_with("fullscreen-window", 5)


def assert_fixture(condition, message):
    if not condition:
        raise AssertionError(message)


class AudioFixtureContract(unittest.TestCase):
    def setUp(self):
        self.previous = getattr(audio_media, 'require', None)
        audio_media.require = assert_fixture

    def tearDown(self):
        if self.previous is None:
            del audio_media.require
        else:
            audio_media.require = self.previous

    def test_device_reports_named_channels_and_mute(self):
        stereo = {name: {'value': 32768} for name in ('front-left', 'front-right')}
        self.assertEqual(audio_media.device_state([{'name': 'other'}, {'name': 'sink', 'volume': stereo, 'mute': True}],
                                                  'sink'), {'level': 50, 'muted': True})
        with self.assertRaises(ValueError):
            audio_media.device_state([], 'sink')

    def test_mute_icons_compare_to_each_bar_own_previous_icon(self):
        core, copy, muted = ({'icons': [name]} for name in ('volume-low', 'volume-mid', 'volume-mute'))
        self.assertTrue(audio_media.changed_mute_icons([core, copy], [muted, muted]))
        self.assertFalse(audio_media.changed_mute_icons([core, copy], [muted, copy]))
        self.assertFalse(audio_media.changed_mute_icons([core, copy], [muted, None]))
        self.assertFalse(audio_media.changed_mute_icons([core, copy], [muted]))

    def test_admission_reuses_same_classification_across_bar_edges(self):
        entries = {'sample': {'barWidget': 'Bar.qml', 'panel': 'Panel.qml'}}
        receipts = {'sample': {'receipts': {'barWidget': {'admitted': False, 'reason': 'shell-write', 'file': 'Bar.qml'},
                                            'panel': {'admitted': False, 'reason': 'shell-write', 'file': 'Panel.qml'}}}}
        rows = audio_media.admission_expectations(receipts, entries)
        self.assertEqual(rows.pop(('sample', 'panel', '')), 'static-refusal')
        self.assertEqual(rows, {('sample', 'barWidget', edge): 'static-refusal' for edge in ('top', 'bottom', 'left', 'right')})
        receipts['sample']['receipts']['panel']['reason'] = 'unknown'
        with self.assertRaisesRegex(AssertionError, 'must refuse its own shell writes'):
            audio_media.admission_expectations(receipts, entries)

    def test_volume_shortcut_checks_the_card_and_both_slider_bounds(self):
        lane = [0, 0, 200, 52]
        card = [10, 5, 180, 42]
        sliders = [[20, 24, 74, 16], [105, 24, 75, 16]]
        audio_media.check_volume_shortcut(dict(lane=lane, card=card, sliders=sliders))
        with self.assertRaisesRegex(AssertionError, 'card does not fit its lane'):
            audio_media.check_volume_shortcut(dict(lane=lane, card=[10, 5, 0, 0], sliders=sliders))
        with self.assertRaisesRegex(AssertionError, 'sliders do not fit their card'):
            audio_media.check_volume_shortcut(dict(lane=lane, card=card, sliders=sliders[:1]))
        with self.assertRaisesRegex(AssertionError, 'equal and aligned side by side'):
            audio_media.check_volume_shortcut(dict(lane=lane, card=card, sliders=[sliders[0], [80, 24, 75, 16]]))
