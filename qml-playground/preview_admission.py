#!/usr/bin/env python3
"""Static compatibility check for trusted Playground plugins, not a sandbox."""

from collections import ChainMap, defaultdict, deque
from dataclasses import dataclass, field
from functools import cache
import json
from pathlib import Path
import posixpath
import re
import sys


WINDOW_TYPES = {
    "QtQuick": "Window",
    "QtQuick.Window": "Window",
    "QtQuick.Controls": "ApplicationWindow",
    "QtQuick.Dialogs": "ColorDialog FileDialog FolderDialog FontDialog MessageDialog",
    "Qt.labs.platform": "ColorDialog FileDialog FolderDialog FontDialog MessageDialog",
    "Quickshell": "FloatingWindow PanelWindow ShellWindow ProxyWindow PopupWindow",
    "Quickshell.Wayland": "WlSessionLock WlSessionLockSurface",
    "qs.Widgets": "NPanelWindow",
}
POPUP_TYPES = frozenset("Popup Dialog Menu Drawer ToolTip".split())
LOADERS = {"QtQuick": "Loader", "Quickshell": "LazyLoader BoundComponent"}
WRITE_HOSTS = {"QtQuick": "Binding PropertyChanges", "QtQml": "Binding"}
# Do not infer input from a signal's name alone. In particular, Connections,
# property changes and arbitrary plugin-defined signals can run at startup.
QT_BUTTONS = (
    "AbstractButton Button CheckBox CheckDelegate DelayButton ItemDelegate "
    "RadioButton RadioDelegate RoundButton Switch SwitchDelegate ToolButton"
)
INPUT_SIGNALS = {
    "QtQuick": {
        "MouseArea": "clicked doubleClicked pressAndHold pressed released wheel",
        "TapHandler": "tapped singleTapped doubleTapped longPressed",
        "WheelHandler": "wheel",
        "TextInput TextEdit": "accepted textEdited",
    },
    "QtQuick.Controls": {
        QT_BUTTONS: "clicked doubleClicked pressAndHold pressed released toggled",
        "Action MenuItem": "triggered clicked",
        "TextField TextArea": "accepted textEdited",
        "Slider RangeSlider Dial": "moved",
        "SpinBox": "valueModified",
        "ComboBox": "activated textActivated accepted",
    },
    "qs.Widgets": {
        "AtmoIconButton AtmoIconButtonHot AtmoButton": "clicked rightClicked middleClicked",
        "AtmoSlider": "moved",
    },
    "qs.Modules.Bar.Extras": {
        "BarPill": "clicked rightClicked middleClicked wheel",
    },
}
# QQuickAbstractButton simulates press and release, including check-state
# changes; QQuickMenuItem also forwards its clicked signal to triggered.
INPUT_TRIGGERS = {
    "QtQuick.Controls": {
        QT_BUTTONS: {"click animateClick": "clicked pressed released toggled"},
        "MenuItem": {"click animateClick": "clicked triggered", "clicked": "triggered"},
        "Action": {"trigger": "triggered"},
    },
}
ASSIGNMENTS = frozenset("= += -= *= /= %= **= &= |= ^= <<= >>= >>>= &&= ||= ??= ++ --".split())
PROCESS_METHODS = frozenset({"exec", "startDetached"})
PROCESS_MEMBERS = PROCESS_METHODS | {"start", "running"}
REFLECTIVE_MUTATORS = frozenset("assign defineProperty defineProperties deleteProperty set setPrototypeOf freeze seal preventExtensions".split())
COLLECTION_WRITES = frozenset("""
    push pop shift unshift splice sort reverse fill copyWithin append remove move clear set setProperty
    delete add
""".split())
# Native operations whose writes aren't visible in source. The service
# generator uses the same inventory for the existing admission graph.
NATIVE_EFFECTS = {
    "Quickshell.Quickshell": {"execDetached", "reload"},
    "Quickshell.Io.Process": {"startDetached"},
    "Quickshell.Io.Socket": {"write", "flush"},
    "Quickshell.Io.FileView": {"setText", "setData"},
    "QtQuick.Timer": {"start", "stop", "restart"},
    "QtQml.Timer": {"start", "stop", "restart"},
    "DBus.DBus": {"call"},  # The remote method body is opaque.
    "Niri.NiriActions": {"sendAction"},
    "Quickshell.Hyprland.Hyprland": {"dispatch"},
    "ConfigQml.ConfigStore": {"saveSelected", "save", "editRecordList"},
}
METHOD_NATIVE_WRITES = {
    **NATIVE_EFFECTS,
    "QtQuick.Item": {"dumpItemTree", "ensurePolished", "forceActiveFocus", "grabToImage"},
}
# Retain the baseline call denials, including opaque boundaries.
MUTATING_API = re.compile(
    r"(?:add|apply|assign|clear|close|destroy|disable|dismiss|edit|enable|ensure|hide|install|"
    r"invoke|load|migrate|open|publish|record|refresh|register|reload|remove|request|reset|"
    r"rollback|save|select|set|show|start|stop|toggle|uninstall|unload|unregister|update|write)"
    r"(?:[A-Z]\w*)?\Z"
)
MUTATING_EXCEPTIONS = {
    "CompositorService": "hibernate lock lockAndSuspend logout reboot shutdown spawn suspend",
    "WallpaperService": "changeWallpaper init wallpaperProcessingComplete",
    "PanelService": "admitPanelOpen", "BarService": "peek",
}
TOKEN = re.compile(
    r"(?P<comment>//[^\n]*|/\*[\s\S]*?\*/)"
    r"|(?P<string>\"(?:\\[\s\S]|[^\"\\])*\"|'(?:\\[\s\S]|[^'\\])*')"
    r"|(?P<operator>===|!==|==|!=|=>|>>>?=|<<=|\*\*=|&&=|\|\|=|\?\?=|[+*/%&|^\-]=|\+\+|--|\?\.|\?\?|&&|\|\|)"
    r"|(?P<word>[^\W\d]\w*|[$]\w*)|(?P<number>\d+(?:\.\d+)?)|(?P<space>\s+)|(?P<symbol>.)"
)
REGEXP = re.compile(r"/(?:\\[^\n]|\[(?:\\[^\n]|[^\]\\\n])*\]|[^/\[\\\n])+/[A-Za-z]*")
WORD = re.compile(r"(?:[^\W\d]|\$)\w*\Z")
TYPE = re.compile(r"[A-Z]\w*\Z")
IMPORT = re.compile(
    r"(?P<target>\"[^\"\\]+\"|'[^'\\]+'|[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)"
    r"(?: (?P<version>\d+(?:\.\d+)?))?(?: as (?P<alias>[A-Z]\w*))?\Z"
)
STRING_ESCAPE = re.compile(r"\\(?:u\{([0-9a-fA-F]+)\}|u([0-9a-fA-F]{4})|x([0-9a-fA-F]{2})|(\r?\n|[\s\S]))")
OPEN = {"(": ")", "[": "]", "{": "}"}
CALL_RESULT = object()
UNKNOWN_RECEIVER = object()
INVALIDATED_RECEIVER = object()


class Refused(Exception):
    def __init__(self, reason, file, root=None):
        self.reason = reason
        self.file = file
        self.root = root


class SourceToken(tuple):
    """A (line, spelling) token with a UTF-16 column for editor identities."""

    def __new__(cls, line, spelling, column):
        token = super().__new__(cls, (line, spelling))
        token.column = column
        return token


def source_tokens(text, file):
    """Skip text, but retain the code in template interpolations."""
    tokens = []
    line = pos = 0
    column = 1

    def emit(value):
        tokens.append(SourceToken(line, value, column))

    def advance(end):
        nonlocal pos, line, column
        line += text.count("\n", pos, end)
        last_break = text.rfind("\n", pos, end)
        if last_break != -1:
            column = 1
        column += len(text[max(pos, last_break + 1):end].encode("utf-16-le")) // 2
        pos = end

    def template():
        start = pos
        interpolated = False
        advance(pos + 1)
        while pos < len(text):
            if text[pos] == "\\":
                advance(pos + 2)
            elif text.startswith("${", pos):
                if not interpolated:
                    emit("<template>")
                    emit("(")
                else:
                    emit(",")  # Adjacent synthetic groups are not a JavaScript call.
                interpolated = True
                emit("(")
                advance(pos + 2)
                scan(interpolation=True)
                emit(")")
            elif text[pos] == "`":
                if interpolated:
                    emit(")")
                else:
                    emit(text[start:pos + 1])
                advance(pos + 1)
                return
            else:
                advance(pos + 1)
        raise Refused("unknown", file)

    def scan(interpolation=False):
        depth = 0
        while pos < len(text):
            match = TOKEN.match(text, pos)
            kind, value = match.lastgroup, match.group()
            if value == "`":
                template()
                continue
            if kind not in {"comment", "space"}:
                if kind == "symbol" and value in {'"', "'", "\\"}:
                    raise Refused("unknown", file)
                if value == "/" and (not tokens or tokens[-1][1] in {
                    "(", "[", "{", "=", ":", ",", "return", "?", "=>", "!", ";", "&&", "||",
                }):
                    regexp = REGEXP.match(text, pos)
                    if regexp:
                        emit("<regexp>")
                        advance(regexp.end())
                        continue
                if interpolation and value == "}" and depth == 0:
                    advance(match.end())
                    return
                depth += (value == "{") - (value == "}")
                emit(value)
            advance(match.end())
        if interpolation:
            raise Refused("unknown", file)

    scan()
    return tokens


