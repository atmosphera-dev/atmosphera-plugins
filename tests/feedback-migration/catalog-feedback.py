"""Guest-only end-to-end probes over real, store-installed catalog plugins."""

import json
import os
from pathlib import Path
import re
from runpy import run_path
import shutil
import subprocess as sp
import sys
import tempfile
import time

TOOLS = Path(__file__).resolve().parent
rt = run_path(str(TOOLS / 'catalog-runtime.py'))
ROOT, SHELL = rt['root'], rt['shell']
COPY_PASSWORD = 'Copy Password'
PASS_TOAST = 'Copied to clipboard'
MEASURE_TIP = 'Copy measurement'
MEASURE_TOAST = 'Measurement copied.'


def instrument(path, needle, addition):
    source = path.read_text()
    assert source.count(needle) == 1, (path, needle)
    path.write_text(source.replace(needle, needle + addition, 1))


def observer(label, work, key, diagnostic):
    shell = work / 'observed-shell'
    shutil.copytree(SHELL, shell, symlinks=True, ignore=shutil.ignore_patterns('.git', '.qmlls.ini'))
    shutil.copyfile(TOOLS / 'CatalogFeedbackObserver.qml.in', shell / 'CatalogFeedbackObserver.qml')
    instrument(shell / 'shell.qml', 'ShellRoot {', '\n  CatalogFeedbackObserver {}')
    instrument(shell / 'Modules/Toast/ToastScreen.qml',
               'toastItem.show(toast.title, toast.description, toast.icon, toast.type, toast.duration, toast.actionLabel, toast.actionCallback);', '''
        if (toastItem.visible && toastItem.title === toast.title)
          console.log("CATALOG_RENDER", JSON.stringify([toastItem.title, panel.screen?.name ?? "", panel.screen === root.screen]));''')
    instrument(shell / 'Modules/Tooltip/Tooltip.qml', '  color: "transparent"', '''
  property bool catalogMeasureTip: false
  onBackingWindowVisibleChanged: {
    if (backingWindowVisible && text === "Copy measurement") {
      catalogMeasureTip = true;
      console.log("CATALOG_POPUP", JSON.stringify([text, anchor.item?.objectName, screen?.name, hostScreen === screen, width, height]));
    } else if (catalogMeasureTip && !backingWindowVisible) {
      catalogMeasureTip = false;
      console.log("CATALOG_RETIRED", JSON.stringify(["Copy measurement", backingWindowVisible]));
    }
  }''')
    if label == 'screen-toolkit':
        plugins = work / 'config/atmosphera/plugins' / key
        measure, = plugins.glob('*/overlays/Measure.qml')
        if diagnostic:
            main = measure.parent.parent / 'Main.qml'
            instrument(main, 'function runMeasure(runtimeApi) {', '''
        console.log("CATALOG_MEASURE_ENTER", JSON.stringify([root.isRunning, !!root.pluginApi, root.pluginApi?.settingsContext?.current() ?? null]));''')
            instrument(measure, 'function show(policy) {', ''' console.log("CATALOG_MEASURE_POLICY", JSON.stringify([!!policy, policy?.context.current() ?? null]));''')
        instrument(measure, 'MouseArea { id: acopyBtn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor', '''
                        objectName: "m4b-measure-copy"
                        Timer {
                            interval: 120; repeat: true; running: activeCard.visible
                            onTriggered: {
                                const p = acopyBtn.mapToGlobal(acopyBtn.width / 2, acopyBtn.height / 2);
                                console.log("CATALOG_MEASURE_BOX", JSON.stringify([p.x, p.y, overlayWin.screen.name]));
                            }
                        }''')
    return shell


