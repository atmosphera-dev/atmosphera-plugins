"""Guest-only: store-backed catalog placements and observed user gestures."""
from contextlib import contextmanager
from pathlib import Path
from runpy import run_path
import hashlib
import json
import os
import re
import shutil
import subprocess as sp
import sys
import tempfile
import time
import traceback

root = Path.cwd()
assert root.parent == Path('/home/tester/Projects/plugin-overlay/runs')
assert root.name.startswith('catalog-m4b-') and os.getuid() == 1000
assert Path(os.environ['TMPDIR']) == root.parent.parent / 'tmp'
shell = root / 'shell'
dev = shell / 'Scripts/dev'
sys.path.insert(0, str(dev))
pointer = run_path(str(dev / 'plugin-menu-regression.py'))['pointer']
store = shell / 'Scripts/python/plugin-install-store.py'
sides = ('base', 'pin', 'candidate')
case_errors = (AssertionError, RuntimeError, sp.SubprocessError, KeyError, ValueError, OSError)
gears = ('air-quality', 'arch-updater', 'keybind-cheatsheet', 'kubectl-ctx', 'latency-monitor',
         'linux-wallpaperengine-controller', 'mawaqit', 'network-indicator', 'port-monitor',
         'ramadan-iftar', 'rss-feed', 'ssh-sessions')
allout = json.loads(sp.check_output(['niri', 'msg', '--json', 'outputs'], timeout=6))
screens = {name: val['logical'] for name, val in sorted(allout.items()) if val['logical']}
screen = next(iter(screens))
width = max(x['x'] + x['width'] for x in screens.values())
height = max(x['y'] + x['height'] for x in screens.values())
assert min(x['x'] for x in screens.values()) == min(x['y'] for x in screens.values()) == 0


def put(path, value):
    path.write_text(json.dumps(value, indent=2) + '\n')


