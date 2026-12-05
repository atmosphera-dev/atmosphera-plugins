#!/usr/bin/env python3
"""Static compatibility check for trusted Playground plugins, not a sandbox."""

from dataclasses import dataclass
import json
from pathlib import Path
import re
import sys


QUICK = frozenset("""
    Item QtObject Component Connections Binding Timer State StateGroup PropertyChanges
    AnchorChanges ParentChange Transition Behavior NumberAnimation ColorAnimation
    PropertyAnimation SequentialAnimation ParallelAnimation PauseAnimation ScriptAction
    SmoothedAnimation SpringAnimation RotationAnimation Rectangle Text TextEdit TextInput
    Image AnimatedImage BorderImage Canvas Flickable Grid Row Column Flow Repeater
    ListView GridView PathView Path PathLine PathQuad PathCubic PathArc PathPercent
    ListModel ListElement DelegateModel ObjectModel DelegateChooser DelegateChoice
    Instantiator Loader MouseArea FocusScope TapHandler HoverHandler DragHandler
    WheelHandler PointHandler PinchHandler MultiPointTouchArea TouchPoint Shortcut
    Gradient GradientStop Transform Rotation Scale Translate FontLoader ShaderEffect
    ShaderEffectSource Accessible Keys KeyNavigation Screen Qt Easing Font TextMetrics
    FontMetrics SystemPalette RegularExpressionValidator IntValidator DoubleValidator
""".split())
MODULES = {
    "QtQml": QUICK,
    "QtQml.Models": QUICK,
    "QtQuick": QUICK,
    "QtQuick.Window": frozenset({"Screen"}),
    "QtQuick.Layouts": frozenset({"Layout", "RowLayout", "ColumnLayout", "GridLayout", "StackLayout"}),
    "QtQuick.Shapes": frozenset({"Shape", "ShapePath", "PathLine", "PathQuad", "PathCubic", "PathArc"}),
    "QtQuick.Effects": frozenset({"MultiEffect", "RectangularShadow"}),
    "Quickshell": frozenset({"Quickshell", "SystemClock", "Scope", "Variants", "LazyLoader", "BoundComponent"}),
    "Quickshell.Io": frozenset({"FileView"}),
}
CORE = frozenset("Settings Service Registry PluginService PluginRegistry ShellState PanelService BarService".split())
WINDOWS = frozenset("""
    Window ApplicationWindow FloatingWindow PanelWindow ShellWindow ProxyWindow
    PopupWindow WlrLayershell WlSessionLock WlSessionLockSurface Menu Popup Dialog
""".split())
DYNAMIC = frozenset("""
    createComponent createQmlObject createObject incubateObject setSource globalThis
    eval Function include openUrlExternally setText setData XMLHttpRequest
""".split())
TOKEN = re.compile(
    r"(?P<comment>//[^\n]*|/\*[\s\S]*?\*/)"
    r"|(?P<string>\"(?:\\[\s\S]|[^\"\\\n])*\"|'(?:\\[\s\S]|[^'\\\n])*'|`(?:\\[\s\S]|[^`\\])*`)"
    r"|(?P<word>[^\W\d]\w*|[$]\w*)|(?P<number>\d+(?:\.\d+)?)|(?P<space>\s+)|(?P<symbol>.)"
)
TYPE = re.compile(r"[A-Z]\w*\Z")
IMPORT = re.compile(
    r"(?P<target>\"[^\"\\]+\"|'[^'\\]+'|[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)"
    r"(?: (?P<version>\d+(?:\.\d+)?))?(?: as (?P<alias>[A-Z]\w*))?\Z"
)


class Refused(Exception):
    def __init__(self, reason, file):
        self.reason = reason
        self.file = file


def source_tokens(text, file):
    """Keep token positions by line; comments and string contents are not code."""
    tokens = []
    line = 0
    for match in TOKEN.finditer(text):
        kind, value = match.lastgroup, match.group()
        if kind not in {"comment", "space"}:
            if (kind == "symbol" and value in {'"', "'", '`', '\\'}) or (
                kind == "string" and value.startswith("`") and "${" in value
            ):
                raise Refused("unknown", file)
            tokens.append((line, value))
        line += value.count("\n")
    return tokens


def split_imports(tokens, file):
    """Pull QML imports and QML JavaScript .imports out of the code stream."""
    imports, code = [], []
    i = 0
    while i < len(tokens):
        line, value = tokens[i]
        if value == "import" and (not i or tokens[i - 1][0] != line or (
            file.endswith(".js") and tokens[i - 1] == (line, ".")
            and (i == 1 or tokens[i - 2][0] != line)
        )):
            if code and code[-1] == "." and tokens[i - 1][0] == line:
                code.pop()
            end = i + 1
            while end < len(tokens) and tokens[end][0] == line and tokens[end][1] != ";":
                end += 1
            words = [token for _, token in tokens[i + 1:end]]
            declaration = " ".join(words)
            if words and not words[0].startswith(('"', "'")):
                declaration = declaration.replace(" . ", ".")
            match = IMPORT.fullmatch(declaration)
            if not match:
                raise Refused("unknown", file)
            imports.append((match["target"], match["alias"]))
            i = end + (end < len(tokens) and tokens[end][1] == ";")
        else:
            code.append(value)
            i += 1
    return imports, code


@dataclass(frozen=True)
class Scope:
    types: frozenset = frozenset()
    directory: Path | None = None
    exports: dict | None = None