def split_imports(tokens, file):
    """Pull QML imports and QML JavaScript .imports out of the code stream."""
    imports, code = [], []
    i = 0
    while i < len(tokens):
        line, value = tokens[i]
        if value == "import" and tokens[i + 1:i + 2] != [(line, "(")] and (not i or tokens[i - 1][0] != line or (
            file.endswith(".js") and tokens[i - 1] == (line, ".")
            and (i == 1 or tokens[i - 2][0] != line)
        )):
            if code and code[-1][1] == "." and tokens[i - 1][0] == line:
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
            code.append(tokens[i])
            i += 1
    return imports, code


@dataclass(frozen=True)
class Scope:
    module: str = ""
    directory: Path | None = None
    exports: dict | None = None


def string_literal(token):
    if not token or token[0] not in "\"'`":
        return None

    def unescape(match):
        codepoint = next((part for part in match.groups()[:3] if part), None)
        if codepoint:
            return chr(int(codepoint, 16))
        escape = match[4]
        return {"r": "\r", "n": "\n", "t": "\t", "\n": "", "\r\n": ""}.get(escape, escape)

    return STRING_ESCAPE.sub(unescape, token[1:-1])


def declaration_key(file, line, column):
    """Cross-language receipt key: SourceMarkers.declarationKey."""
    return f"{file}:{line}:{column}"


def reflection_hazards(tokens):
    """Recognize constructs whose values cannot be reflected without JS hooks."""
    spellings = [token for _, token in tokens]
    hooks = {"Proxy", "defineProperty", "defineProperties", "__defineGetter__", "__defineSetter__",
             "toStringTag", "setPrototypeOf", "__proto__"}
    # Track all groups to distinguish an accessor's computed name and the
    # argument separator of a call to Object.create from nested commas.
    groups = []
    ends = {}
    for i, token in enumerate(spellings):
        if token in hooks:
            return True
        if token.startswith(("\"", "'", "`")):
            try:
                if string_literal(token) in hooks:
                    return True
            except ValueError:
                return True  # Cannot prove the spelling is unrelated to a hook.
        if token in OPEN:
            groups.append(i)
        elif groups and token == OPEN[spellings[groups[-1]]]:
            ends[groups.pop()] = i

    for i, token in enumerate(spellings):
        if token in {"get", "set"} and spellings[i - 1:i] not in (["."], ["?."]):
            name = spellings[i + 1:i + 2]
            end = ends.get(i + 1, i + 1) + 1
            if name and (name == ["["] or WORD.fullmatch(name[0]) or name[0].startswith(("'", '"'))) and spellings[end:end + 1] == ["("]:
                return True
        if spellings[i:i + 4] == ["Object", ".", "create", "("]:
            arg = i + 4
            while arg < ends.get(i + 3, arg):
                if spellings[arg] == "," and arg + 1 < ends[i + 3]:
                    return True
                arg = ends.get(arg, arg) + 1
    return False


