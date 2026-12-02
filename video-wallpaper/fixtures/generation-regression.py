#!/usr/bin/env python3
"""Real Main, native preferences and Imv video frame consumers. Guest only."""
import argparse
import base64
from contextlib import closing, contextmanager
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import zlib

CASES = ('failure', 'retry', 'outside', 'replacement', 'disable', 'baseline-retry', 'baseline-obsolete', 'refresh-membership', 'init-retry')


def check_frame(path, frame_dir, rgb):
    """Prove the wallpaper consumer got the selected source's retained frame."""
    assert path.parent == frame_dir and path.is_file(), path
    data = path.read_bytes()
    assert path.name == f'atmosphera-{hashlib.sha256(data).hexdigest()}.png', path
    assert data[:8] == b'\x89PNG\r\n\x1a\n', path
    offset = 8
    kind = None
    while offset < len(data):
        length, kind = struct.unpack('>I4s', data[offset:offset + 8])
        body = data[offset + 8:offset + 8 + length]
        assert struct.unpack('>I', data[offset + 8 + length:offset + 12 + length])[0] == zlib.crc32(kind + body), path
        offset += 12 + length
        if kind == b'IEND':
            break
    assert kind == b'IEND' and offset == len(data), path
    pixel = subprocess.check_output(['ffmpeg', '-nostdin', '-v', 'error', '-i', str(path),
        '-vf', 'scale=1:1', '-frames:v', '1', '-pix_fmt', 'rgb24', '-f', 'rawvideo', '-threads', '1', '-'], timeout=10)
    assert len(pixel) == 3 and all(abs(a - b) <= 12 for a, b in zip(pixel, rgb)), (path, list(pixel), rgb)


FIRST_RGB, OUTSIDE_RGB, ADDED_RGB = (255, 0, 0), (0, 255, 0), (0, 0, 255)