def setup(side, label, ids, out, trace=False, duplicates=False):
    work = root / f'work-{label}-{side}'
    profile = work / 'config' / 'atmosphera'
    changes = profile / 'settings'
    changes.mkdir(mode=0o700, parents=True)
    plugins = profile / 'plugins'
    plugins.mkdir()
    cat = root / side
    url = cat.as_uri()
    prefix = hashlib.sha256(url.encode()).hexdigest()[:6]
    keys = {i: f'{prefix}:{i}' for i in ids}
    versions = {i: json.loads((cat / i / 'manifest.json').read_text())['version'] for i in ids}
    staged = {}
    placements = []
    with (out / 'store.log').open('w') as log:
        for i, key in keys.items():
            for args in (['stage', str(plugins), key, url], ['activate', str(plugins), key, versions[i], 'catalog']):
                print(side, i, *args, file=log, flush=True)
                result = sp.run([sys.executable, '-B', store, *args], stdout=log, stderr=sp.STDOUT, timeout=9)
                if result.returncode:
                    print('STORE_FAIL', side, i, args[0], result.returncode, flush=True)
                    break
            else:
                stored = plugins / key / versions[i]
                compare = sp.run(['diff', '-qr', cat / i, stored], capture_output=True, text=True, timeout=6)
                assert compare.returncode == 0 or (compare.returncode == 1 and
                       compare.stdout.strip() == f'Only in {cat / i}: settings.json'), compare.stdout
                if trace:
                    # Overlay only the disposable store copy, after exact-source
                    # comparison. Trace delivery and the unchanged boolean result.
                    assert ids == ('mini-docker',)
                    bar = stored / 'BarWidget.qml'
                    source = bar.read_text()
                    request = ('PanelService.showContextMenu(contextMenu, root, root.screen)'
                               if side == 'base' else 'pluginApi?.showContextMenu(root, [])')
                    assert source.count(request + ';') == 2, bar
                    source = source.replace(request + ';', f'console.info("M3TRACE request", {request});')
                    source = source.replace('onClicked: (mouse) => {', 'onClicked: (mouse) => {\n            console.info("M3TRACE clicked", mouse.button);', 1)
                    source = source.replace('onPressAndHold: (mouse) => {', 'onPressAndHold: (mouse) => {\n            console.info("M3TRACE hold", mouse.button);', 1)
                    source = source.replace('cursorShape: Qt.PointingHandCursor', 'cursorShape: Qt.PointingHandCursor\n        onPressed: (mouse) => console.info("M3TRACE pressed", mouse.button)\n        onReleased: (mouse) => console.info("M3TRACE released", mouse.button)\n        onCanceled: console.info("M3TRACE cancelled")', 1)
                    bar.write_text(source)
                staged[i] = key
                placements.append({'id': 'plugin:' + key})
    put(out / 'versions.json', versions)
    sources = [{'name': 'Local catalog', 'url': url, 'enabled': True}]
    states = {k: {'enabled': True, 'sourceUrl': url} for k in staged.values()}
    if 'niri-windows-map' in ids and label.startswith('menu-'):
        # The prior isolated profile disabled everything except the map, including
        # the packaged icon set that supplies Icon.check. Seed and enable it on both sides.
        icon_dir = root / 'shell-observed' / 'builtin/plugins'
        icon_url = icon_dir.as_uri()
        icon_key = hashlib.sha256(icon_url.encode()).hexdigest()[:6] + ':atmosphera-icons'
        with (out / 'store.log').open('a') as log:
            sp.run([sys.executable, '-B', store, 'seed', plugins, icon_key, icon_url],
                   stdout=log, stderr=sp.STDOUT, check=True, timeout=12)
        sources.append({'name': 'Built-in', 'url': icon_url, 'enabled': True})
        states[icon_key] = {'enabled': True, 'sourceUrl': icon_url}
    if duplicates:
        assert ids == ('arch-updater',) and len(placements) == 1
        placements = [dict(placements[0], instanceSettings={'iconName': 'star'}),
                      dict(placements[0], instanceSettings={'iconName': 'heart'})]
    put(profile / 'plugins.json', {'version': 6, 'sources': sources, 'states': states})
    put(changes / 'bar.json', {'position': 'top', 'displayMode': 'always_visible', 'barType': 'simple',
                               'widgets': {'left': [], 'center': placements, 'right': []}})
    put(changes / 'general.json', {})
    put(changes / 'dock.json', {'enabled': False})
    put(changes / 'wallpaper.json', {'enabled': False})
    for leaf in ('home', 'data', 'state', 'cache/atmosphera', 'config/atmosphera/colorschemes/downloaded'):
        (work / leaf).mkdir(parents=True, exist_ok=True)
    put(work / 'cache/atmosphera/shell-state.json', {'changelogState': {'lastSeenVersion': 'v' + (shell / 'VERSION').read_text().strip()}})
    env = dict(os.environ, HOME=str(work / 'home'), QT_FORCE_STDERR_LOGGING='1', LANG='en_US.UTF-8',
               PIPEWIRE_RUNTIME_DIR='/run/user/1000', WAYLAND_DISPLAY='/run/user/1000/wayland-1',
               ATMOSPHERA_CONFIG_DIR=str(profile) + '/', ATMOSPHERA_CACHE_DIR=str(work / 'cache/atmosphera') + '/',
               ATMOSPHERA_STATE_DIR=str(work / 'state/atmosphera') + '/', ATMOSPHERA_UPGRADELOG_URL='http://127.0.0.1:9')
    for folder in ('config', 'cache', 'state', 'data'):
        env[f'XDG_{folder.upper()}_HOME'] = str(work / folder)
    return staged, work, env