class Code:
    """Token structure used by the classifiers, without executing any QML."""

    def __init__(self, tokens, file, binding_on=False):
        self.tokens = tokens
        self.file = file
        self.binding_on = binding_on
        self.object_starts = {}
        self.ends = {}
        stack = []
        for i, (_, token) in enumerate(tokens):
            if token in OPEN:
                stack.append(i)
            elif token in OPEN.values():
                if not stack or OPEN[self[stack[-1]]] != token:
                    raise Refused("unknown", file)
                self.ends[stack.pop()] = i
        if stack:
            raise Refused("unknown", file)
        self.starts = {end: start for start, end in self.ends.items()}

    def __getitem__(self, index):
        return self.tokens[index][1] if 0 <= index < len(self.tokens) else ""

    def level(self, start, end):
        """Walk just the requested syntactic level, skipping complete groups."""
        while start < end:
            yield start
            start = self.ends.get(start, start) + 1

    def expression_end(self, start, limit, qml=False):
        conditional = 0
        for i in self.level(start, limit):
            if self[i] in {";", ",", "}", ")", "]", "property", "readonly", "function"} or (
                    qml and self[i] in {"signal", "component"}):
                return i
            if i > start and not conditional and WORD.fullmatch(self[i]) and self[i - 1] not in {".", "?."}:
                if self[i + 1] == ":" or qml and (self.member_end(i) is not None or self.object_type(i)[0]):
                    return i
            if self[i] == "?":
                conditional += 1
            elif self[i] == ":" and conditional:
                conditional -= 1
            if i > start and self.tokens[i][0] != self.tokens[i - 1][0]:
                if self[i - 1] not in {"=", ":", "?", "??", "||", "&&", "+", "-", "return"} and (
                    WORD.fullmatch(self[i]) and self[i] not in {"in", "instanceof"}
                ):
                    return i
        return limit

    def bindings(self, body):
        """Find the direct name: value bindings of a QML object body."""
        for i in self.level(body + 1, self.ends[body]):
            if WORD.fullmatch(self[i]) and self[i + 1] == ":":
                yield self[i], i + 2, self.expression_end(i + 2, self.ends[body])

    def member_bindings(self, body):
        """Include qualified QML bindings such as Binding { worker.running: true }."""
        for i in self.level(body + 1, self.ends[body]):
            colon = self.member_end(i)
            if colon is not None:
                path = tuple(self[j] for j in range(i, colon, 2))
                yield path, colon + 1, self.expression_end(colon + 1, self.ends[body], qml=True)

    def literal_false(self, start, end):
        while self[start] == "(" and self.ends[start] == end - 1:
            start, end = start + 1, end - 1
        return self[start] == "false" and end == start + 1

    def initial_writes(self, start, end):
        """Non-stop properties in a simple initializer, or an unknown property."""
        while self[start] == "(" and self.ends[start] == end - 1:
            start, end = start + 1, end - 1
        if self[start] != "{" or self.ends[start] != end - 1:
            yield (None,)
            return
        first = start + 1
        for i in self.level(first, end):
            if self[i] not in {",", "}"} or i == first:
                continue
            key = string_literal(self[first])
            if key is None and WORD.fullmatch(self[first]):
                key = self[first]
            if key is None or self[first + 1] != ":":
                yield (None,)
            elif not self.literal_false(first + 2, i):
                yield tuple(key.split("."))
            first = i + 1

    def member_end(self, start):
        """Locate the colon of a direct (possibly attached) QML binding."""
        if not WORD.fullmatch(self[start]) or self[start - 1] == ".":
            return None
        end = start + 1
        while self[end] == "." and WORD.fullmatch(self[end + 1]):
            end += 2
        return end if self[end] == ":" else None

    def named_function(self, start):
        if not (self[start] == "function" and WORD.fullmatch(self[start + 1]) and self[start + 2] == "("):
            return None
        body = self.ends[start + 2] + 1
        if self[body] == ":":  # QML return type annotation
            body += 2
            while self[body] == "." and WORD.fullmatch(self[body + 1]):
                body += 2
        return (self[start + 1], self.ends[body] + 1) if self[body] == "{" else None

    def execution_units(self, objects, resolve, qml):
        """Identify QML binding/handler expressions and callable declarations."""
        def scan(start, stop, source):
            i = start
            while i < stop:
                named = self.named_function(i)
                if named:
                    name, end = named
                    connection = source and source.origin[1] == "Connections" and is_handler(name)
                    yield i, end, name, "automatic" if connection else "function", ()
                    i = end
                    continue
                colon = self.member_end(i) if source else None
                if colon is not None:
                    path = tuple(self[j] for j in range(i, colon, 2))
                    if colon + 1 < stop and self.object_type(colon + 1)[0]:
                        # The nested object owns its bindings, not this property.
                        i = self.ends[self.object_type(colon + 1)[1]] + 1
                        continue
                    end = self.expression_end(colon + 1, stop, qml=True)
                    # A scripted binding can be an inline function or arrow.
                    if self[colon + 1] == "function":
                        param = colon + 1
                        while param < stop and self[param] not in {"(", ";", "{"}:
                            param += 1
                        if self[param] == "(" and self[self.ends[param] + 1] == "{":
                            end = self.ends[self.ends[param] + 1] + 1
                    kind, triggers = handler_source(path, source, resolve)
                    yield colon + 1, end, ".".join(path), kind, triggers
                    i = end
                    continue
                i = self.ends.get(i, i) + 1

        if qml:
            for body, (source, _) in objects.items():
                yield from scan(body + 1, self.ends[body], source)
        else:
            yield from scan(0, len(self.tokens), None)

    def alternatives(self, start, values, calls=False, terminal=False, on_call=None):
        """Simple values and symbolic member paths, including grouped receivers."""
        literal = string_literal(self[start])
        if literal is not None:
            options, i = {literal}, start + 1
        elif self[start] == "(":
            i = self.ends[start] + 1
            options = self.value(start + 1, i - 1, values, calls=calls)
        elif WORD.fullmatch(self[start]):
            options, i = values.get(self[start], {(self[start],)}), start + 1
        else:
            return {()}, start
        while True:
            if self[i] == "?." and self[i + 1] == "[":
                i += 1
            if self[i] in {".", "?."} and WORD.fullmatch(self[i + 1]):
                names = {self[i + 1]}
                i += 2
            elif self[i] == "[":
                close = self.ends[i]
                names = {value if isinstance(value, str) else None
                         for value in self.value(i + 1, close, values)}
                i = close + 1
            elif calls and self[i + (self[i] == "?.")] == "(":
                close = self.ends[i + (self[i] == "?.")]
                if on_call is not None:
                    on_call(options)
                if not terminal and self[close + 1] not in {".", "?.", "["}:
                    return options, i
                names, i = {CALL_RESULT}, close + 1
            else:
                return options, i
            options = {ref + (name,) if isinstance(ref, tuple) and ref else ()
                       for ref in options for name in names}

    def references(self, start, values, calls=False):
        options, end = self.alternatives(start, values, calls=calls)
        return (ref for ref in options if isinstance(ref, tuple) and ref), end

    def grouped_receiver(self, start):
        """Recognize an expression group used as a receiver, not call arguments."""
        if self[start] != "(" or self[self.ends[start] + 1] not in {".", "?.", "[", "("}:
            return False
        previous = self[start - 1]
        return previous in {"return", "throw", "yield", "await", "void", "typeof", "delete"} or (
            not WORD.fullmatch(previous) and previous not in {")", "]", "?."}
            and string_literal(previous) is None
        )

    def call_targets(self, start, values):
        """Retain each invoked receiver before continuing through its result."""
        targets = set()
        self.alternatives(start, values, calls=True, on_call=targets.update)
        return (ref for ref in targets if isinstance(ref, tuple) and ref)

    def declaration_name(self, start):
        index = start + 1
        if self[start] != "property":
            return index
        while self[index + 1] == ".":
            index += 2
        if self[index + 1] == "<":
            index += 2
            while self[index + 1] == ".":
                index += 2
            if self[index + 1] == ">":
                index += 1
        return index + 1

    def value(self, start, end, values, calls=False):
        """A simple alias, optionally including a symbolic call result."""
        options, stop = self.alternatives(start, values, calls=calls, terminal=calls)
        return options if stop == end else {()}

    def binding_value(self, start, end, values):
        """Extend existing alias decisions with separately checked call paths."""
        return self.value(start, end, values) | {
            ref for ref in self.value(start, end, values, calls=True)
            if isinstance(ref, tuple) and CALL_RESULT in ref
        }

    def source_literals(self, start, end, values):
        while self[start] == "(" and self.ends[start] == end - 1:
            start, end = start + 1, end - 1
        options, stop = self.alternatives(start, values)
        if stop == end and all(isinstance(value, str) for value in options):
            return sorted(options)
        if options == {("Qt", "resolvedUrl")} and self[stop] == "(" and self.ends[stop] == end - 1:
            return self.source_literals(stop + 1, end - 1, values)
        questions = 0
        first = None
        for i in self.level(start, end):
            if self[i] == "?":
                if first is None:
                    first = i
                questions += 1
            if self[i] == ":" and questions:
                questions -= 1
                if not questions:
                    return (self.source_literals(first + 1, i, values) +
                            self.source_literals(i + 1, end, values))
        raise Refused("unknown", self.file)

    def object_type(self, start):
        """Read a QML type name independently of JavaScript bindings."""
        end = start + 1
        while self[end] == "." and WORD.fullmatch(self[end + 1]):
            end += 2
        if (self.binding_on and self[end - 1] == "Binding" and self[end] == "on"
                and WORD.fullmatch(self[end + 1]) and self[end + 2] == "{"):
            return tuple(self[i] for i in range(start, end, 2)), end + 2
        if TYPE.fullmatch(self[end - 1]) and self[end] == "{":
            return tuple(self[i] for i in range(start, end, 2)), end
        return None, end

    def qml_objects(self, resolve, prototypes):
        """Index object bodies and IDs before evaluating any member expressions."""
        objects = {}

        def collect(start, end, ids, component_children=False):
            # Only direct object declarations and object lists: JS groups are
            # skipped by level(), so their identifiers cannot become QML IDs.
            for i in self.level(start, end):
                if self[i] == "[" and self[i - 1] == ":":
                    collect(i + 1, self.ends[i], ids, component_children)
                if not WORD.fullmatch(self[i]) or self[i - 1] == ".":
                    continue
                ref, body = self.object_type(i)
                if ref is None:
                    continue
                origin = resolve(ref)
                scope = ids.new_child() if component_children or self[i - 3] == "component" and self[i - 1] == ":" else ids
                signals = frozenset(self[j + 1] for j in self.level(body + 1, self.ends[body])
                                    if self[j] == "signal" and WORD.fullmatch(self[j + 1]))
                source = QmlObject(origin, signals, prototypes(ref))
                objects[body] = source, scope
                self.object_starts[body] = i
                for field, first, stop in self.bindings(body):
                    if field == "id" and first + 1 == stop:
                        scope[self[first]] = {(source,)}
                module, name, members = origin
                collect(body + 1, self.ends[body], scope,
                        not members and name == "Component" and module in {"", "QtQuick", "QtQml"})

        collect(0, len(self.tokens), ChainMap({}))
        return objects

    def ordered_block(self, body):
        """Plain statement blocks execute in the enclosing statement order."""
        previous = self[body - 1]
        return previous in {"{", ";", "}"} or (
            WORD.fullmatch(previous) and previous not in {"else", "try", "finally", "do"}
            and self.tokens[body][0] != self.tokens[body - 1][0]
        )

    def object_defaults(self, body):
        """Direct property declarations are visible regardless of QML field order."""
        defaults = {}
        for i in self.level(body + 1, self.ends[body]):
            if self[i] == "property":
                name = self.declaration_name(i)
                if WORD.fullmatch(self[name]):
                    end = self.expression_end(name + 2, self.ends[body])
                    value = string_literal(self[name + 2]) if self[name + 1] == ":" and end == name + 3 else None
                    defaults[self[name]] = {value} if value is not None else {()}
        return defaults


@dataclass
class FunctionSite:
    code: Code
    start: int
    limit: int
    fields: dict
    calls: dict
    parameters: frozenset
    native_calls: dict


def native_method_writes(code, imports, objects):
    """Only exact native declarations, not typed properties or inherited guesses."""
    writes = {}
    for body, (obj, _) in objects.items():
        module, name, members = obj.origin
        if members or module == "<local>":
            continue
        ref, _ = code.object_type(code.object_starts[body])
        if len(ref) == 2:
            # For aliased imports the receiver's native module is explicit.
            modules = {target for target, alias in imports if alias == ref[0]}
        else:
            modules = {target for target, alias in imports if not alias}
        matches = [METHOD_NATIVE_WRITES[f"{candidate}.{name}"] for candidate in modules
                   if f"{candidate}.{name}" in METHOD_NATIVE_WRITES]
        if matches and all(match == matches[0] for match in matches):
            writes[body] = matches[0]
    return writes


def script_imports(file, imports):
    return {alias: posixpath.normpath(posixpath.join(posixpath.dirname(file), target[1:-1]))
            for target, alias in imports if alias and target.startswith(('"', "'")) and target[1:-1].endswith((".js", ".mjs"))}


def exposed_scripts(code, imports):
    """Only certify imported namespaces used as direct calls, never as data."""
    scripts = script_imports(code.file, imports)
    return {scripts[token] for i, (_, token) in enumerate(code.tokens) if token in scripts and not (
        code[i + 1] == "." and WORD.fullmatch(code[i + 2]) and code[i + 3] == "("
    )}


