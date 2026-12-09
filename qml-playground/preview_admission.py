#!/usr/bin/env python3
"""Static compatibility check for trusted Playground plugins, not a sandbox."""

from collections import ChainMap, defaultdict, deque
from dataclasses import dataclass, field
from functools import cache
import json
from pathlib import Path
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
COLLECTION_WRITES = frozenset("""
    push pop shift unshift splice sort reverse fill copyWithin append remove move clear set setProperty
    delete add
""".split())
# Retain the baseline singleton and call denials, including opaque boundaries.
SHELL_SINGLETONS = {"qs." + module: frozenset(names.split()) for module, names in {
    "Commons": "AtmoColor AtmoSingletonCheck FuzzySort I18n Icon Icons Keybinds LockerSettings Logger Settings SettingsPaths ShellState Style ThemeIcons Time",
    "Services.Actions": "ActionRegistry LegacyPanelCommands",
    "Services.Compositor": "CompositorInit CompositorService NiriIpcStatus NiriSessionInit",
    "Services.Control": "CustomButtonIPCService HooksService IPCService",
    "Services.Files": "FileChooserMemory FileLabels FilePlaces FileTypes FileVolumes",
    "Services.Hardware": "BatteryService BrightnessService HardwareHealthService TurboService",
    "Services.Keyboard": "BindingsService ClipboardService EmojiService InputMethodBinds InputMethodService KeyboardLayoutService KeydService LockKeysService XremapService",
    "Services.Location": "CalendarService DarkModeService LocationService NightLightService",
    "Services.Location.Calendar": "EvolutionDataServer Khal",
    "Services.Locker": "LockOwnerService LockerService",
    "Services.Media": "AudioService MediaService SpectrumService",
    "Services.Networking": "BluetoothService NetworkService NmState VPNService",
    "Services.Plugins": "PluginInstances PluginLoader Registry Service",
    "Services.Power": "IdleInhibitorService IdleService LogindService PowerProfileService",
    "Services.Session": "InitService SessionHelpers ShellRegistration",
    "Services.System": "FontService HostService NotificationRulesService NotificationService ProgramCheckerService SoundService SystemStatService",
    "Services.Theming": "AppThemeService ColorSchemeService TemplateProcessor TemplateRegistry",
    "Services.UI": "BarService BarWidgetRegistry ControlCenterWidgetRegistry DesktopWidgetRegistry DialogService DockGeometryService EdgeScrollService HotCornersService IconRegistry ImageCacheService ImageDownloads LauncherActionService LauncherProviderRegistry LockScreenRegistry PanelService ScreenZonesService SettingsPanelService SettingsSearchService SetupService TerminalRegistry ToastService TooltipService WallhavenService WallpaperLibrary WallpaperProviderRegistry WallpaperService",
    "Services": "Version",
}.items()}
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


class Refused(Exception):
    def __init__(self, reason, file, root=None):
        self.reason = reason
        self.file = file
        self.root = root


def source_tokens(text, file):
    """Skip text, but retain the code in template interpolations."""
    tokens = []
    line = pos = 0

    def emit(value):
        tokens.append((line, value))

    def advance(end):
        nonlocal pos, line
        line += text.count("\n", pos, end)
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
            code.append((line, value))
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


class Code:
    """Token structure used by the classifiers, without executing any QML."""

    def __init__(self, tokens, file):
        self.tokens = tokens
        self.file = file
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


class Bindings:
    """Nearest lexical binding, separate from the current QML component's IDs."""

    def __init__(self, parent=None, ids=None, ordered=False, initial=None):
        self.parent = parent
        self.ids = ids if ids is not None else parent.ids if parent else {}
        self.ordered = ordered
        self.local = {} if initial is None else initial

    def get(self, name, default):
        scope = self
        while scope:
            if name in scope.local:
                return scope.local[name]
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


class ShellWriteReachability:
    def __init__(self):
        self.units = []
        self.writes = {}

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
        for unit in self.writes:
            if unit in automatic:
                root = unit
                while automatic[root] is not None:
                    root = automatic[root]
                raise Refused("shell-write", unit.file, root)