def fixture_commands(work, label, env):
    commands = work / 'fixture-bin'
    commands.mkdir()
    store = work / 'home/.password-store'
    store.mkdir()
    (store / 'm4b-synthetic.gpg').touch()
    env.update(PATH=str(commands) + ':/usr/bin', CATALOG_CONTROL=str(work), CATALOG_PASS_STORE=str(store))
    # Wrappers have no fallback to the real credential/clipboard commands.
    scripts = {'pass': '''
test "$PASSWORD_STORE_DIR" = "$CATALOG_PASS_STORE"
test "$#" = 2 && test "$2" = m4b-synthetic
case "$1" in
  show) printf 'm4b-synthetic-token\\nuser: synthetic-user\\n' ;;
  -c)
    : > "$CATALOG_CONTROL/pass-started"
    timeout 15 bash -c 'until test -f "$CATALOG_CONTROL/pass-release"; do sleep .05; done'
    printf 'm4b-synthetic-token' | wl-copy
    : > "$CATALOG_CONTROL/pass-finished" ;;
  *) exit 99 ;;
esac''', 'wl-copy': '''
timeout 4 cat > "$CATALOG_CONTROL/clipboard.new"
mv "$CATALOG_CONTROL/clipboard.new" "$CATALOG_CONTROL/clipboard"'''}
    for name, script in scripts.items():
        destination = commands / name
        destination.write_text('#!/usr/bin/env bash\nset -euo pipefail\n' + script + '\n')
        destination.chmod(0o700)


class Probe:
    def __init__(self, process, cmd, env, out):
        self.process, self.cmd, self.env, self.out = process, cmd, env, out
        self.gui = dict(os.environ, XDG_RUNTIME_DIR='/run/user/1000', WAYLAND_DISPLAY='wayland-1')

    def log(self):
        return (self.out / 'shell.log').read_text(errors='replace')

    def call(self, *args):
        result = sp.run([*self.cmd, 'ipc', 'call', *args], env=self.env, timeout=5, text=True, capture_output=True)
        if args[0] == 'plugin:screen-toolkit':
            print('IPC', args, result.returncode, repr(result.stdout), repr(result.stderr), flush=True)
        result.check_returncode()
        return result.stdout.strip()

    def state(self):
        return json.loads(self.call('catalogFeedback', 'state'))

    def key(self, key):
        sp.run(['/usr/bin/wtype', '-k', key], env=self.gui, check=True, timeout=4)

    def capture(self, name, screen):
        sp.run(['grim', '-o', screen, str(self.out / (name + '.png'))], env=self.gui, check=True, timeout=5)

    def wait(self, read, predicate, label, seconds=12):
        end = time.monotonic() + seconds
        last = None
        while time.monotonic() < end and self.process.poll() is None:
            try:
                last = read()
            except (sp.CalledProcessError, json.JSONDecodeError, FileNotFoundError) as exc:
                last = str(exc)
            else:
                if predicate(last):
                    return last
            time.sleep(.09)
        if isinstance(last, str) and len(last) > 1000:
            last = last[-1000:]
        raise AssertionError((label, last, self.process.poll()))

    def rows(self, marker, title=None):
        tag = f' {marker} '
        rows = [json.loads(line.split(tag, 1)[1]) for line in self.log().splitlines() if tag in line]
        return rows if title is None else [row for row in rows if row[0] == title]

    def toast(self, title, screen):
        for marker in ('CATALOG_ADMIT', 'CATALOG_RENDER'):
            assert self.wait(lambda: self.rows(marker, title), bool, marker) == [[title, screen, True]]