def function_sites(code, imports, objects, qml):
    """Collect only visible named declarations, not functions in properties."""
    if qml and any(token in {"__pgLoc", "__pgId", "__pgDeclaration"} for _, token in code.tokens):
        return {}  # The editor cannot establish its own marker on this source.
    declarations = {}
    owners = {}
    for body in objects:
        token = code.tokens[code.object_starts[body]]
        owners[body] = declaration_key(code.file, token[0] + 1, token.column)
    contexts = [(body + 1, code.ends[body], owners[body], body) for body in objects] if qml else [
        (0, len(code.tokens), code.file, None)]
    scripts = script_imports(code.file, imports)
    qml_names = {obj: body for body, (obj, _) in objects.items()}
    native_objects = native_method_writes(code, imports, objects)
    for first, limit, key, owner in contexts:
        methods = {}
        fields = {}
        native_calls = {}
        for i in code.level(first, limit):
            if code[i] == "property":
                fields[code[code.declaration_name(i)]] = code[i + 1]
            declaration = code.named_function(i)
            if (declaration and (i == first or code[i - 1] in {";", "}"}
                                or code.tokens[i - 1][0] != code.tokens[i][0])
                    and not (owner is not None and objects[owner][0].origin[1] == "Connections" and is_handler(declaration[0]))):
                methods[declaration[0]] = i, declaration[1]
        calls = {(name,): f"{key}.{name}" for name in methods if name not in fields}
        for alias, file in scripts.items():
            if alias not in fields and alias not in methods:
                calls[alias, None] = file
        if owner is not None:
            for name in native_objects.get(owner, ()):
                if name not in methods and name not in fields:
                    native_calls[name,] = "changes"
            for name, targets in objects[owner][1].items():
                if len(targets) == 1 and name not in fields and name not in methods and name not in scripts:
                    (ref,) = targets
                    if len(ref) == 1 and ref[0] in qml_names:
                        target = qml_names[ref[0]]
                        calls[name, None] = owners[target]
                        for method in native_objects.get(target, ()):
                            native_calls[name, method] = "changes"
        for name, (i, end) in methods.items():
            if not qml and any(code[j] == name and (code[j + 1] in ASSIGNMENTS or code[j - 1] in {"delete", "++", "--"})
                               for j in range(len(code.tokens))):
                continue  # No runtime identity for a reassigned JavaScript export.
            params = frozenset(code[j] for j in code.level(i + 3, code.ends[i + 2])
                               if code[j - 1] in {"(", ","} and WORD.fullmatch(code[j]))
            declarations[f"{key}.{name}"] = FunctionSite(code, i, end, fields, calls, params, native_calls)
    return declarations


PRIMITIVES = frozenset("bool double int real string uint".split())
READER_WORDS = frozenset("return throw if else let const var true false null undefined NaN Infinity typeof void".split())
PRIMITIVE_LITERALS = frozenset({"true", "false", "null"})
PRIMITIVE_UNARY = frozenset("+ - ! ~ typeof void".split())
PRIMITIVE_BINARY = frozenset("+ - * / % < > <= >= == != === !== & | ^ && || ??".split())


def function_bindings(code, body):
    """Scope each local to the block that declares it, except hoisted var."""
    blocks = [body]
    scopes = defaultdict(list)
    for i in range(body + 1, code.ends[body]):
        token = code[i]
        if token == "{":
            blocks.append(i)
        elif i == code.ends[blocks[-1]]:
            blocks.pop()
        elif token in {"var", "let", "const"} and WORD.fullmatch(code[i + 1]):
            owner = body if token == "var" else blocks[-1]
            start = body if token == "var" else i
            scopes[code[i + 1]].append((start, code.ends[owner]))
    return scopes


def primitive_expression(code, first, limit, names):
    """Prove each operand primitive; no property gets, calls or coercion of objects."""
    operand = True
    i = first
    while i < limit:
        token = code[i]
        if operand:
            if token in PRIMITIVE_UNARY:
                i += 1
                continue
            if token == "(" and code.ends[i] < limit and primitive_expression(code, i + 1, code.ends[i], names):
                i = code.ends[i]
            elif token not in names and token not in PRIMITIVE_LITERALS and not (
                token.startswith(('"', "'")) or re.fullmatch(r"[0-9]+(?:\.[0-9]+)?", token)
            ):
                return False
        elif token not in PRIMITIVE_BINARY:
            return False
        elif token in {"<", ">"} and code[i + 1] == "=":
            i += 1  # Existing admission lexer keeps these two tokens separate.
        operand = not operand
        i += 1
    return not operand


def reader_body(code, body, names, locals_, is_reader):
    """Recognize a bounded proof, not all of JavaScript. A reader return may be opaque."""
    names, locals_ = set(names), set(locals_)
    first, limit = body + 1, code.ends[body]
    i = first
    while i < limit:
        token = code[i]
        if token == ";":
            i += 1
            continue
        if token == "if" and code[i + 1] == "(":
            end = code.ends[i + 1]
            if not primitive_expression(code, i + 2, end, names) or code[end + 1] != "{":
                return False
            i = end + 1
        if code[i] == "{":
            # var is function-scoped; don't reason about declarations in branches.
            if any(code[j] == "var" for j in range(i + 1, code.ends[i])):
                return False
            if not reader_body(code, i, names, locals_, is_reader):
                return False
            i = code.ends[i] + 1
            if token == "if" and code[i] == "else":
                if code[i + 1] != "{" or not reader_body(code, i + 1, names, locals_, is_reader):
                    return False
                i = code.ends[i + 1] + 1
            continue
        end = code.expression_end(i + 1, limit)
        if token in {"const", "let", "var"}:
            name = code[i + 1]
            if not WORD.fullmatch(name) or name in names or code[i + 2] != "=" or not primitive_expression(code, i + 3, end, names):
                return False
            names.add(name)
            locals_.add(name)
        elif token in {"return", "throw"}:
            if not primitive_expression(code, i + 1, end, names) and not is_reader(i + 1, end, names):
                return False
        elif token in {"++", "--"} and i + 2 == end and code[i + 1] in locals_:
            pass
        elif token in locals_ and code[i + 1] in {"++", "--"} and i + 2 == end:
            pass
        elif token in locals_ and code[i + 1] in ASSIGNMENTS and primitive_expression(code, i + 2, end, names):
            pass
        elif not is_reader(i, end, names):
            return False
        if end < limit and code[end] != ";" and code.tokens[end][0] == code.tokens[end - 1][0]:
            return False  # Not a statement boundary (e.g. a second declarator).
        i = end
    return True


def function_effect(site, effects, known_changes=False):
    """An explicit write wins over an unresolved read; unknowns aren't runnable."""
    code = site.code
    params_end = code.ends[site.start + 2]
    body = code.starts[site.limit - 1]
    scopes = function_bindings(code, body)
    primitive_fields = {name for name, kind in site.fields.items() if kind in PRIMITIVES}
    if known_changes:
        return "changes"

    def call_effect(ref):
        identity = site.calls.get(ref)
        if not identity and len(ref) == 2 and (ref[0], None) in site.calls:
            identity = f"{site.calls[ref[0], None]}.{ref[1]}"
        return effects.get(identity) or site.native_calls.get(ref)

    def is_reader(first, end, names):
        # Only a direct call can use a certificate. Arguments are deliberately
        # not part of this proof; a zero-argument callee can't coerce one.
        if not WORD.fullmatch(code[first]) or code[first] in names or code[first] in site.fields:
            return False
        ref = (code[first],)
        call = first + 1
        if code[call] == "." and WORD.fullmatch(code[call + 1]):
            ref += (code[call + 1],)
            call += 2
            if not site.calls.get((ref[0], None), "").endswith((".js", ".mjs")):
                return False  # A QML receiver's method could be overridden.
        return (code[call] == "(" and code[call + 1] == ")" and call + 2 == end
                and ref[0] not in scopes and call_effect(ref) == "reads")

    i = body + 1
    while i < site.limit - 1:
        token = code[i]
        locals_ = site.parameters | {name for name, spans in scopes.items() if any(first <= i < stop for first, stop in spans)}
        if token in {"delete", "++", "--"}:
            postfix = (token != "delete" and WORD.fullmatch(code[i - 1]) and code[i - 1] not in READER_WORDS
                       and code.tokens[i - 1][0] == code.tokens[i][0])
            at = i - 1 if postfix else i + 1
            refs, stop = code.references(at, {})
            if (token == "delete" or postfix and code[at - 1] in {".", "?."}
                    or any(len(ref) != 1 or ref[0] not in locals_ for ref in refs) or stop == at):
                return "changes"
        elif token in ASSIGNMENTS:
            previous = code[i - 1]
            if token == "=" and previous in {"<", ">"}:
                pass  # The admission lexer does not group <= and >=.
            elif previous not in locals_ or code[i - 2] in {".", "?."}:
                return "changes"
        elif WORD.fullmatch(token) and token not in READER_WORDS:
            refs, stop = code.references(i, {})
            ref = next(refs, ())
            call = stop + (code[stop] == "?.")
            if ref and code[call] == "(":
                status = call_effect(ref) if ref[0] not in locals_ else None
                if status == "changes" or len(ref) > 1 and ref[-1] in COLLECTION_WRITES:
                    return "changes"
                i = call + 1  # Also check the arguments, not just the target.
                continue
        i += 1
    if any(code[i] in {"=", "[", "{", "."} for i in range(site.start + 3, params_end)):
        return None
    # Argument-taking functions aren't invoked. is_reader only calls zero-arg
    # signatures, so a parameter here is either a placeholder or undefined.
    if reader_body(code, body, primitive_fields | site.parameters, site.parameters, is_reader):
        return "reads"
    return None