class Inspector:
    def __init__(self, root, excluded):
        self.root = root.resolve(strict=True)
        # The manifest can carry a cache-busting query on an entry URL. The
        # exclusion applies to its underlying file, not to unrelated surfaces.
        self.excluded = {self.path(self.root, name.split("?", 1)[0], name) for name in excluded}
        self.seen = set()
        self.qml_roots = {}
        self.reachability = ShellWriteReachability()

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

    def inspect_sources(self, code, start, end, values, generated=False):
        parent = (self.root / code.file).parent
        for source in code.source_literals(start, end, values):
            if generated:
                self.inspect_text(source, code.file, base_dir=parent, qml=True)
            elif source:
                path = self.path(parent, source, code.file)
                if path.suffix not in {".qml", ".js", ".mjs"} or not path.is_file():
                    raise Refused("unknown", code.file)
                self.inspect_file(path)

    def inspect_object(self, code, body, origin, values, resolve, owners):
        module, name, members = origin
        if members:
            return
        file = code.file
        if applies(module, name, WINDOW_TYPES):
            raise Refused("window", file)
        if name == "Process" and module in {"", "Quickshell.Io"}:
            raise Refused("process", file)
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
            self.reachability.writes[unit] = None

    def inspect_reference(self, code, start, end, origin, values, resolve, raw_ref, unit):
        module, name, members = origin
        previous, following = code[start - 1], code[end]
        call = end + (following == "?.")
        called = code[call] == "("
        file = code.file
        if name == "Quickshell" and module in {"", "Quickshell"} and members and members[0] == "execDetached":
            raise Refused("process", file)
        if name == "Process" and module in {"", "Quickshell.Io"} and (previous == "new" or called):
            raise Refused("process", file)
        if shell_singleton(module, name) and members:
            rebinds = end == start + 1 and values.binding(code[start]) is not None
            if not rebinds and (previous in {"++", "--", "delete"} or following in ASSIGNMENTS):
                self.reachability.writes[unit] = None
            if called and shell_mutator(module, name, members):
                self.reachability.writes[unit] = None
        if not called:
            return
        if name in {"Object", "Reflect"} and not module and members and members[0] in {
            "assign", "defineProperty", "defineProperties", "deleteProperty", "set", "setPrototypeOf", "freeze", "seal", "preventExtensions",
        }:
            self.inspect_write_target(code, call + 1, values, resolve, unit)
        if not module and name == "globalThis" and members:
            name, *members = members
        if not module and not members and name in {"eval", "Function", "import"}:
            raise Refused("unknown", file)
        operation = members[0] if members else ""
        if ((name == "Qt" and module in {"", "QtQuick", "QtQml"} and operation in {"createComponent", "createQmlObject", "include"})
                or (is_loader_reference(raw_ref, "setSource"))):
            self.inspect_sources(code, call + 1, code.expression_end(call + 1, code.ends[call]),
                                 values, generated=operation == "createQmlObject")

    def inspect_code(self, code, scopes, aliases, qml):
        inline = {code[i + 1] for i, (_, token) in enumerate(code.tokens)
                  if token == "component" and code[i + 2] == ":"}
        values = Bindings()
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
                    self.reachability.writes[owners[start]] = None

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
            if token == "{":
                scope_ends.append(code.ends[i])
                if i in object_bodies:
                    source, ids = object_bodies[i]
                    values = Bindings(values, ids=ids, initial=source.signal_bindings() | code.object_defaults(i))
                    self.inspect_object(code, i, source.origin, values, resolve, owners)
                else:
                    values = Bindings(values, ordered=code.ordered_block(i), initial=function_params.get(i))
            elif token == "function" and WORD.fullmatch(code[i + 1]) and code[i + 2] == "(":
                values.local[code[i + 1]] = {(code[i + 1],)}
                params = code.ends[i + 2]
                function_params[params + 1] = {code[j]: {()} for j in code.level(i + 3, params)
                                               if code[j - 1] in {"(", ","} and WORD.fullmatch(code[j])}
            elif token in {"var", "let", "const", "property"}:
                j = code.declaration_name(i)
                if WORD.fullmatch(code[j]):
                    limit = scope_ends[-1] if scope_ends else len(code.tokens)
                    values.local[code[j]] = (code.binding_value(j + 2, code.expression_end(j + 2, limit), values)
                                             if code[j + 1] in {"=", ":"} else {()})
            if code.grouped_receiver(i):
                inspect_calls(i, grouped=True)
                record_references(i)
            if not WORD.fullmatch(token) or code[i - 1] in {".", "?.", "function"} or code[i + 1] == ":":
                continue
            record_references(i)
            limit = scope_ends[-1] if scope_ends else len(code.tokens)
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
                else:
                    finish = code.expression_end(i + 2, limit)
                    options = code.binding_value(i + 2, finish, values) if assignment == "=" else {()}
                    assignments.setdefault(finish, []).append((values, token, options, ordered))

    def inspect_text(self, text, file, base_dir, qml):
        imports, tokens = split_imports(source_tokens(text, file), file)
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
        self.inspect_code(Code(tokens, file), scopes, aliases, qml)

    def inspect_file(self, path):
        file = path.relative_to(self.root).as_posix()
        if path in self.excluded:
            raise Refused("entry-role", file)
        if path in self.seen:
            return
        self.seen.add(path)
        try:
            self.inspect_text(path.read_text(encoding="utf-8-sig"), file, path.parent, path.suffix == ".qml")
        except (OSError, UnicodeError):
            raise Refused("unknown", file) from None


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
    if module:
        return name in SHELL_SINGLETONS.get(module, ())
    return any(name in names for names in SHELL_SINGLETONS.values())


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
        inspector.reachability.check()
    except Refused as refusal:
        result.update(reason=refusal.reason, file=refusal.file)
    except (OSError, ValueError, RuntimeError, KeyError):
        result.update(reason="unknown", file=entry)
    else:
        result["admitted"] = True
        result["sources"] = sorted(path.relative_to(inspector.root).as_posix()
                                   for path in inspector.seen if path.suffix == ".qml")
    return result


def main(root):
    request = json.load(sys.stdin)
    print(json.dumps(inspect_preview_tree(Path(root), request["entry"], request["excluded"], request["generation"])))


if __name__ == "__main__":
    main(sys.argv[1])