def launcher(probe, work, screen):
    probe.call('launcher', 'toggle')
    probe.wait(probe.state, lambda s: s['open'], 'shell launcher did not open')
    sp.run(['/usr/bin/wtype', '>pass '], env=probe.gui, check=True, timeout=4)
    probe.wait(probe.state, lambda s: s['rows'] == ['m4b-synthetic'] and s['selected'] == 0,
               'real pass provider did not list disposable entry')
    probe.key('Return')
    state = probe.wait(probe.state, lambda s: COPY_PASSWORD in s['rows'], 'pass details did not mount')
    selected = state['rows'].index(COPY_PASSWORD)
    for _ in range(selected - state['selected']):
        probe.key('Down')
    probe.wait(probe.state, lambda s: s['open'] and s['selected'] == selected, 'copy row not selected')
    probe.capture('selected-copy', screen)
    probe.key('Return')
    probe.wait((work / 'pass-started').is_file, bool, 'copy child did not start')
    closed = probe.wait(probe.state, lambda s: not s['open'] and s['destroyed'], 'launcher core still alive')
    assert closed['output'] == screen and not (work / 'pass-finished').exists()
    assert not probe.rows('CATALOG_ADMIT', PASS_TOAST) and not probe.rows('CATALOG_RENDER', PASS_TOAST)
    (work / 'pass-release').touch()
    probe.wait((work / 'pass-finished').is_file, bool, 'controlled child did not complete')
    assert (work / 'clipboard').read_text() == 'm4b-synthetic-token'
    probe.toast(PASS_TOAST, screen)
    time.sleep(.30)  # Capture a compositor frame after the toast enter animation.
    probe.capture('copy-after-close', screen)
    assert not probe.state()['open'] and len(probe.rows('CATALOG_RENDER', PASS_TOAST)) == 1
    print('PASS launcher-pass: launcher destroyed before release; clipboard consumer and once-only toast on', screen)


def measure_popup_mapped(trace, hover):
    layers = re.findall(r'get_layer_surface\(new id (zwlr_layer_surface_v1[#@]\d+), [^\n]*"noctalia-measure"', trace[:hover])
    assert len(layers) == 1, ('Measure layer identity', layers)
    for pop in re.finditer(rf'{layers[0]}\.get_popup\((xdg_popup[#@]\d+)\)', trace[hover:]):
        configure = re.search(rf'{pop[1]}\.configure\((-?\d+), (-?\d+), (\d+), (\d+)\)',
                              trace[hover + pop.end():])
        if configure and min(map(int, configure.groups()[2:])) > 0:
            return pop[1], configure.groups()
    return None