def classify_functions(sites, known_changes=(), exposed=()):
    """Resolve effects to a fixed point; a cycle without a write stays unknown."""
    effects = {}
    while True:
        found = {key: effect for key, site in sites.items()
                 if (effect := function_effect(site, effects, key in known_changes))
                 and (effect == "changes" or site.code.file not in exposed)}
        if found == effects:
            return found
        effects = found


class Bindings:
    """Nearest lexical binding, separate from the current QML component's IDs."""

    def __init__(self, parent=None, ids=None, ordered=False, initial=None, members=None):
        self.parent = parent
        self.ids = ids if ids is not None else parent.ids if parent else {}
        self.ordered = ordered
        self.local = {} if initial is None else initial
        self.members = {} if members is None else members

    def get(self, name, default):
        scope = self
        while scope:
            if name in scope.local:
                return scope.local[name]
            if name in scope.members:
                return scope.members[name]
            scope = scope.parent
        return self.ids.get(name, default)

    def binding(self, name):
        scope = self
        while scope and name not in scope.local:
            scope = scope.parent
        return scope

    def assign(self, name, options, ordered):
        scope = self
        while scope:
            if name in scope.local:
                # If a control-flow edge can skip the write, retain both
                # options. This is not an interpreter or a sandbox.
                scope.local[name] = options if ordered else scope.local[name] | options
                return
            if name in scope.members:
                return
            ordered = ordered and scope.ordered
            scope = scope.parent


def is_handler(name):
    return len(name) > 2 and name.startswith("on") and name[2].isupper()


def native_signals(origin):
    module, name, members = origin
    if members:
        return ()
    return tuple(signal for owner, types in INPUT_SIGNALS.items() if module in {"", owner}
                 for names, signals in types.items() if name in names.split() for signal in signals.split())


def native_activators(origin, signal):
    module, name, members = origin
    if members:
        return ()
    return tuple(method for owner, types in INPUT_TRIGGERS.items() if module in {"", owner}
                 for names, triggers in types.items() if name in names.split()
                 for methods, signals in triggers.items() if signal in signals.split()
                 for method in methods.split())


@dataclass(eq=False)
class QmlObject:
    origin: tuple
    signals: frozenset
    prototypes: tuple
    process_type: bool = False
    process_bases: tuple = ()
    process_fields: dict = field(default_factory=dict)
    mutable_fields: set = field(default_factory=set)
    written_fields: set = field(default_factory=set)

    def is_process(self, seen=frozenset()):
        return self.process_type or (self not in seen and
            any(base.is_process(seen | {self}) for base in self.process_bases))

    def process_field_owner(self, name, seen=frozenset()):
        if self in seen:
            return None
        if name in self.process_fields:
            return self
        for base in self.process_bases:
            if (owner := base.process_field_owner(name, seen | {self})) is not None:
                return owner
        return None

    def process_defaults(self, seen=frozenset()):
        if self in seen:
            return {}
        inherited = {}
        for base in self.process_bases:
            inherited.update(base.process_defaults(seen | {self}))
        names = self.process_fields.keys() | (PROCESS_MEMBERS if self.is_process() else set())
        return inherited | {name: {(self, name)} for name in names}

    def declared_signals(self):
        return self.signals.union(*(base.declared_signals() for base in self.prototypes))

    def signal_keys(self, signal):
        if signal in self.signals:
            return ((self, signal),)
        return tuple(key for base in self.prototypes for key in base.signal_keys(signal))

    def trigger_keys(self, name):
        signals = self.signal_keys(name)
        if signals:
            return signals
        if any(name == signal or name in native_activators(self.origin, signal)
               for signal in native_signals(self.origin)):
            return ((self, name),)
        return ()

    def signal_bindings(self):
        native = native_signals(self.origin)
        activators = {name for signal in native for name in native_activators(self.origin, signal)}
        return {name: {(self, name)} for name in self.declared_signals() | set(native) | activators}


def handler_source(path, source, resolve):
    if not is_handler(path[-1]):
        return "automatic", ()
    signal = path[-1][2].lower() + path[-1][3:]
    if len(path) > 1:
        module, name, members = resolve(path[:-1])
        if (name == "Keys" and module in {"", "QtQuick"} and not members
                and (signal in {"pressed", "released", "shortcutOverride"} or signal.endswith("Pressed"))):
            return "input", ((source, signal),)
        return "automatic", ()
    keys = source.signal_keys(signal)
    if keys:
        return "forwarded", keys
    if signal in native_signals(source.origin):
        return "input", tuple((source, name) for name in (signal, *native_activators(source.origin, signal)))
    return "automatic", ()


@dataclass(eq=False)
class ExecutionUnit:
    file: str
    line: int
    name: str
    kind: str
    triggers: tuple = ()
    references: dict = field(default_factory=dict)
    opaque: bool = False
    effects: set = field(default_factory=set)

    def reference(self, ref, called):
        # A callback can be passed, saved, or invoked directly. Retain any
        # named candidate; duplicate names across components are intentionally
        # joined rather than arbitrarily resolving to one candidate.
        if called and not isinstance(ref[-1], str):
            self.opaque = True
        elif isinstance(ref[-1], str):
            if isinstance(ref[0], QmlObject) and len(ref) == 2:
                self.references.update(dict.fromkeys(ref[0].trigger_keys(ref[1])))
            self.references[ref[-1]] = None


class EffectReachability:
    def __init__(self):
        self.units = []
        self.effects = {reason: {} for reason in ("process", "shell-write")}
        self.uncertain_processes = {}
        self.has_process = False

    def record(self, reason, unit):
        unit.effects.add(reason)
        self.effects[reason][unit] = None

    def uncertain_process(self, unit, *, proven, automatic_only=False):
        site = unit, automatic_only
        self.uncertain_processes[site] = proven or self.uncertain_processes.get(site, False)

    def index(self, code, objects, resolve, qml):
        root = ExecutionUnit(code.file, 1, "top-level code", "automatic")
        self.units.append(root)
        owners = [root] * len(code.tokens)
        for start, end, name, kind, triggers in code.execution_units(objects, resolve, qml):
            if start == end:
                continue
            unit = ExecutionUnit(code.file, code.tokens[start][0] + 1, name, kind, triggers)
            self.units.append(unit)
            owners[start:end] = [unit] * (end - start)
        return owners

    def check(self):
        receivers = defaultdict(list)
        for unit in self.units:
            if unit.kind == "function":
                receivers[unit.name].append(unit)
            for trigger in unit.triggers:
                receivers[trigger].append(unit)
        callables = [unit for unit in self.units if unit.kind != "automatic"]

        def walk(roots, reached=None, *, conservative=True):
            reached = {} if reached is None else reached
            reached.update(dict.fromkeys(roots))
            pending = deque(roots)
            while pending:
                unit = pending.popleft()
                targets = callables if unit.opaque and conservative else (
                    target for key in unit.references for target in receivers[key])
                for target in targets:
                    if target not in reached:
                        reached[target] = unit
                        pending.append(target)
            return reached

        input_path = walk([unit for unit in self.units if unit.kind == "input"], conservative=False)
        # A method or forwarded signal that cannot be positively tied to
        # input can still be entered by a route this checker cannot follow.
        automatic = walk([unit for unit in self.units if unit.kind == "automatic"])
        walk([unit for unit in callables if unit not in input_path and unit not in automatic], automatic)
        for reason, sites in self.effects.items():
            for unit in sites:
                if unit in automatic:
                    root = unit
                    while automatic[root] is not None:
                        root = automatic[root]
                    raise Refused(reason, unit.file, root)
            if reason == "process":
                for (unit, automatic_only), proven in self.uncertain_processes.items():
                    if (proven or self.has_process) and (not automatic_only or unit in automatic):
                        raise Refused(reason, unit.file, unit)