class Inspector:
    def __init__(self, root, excluded):
        self.root = root.resolve(strict=True)
        self.excluded = {self.path(self.root, name, name) for name in excluded}
        self.seen = set()

    def path(self, parent, name, file):
        relative = Path(name)
        if relative.is_absolute() or ":" in name or "\\" in name:
            raise Refused("unknown", file)
        path = parent / relative
        resolved = path.resolve()
        # Internal ../ imports are fine; refused code may not resolve through
        # a symlink, outside the frozen root, or through URL decoding.
        if not resolved.is_relative_to(self.root) or "%" in name or "#" in name or "?" in name:
            raise Refused("unknown", file)
        current = path
        while current != self.root and current.is_relative_to(self.root):
            if current.is_symlink():
                raise Refused("unknown", file)
            current = current.parent
        return resolved

    def directory_scope(self, directory, source):
        qmldir = self.path(directory, "qmldir", source)
        exports = {}
        if qmldir.exists():
            file = qmldir.relative_to(self.root).as_posix()
            for row in qmldir.read_text(encoding="utf-8-sig").splitlines():
                fields = row.split("#", 1)[0].split()
                if not fields or re.fullmatch(r"module [\w.]+", " ".join(fields)):
                    continue
                if fields[0] in {"singleton", "internal"}:
                    fields.pop(0)
                if len(fields) == 3 and re.fullmatch(r"\d+\.\d+", fields[1]):
                    fields.pop(1)
                if len(fields) != 2 or not TYPE.fullmatch(fields[0]) or not fields[1].endswith((".qml", ".js")):
                    raise Refused("unknown", file)
                # Inspect all possible version mappings, not just the first.
                exports.setdefault(fields[0], []).append(self.path(directory, fields[1], file))
        return Scope(directory=directory, exports=exports)

    def import_scope(self, parent, target, file):
        if not target.startswith(('"', "'")):
            if target not in MODULES:
                raise Refused("shell-write" if target == "qs.Services" or target.startswith("qs.Services.") else "unknown", file)
            return Scope(types=MODULES[target])
        path = self.path(parent, target[1:-1], file)
        if path.is_dir():
            return self.directory_scope(path, file)
        if path.suffix == ".js":
            self.inspect_file(path)
            return Scope()
        raise Refused("unknown", file)

    def inspect_symbol(self, scopes, name, required, file):
        known = False
        for scope in scopes:
            known |= name in scope.types
            if scope.directory is None:
                continue
            paths = scope.exports.get(name, [])
            conventional = self.path(scope.directory, name + ".qml", file)
            if conventional.exists():
                paths = paths + [conventional]
            known |= bool(paths)
            for path in paths:
                self.inspect_file(path)
        if required and not known:
            raise Refused("unknown", file)

    def inspect_code(self, code, scopes, aliases, file):
        inline = {code[i + 1] for i, value in enumerate(code[:-2])
                  if value == "component" and code[i + 2] == ":"}
        for i, value in enumerate(code):
            before = code[i - 1] if i else ""
            after = code[i + 1] if i + 1 < len(code) else ""
            if value in {"Process", "execDetached"}:
                raise Refused("process", file)
            if value in WINDOWS and (before == "." or after in {"{", "."}):
                raise Refused("window", file)
            # Access to shell state (including reading a mutable handle) is
            # unclassifiable here. Preview data must come through the facade.
            if value in CORE:
                raise Refused("shell-write", file)
            if value in DYNAMIC or value == "import":
                raise Refused("unknown", file)
            if value in {"Loader", "LazyLoader", "BoundComponent"} and "source" in code:
                raise Refused("unknown", file)
            if value.startswith(('"', "'")) and before == "[" and after == "]":
                member = value[1:-1]
                if member in {"Process", "execDetached"}:
                    raise Refused("process", file)
                if "\\" in member or member in CORE | WINDOWS | DYNAMIC:
                    raise Refused("unknown", file)
            if not TYPE.fullmatch(value) or value in aliases or value in inline:
                continue
            # An object/base type must be known; also follow singleton and
            # attached-type references, which can evaluate QML without {}.
            required = after == "{" and file.endswith(".qml")
            if before == ".":
                scope = aliases.get(code[i - 2]) if i >= 2 else None
                if scope is not None:
                    self.inspect_symbol([scope], value, required, file)
                elif required:
                    raise Refused("unknown", file)
            elif required or after == ".":
                self.inspect_symbol(scopes, value, required, file)

    def inspect_file(self, path):
        file = path.relative_to(self.root).as_posix()
        if path in self.excluded:
            raise Refused("entry-role", file)
        if path in self.seen:
            return
        self.seen.add(path)
        scopes, aliases = [], {}
        try:
            text = path.read_text(encoding="utf-8-sig")
            imports, code = split_imports(source_tokens(text, file), file)
            if path.suffix == ".qml":
                scopes.append(self.directory_scope(path.parent, file))
            for target, alias in imports:
                scope = self.import_scope(path.parent, target, file)
                if alias in aliases:
                    raise Refused("unknown", file)
                if alias:
                    aliases[alias] = scope
                else:
                    scopes.append(scope)
            self.inspect_code(code, scopes, aliases, file)
        except (OSError, UnicodeError):
            raise Refused("unknown", file) from None


def inspect_preview_tree(root, entry, excluded, generation):
    """Classify one entry in the given generation; do not construct or cache it."""
    result = dict(generation=generation, admitted=False, reason="", file="")
    try:
        if not entry.endswith(".qml"):
            raise Refused("entry-role", entry)
        inspector = Inspector(root, excluded)
        inspector.inspect_file(inspector.path(inspector.root, entry, entry))
    except Refused as refusal:
        result.update(reason=refusal.reason, file=refusal.file)
    except (OSError, ValueError, RuntimeError):
        result.update(reason="unknown", file=entry)
    else:
        result["admitted"] = True
    return result


def main(root):
    request = json.load(sys.stdin)
    print(json.dumps(inspect_preview_tree(Path(root), request["entry"], request["excluded"], request["generation"])))


if __name__ == "__main__":
    main(sys.argv[1])
