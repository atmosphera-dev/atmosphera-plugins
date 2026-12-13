"""Exercise the installed native Dock using the real Wayland toplevel list."""
import json
import subprocess
from pathlib import Path


def observe_toplevels(profile, key, call, compositor, until, put_json, require, env):
    target = 'cohortDockToplevels'
    app_id = 'cmake-gui'

    def inventory(identifier=app_id):
        return json.loads(call(target, 'inventory', key, identifier) or 'null')

    evidence = {}

    def record(name, state):
        evidence[name] = state
        put_json(profile / 'dock-toplevels.json', evidence)
        return state

    before = record('before', until(inventory, 'native Dock did not mount'))
    require(not before['present'] and not before['model'] and not before['tile'], f'witness already running: {before}')
    with (profile / 'dock-witness.log').open('w') as log:
        app = subprocess.Popen(['cmake-gui'], stdout=log, stderr=subprocess.STDOUT, env=env)
        try:
            window = until(lambda: next((row for row in compositor('windows') if row['pid'] == app.pid), None),
                           'witness did not open a Wayland window')
            identifier = window['app_id']
            require(identifier.lower() == app_id, f'unexpected witness app ID: {window}')
            record('compositor', window)

            def rendered():
                row = record('opened', inventory(identifier))
                return row and row['present'] and row['model'] == 1 and row['tile'] and row['tile']['running']

            until(rendered, 'Dock did not render the toplevel opened after startup')
        finally:
            app.terminate()
            app.wait(timeout=10)

    def removed():
        row = record('closed', inventory(window['app_id']))
        return row and not row['present'] and row['model'] == 0 and row['tile'] is None

    until(removed, 'Dock kept an unpinned toplevel after its window closed')
    print('PASS native Dock renders a new Wayland window and removes its tile on close', flush=True)


def fixture_probe():
    return ('import Quickshell.Wayland as DockFixtureWayland\n',
            Path(__file__).with_name('dock-toplevel-probe.inc').read_text())