class Inspector:
    def __init__(self, root, excluded):
        self.root = root.resolve(strict=True)
        # The manifest can carry a cache-busting query on an entry URL. The
        # exclusion applies to its underlying file, not to unrelated surfaces.
        self.excluded = {self.path(self.root, name.split("?", 1)[0], name) for name in excluded}
        self.seen = set()
        self.qml_roots = {}
        self.process_sources = set()
        self.reachability = EffectReachability()
        self.function_sites = {}
        self.reflection_safe = True
        self.method_units = {}
        self.process_checks = []
        self.process_writes = set()
        self.method_analysis_valid = True
        self.exposed_scripts = set()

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
            return Scope(module=target)
        path = self.path(parent, target[1:-1], file)
        if path.is_dir():
            return self.directory_scope(path, file)
        if path.suffix in {".js", ".mjs"}:
            self.inspect_file(path)
            return Scope()
        raise Refused("unknown", file)

    def local_symbols(self, scope, name, file):
        if scope.directory is None:
            return ()
        paths = scope.exports.get(name, [])
        conventional = self.path(scope.directory, name + ".qml", file)
        return tuple(dict.fromkeys([*paths, conventional] if conventional.exists() else paths))

    def inspect_symbol(self, scope, name, file):
        paths = self.local_symbols(scope, name, file)
        for path in paths:
            self.inspect_file(path)
        return bool(paths)

    def symbol_origin(self, ref, file, scopes, aliases, inline):
        """Return symbol (module, name, members), following local declarations."""
        if not ref:
            return "", "", ()
        if isinstance(ref[0], QmlObject):
            return "<local>", ref[0].origin[1], ref[1:]
        if ref[0] in aliases:
            if len(ref) < 2:
                return "", "", ()
            scope = aliases[ref[0]]
            name, *members = ref[1:]
            local = isinstance(name, str) and TYPE.fullmatch(name) and self.inspect_symbol(scope, name, file)
            return "<local>" if local else scope.module, name, members
        name, *members = ref
        if name in inline:
            return "<local>", name, members
        if TYPE.fullmatch(name):
            for scope in reversed(scopes):
                if scope.module and shell_singleton(scope.module, name):
                    return scope.module, name, members
                if self.inspect_symbol(scope, name, file):
                    return "<local>", name, members
        return "", name, members

    def inspect_sources(self, code, start, end, values, generated=False, roots=None):
        parent = (self.root / code.file).parent
        has_process = False
        for source in code.source_literals(start, end, values):
            if generated:
                has_process |= self.inspect_text(source, code.file, base_dir=parent, qml=True)
            elif source:
                path = self.path(parent, source, code.file)
                if path.suffix not in {".qml", ".js", ".mjs"} or not path.is_file():
                    raise Refused("unknown", code.file)
                self.inspect_file(path)
                has_process |= path in self.process_sources
                if roots is not None and path in self.qml_roots:
                    roots.append(self.qml_roots[path])
        return has_process

    def inspect_object(self, code, body, origin, values, resolve, owners):
        module, name, members = origin
        if members:
            return
        file = code.file
        if applies(module, name, WINDOW_TYPES):
            raise Refused("window", file)
        loader = applies(module, name, LOADERS)
        for field, start, end in code.bindings(body):
            if loader and field == "source":
                self.inspect_sources(code, start, end, values)
            if module in {"", "QtQuick.Controls"} and name in POPUP_TYPES and field == "popupType":
                for i in range(start, end):
                    if code[i - 1] not in {".", "?."} and WORD.fullmatch(code[i]):
                        for ref in code.references(i, values)[0]:
                            popup_module, popup, mode = resolve(ref)
                            if (popup_module in {"", "QtQuick.Controls"} and popup in POPUP_TYPES
                                    and mode and mode[0] in {"Window", "Native"}):
                                raise Refused("window", file)
            if applies(module, name, WRITE_HOSTS) and field == "target":
                self.inspect_write_target(code, start, values, resolve, owners[start])

    def inspect_write_target(self, code, start, values, resolve, unit):
        if any(shell_singleton(*resolve(ref)[:2]) for ref in code.references(start, values)[0] if CALL_RESULT not in ref):
            self.reachability.record("shell-write", unit)

    def inspect_reference(self, code, start, end, origin, values, resolve, raw_ref, unit):
        module, name, members = origin
        previous, following = code[start - 1], code[end]
        call = end + (following == "?.")
        called = code[call] == "("
        file = code.file
        if shell_singleton(module, name) and members:
            rebinds = end == start + 1 and values.binding(code[start]) is not None
            if not rebinds and (previous in {"++", "--", "delete"} or following in ASSIGNMENTS):
                self.reachability.record("shell-write", unit)
            if called and shell_mutator(module, name, members):
                self.reachability.record("shell-write", unit)
        if not called:
            return
        if name in {"Object", "Reflect"} and not module and members and members[0] in REFLECTIVE_MUTATORS:
            self.inspect_write_target(code, call + 1, values, resolve, unit)
        if not module and name == "globalThis" and members:
            name, *members = members
        if not module and not members and name in {"eval", "Function", "import"}:
            raise Refused("unknown", file)
        operation = members[0] if members else ""
        qt_load = name == "Qt" and module in {"", "QtQuick", "QtQml"} and operation in {
            "createComponent", "createQmlObject", "include",
        }
        loader = is_loader_reference(raw_ref, "setSource")
        if qt_load or loader:
            stop = code.ends[call]
            source_end = code.expression_end(call + 1, stop)
            loaded = []
            has_process = self.inspect_sources(code, call + 1, source_end, values, generated=operation == "createQmlObject",
                                                roots=loaded if loader else None)
            if qt_load and has_process and operation != "include":
                # The generated source has its own roots. The returned instance
                # and initialization properties are not resolved by this walk.
                self.reachability.uncertain_process(unit, proven=True)
            if loader and code[source_end] == "," and source_end + 1 < stop:
                for path in code.initial_writes(source_end + 1, code.expression_end(source_end + 1, stop)):
                    for obj in loaded:
                        self.note_process_member((obj, *path), "load", resolve, unit, mutates=True)

    def index_process_objects(self, code, objects, scopes, aliases, prototypes):
        """Index process-specific type and property evidence without changing shell-write aliases."""
        by_start = {code.object_starts[body]: obj for body, (obj, _) in objects.items()}
        inline_roots = {code[start - 2]: obj for start, obj in by_start.items()
                        if code[start - 3] == "component" and code[start - 1] == ":"}
        for start, obj in by_start.items():
            ref, _ = code.object_type(start)
            obj.process_type = process_type(ref, obj.origin, scopes, aliases)
            obj.process_bases = (inline_roots[ref[0]],) if len(ref) == 1 and ref[0] in inline_roots else obj.prototypes
        for body, (obj, ids) in objects.items():
            properties = {}
            for i in code.level(body + 1, code.ends[body]):
                if code[i] == "property":
                    name = code.declaration_name(i)
                    if WORD.fullmatch(code[name]):
                        properties[code[name]] = i + 1, name
            members = Bindings(ids=ids, initial=obj.process_defaults() | {
                name: {(obj, name)} for name in properties
            })
            for name, (type_start, declaration) in properties.items():
                type_ref = tuple(code[j] for j in range(type_start, declaration, 2))
                scalar = code[type_start] in PRIMITIVES or code[type_start] in {"color", "date", "url"}
                if not scalar and code[type_start] != "alias" and code[type_start - 2] != "readonly":
                    obj.mutable_fields.add(name)
                start = declaration + 2
                if code[declaration + 1] == ":" and start in by_start:
                    options = {(by_start[start],)}
                elif (process_type(type_ref, ("", "", ()), scopes, aliases)
                      or any(base.is_process() for base in prototypes(type_ref))
                      or len(type_ref) == 1 and type_ref[0] in inline_roots and inline_roots[type_ref[0]].is_process()):
                    options = {(QmlObject(("Quickshell.Io", "Process", ()), frozenset(), (), process_type=True),)}
                elif scalar:
                    options = set()
                elif code[declaration + 1] == ":":
                    options = code.value(start, code.expression_end(start, code.ends[body], qml=True), members)
                else:
                    options = {()}
                obj.process_fields[name] = process_options(options)
        has_process = any(obj.is_process() or any(
            ref and isinstance(ref[0], QmlObject) and ref[0].is_process()
            for options in obj.process_fields.values() for ref in options if isinstance(ref, tuple)
        ) for obj, _ in objects.values())
        self.reachability.has_process |= has_process
        return has_process

    def note_process_member(self, ref, operation, resolve, unit, *, mutates=False):
        if mutates:
            self.process_writes.add(ref)
        self.process_checks.append((ref, operation, resolve, unit))

    def finish_process_members(self):
        # Collect written fields before expanding receivers: handlers and
        # included sources need not execute in their order in the scan.
        written = {field for ref in self.process_writes for field in process_write_fields(ref)}
        for obj, name in written:
            obj.written_fields.add(name)
        for check in self.process_checks:
            self.inspect_process_member(*check)
        self.process_writes.clear()
        self.process_checks.clear()

    def inspect_process_member(self, ref, operation, resolve, unit):
        """Recognize starts on resolved receivers; retain the veto on unresolved candidates."""
        operations = PROCESS_METHODS | {"start", "execDetached"} if operation == "call" else {"running"}
        for target in process_refs(ref):
            if operation == "call" and target[-1] in {"call", "apply"} and len(target) > 2:
                target = target[:-1]
            receiver, *path = target
            if isinstance(receiver, QmlObject):
                if receiver.is_process() and len(path) == 1:
                    if path[0] is None:
                        self.reachability.uncertain_process(unit, proven=True)
                    elif path[0] in (PROCESS_METHODS if operation == "call" else operations):
                        if operation == "load":
                            self.reachability.uncertain_process(unit, proven=True)
                        else:
                            self.reachability.record("process", unit)
                elif len(path) > 1 and (path[-1] is None or path[-1] in operations):
                    self.reachability.uncertain_process(unit, proven=False)
            elif receiver in (UNKNOWN_RECEIVER, INVALIDATED_RECEIVER) or CALL_RESULT in target:
                if path and (path[-1] is None or path[-1] in operations):
                    self.reachability.uncertain_process(unit, proven=False)
                elif receiver is INVALIDATED_RECEIVER and operation == "call":
                    self.reachability.uncertain_process(unit, proven=False, automatic_only=True)
            elif isinstance(receiver, str) and operation == "call":
                module, name, members = resolve(target)
                if name == "Quickshell" and module in {"", "Quickshell"}:
                    if tuple(members) == ("execDetached",):
                        self.reachability.record("process", unit)
                    elif tuple(members) == (None,):
                        self.reachability.uncertain_process(unit, proven=True)

    def inspect_process_bindings(self, code, body, obj, values, resolve, owners):
        bindings = {path: (start, end) for path, start, end in code.member_bindings(body)}
        module, name, members = obj.origin
        host = not members and applies(module, name, WRITE_HOSTS)
        target_at = bindings.get(("target",)) if host else None
        targets = code.references(target_at[0], values)[0] if target_at else ()
        targets = tuple(targets)
        if host and name == "Binding" and code[body - 2] == "on" and ("value",) in bindings:
            start, end = bindings["value",]
            if values.parent is not None and not code.literal_false(start, end):
                for ref in values.parent.get(code[body - 1], ()):
                    if isinstance(ref, tuple) and ref:
                        self.note_process_member(ref, "write", resolve, owners[start], mutates=True)
        for path, (start, end) in bindings.items():
            if code.literal_false(start, end):
                continue
            if host and name == "Binding" and path == ("value",) and ("property",) in bindings:
                first, last = bindings["property",]
                for prop in code.value(first, last, values):
                    member = prop if isinstance(prop, str) else None
                    for target in targets:
                        self.note_process_member((*target, member), "write", resolve, owners[start], mutates=True)
            elif host and len(path) > 1:
                for target in values.get(path[0], {(UNKNOWN_RECEIVER,)}):
                    if isinstance(target, tuple) and target:
                        self.note_process_member(target + path[1:], "write", resolve, owners[start], mutates=True)
            elif host and name == "PropertyChanges" and path != ("target",):
                for target in targets:
                    self.note_process_member(target + path, "write", resolve, owners[start], mutates=True)
            elif len(path) == 1 and code[start - 3] != "alias":
                self.note_process_member((obj, *path), "write", resolve, owners[start])
        if host and name == "PropertyChanges":
            # Qt 6 also accepts PropertyChanges { worker { running: ... } }.
            for i in code.level(body + 1, code.ends[body]):
                if code[i + 1] != "{" or not WORD.fullmatch(code[i]):
                    continue
                for path, start, end in code.member_bindings(i + 1):
                    if not code.literal_false(start, end):
                        for ref in values.get(code[i], ()):
                            if isinstance(ref, tuple) and ref:
                                self.note_process_member(ref + path, "write", resolve, owners[start], mutates=True)

    def inspect_code(self, code, scopes, aliases, qml, imports=(), record=True):
        inline = {code[i + 1] for i, (_, token) in enumerate(code.tokens)
                  if token == "component" and code[i + 2] == ":"}
        values = Bindings()
        process_values = Bindings()
        function_params = {}
        scope_ends = []
        assignments = {}

        def resolve(ref):
            return self.symbol_origin(ref, code.file, scopes, aliases, inline)

        def inspect_calls(start, grouped=False):
            for ref in code.call_targets(start, values):
                if CALL_RESULT in ref:
                    writes = returned_mutator(*resolve(ref))
                elif grouped:
                    module, name, members = resolve(ref)
                    writes = members and shell_singleton(module, name) and shell_mutator(module, name, members)
                else:
                    continue  # inspect_reference handles ordinary calls.
                if writes:
                    self.reachability.record("shell-write", owners[start])

        def inspect_process_references(start, limit):
            unit = owners[start]
            if qml and unit is owners[0]:
                return  # QML object syntax is not executable JavaScript.
            for ref in code.call_targets(start, process_values):
                if isinstance(ref[0], str) and process_type(ref, resolve(ref), scopes, aliases):
                    self.reachability.uncertain_process(unit, proven=True)
                self.note_process_member(ref, "call", resolve, unit)
            callees, call = code.references(start, process_values)
            call += code[call] == "?."
            if code[call] == "(" and any(reflective_process_write(ref) for ref in callees):
                for ref in code.references(call + 1, process_values, calls=True)[0]:
                    self.note_process_member((*ref, None), "write", resolve, unit, mutates=True)
            refs, end = code.references(start, process_values, calls=True)
            op = code[end]
            if op not in ASSIGNMENTS and code[start - 1] not in {"++", "--"}:
                return
            if end == start + 1 and process_values.binding(code[start]) is not None:
                return  # Rebinding a JavaScript variable does not write through it.
            if op == "=" and code.literal_false(end + 1, code.expression_end(end + 1, limit)):
                self.process_writes.update(refs)
                return
            for ref in refs:
                self.note_process_member(ref, "write", resolve, unit, mutates=True)

        def record_references(start):
            unit = owners[start]
            if qml and unit is owners[0]:
                return  # declarations in the QML object syntax are not calls
            refs, end = code.references(start, values)
            if code[end] == "?":
                return  # the condition tests presence; it does not call or pass a callback
            called = code[end + (code[end] == "?.")] == "("
            for ref in refs:
                unit.reference(ref, called)

        def prototypes(ref):
            if len(ref) == 1 and ref[0] not in inline:
                candidates, name = reversed(scopes), ref[0]
            elif len(ref) == 2 and ref[0] in aliases:
                candidates, name = (aliases[ref[0]],), ref[1]
            else:
                return ()
            for scope in candidates:
                paths = self.local_symbols(scope, name, code.file)
                if paths:
                    return tuple(self.qml_roots[path] for path in paths if path in self.qml_roots)
            return ()

        object_bodies = code.qml_objects(resolve, prototypes) if qml else {}
        has_process = self.index_process_objects(code, object_bodies, scopes, aliases, prototypes)
        if object_bodies:
            self.qml_roots[self.root / code.file] = next(iter(object_bodies.values()))[0]
        owners = self.reachability.index(code, object_bodies, resolve, qml)
        for i, (_, token) in enumerate(code.tokens):
            # An assignment changes aliases only after its RHS was scanned.
            # When nested assignments end together, apply the innermost first.
            for scope, name, options, ordered in reversed(assignments.pop(i, ())):
                scope.assign(name, options, ordered)
            if scope_ends and i == scope_ends[-1]:
                scope_ends.pop()
                values = values.parent
                process_values = process_values.parent
            if token == "{":
                scope_ends.append(code.ends[i])
                if i in object_bodies:
                    source, ids = object_bodies[i]
                    values = Bindings(values, ids=ids, initial=source.signal_bindings() | code.object_defaults(i))
                    process_values = Bindings(process_values, ids=ids, members=source.process_defaults())
                    self.inspect_object(code, i, source.origin, values, resolve, owners)
                    self.inspect_process_bindings(code, i, source, process_values, resolve, owners)
                else:
                    values = Bindings(values, ordered=code.ordered_block(i), initial=function_params.get(i))
                    params = function_params.get(i)
                    process_values = Bindings(process_values, ordered=values.ordered,
                                              initial={name: {(UNKNOWN_RECEIVER,)} for name in params} if params else None)
            elif token == "function" and WORD.fullmatch(code[i + 1]) and code[i + 2] == "(":
                values.local[code[i + 1]] = {(code[i + 1],)}
                process_values.local[code[i + 1]] = {(code[i + 1],)}
                params = code.ends[i + 2]
                function_params[params + 1] = {code[j]: {()} for j in code.level(i + 3, params)
                                                if code[j - 1] in {"(", ","} and WORD.fullmatch(code[j])}
            elif token in {"var", "let", "const", "property"}:
                j = code.declaration_name(i)
                if WORD.fullmatch(code[j]):
                    limit = scope_ends[-1] if scope_ends else len(code.tokens)
                    values.local[code[j]] = (code.binding_value(j + 2, code.expression_end(j + 2, limit), values)
                                              if code[j + 1] in {"=", ":"} else {()})
                    if token != "property" and code[i - 1] != "property":
                        options = (code.binding_value(j + 2, code.expression_end(j + 2, limit), process_values)
                                   if code[j + 1] == "=" else {()})
                        process_values.local[code[j]] = process_options(options)
            limit = scope_ends[-1] if scope_ends else len(code.tokens)
            if code.grouped_receiver(i):
                inspect_calls(i, grouped=True)
                record_references(i)
                inspect_process_references(i, limit)
            if not WORD.fullmatch(token) or code[i - 1] in {".", "?.", "function"} or code[i + 1] == ":":
                continue
            record_references(i)
            inspect_process_references(i, limit)
            refs, end = code.references(i, values)
            for ref in refs:
                if CALL_RESULT in ref:
                    continue
                if ref != (token,) or code[end] in {"(", "?."}:
                    self.inspect_reference(code, i, end, resolve(ref), values, resolve, ref, owners[i])
                if is_loader_reference(ref, "source") and code[end] == "=":
                    self.inspect_sources(code, end + 1, code.expression_end(end + 1, limit), values)
            inspect_calls(i)
            assignment = code[i + 1]
            previous = code[i - 1]
            if assignment in ASSIGNMENTS and previous not in {"let", "const", "var"}:
                ordered = previous in {"{", "}", ";"} or i == 0 or (
                    i > 0 and code.tokens[i][0] != code.tokens[i - 1][0]
                    and previous not in {"else", ")", "&&", "||", "??", "?", ":", "=>"}
                )
                if assignment in {"++", "--"}:
                    values.assign(token, {()}, ordered)
                    process_values.assign(token, {(UNKNOWN_RECEIVER,)}, ordered)
                else:
                    finish = code.expression_end(i + 2, limit)
                    options = code.binding_value(i + 2, finish, values) if assignment == "=" else {()}
                    assignments.setdefault(finish, []).append((values, token, options, ordered))
                    options = code.binding_value(i + 2, finish, process_values) if assignment == "=" else {()}
                    assignments[finish].append((process_values, token, process_options(options), ordered))
        if record:
            try:
                sites = function_sites(code, imports, object_bodies, qml)
                self.function_sites.update(sites)
                self.exposed_scripts.update(exposed_scripts(code, imports))
                self.method_units.update((key, owners[site.start]) for key, site in sites.items())
            except (ValueError, RuntimeError, KeyError):
                self.method_analysis_valid = False
        return has_process

    def inspect_text(self, text, file, base_dir, qml, record=False):
        original_tokens = source_tokens(text, file)
        self.reflection_safe = self.reflection_safe and not reflection_hazards(original_tokens)
        imports, tokens = split_imports(original_tokens, file)
        scopes = [self.directory_scope(base_dir, file)] if qml else []
        aliases = {}
        for target, alias in imports:
            scope = self.import_scope(base_dir, target, file)
            if alias in aliases:
                raise Refused("unknown", file)
            if alias:
                aliases[alias] = scope
            else:
                scopes.append(scope)
        return self.inspect_code(Code(tokens, file, binding_on=qml), scopes, aliases, qml, imports, record)

    def inspect_file(self, path):
        file = path.relative_to(self.root).as_posix()
        if path in self.excluded:
            raise Refused("entry-role", file)
        if path in self.seen:
            return
        self.seen.add(path)
        try:
            if self.inspect_text(path.read_text(encoding="utf-8-sig"), file, path.parent, path.suffix == ".qml", record=True):
                self.process_sources.add(path)
        except (OSError, UnicodeError):
            raise Refused("unknown", file) from None