@contextmanager
def recorded_case(output, rows, case):
    row = dict(case=case, status='FAIL', exit=None)
    rows.append(row)
    try:
        yield row
    except BaseException as error:
        row['error'] = type(error).__name__
        raise
    else:
        row['status'] = 'PASS'
    finally:
        (output / 'result.json').write_text(json.dumps(dict(
            status='PASS' if all(r['status'] == 'PASS' for r in rows) else 'FAIL', cases=rows), indent=2) + '\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('source', 'plugins', 'guest-profile', 'output'):
        parser.add_argument('--' + name, type=Path, required=True)
    parser.add_argument('--case', choices=CASES + ('all',), default='all')
    # The guest this profile must describe (the profile itself verifies the live guest).
    parser.add_argument('--expected-guest-uuid', default='12f17a02-25e9-474c-9dae-fea092c2d2be')
    args = parser.parse_args()
    source, plugins, output = (p.resolve() for p in (args.source, args.plugins, args.output))
    sys.path.insert(0, str(source / 'Scripts/dev'))
    from guest_profile import activate_profile
    from probe_files import ProbeFiles
    profile = activate_profile(args.guest_profile.resolve())
    assert profile.uuid == args.expected_guest_uuid and not profile.console.records
    output.mkdir(parents=True, exist_ok=False)
    rows = []

    def run_case(case, row):
        work = output / case
        config = work / 'c'
        preferences = config / 'settings/plugins'
        preferences.mkdir(parents=True)
        (config / 'settings.json').write_text('{"settingsVersion":62}')
        # Let the registry select the installed payload, but keep autoload off:
        # the probe wraps saveSettings before it constructs the real Main.
        source_plugin = plugins / 'video-wallpaper'
        version = json.loads((source_plugin / 'manifest.json').read_text())['version']
        install = config / 'plugins/video-wallpaper'
        plugin = install / version
        shutil.copytree(source_plugin, plugin)
        (install / '.versions.json').write_text(json.dumps(dict(active=version, previous=None)))
        (config / 'plugins.json').write_text(json.dumps(dict(version=6, sources=[],
            states={'video-wallpaper': dict(enabled=False, sourceUrl=None)})))
        path = plugin / 'main/ColorGeneration.qml'
        original = path.read_text()
        assert original.count('id: root') == 1 and original.count('function startColorGen() {') == 1
        instrumented = original.replace('id: root', 'id: root\n    property int reviewAttempts: 0').replace(
            'function startColorGen() {', 'function startColorGen() {\n        root.reviewAttempts++;')
        path.write_text(instrumented)
        instrumentation = [dict(file='main/ColorGeneration.qml',
            originalSha256=hashlib.sha256(original.encode()).hexdigest(),
            instrumentedSha256=hashlib.sha256(instrumented.encode()).hexdigest(),
            change='count consumer attempts without changing guards or effects')]
        if case in ('replacement', 'disable'):
            # Hold only the real provider reply at its delivery boundary. Imv,
            # the retention writer, and the plugin's reply handling stay real.
            path = plugin / 'main/Thumbnails.qml'
            original = path.read_text()
            call = 'entry.request = ImageCacheService.exportVideoFrame(videoPath, function (path, ready, reply) {'
            clear = '            entry.request = null;\n'
            end = '        });\n        return entry;'
            assert all(original.count(anchor) == 1 for anchor in ('id: root', call, clear, end))
            instrumented = original.replace('id: root', 'id: root\n    property var reviewGate: null').replace(
                call, 'const complete = function (path, ready, reply) {').replace(clear, '').replace(end, '''        };
        entry.request = ImageCacheService.exportVideoFrame(videoPath, function (path, ready, reply) {
            // The provider destroys this request when the real callback returns.
''' + clear + '''\
            if (root.reviewGate) {
                if (entry.request !== null)
                    throw new Error("WALLPAPER_ASSERT: completed request remains cancellable at the reply gate");
                root.reviewGate(videoPath, path, ready, () => complete(path, ready, reply));
            } else
                complete(path, ready, reply);
        });
        return entry;''')
            path.write_text(instrumented)
            instrumentation.append(dict(file='main/Thumbnails.qml',
                originalSha256=hashlib.sha256(original.encode()).hexdigest(),
                instrumentedSha256=hashlib.sha256(instrumented.encode()).hexdigest(),
                change='retire the request at provider delivery; hold only consumer handling'))
        (work / 'instrumentation.json').write_text(json.dumps(instrumentation, indent=2) + '\n')
        media = work / 'media'
        media.mkdir()
        first, valid, outside = media / 'first.mp4', work / 'valid.mp4', work / 'outside.mp4'
        with (work / 'media.log').open('w') as log:
            for target, color in ((valid, 'red'), (outside, 'lime'), (work / 'added.mp4', 'blue')):
                subprocess.run(['ffmpeg', '-nostdin', '-f', 'lavfi', '-i', f'color=c={color}:s=32x32:r=2',
                    '-t', '1', '-c:v', 'mpeg4', str(target)], stdout=log, stderr=subprocess.STDOUT, check=True, timeout=20)
        if case in ('failure', 'retry'):
            first.write_text('invalid video input')
        else:
            shutil.copy2(valid, first)
        if case == 'outside':
            first.unlink()
        image = work / 'original.png'
        image.write_bytes(base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a3ioAAAAASUVORK5CYII='))
        environment = dict(os.environ, **profile.session_environment())
        outputs = json.loads(subprocess.check_output(['niri', 'msg', '--json', 'outputs'], env=environment, text=True, timeout=10))
        name = next(iter(outputs))
        user = preferences / 'video-wallpaper.json'
        initial = json.dumps(dict(enabled=not case.startswith('baseline-'), activeBackend='none',
            wallpapersFolder=str(media), monitors={name: dict(currentWallpaper=str(outside if case == 'outside' else first), noctaliaWallpaper=str(image))}))
        user.write_text(initial)
        cache = work / 'cache'
        cache.mkdir()
        frame_dir = cache / 'images/video-wallpapers'
        if case == 'init-retry':
            # The store chmods directories it owns; a non-directory at the
            # exact output boundary denies publication without blocking decode.
            frame_dir.parent.mkdir()
            frame_dir.write_text('fixture blocks retained frame directory')
        (cache / 'wallpapers.json').write_text(json.dumps(dict(wallpapers={name: dict(light=str(image), dark=str(image))})))
        runtime = profile.child_environment('wpgen-')
        env = dict(os.environ, **runtime, QT_QPA_PLATFORM='wayland', QML_DISABLE_DISK_CACHE='1',
            ATMOSPHERA_CONFIG_DIR=str(config), ATMOSPHERA_SETTINGS_FILE=str(config / 'settings.json'),
            ATMOSPHERA_CACHE_DIR=str(cache), XDG_CACHE_HOME=str(cache), ATMOSPHERA_STATE_DIR=str(work / 'state'),
            WALLPAPER_REVIEW_CASE=case,
            WALLPAPER_REVIEW_WORK=str(work), WALLPAPER_REVIEW_FIRST=str(first), WALLPAPER_REVIEW_OUTSIDE=str(outside),
             WALLPAPER_REVIEW_ORIGINAL=str(image), WALLPAPER_REVIEW_FRAME_DIR=str(frame_dir))
        try:
            with closing(ProbeFiles(source, Path(__file__).with_suffix('.qml'))) as probes:
                result = subprocess.run(['timeout', '30', 'dbus-run-session', '--', 'qs', '-p', str(probes.probe), '--no-color'],
                    cwd=source, env=env, capture_output=True, text=True, timeout=40)
                text = result.stdout + result.stderr
                row['exit'] = result.returncode
                (work / 'engine.log').write_text(text)
                print(text, flush=True)
                passed = result.returncode == 0 and 'WALLPAPER_GENERATION: PASS ' + case in text and not any(
                    token in text for token in ('TypeError:', 'ReferenceError:', 'SyntaxError:', '_ASSERT:'))
                if passed and len(rows) == 1:
                    vfs = list((Path(runtime['XDG_RUNTIME_DIR']) / 'quickshell/vfs').iterdir())
                    assert len(vfs) == 1
                    paths = [plugin / name for name in ('Main.qml', 'main/ColorGeneration.qml', 'main/InnerService.qml',
                        'main/Thumbnails.qml', 'common/SaveTimer.qml', 'fixtures/generation-regression.qml')]
                    lint = subprocess.run(['bash', source / 'Scripts/dev/qmllint.sh', *paths, probes.probe], cwd=source,
                        env=dict(env, QS_VFS=str(vfs[0])), capture_output=True, text=True, timeout=60)
                    (work / 'lint.log').write_text(lint.stdout + lint.stderr)
                    assert lint.returncode == 0, (lint.stdout + lint.stderr)[-6000:]
                if passed and case in ('failure', 'retry', 'outside', 'disable', 'refresh-membership', 'init-retry'):
                    assert user.read_text() == initial, 'startup/generation must not publish preferences'
                if passed and case == 'baseline-retry':
                    assert json.loads(user.read_text())['monitors'][name]['noctaliaWallpaper'] == str(image)
                if passed and case in ('retry', 'outside', 'replacement', 'baseline-retry', 'baseline-obsolete', 'refresh-membership', 'init-retry'):
                    observed = json.loads((work / 'observed.json').read_text())
                    rgb = ADDED_RGB if case == 'refresh-membership' else OUTSIDE_RGB if case in ('outside', 'replacement', 'baseline-obsolete') else FIRST_RGB
                    check_frame(Path(observed['wallpaper']), frame_dir, rgb)
                if passed and case in ('replacement', 'disable', 'baseline-obsolete', 'refresh-membership'):
                    observed = json.loads((work / 'observed.json').read_text())
                    check_frame(Path(observed['firstFrame']), frame_dir, FIRST_RGB)
                if not passed:
                    raise SystemExit(2)
        finally:
            preferences.chmod(0o755)
            shutil.rmtree(Path(runtime['XDG_RUNTIME_DIR']))

    for case in CASES if args.case == 'all' else (args.case,):
        with recorded_case(output, rows, case) as row:
            run_case(case, row)
    profile.verify()


if __name__ == '__main__':
    main()
