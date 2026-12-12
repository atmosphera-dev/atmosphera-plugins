"""Native and Playground smoke for the audio/media catalog copies."""
import json
import os
import re
import subprocess
from pathlib import Path

from fixture_ipc import click_and_wait


def bind_helpers(assertion, write, wait, input_event):
    global require, put_json, until, fixture_input
    require, put_json, until, fixture_input = assertion, write, wait, input_event


def center(box):
    x, y, w, h = box
    return round(x + w / 2), round(y + h / 2)


def pactl(*args):
    return json.loads(subprocess.check_output(['pactl', '--format=json', *args], text=True, timeout=10,
                      env=dict(os.environ, XDG_RUNTIME_DIR='/run/user/1000')))


def device_state(rows, device):
    row, = (r for r in rows if r['name'] == device)
    levels = {round(channel['value'] * 100 / 65536) for channel in row['volume'].values()}
    level, = levels
    return {'level': level, 'muted': row['mute']}


def changed_mute_icons(before, after):
    return len(after) == len(before) and all(row and row['icons'] and row['icons'] != prior['icons']
                                              for prior, row in zip(before, after))


def check_volume_shortcut(card):
    def contains(outer, inner):
        ox, oy, ow, oh = outer
        x, y, w, h = inner
        return w > 0 and h > 0 and ox <= x and oy <= y and x + w <= ox + ow and y + h <= oy + oh

    require(contains(card['lane'], card['card']), f'Volume Control Center card does not fit its lane: {card}')
    require(len(card['sliders']) == 2 and all(contains(card['card'], box) for box in card['sliders']),
            f'Volume Control Center sliders do not fit their card: {card}')
    output, microphone = card['sliders']
    require(output[0] + output[2] <= microphone[0] and all(abs(a - b) <= 1 for a, b in zip(output[1:], microphone[1:])),
            f'Volume Control Center sliders must be equal and aligned side by side: {card}')


def admission_expectations(admissions, entries):
    from weather_changelog import BAR_EDGES
    expected = {}
    for key, receipt in admissions.items():
        plugin_id = key.split(':', 1)[1]
        for role, file in entries[key].items():
            detail = receipt['receipts'].get(role)
            # These bars call Quickshell.execDetached for configured commands.
            reason = ('process' if role == 'barWidget' and plugin_id in
                      ('playground-example-volume', 'playground-example-microphone') else 'shell-write')
            require(detail == {'admitted': False, 'reason': reason, 'file': file},
                    f'{key}/{role} must be refused for {reason}: {detail}')
            for edge in BAR_EDGES if role == 'barWidget' else ('',):
                expected[key, role, edge] = 'static-refusal'
    return expected


def prepare_bar_picker(shell):
    section = shell / "Widgets" / "NSectionEditor.qml"
    source = section.read_text()
    labels = (("        id: comboBox\n", '        objectName: "fixtureBarPicker"\n'),
              ("        icon: Icon.add\n", '        objectName: "fixtureBarAdd"\n'))
    for marker, label in labels:
        require(source.count(marker) == 1, f"bar picker fixture marker changed: {marker}")
        source = source.replace(marker, marker + label, 1)
    section.write_text(source)


def place_bar(profile, key, query, call, fullscreen_settings, capture, previous=()):
    from verify import read

    # Catalog #61: Bar -> Widgets -> section picker -> search -> row -> plus.
    call("settings", "openTab", "bar/1")
    win = fullscreen_settings()
    widget = f"plugin:{key}"

    def control(name):
        return read(call, "cohortBar", "barControl", widget, query, name)

    # The live spectrum behind a windowed Settings surface changes every
    # frame. Assert fullscreen before comparing whole-output pixels.
    until(lambda: call("cohortBar", "settingsFullscreen") == "true" and control("picker"),
          "fullscreen Settings and the right bar picker did not settle")
    capture("settings-bar-widgets", win, "Atmosphera")
    click_and_wait(fixture_input, until, until(lambda: control("picker"), "right bar picker did not appear"),
                   lambda: control("search"), "bar picker search did not take focus")
    for char in query:
        fixture_input("key", char)
    add = click_and_wait(fixture_input, until,
                         until(lambda: control("row"), f"{query} search did not find the installed bar widget"),
                         lambda: control("add"), f"choosing {query} did not enable the plus button")

    def persisted():
        rows = json.loads((profile / "config/settings/bar.json").read_text())["widgets"]["right"]
        return rows if tuple(row["id"] for row in rows) == (*previous, widget) else None

    receipt = f"bar-placement-{query}" if previous else "bar-placement"
    put_json(profile / f"{receipt}.json", click_and_wait(fixture_input, until, add, persisted,
                                                       "right bar placement was not persisted"))
    capture("settings-bar-placement", win, "Atmosphera")
    call("settings", "toggleTab", "bar/1")
    until(lambda: call("m9Examples", "settingsVisible") == "false", "bar Settings did not close")
    print(f"PASS {key} added and persisted through Settings > Bar > Widgets", flush=True)