def process_type(ref, origin, scopes, aliases):
    if origin[0] == "<local>" or not ref or ref[-1] != "Process":
        return False
    if len(ref) == 2:
        return ref[0] in aliases and aliases[ref[0]].module == "Quickshell.Io"
    return len(ref) == 1 and any(scope.module == "Quickshell.Io" for scope in scopes)


def process_options(options):
    """Retain an opaque receiver through a later property or method access."""
    return {option if option != () else (UNKNOWN_RECEIVER,) for option in options}


def reflective_process_write(ref):
    if ref[0] == "globalThis":
        ref = ref[1:]
    return len(ref) == 2 and ref[0] in {"Object", "Reflect"} and ref[1] in REFLECTIVE_MUTATORS


def process_refs(ref, seen=frozenset(), *, write_target=False):
    """Expand QML fields for effect checks or for identifying write targets."""
    obj, *members = ref
    if len(ref) < 2 or not isinstance(obj, QmlObject) or (obj.is_process() and members[0] in PROCESS_MEMBERS):
        yield ref
        return
    key = obj, members[0]
    owner = obj.process_field_owner(members[0])
    if owner is None or write_target and len(members) == 1 and members[0] in owner.mutable_fields:
        yield ref
        return
    written = members[0] in owner.written_fields
    if key in seen or written:
        yield (INVALIDATED_RECEIVER if written else UNKNOWN_RECEIVER, *members[1:])
        if key in seen or write_target:
            return
        # An invalidated receiver is unresolved. Only the effect checker may
        # also use its initializer as evidence, so a write cannot erase a veto.
    for option in owner.process_fields[members[0]]:
        if isinstance(option, tuple) and option:
            yield from process_refs(option + tuple(members[1:]), seen | {key}, write_target=write_target)