def measure(probe, work, screen, send, diagnostic):
    width, height = rt['width'], rt['height']

    def move(x, y):
        send(f'move {int(x)} {int(y)} {width} {height}')

    def button(down):
        send(f'button 272 {int(down)}')

    probe.call('plugin:screen-toolkit', 'measure')
    probe.wait(probe.log, lambda s: '"noctalia-measure"' in s and 'noctalia-measure' in s, 'Measure layer did not open')
    time.sleep(.30)  # Venue for initial layer configure/commit, not a speed assertion.
    move(width // 4, height // 3)
    button(True)
    move(width // 2, height // 2)
    button(False)
    x, y, output = probe.wait(lambda: probe.rows('CATALOG_MEASURE_BOX'), bool, 'drag did not create real measurement')[-1]
    assert output == screen and 0 < x < width and 0 < y < height
    if diagnostic:
        move(x, y)
        button(True)
        button(False)
        probe.wait(lambda: (work / 'clipboard').read_text(), lambda s: 'px (' in s, 'Measure copy did not reach clipboard consumer')
        probe.key('Escape')
        print('PASS Measure common path: opened, dragged and copied on', screen)
        return
    hover = len(probe.log())
    assert not probe.rows('CATALOG_POPUP', MEASURE_TIP)
    assert not (work / 'clipboard').exists()
    assert not probe.rows('CATALOG_ADMIT', MEASURE_TOAST) and not probe.rows('CATALOG_RENDER', MEASURE_TOAST)
    move(x, y)
    popup, = probe.wait(lambda: probe.rows('CATALOG_POPUP', MEASURE_TIP), bool, 'native Measure hover tooltip missing')
    assert popup[1:4] == ['m4b-measure-copy', screen, True] and min(popup[4:]) > 0
    native_popup, geometry = probe.wait(lambda: measure_popup_mapped(probe.log(), hover), bool, 'popup not attached to Measure layer')
    print('MEASURE_POPUP configure', geometry)
    probe.capture('measure-hover', screen)
    click = len(probe.log())
    button(True)
    button(False)
    clipboard = probe.wait(lambda: (work / 'clipboard').read_text(), bool, 'Measure copy did not reach clipboard consumer')
    assert re.fullmatch(r'[1-9]\d*px \([1-9]\d*×[1-9]\d*\)', clipboard), clipboard
    probe.toast(MEASURE_TOAST, screen)
    time.sleep(.30)
    probe.capture('measure-toast', screen)
    before_leave = probe.log()
    assert all(f' {tag} ["{MEASURE_TOAST}"' in before_leave[click:] for tag in ('CATALOG_ADMIT', 'CATALOG_RENDER'))
    assert not probe.rows('CATALOG_RETIRED', MEASURE_TIP) and f'{native_popup}.destroy()' not in before_leave
    move(width // 4, height // 4)
    assert probe.wait(lambda: probe.rows('CATALOG_RETIRED', MEASURE_TIP), bool,
                      'Measure leave did not hide the backing window') == [[MEASURE_TIP, False]]
    probe.wait(probe.log, lambda s: f'{native_popup}.destroy()' in s[len(before_leave):],
               'Measure leave did not destroy the anchored protocol popup')
    probe.capture('measure-after-leave', screen)
    assert probe.rows('CATALOG_POPUP', MEASURE_TIP) == [popup]
    for tag in ('CATALOG_ADMIT', 'CATALOG_RENDER'):
        assert probe.rows(tag, MEASURE_TOAST) == [[MEASURE_TOAST, screen, True]]
    probe.key('Escape')
    print('PASS screen-toolkit: drag, native Measure hover/leave, copy and toast on', screen)


def run(label, side='candidate', diagnostic=False):
    out = ROOT / 'checks' / ('feedback-' + label + ('-' + side if diagnostic else ''))
    out.mkdir()
    keys, work, env = rt['setup'](side, 'feedback-' + label, (label,), out)
    assert len(keys) == 1 and len(rt['screens']) == 1
    screen = rt['screen']
    settings = work / 'config/atmosphera/settings'
    rt['put'](settings / 'bar.json', {'widgets': {'left': [], 'center': [], 'right': []}})
    rt['put'](settings / 'appLauncher.json', {'overviewLayer': False, 'viewMode': 'list'})
    rt['put'](settings / 'notifications.json', {'overlayLayer': True})
    fixture_commands(work, label, env)
    shell = observer(label, work, keys[label], diagnostic)
    cmd = ['qs', '--no-color', '-p', str(shell)]
    gui = dict(os.environ, XDG_RUNTIME_DIR='/run/user/1000', WAYLAND_DISPLAY='wayland-1')
    with tempfile.TemporaryDirectory(prefix='catalog-feedback-') as runtime, (out / 'shell.log').open('w') as log:
        env['XDG_RUNTIME_DIR'] = runtime
        with rt['pointer'](SHELL, work, gui) as send:
            with sp.Popen(['timeout', '-k', '4s', '65s', *cmd, '-n'], env=dict(env, WAYLAND_DEBUG='client'),
                          stdout=log, stderr=sp.STDOUT) as process:
                probe = Probe(process, cmd, env, out)
                try:
                    probe.wait(probe.state, lambda s: s['settings'] and s['output'] == screen, 'shell settings not ready')
                    if label == 'launcher-pass':
                        probe.wait(probe.log, lambda s: any('Registered and instantiated plugin provider:' in line and
                                   keys[label] in line for line in s.splitlines()), 'pass provider not registered')
                        launcher(probe, work, screen)
                    else:
                        key = keys[label]
                        probe.wait(probe.log, lambda s: any(line.endswith('Plugin loaded: ' + key) for line in s.splitlines()),
                                   'Screen Toolkit revision not ready')
                        measure(probe, work, screen, send, diagnostic)
                finally:
                    try:
                        if process.poll() is None:
                            probe.call('catalogFeedback', 'quit')
                    finally:
                        rc = process.wait(timeout=72)
                        (out / 'joined.txt').write_text(f'{rc}\n')
                        assert rc == 0, (label, rc)


if __name__ == '__main__':
    assert sys.argv[1] in ('launcher-pass', 'screen-toolkit')
    if len(sys.argv) == 2:
        run(sys.argv[1])
    else:
        assert sys.argv[1] == 'screen-toolkit' and sys.argv[2] in ('stack', 'candidate')
        run(sys.argv[1], sys.argv[2], diagnostic=True)
