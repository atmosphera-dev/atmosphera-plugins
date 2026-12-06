#!/usr/bin/env python3
"""Conservative source inventory, not a JS resolver or an enforcement policy."""
import argparse
from collections import Counter
from pathlib import Path
import re


SERVICES = {'ToastService', 'TooltipService'}
SOURCE = {'.qml', '.js', '.mjs', '.c', '.cc', '.cpp', '.h', '.hpp', '.py', '.sh', '.ts', '.go', '.rs', '.lua'}
TOKEN = re.compile(r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`|[\w$]+|\?\.|=>|===|==|[^\s]|\n')
PYTHON_TOKEN = re.compile(r'''"""[\s\S]*?"""|\x27{3}[\s\S]*?\x27{3}|''' + TOKEN.pattern)
IDENT = re.compile(r'^[A-Za-z_$][\w$]*$')
OBSERVER = 'tests/qml-playground/probe.qml'
LEGACY_OBSERVER = 'qml-playground/tests/probe.qml'
PROBE_OBSERVER = 'tests/feedback-migration/CatalogFeedbackObserver.qml.in'
GUARDS = 'noctalia-vpn/Panel.qml'
ALIASED = {
    'network-manager-vpn/Main.qml': {93: 'actionPolicy.toast.showNotice', 98: 'actionPolicy.toast.showError',
                                    113: 'actionPolicy.toast.showNotice', 118: 'actionPolicy.toast.showError',
                                    153: 'actionPolicy.toast.showNotice', 157: 'actionPolicy.toast.showError'},
    'openvpn3/Main.qml': dict.fromkeys((321, 341, 353, 368, 381, 393), 'toast.showError'),
}
FALSE_CALLS = {
    ('network-manager-vpn/Main.qml', 15, 'context.current'): 'Revision predicate; alias taint escapes a containing binding.',
    ('network-manager-vpn/Main.qml', 168, 'pluginApi.tr'): 'Translation lookup; alias taint escapes a containing handler.',
}
ROUTES = {
    'arch-updater/Main.qml': ('M4/M4b', 'Query-owned notifier; item busy feedback and accepted update completion receipt or Main API.', r'admission\.notify\?\.\(', 2),
    'clipper/SelectionContextMenu.qml': ('M4b', 'Native toast anchored to anchorPoint, before close.', r'showToast\?\.\(anchorPoint,', 1),
    'launcher-pass/LauncherProvider.qml': ('M4b', 'Password/custom and OTP completions spend the invoking launcher receipt.', r'(?:root\.showCopied\(receipt\))', 2),
    'network-manager-vpn/Main.qml': ('M4', 'Revision-owned action policy retains optional mounted-item notifier and opt-out.', r'actionPolicy\?\.notify\?\.\(', 6),
    'openvpn3/Main.qml': ('M4', 'Each process keeps its accepted mounted-item notifier; reportError consumes it once.', r'root\.reportError\(', 6),
    'polkit-agent/PolkitWindow.qml': ('M4b', 'Native toast anchored to contentContainer.', r'showToast\?\.\(contentContainer,', 1),
    'screen-toolkit/Main.qml': ('M4', 'Revision-owned Main toast for nonvisual completion/IPC.', r'showToast\?\.\(\{', 10),
    'screen-toolkit/overlays/Annotate.qml': ('M4b', 'Original native item; session-owned completion uses Main only when the view is stale.', r'(?:Feedback\.showCompletion\(|showToast\?\.\(fullMask,)', 12),
    'screen-toolkit/overlays/Measure.qml': ('M4b', 'Original native item; delegate/policy-owned completion uses Main only when the view is stale.', r'(?:Feedback\.showCompletion\(|showToast\?\.\(overlayWin\.contentItem,)', 5),
    'screen-toolkit/overlays/Mirror.qml': ('M4b', 'Primary delegate/policy/generation-owned completion uses its native item or current Main.', r'\b_showCompletion\([^)]*, \{', 6),
    'screen-toolkit/overlays/Pin.qml': ('M4', 'Revision-owned Main toast for admission failure.', r'showToast\?\.\(\{', 1),
    'screen-toolkit/overlays/Record.qml': ('M4', 'Revision-owned Main toast after indicator hide.', r'showToast\?\.\(\{', 5),
    'screen-toolkit/tools/Lens.qml': ('M4', 'Revision-owned Main toast for nonvisual Lens work.', r'showToast\?\.\(\{', 1),
    'spotify-player/SpotifySettingsClient.qml': ('M4', 'Revision-owned background notifier before existing shuffle/close.', r'backgroundFeedback\?\.\(\{', 1),
}


def tokens(source, lexer=TOKEN):
    line = 1
    for m in lexer.finditer(source):
        text = m[0]
        if not text.startswith(('//', '/*')):
            yield text, line
        line += text.count('\n')


def name_at(code, i):
    s = code[i]
    # A string key is code for bracket/member or object-literal access, not a message.
    if s.startswith(('"', "'")):
        s = s[1:-1]
        if not ((i and code[i-1] == '[' and code[i+1:i+2] == [']']) or code[i+1:i+2] == [':']):
            return None
    return s if IDENT.fullmatch(s) else None


def member_at(code, i):
    parts = []
    while i >= 0 and (name := name_at(code, i)):
        parts.append(name)
        if i > 0 and code[i-1] == '[' and code[i+1:i+2] == [']']:
            i -= 2
            if i >= 0 and code[i] == '?.':
                i -= 1
        elif i >= 2 and code[i-1] in ('.', '?.'):
            i -= 2
        else:
            break
        if i >= 2 and code[i] == ']':
            i -= 1
    return tuple(reversed(parts))


def rhs_end(code, i):
    depth = 0
    for j in range(i, len(code)):
        s = code[j]
        if s in ('(', '[', '{'):
            depth += 1
        elif s in (')', ']', '}'):
            if not depth:
                return j
            depth -= 1
        elif depth == 0 and s in (';', ',', '\n'):
            before, after = code[j-1], code[j+1:j+2]
            if s == '\n' and (j == i or before in ('?', ':', '??', '=', '||', '&&', '.') or after in (['?'], [':'], ['.'], ['?.'])):
                continue
            return j
    return len(code)


def aliases(code, members, observations):
    assignments = []
    for i, token in enumerate(code[:-1]):
        if i not in observations and members[i] and token not in SERVICES and code[i+1] in ('=', ':'):
            assignments.append((i, i+2, rhs_end(code, i+2)))
    bound = set()

    def tainted(chain):
        return bool(set(chain) & SERVICES) or any(chain[j:k] in bound for j in range(len(chain)) for k in range(j+1, len(chain)+1))

    while True:
        new = set()
        for target, begin, end in assignments:
            if any(tainted(members[j]) for j in range(begin, end)):
                chain = members[target]
                # Track field names as well as paths: object literals, QML id lookups,
                # and copying a bag of methods do not have a single spelling.
                new.update((chain, chain[-1:]))
        if new <= bound:
            return bound, tainted
        bound.update(new)


def observer_bindings(path, code):
    observed = {OBSERVER: (('ToastService',), 'test-observer'),
                LEGACY_OBSERVER: (('ToastService',), 'test-observer'),
                PROBE_OBSERVER: (('ToastService', '.', 'host'), 'probe-observer')}.get(path)
    if not observed:
        return {}
    member, kind = observed
    binding = ['Connections', '{', '\n', 'target', ':', *member, '\n', 'function']
    return {i + 3: (i + 4 + len(member), kind) for i in range(len(code)) if code[i:i+len(binding)] == binding}


def scan(path, source):
    rows = list(tokens(source, PYTHON_TOKEN if path.endswith('.py') else TOKEN))
    code = [text for text, _ in rows]
    members = [member_at(code, i) for i in range(len(code))]
    # Most files cannot reach a singleton: only walk alias chains for seeded files.
    observations = observer_bindings(path, code)
    observation_members = dict(observations.values())
    _, tainted = aliases(code, members, observations) if any(set(c) & SERVICES for c in members) else (set(), lambda _: False)
    result = set()
    for i, (text, line) in enumerate(rows):
        if text == 'ToolTip' and (code[i+1:i+3] == ['.', 'visible'] or code[i+1:i+2] == ['{']):
            result.add((path, line, 'qt-primitive', 'ToolTip'))
        if text == 'Tooltip' and code[i+1:i+2] == ['{']:
            result.add((path, line, 'legacy-type', 'Tooltip'))
        if text == 'import' and code[i+1:i+6] == ['qs', '.', 'Modules', '.', 'Tooltip']:
            result.add((path, line, 'legacy-import', 'qs.Modules.Tooltip'))
        chain = members[i]
        if not chain or not tainted(chain):
            continue
        if code[i+1:i+2] in (['.'], ['?.'], ['[']) and code[i+2:i+3] != ['(']:
            continue  # report the longest member path
        if i in observation_members:
            kind = observation_members[i]
        elif code[i+1:i+3] in (['?.', '('], [']', '(']) or code[i+1:i+2] == ['(']:
            kind = 'call'
        elif set(chain) & SERVICES:
            kind = 'singleton-reference'
        else:
            kind = 'alias-reference'
        result.add((path, line, kind, '.'.join(chain)))
    return sorted(result)


def selftest():
    fixture = '''import qs.Services.UI as Shell
QtObject {
  id: root
  property var notifier:
    enabled ? Shell.ToastService : null
  property alias other: root.notifier
  // other.iWasOnlyAComment()
  function use() {
    const methods = ({ f: other.showNotice, t: Shell['TooltipService'].hide });
    const q = methods;
    const call = q.f;
    call?.("// ToastService.showError()");
    /* Shell.ToastService.whichWouldBeAFalsePositive() */ methods.t();
    sink(call);
  }
}'''
    rows = scan('synthetic.qml', fixture)
    assert {row[3] for row in rows if row[2] == 'call'} >= {'call', 'methods.t'}, rows
    assert {'Shell.ToastService', 'Shell.TooltipService', 'root.notifier', 'call'} <= {row[3] for row in rows}, rows
    assert not any('Comment' in row[3] or 'FalsePositive' in row[3] or 'showError' in row[3] for row in rows), rows
    assert ('synthetic.qml', 14, 'alias-reference', 'call') in rows, rows
    observer = 'Connections {\n  target: ToastService\n  function onNotify() { ToastService.showNotice("unexpected"); }\n}\n'
    assert scan(OBSERVER, observer) == [(OBSERVER, 2, 'test-observer', 'ToastService'),
                                        (OBSERVER, 3, 'call', 'ToastService.showNotice')]
    assert scan(LEGACY_OBSERVER, observer) == [(LEGACY_OBSERVER, 2, 'test-observer', 'ToastService'),
                                               (LEGACY_OBSERVER, 3, 'call', 'ToastService.showNotice')]
    observer = observer.replace('target: ToastService', 'target: ToastService.host')
    observer += 'IpcHandler { target: "unrelated" }\n'
    assert scan(PROBE_OBSERVER, observer) == [(PROBE_OBSERVER, 2, 'probe-observer', 'ToastService.host'),
                                             (PROBE_OBSERVER, 3, 'call', 'ToastService.showNotice')]
    assert not scan('synthetic.py', 'fixture = """\n' + observer + '"""')
    entry = 'Measure.qml:317: onEntered: TooltipService.show(anchor, text); onExited: TooltipService.hide()\twaiting'
    assert set(m4_line_calls(entry)) == {('Measure.qml', 317, 'TooltipService.show'), ('Measure.qml', 317, 'TooltipService.hide')}
    expected_false = (('network-manager-vpn/Main.qml', 15, 'call', 'context.current'))
    assert false_reason(expected_false, 'if (!context?.current())')
    assert not false_reason(expected_false, 'context.current(ToastService.showError("real"))')
    return rows


def tree(root, paths):
    for path in paths:
        p = root / path
        if p.is_file() and not p.is_symlink():
            with p.open('rb') as stream:
                if p.suffix in SOURCE or path.endswith('.qml.in') or stream.read(2) == b'#!':
                    stream.seek(0)
                    yield from scan(path, stream.read().decode('utf-8'))


def false_reason(row, line):
    path, number, _, call = row
    reason = FALSE_CALLS.get((path, number, call))
    expression = r'(?:\.|\?\.)'.join(map(re.escape, call.split('.')))
    return reason if reason and re.search(expression + r'\(', line) and not re.search(r'(?:ToastService|TooltipService)\s*\.\s*(?:show\w*|hide)\s*\(', line) else None


def m4_line_calls(line):
    file, number, code = line.split('\t', 1)[0].split(':', 2)
    for call in re.findall(r'\b((?:ToastService|TooltipService)\.(?:showNotice|showError|show|hide))\(', code):
        yield file, int(number), call


def m4_calls(path):
    return {call for line in path.read_text().splitlines()[1:] for call in m4_line_calls(line)}


def reconcile(args, base, candidate):
    legacy = m4_calls(args.m4_inventory)
    assert len(legacy) == 104, ('M4 direct inventory', len(legacy))
    legacy |= {(file, line, call) for file, lines in ALIASED.items() for line, call in lines.items()}
    sources = {side: {} for side in ('base', 'candidate')}

    def source(side, file):
        if file not in sources[side]:
            sources[side][file] = (getattr(args, side) / file).read_text()
        return sources[side][file]

    def line(side, file, number):
        return source(side, file).splitlines()[number - 1].strip()

    expected = {('base', 'migrated'): 116, ('base', 'Qt-local'): 10, ('candidate', 'Qt-local'): 10,
                ('base', 'scanner-false-positive'): 2, ('base', 'presence-guard'): 4,
                 ('base', 'test-observer'): 1, ('candidate', 'test-observer'): 1, ('candidate', 'probe-observer'): 1}
    counts, routed = Counter(), Counter()
    unknown, output = [], []
    for side, rows in [('base', base), ('candidate', candidate)]:
        for row in rows:
            file, number, kind, call = row
            original = line(side, file, number)
            key = file, number, call
            category = route = reason = ''
            if kind == 'call':
                if side == 'base' and key in legacy and file in ROUTES:
                    legacy.remove(key)
                    category = 'migrated'
                    if call.startswith('TooltipService.'):
                        route = 'M4b'
                        method = 'showTooltip' if call.endswith('.show') else 'hideTooltip'
                        reason = f'{method} through the original native hover item; no singleton.'
                        routed[file, method] += 1
                    else:
                        route, reason, _, _ = ROUTES[file]
                elif side == 'base' and (explanation := false_reason(row, original)):
                    category, reason = 'scanner-false-positive', explanation
            elif kind == 'qt-primitive':
                category, reason = 'Qt-local', 'Plugin-local Qt Controls primitive; no shell route.'
            elif kind == 'test-observer':
                category, reason = 'test-observer', 'Connections observes onNotify in the playground test; it never calls the service.'
            elif kind == 'probe-observer':
                category, reason = 'probe-observer', 'Guest-only shell instrumentation observes toast host admission.'
            elif side == 'base' and file == GUARDS and call == 'ToastService' and re.search(r'typeof\s+ToastService\b', original):
                category, reason = 'presence-guard', 'Obsolete singleton presence check; the branch already called the optional item API.'
            elif side == 'base' and kind in ('alias-reference', 'singleton-reference'):
                category, reason = 'non-call', 'Legacy reference or alias propagation, not an invocation.'
            if not category:
                category = 'UNCLASSIFIED'
                unknown.append((side, *row))
            counts[side, category] += 1
            output.append((side, *row, category, route, reason, original))
    with (args.output / 'audit-reconciled.tsv').open('w') as report:
        report.write('side\tfile\tline\tkind\texpression\tclassification\troute\treason\tsource\n')
        for row in output:
            report.write('\t'.join(str(field).replace('\t', ' ') for field in row) + '\n')
    assert not unknown and not legacy, ('unclassified', unknown, 'missing baseline', sorted(legacy))
    assert {k: v for k, v in counts.items() if k[1] != 'non-call'} == expected, counts
    keep = lambda rows: [(file, n, kind, call) for file, n, kind, call in rows if kind in ('qt-primitive', 'test-observer')]
    baseline = keep(base)
    updated = keep(candidate)
    paths = {file for file, _, _, _ in updated}
    moved = {LEGACY_OBSERVER: OBSERVER} if OBSERVER in paths else {}
    assert sorted((moved.get(file, file), n, kind, call) for file, n, kind, call in baseline) == sorted(updated), \
        'Qt primitives or test observer changed'
    for file, n, _, _ in baseline:
        assert line('base', file, n) == line('candidate', moved.get(file, file), n), (file, n)
    for file, (_, _, pattern, count) in ROUTES.items():
        assert len(re.findall(pattern, source('candidate', file))) == count, ('candidate toast route drift', file, pattern, count)
    for (file, method), count in routed.items():
        assert len(re.findall(rf'\b{method}\?\.\(', source('candidate', file))) == count, (file, method, count)
    print('Reconciled:', dict(counts))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('base', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('paths', type=Path, help='NUL-separated tracked source paths from both trees')
    parser.add_argument('output', type=Path)
    parser.add_argument('m4_inventory', type=Path)
    args = parser.parse_args()
    paths = sorted(set(filter(None, args.paths.read_text().split('\0'))))
    tables = {'synthetic': selftest(), 'base': list(tree(args.base, paths)), 'candidate': list(tree(args.candidate, paths))}
    for side, rows in tables.items():
        (args.output / f'audit-{side}.tsv').write_text('file\tline\tkind\texpression\n' + ''.join('\t'.join(map(str, r)) + '\n' for r in rows))
        print(side, dict(Counter(row[2] for row in rows)))
    reconcile(args, tables['base'], tables['candidate'])


if __name__ == '__main__':
    main()