def process_write_fields(ref):
    for obj, *members in process_refs(ref, write_target=True):
        if not isinstance(obj, QmlObject) or len(members) != 1:
            continue
        for name in obj.process_defaults() if members[0] is None else members:
            owner = obj.process_field_owner(name)
            if owner is not None and name in owner.mutable_fields:
                yield owner, name


def is_loader_reference(ref, member):
    return len(ref) == 2 and isinstance(ref[0], QmlObject) and applies(*ref[0].origin[:2], LOADERS) and ref[1] == member


def applies(module, name, modules):
    if module:
        return name in modules.get(module, "").split()
    return any(name in names.split() for names in modules.values())


@cache
def service_effects_table():
    path = Path(__file__).with_name("service_effects.json")
    return json.loads(path.read_text(encoding="utf-8"))


def shell_singleton(module, name):
    services = service_effects_table()["services"]
    if module:
        return name in services.get(module, ())
    return any(name in singletons for singletons in services.values())


def shell_mutator(module, name, members):
    method = members[-1]
    if method and (method in COLLECTION_WRITES or MUTATING_API.fullmatch(method)
                   or method in MUTATING_EXCEPTIONS.get(name, "").split()):
        return True
    if len(members) == 1:
        services = service_effects_table()["services"]
        if module:
            return method in services.get(module, {}).get(name, ())
        return any(method in singletons.get(name, ()) for singletons in services.values())
    return False


def returned_mutator(module, name, members):
    if len(members) != 3 or members[1] is not CALL_RESULT:
        return False
    factory, _, method = members
    table = service_effects_table()["returned"]
    modules = (table.get(module, {}),) if module else table.values()
    return any(method in singletons.get(name, {}).get(factory, ()) for singletons in modules)


def inspect_preview_tree(root, entry, excluded, generation):
    """Classify one entry in the given generation; do not construct or cache it."""
    result = dict(generation=generation, admitted=False, reason="", file="")
    try:
        if not entry.endswith(".qml"):
            raise Refused("entry-role", entry)
        inspector = Inspector(root, excluded)
        inspector.inspect_file(inspector.path(inspector.root, entry, entry))
        inspector.finish_process_members()
        inspector.reachability.check()
    except Refused as refusal:
        result.update(reason=refusal.reason, file=refusal.file)
    except (OSError, ValueError, RuntimeError, KeyError):
        result.update(reason="unknown", file=entry)
    else:
        result["admitted"] = True
        result["sources"] = sorted(path.relative_to(inspector.root).as_posix()
                                   for path in inspector.seen if path.suffix == ".qml")
        result["inspectionScripts"] = sorted(path.relative_to(inspector.root).as_posix()
                                             for path in inspector.seen if path.suffix in {".js", ".mjs"})
        result["functionEffects"] = {}
        if inspector.method_analysis_valid:
            try:
                known_changes = {key for key, unit in inspector.method_units.items() if unit.effects}
                result["functionEffects"] = classify_functions(inspector.function_sites, known_changes=known_changes,
                                                               exposed=inspector.exposed_scripts)
            except (ValueError, RuntimeError, KeyError):
                pass  # Unsupported method proof never changes preview admission.
        result["reflectionSafe"] = inspector.reflection_safe
    return result


def main(root):
    request = json.load(sys.stdin)
    print(json.dumps(inspect_preview_tree(Path(root), request["entry"], request["excluded"], request["generation"])))


if __name__ == "__main__":
    main(sys.argv[1])