@contextmanager
def observe(side, label, ids, cold=False, trace=False, duplicates=False):
    out = root / 'checks' / f'{label}-{side}'
    out.mkdir()
    keys, work, env = setup(side, label, ids, out, trace, duplicates)
    source = root / ('shell-cold' if cold else 'shell-observed')
    with tempfile.TemporaryDirectory(prefix='cm3-') as runtime, (out / 'shell.log').open('w') as log:
        env['XDG_RUNTIME_DIR'] = runtime
        cmd = ['qs', '--no-color', '-p', str(source)]
        limit = 85 if duplicates else 55 if not cold else 25
        proc = sp.Popen(['timeout', '-k', '4s', f'{limit}s', *cmd, '-n'],
                        env=env, stdout=log, stderr=sp.STDOUT)

        def call(*args):
            result = sp.run([*cmd, 'ipc', 'call', 'catalogMenus', *map(str, args)], env=env, text=True,
                            capture_output=True, timeout=4)
            if result.returncode:
                raise RuntimeError((args, result.returncode, result.stdout, result.stderr))
            return result.stdout.strip()

        def wait(i, predicate, why, index=0, seconds=6):
            end = time.monotonic() + seconds
            last = None
            while time.monotonic() < end and proc.poll() is None:
                try:
                    last = json.loads(call('state', screen, keys[i], index))
                except (RuntimeError, sp.TimeoutExpired, json.JSONDecodeError) as err:
                    last = str(err)
                else:
                    if predicate(last):
                        return last
                time.sleep(.12)
            raise AssertionError(f'{side}/{label}/{i}: {why}; last={last}; process={proc.poll()}')

        try:
            yield keys, work, out, call, wait
        finally:
            if not cold and proc.poll() is None:
                try:
                    call('quit')
                except (RuntimeError, sp.TimeoutExpired):
                    pass  # the joined process still owns the timeout and verdict
            rc = proc.wait(timeout=limit + 6)
            (out / 'joined.txt').write_text(f'{rc}\n')
            print('JOINED', side, label, rc, flush=True)
            assert rc == 0, (side, label, rc)
            assert 'Configuration Loaded' in (out / 'shell.log').read_text(), (side, label, 'no load marker')


def copy_observable(cold):
    dest = root / ('shell-cold' if cold else 'shell-observed')
    shutil.copytree(shell, dest, symlinks=True, ignore=shutil.ignore_patterns('.git', '.qmlls.ini'))
    entry = dest / 'shell.qml'
    code = entry.read_text()
    assert code.count('ShellRoot {') == 1
    addition = ('Timer { interval: 6500; running: true; onTriggered: Qt.quit() }' if cold else 'CatalogObserver {}')
    entry.write_text(code.replace('ShellRoot {', 'ShellRoot {\n  ' + addition, 1))
    if not cold:
        shutil.copyfile(root / 'CatalogObserver.qml', dest / 'CatalogObserver.qml')
        # Same top-layer control as core-menu-parity.py, on both catalog sides.
        session = dest / 'ShellSession.qml'
        code = session.read_text()
        assert code.count('ToastOverlay {}') == 1
        session.write_text(code.replace('ToastOverlay {}', '', 1))


def cold_cases():
    # Identical real-store placements on the base and each prospective tree.
    ids = ('notes-scratchpad', 'niri-windows-map', 'arch-updater', 'rss-feed')
    copy_observable(True)
    reports = {}
    failed = False
    for side in sides:
        try:
            with observe(side, 'cold', ids, cold=True) as (keys, work, out, *_):
                assert set(keys) == set(ids), (side, keys)
        except case_errors:
            failed = True
            print('FAIL cold', side, flush=True)
            traceback.print_exc()
            continue
        raw = (out / 'shell.log').read_text()
        norm = raw.replace(str(root), '<run>').replace(str(work.relative_to(root)), '<profile>')
        norm = re.sub(r'[0-9a-f]{6}:(?=[a-z])', '<source>:', norm)
        norm = re.sub(r'\[[0-9]+:[^\]]*\]', '[loc]', norm)
        norm = re.sub(r'\x1b\[[0-9;]*m', '', norm)
        norm = re.sub(r'\[\d{8}-\d{6}\]', '[<time>]', norm)
        norm = re.sub(r'\b\d{2}:\d{2}:\d{2}(?:\.\d+)?\b', '<time>', norm)
        norm = re.sub(r'(<source>:[^/\s]+/)\d+\.\d+\.\d+(?=/)', r'\1<version>', norm)
        warnings = {line for line in norm.splitlines() if re.search(r'WARN scene:|ERROR (?:scene|qml):|Failed to load', line)}
        reports[side] = warnings
        (out / 'warnings.txt').write_text('\n'.join(sorted(warnings)) + '\n')
    if 'base' in reports:
        for side in sides[1:]:
            if side not in reports:
                continue
            new = reports[side] - reports['base']
            print('COLD_NEW', side, len(new), *sorted(new), sep='\n')
            failed |= bool(new)
    return failed


if __name__ == '__main__':
    assert sys.argv[1:] == ['cold']
    raise SystemExit(cold_cases())