def setup_fixture(args):
    return AudioMedia(args.mode, args.check_apply)


class AudioMedia:
    SLUGS = ('volume', 'microphone', 'audio-visualizer', 'media')
    TITLES = ('Volume', 'Microphone', 'Audio Visualizer', 'Media')
    CORE = ('Volume', 'Microphone', 'AudioVisualizer', 'MediaMini')
    TARGET = 'cohortAudioMedia'
    WHEEL_STEP = 5

    def __init__(self, mode, check_apply):
        self.mode = mode
        self.check_apply = check_apply

    def prepare(self, profile, shell, owner):
        (shell / 'VERSION').write_text('0.14.1\n')
        source_id = owner.split(':', 1)[0]
        plugins = ['plugin:' + source_id + ':playground-example-' + slug for slug in self.SLUGS]
        settings = profile / 'config' / 'settings'
        put_json(settings / 'audio.json', {'visualizerType': 'linear', 'volumeStep': self.WHEEL_STEP})
        if self.mode != 'playground':
            put_json(settings / 'controlCenter.json', {'shortcuts': {
                'left': [{'id': plugins[0]}], 'right': [{'id': 'NightLight'}],
            }})
            put_json(settings / 'bar.json', {'position': 'top', 'widgets': {
                'left': [{'id': name, 'hideMode': 'visible'} for name in self.CORE],
                'center': [],
                'right': [{'id': name, 'hideMode': 'visible'} for name in plugins] if self.mode == 'cold' else [],
            }})
            put_json(settings / 'desktopWidgets.json', {'enabled': True, 'gridSnap': False, 'monitorWidgets': [{
                'name': 'Virtual-1', 'widgets': [{'id': name, 'x': x, 'y': y} for name, x, y in (
                    ('AudioVisualizer', 120, 120), (plugins[2], 540, 120),
                    ('MediaPlayer', 120, 250), (plugins[3], 540, 250),
                )],
            }]})
            if self.mode == 'native':
                prepare_bar_picker(shell)

    def fixture(self):
        probe = Path(__file__).with_name('audio-media-probe.inc').read_text()
        if self.mode == 'native':
            probe += Path(__file__).with_name('bar-probe.inc').read_text()
        return 'import qs.Services.Media as CohortMedia\n', probe

    def check(self, profile, installed, call, fullscreen_editor, fullscreen_settings, capture):
        from verify import read

        require(tuple(title for _, title, _ in installed) == self.TITLES, f'unexpected installs: {installed}')
        self.installed_keys = tuple(key for key, _, _ in installed)
        compiled = {name: {role: call(self.TARGET, 'compileEntry', key, file)
                    for role, file in json.loads((payload / 'manifest.json').read_text())['entryPoints'].items()}
                    for key, name, payload in installed}
        put_json(profile / 'compiled-entries.json', compiled)
        require(all(result == 'ready' for roles in compiled.values() for result in roles.values()), compiled)
        print('PASS: all Audio and Media entries compiled', flush=True)
        if self.mode == 'playground':
            self.playground(profile, installed, call, fullscreen_editor)
        else:
            try:
                call('controlCenter', 'toggle')
                key = self.installed_keys[0]
                card = until(lambda: read(call, self.TARGET, 'volumeShortcut', key),
                             'Control Center did not mount the placed Volume shortcut')
                put_json(profile / 'volume-shortcut.json', card)
                path = profile / 'volume-shortcut.png'
                require(call(self.TARGET, 'captureVolumeShortcut', key, str(path)) == 'true',
                        'could not capture the placed Volume shortcut')
                until(lambda: call('m9Examples', 'captureStatus') == 'saved', 'Volume shortcut capture did not save')
                check_volume_shortcut(card)
                print('PASS: Volume Control Center shortcut lays out both sliders in its assigned lane', flush=True)
            finally:
                call('controlCenter', 'toggle')
            if self.mode == 'native':
                previous = ()
                for key, query in zip(self.installed_keys, ('volume', 'microphone', 'visualizer', 'media')):
                    place_bar(profile, key, query, call, fullscreen_settings, capture, previous)
                    previous += ('plugin:' + key,)
            self.native(profile, call)

    def native(self, profile, call):
        from verify import read
        target = self.TARGET
        def bar(identifier):
            return read(call, target, 'barWidget', identifier)

        def audio():
            row = read(call, target, 'audioState')
            put_json(profile / 'audio-media-state.json', row)
            return row if row and row['title'] == 'Spectrum Fixture' and row['playing'] and row['streams'] else None

        until(audio, 'test MPRIS player or actual playback stream was not discovered')
        rows = {}
        for name, slug, key in zip(self.CORE, self.SLUGS, self.installed_keys):
            for identifier in (name, 'plugin:' + key):
                rows[identifier] = until(lambda: bar(identifier), f'{identifier} not rendered')
                path = str(profile / f'{slug}-{ "plugin" if identifier.startswith("plugin:") else "core"}-preview.png')
                require(call(target, 'captureBar', identifier, path) == 'true', f'could not capture {identifier}')
                until(lambda: call('m9Examples', 'captureStatus') == 'saved', f'capture not saved: {identifier}')
        put_json(profile / 'audio-media-bars.json', rows)

        visualizers = (self.CORE[2], 'plugin:' + self.installed_keys[2])
        spectra = until(lambda: (values := [bar(identifier) for identifier in visualizers])
                        and all(row and max(row['bands'], default=0) > 0 for row in values) and values,
                        'both mounted bar visualizers did not receive nonzero live spectrum')
        put_json(profile / 'spectra.json', spectra)
        media = (self.CORE[3], 'plugin:' + self.installed_keys[3])
        require(all(any('Spectrum Fixture' in text for text in rows[identifier]['texts']) for identifier in media),
                f'test MPRIS title did not reach both bars: {[rows[i] for i in media]}')
        print('PASS: paired mounted bars show real MPRIS and live spectrum', flush=True)

        if self.mode == 'native':
            failures = []
            for index, kind, device in ((0, 'sinks', 'cohort_audio_sink'), (1, 'sources', 'cohort_microphone')):
                identifiers = (self.CORE[index], 'plugin:' + self.installed_keys[index])
                failures.extend(self.verify_gestures(profile, call, bar, identifiers, kind, device))
            require(not failures, '; '.join(failures))

    def verify_gestures(self, profile, call, bar, identifiers, kind, device):
        from verify import read
        def read_device():
            return device_state(pactl('list', kind), device)

        def hover(identifier):
            point = None
            def reached():
                nonlocal point
                row = bar(identifier)
                if not row:
                    return None
                updated = center(row['box'])
                if updated != point:
                    fixture_input('move', *updated)
                    point = updated
                    return None
                return row if row['hovered'] else None
            return until(reached, f'{identifier} did not get real pointer hover')

        def exercise(identifier, receipt):
            baseline = read_device()
            receipt['before'] = baseline
            hover(identifier)
            fixture_input('wheel', 'up')
            changed = until(lambda: (row := read_device())['level'] == baseline['level'] + self.WHEEL_STEP and row,
                            f'{identifier} wheel did not raise {device} level')
            receipt['afterWheel'] = changed
            observed = until(lambda: (rows := [bar(i) for i in identifiers]) and all(row and
                              str(changed['level']) in row['texts'] for row in rows) and rows,
                              f'both {kind} bars did not show the new level {changed}')
            receipt['levels'] = observed
            print(f'PASS: {identifier} wheel changed {device} {baseline["level"]} -> {changed["level"]}', flush=True)
            hover(identifier)
            before_mute = read_device()
            receipt['beforeMute'] = before_mute
            receipt['menuBefore'] = read(call, self.TARGET, 'menuPoint', identifier)
            def pressed():
                row = bar(identifier)
                if row and row['rightPressed']:
                    receipt['pressed'] = row
                return row['rightPressed'] if row else None

            click_and_wait(fixture_input, until, None, None, f'{identifier} real right-button press/release',
                           button='right-button', pressed=pressed)

            def mute_row():
                menu = read(call, self.TARGET, 'menuPoint', identifier)
                receipt['menuAtAim'] = menu
                return menu and menu.get('point')

            # The menu locates the actual control; only pactl proves it changed the device.
            point = until(mute_row, f'{identifier} mute row was not available')
            expected = {'level': before_mute['level'], 'muted': not before_mute['muted']}
            def mute_readback():
                if 'menuAfterClick' not in receipt:
                    receipt['menuAfterClick'] = read(call, self.TARGET, 'menuPoint', identifier)
                row = read_device()
                receipt['afterMute'] = row
                return row if row == expected else None

            muted = click_and_wait(fixture_input, until, point, mute_readback,
                                   f'{identifier} mute action did not change {device} to {expected}')
            receipt['icons'] = until(lambda: (rows := [bar(i) for i in identifiers]) and
                                     changed_mute_icons(observed, rows) and rows,
                                     f'both {kind} bars did not update their mute icon')
            print(f'PASS: {identifier} toggled {device} mute {before_mute["muted"]} -> {muted["muted"]}', flush=True)

        receipts = []
        failures = []
        for identifier in identifiers:
            receipt = {'id': identifier}
            receipts.append(receipt)
            try:
                exercise(identifier, receipt)
            except AssertionError as error:
                receipt['failure'] = str(error)
                failures.append(str(error))
                print(f'FAIL: {error}', flush=True)
                if (read(call, self.TARGET, 'menuPoint', identifier) or {}).get('menuVisible'):
                    fixture_input('key', 'esc')
            finally:
                put_json(profile / f'{kind}-gestures.json', receipts)
        return failures

    def playground(self, profile, installed, call, fullscreen_editor):
        from verify import read
        from weather_changelog import settled_islands
        win = fullscreen_editor()
        for title, query in zip(self.TITLES, ('volume', 'microphone', 'visualizer', 'media')):
            require(call('m9Editor', 'openPicker') == 'true', 'picker did not open')
            until(lambda: call('m9Editor', 'searchFocused') == 'true', 'picker did not focus')
            for char in query:
                fixture_input('key', char)
            until(lambda: title in {row[0] for row in read(call, 'm9Editor', 'rows') or []}, f'picker did not find {title}')
            require(call('m9Examples', 'choose', title) == 'true', f'picker could not add {title}')
        visual_roles = {'barWidget', 'panel', 'desktopWidget', 'controlCenterWidget'}
        entries = {key: {role: file for role, file in json.loads((payload / 'manifest.json').read_text())['entryPoints'].items()
                         if role in visual_roles} for key, _, payload in installed}

        def settled(after=0):
            receipts = {key: read(call, self.TARGET, 'admission', key) for key in entries}
            workspace = read(call, 'm9Examples', 'workspace')
            put_json(profile / 'audio-media-admissions.json', receipts)
            put_json(profile / 'audio-media-workspace.json', workspace)
            if not all(row and entries[key].keys() <= row['receipts'].keys() for key, row in receipts.items()):
                return None
            generation = {key: row['generation'] for key, row in receipts.items()}
            if generation[self.installed_keys[0]] <= after:
                return None
            rows = settled_islands(workspace, admission_expectations(receipts, entries), generation)
            return (rows, generation) if rows else None

        _, generation = until(settled, 'Playground did not settle all audio and media roles')
        for key, _, _ in installed:
            for role in entries[key]:
                path = profile / f'{key.split(":", 1)[1]}-{role}-playground.png'
                require(call(self.TARGET, 'captureIsland', key, role, str(path)) == 'true', f'cannot capture {key}/{role}')
                until(lambda: call('m9Examples', 'captureStatus') == 'saved' and path.is_file(), f'{key}/{role} did not save')
        if self.check_apply:
            key, _, payload = installed[0]
            self.apply_volume(profile, key, payload, call, win, settled, generation[key])

    def native_width(self, profile, key, call, phase, token, refocus, receipts):
        from examples import native_panel_instance
        from verify import read

        instance_id = native_panel_instance(call, key, 'unplaced')
        require(call('m9Examples', 'nativePanel', key, 'open', instance_id) == 'true', 'Volume native panel did not open')
        try:
            row = until(lambda: (row := read(call, self.TARGET, 'panel', key)) and row['texts'] and row,
                        'Volume native panel did not render')
            receipts[phase] = {'directory': token()['appliedDirectory'], 'width': row['width'], 'panel': row}
            put_json(profile / 'volume-apply.json', receipts)
            return receipts[phase]
        finally:
            require(call('m9Examples', 'nativePanel', key, 'close', instance_id) == 'true', 'Volume native panel did not close')
            until(lambda: not read(call, self.TARGET, 'panel', key), 'native Volume panel did not retire')
            refocus()

    def apply_volume(self, profile, key, payload, call, win, settled, generation):
        from editor import exact_draft_source
        from verify import read
        file = 'Panel.qml'
        snapshot = {p: p.read_bytes() for p in payload.rglob('*') if p.is_file()}
        original = snapshot[payload / file].decode()
        width = re.search(r'contentPreferredWidth: Math\.round\(440 \* [\w.]+\.uiScaleRatio(?=\)\n)', original)
        require(width, 'Volume panel width expression not found')
        offset = width.end()
        require(original[offset:offset + 2] == ')\n', 'width is not one character before line end')
        edited = original[:offset] + ' + 32' + original[offset:]
        source, plugin = key.split(':', 1)
        pattern = f'*/data/drafts/{plugin}-{source}/draft.json'
        config = profile / 'config/plugins'
        require(not list(config.glob(pattern)), 'unexpected draft before editing Volume')

        def token():
            return read(call, self.TARGET, 'documentToken', key)

        def exact(text):
            row = token()
            active = exact_draft_source(lambda name: read(call, 'm9Editor', name), key, file, text)
            return active if active and row['activeMatches'] and row['requestMatches'] and row['editable'] and \
                row['control'] == row['tab'] == text else None

        def refocus():
            socket, = Path('/run/user/1000').glob('niri.wayland-*.sock')
            subprocess.run(['niri', 'msg', 'action', 'focus-window', '--id', str(win)], check=True,
                           env=dict(os.environ, NIRI_SOCKET=str(socket)), timeout=10)

        receipts = {}
        def native_width(phase):
            return self.native_width(profile, key, call, phase, token, refocus, receipts)

        call('m9Editor', 'applyFixtureOpen', key, file)
        before = native_width('before')
        require(before['directory'] == str(payload), f'not based on installed Volume payload: {before}')
        x, y, w, h = until(lambda: exact(original), 'Volume did not open exact editable installed source')['boxes'][-1]
        require(w > 16 and h > 16, 'source control too small to focus')
        click_and_wait(fixture_input, until, (round(x + 8), round(y + 8)),
                       lambda: (row := exact(original)) and row['sourceFocused'], 'source did not take focus')
        fixture_input('key', 'ctrl-home')
        for _ in range(original.count('\n', 0, offset)):
            fixture_input('key', 'down')
        for code in ('end', 'left'):
            fixture_input('key', code)
        until(lambda: token()['cursor'] == offset, 'real keys missed the Volume width expression')
        for code in ('spc', 'shift-equal', 'spc', '3', '2'):
            fixture_input('key', code)
        until(lambda: exact(edited), 'edited draft did not reach the active source token')
        journal = until(lambda: next((p for p in config.glob(pattern)
                        if json.loads(p.read_text())['changes'] == {file: edited}), None), 'exact Volume draft was not journaled')
        draft = json.loads(journal.read_text())
        put_json(profile / 'volume-draft.json', draft)
        until(lambda: settled(generation), 'Volume edit did not settle a new classified generation')
        pending = native_width('pending')
        require((pending['directory'], pending['width']) == (before['directory'], before['width']), 'unapplied draft changed native Volume')
        control = until(lambda: (row := read(call, 'm9Editor', 'applyFixtureControl')) and row['enabled'] and row,
                        'real Apply did not enable')
        directory = click_and_wait(fixture_input, until, control['point'],
                                   lambda: (path := token()['appliedDirectory']) != before['directory'] and not journal.exists() and path,
                                   'Apply did not select the working copy and clear the draft')
        call('m9Editor', 'applyFixtureHistory', key)
        history = until(lambda: read(call, 'm9Editor', 'applyFixtureHistoryReceipt'), 'Volume history did not settle')
        put_json(profile / 'volume-history.json', history)
        require(history['ok'] and len(history['value']) >= 2 and history['value'][0]['current']
                and history['value'][1]['commit'] == draft['base'], f'Apply history has incorrect base: {history}')
        after = native_width('after')
        require((after['directory'], after['width']) == (directory, before['width'] + 32), f'native Volume width did not update: {after}')
        require(snapshot == {p: p.read_bytes() for p in payload.rglob('*') if p.is_file()}, 'Apply mutated installed Volume')
        print('PASS: real Volume edit and Apply updated native width by 32; installed bytes unchanged', flush=True)
