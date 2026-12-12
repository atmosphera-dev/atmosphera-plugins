#!/usr/bin/env python3
"""Generate Playground service effects from the plugin repository's shell pin."""

import argparse
from collections import defaultdict, deque
from dataclasses import dataclass, field
from io import BytesIO
import json
from pathlib import Path, PurePosixPath
import posixpath
import re
import subprocess
import tarfile

from preview_admission import (
    ASSIGNMENTS, CALL_RESULT, COLLECTION_WRITES, NATIVE_EFFECTS, WORD, Bindings, Code, Refused, classify_functions,
    declaration_key, exposed_scripts, function_sites, reflection_hazards, script_imports, source_tokens, split_imports,
)


SINGLETON_PRAGMA = re.compile(r"^[ \t]*pragma[ \t]+Singleton\b", re.M)
RELEASE = re.compile(r"v((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))\Z")


@dataclass
class Object:
    type: object
    fields: dict = field(default_factory=lambda: defaultdict(set))
    methods: dict = field(default_factory=dict)
    signals: set = field(default_factory=set)
    returns: dict = field(default_factory=lambda: defaultdict(set))


def method_body(code, start, limit):
    params = code.ends[start + 2]
    for body in code.level(params + 1, limit):
        if code[body] == "{":
            return body, {code[i]: {()} for i in code.level(start + 3, params)
                          if code[i - 1] in {"(", ","} and WORD.fullmatch(code[i])}
    raise ValueError(f"No function body in {code.file}:{code.tokens[start][0]}")


class Document:
    def __init__(self, path, text):
        self.path = path
        self.singleton = bool(SINGLETON_PRAGMA.search(text))
        self.imports, tokens = split_imports(source_tokens(text, path), path)
        self.code = Code(tokens, path)
        self.bodies = self.code.qml_objects(lambda ref: ("", ref[-1], ()), lambda _: ())
        self.root = min(self.bodies)

    def types(self, ref, documents):
        """Resolve inline object types and imported singletons in this file."""
        name = ref[-1]
        for module, alias in reversed(self.imports):
            if (len(ref) > 1 and ref[0] != alias) or (len(ref) == 1 and alias):
                continue
            if module.startswith(('"', "'")):
                directory = posixpath.join(posixpath.dirname(self.path), module[1:-1])
            elif module.startswith("qs."):
                directory = module[3:].replace(".", "/")
            else:
                qualified = f"{module}.{name}"
                if qualified in NATIVE_EFFECTS or (name in {"Component", "Loader"} and module in {"QtQuick", "QtQml"}):
                    return qualified
                continue
            child = documents.get(posixpath.normpath(posixpath.join(directory, name + ".qml")))
            if child:
                return child.path, child.root
        if len(ref) == 1:
            child = documents.get(posixpath.join(posixpath.dirname(self.path), name + ".qml"))
            if child:
                return child.path, child.root
        return None


def bare_receiver(key, name):
    return {(key, name)}


def object_values(doc, body, objects, globals_, ids):
    """Component IDs, outer root state and the current object's declarations."""
    key = doc.path, body
    root = doc.path, doc.root
    owners = [root, key] if body != doc.root else [root]
    values = dict(globals_)
    for owner in owners:
        obj = objects[owner]
        for name in obj.fields.keys() | obj.methods.keys() | obj.signals:
            values[name] = bare_receiver(owner, name)
    for scope in reversed(doc.bodies[body][1].maps):
        values.update(ids[id(scope)])
    return values


def imported_values(doc, documents):
    values = {}
    for path, child in documents.items():
        name = PurePosixPath(path).stem
        identity = (path, child.root)
        if child.singleton and name not in values and doc.types((name,), documents) == identity:
            values[name] = {(identity,)}
    for module, alias in doc.imports:
        names = [name[len(module) + 1:] for name in NATIVE_EFFECTS if name.rpartition(".")[0] == module]
        for name in names:
            values.setdefault(alias or name, {(("import", module),)} if alias else {(f"{module}.{name}",)})
        if alias and module.startswith("qs."):
            values.setdefault(alias, {(("import", module),)})
    return values


def receiver_values(code, start, stop, values):
    """Keep explicit receivers on either side of a fallback expression."""
    options = set()
    for i in code.level(start, stop):
        if code[i] in {"||", "??"}:
            options.update(code.value(start, i, values, calls=True))
            start = i + 1
    return options | code.value(start, stop, values, calls=True)


def references(code, first, stop, initial, closures=()):
    """Walk a JS body, resolving local aliases without treating locals as state."""
    values = Bindings(ids=initial)
    scope_ends = []
    parameters = {}
    skip = first
    for i in range(first, stop):
        if i < skip:
            continue
        while scope_ends and scope_ends[-1] == i:
            scope_ends.pop()
            values = values.parent
        token = code[i]
        if token == "function":
            named = WORD.fullmatch(code[i + 1]) and code[i + 2] == "("
            if named or code[i + 1] == "(":
                body, params = method_body(code, i if named else i - 1, stop)
                if body in closures:
                    skip = code.ends[body] + 1
                    continue
                if named:
                    values.local[code[i + 1]] = {()}
                parameters[body] = params
        elif token == "{":
            scope_ends.append(code.ends[i])
            params = parameters.get(i)
            if code[i - 1] == "=>":
                start = code.starts.get(i - 2)
                params = ({code[j]: {()} for j in code.level(start + 1, i - 2)
                           if WORD.fullmatch(code[j])} if start is not None
                          else {code[i - 2]: {()}})
            if code[i - 1] == ")" and code[code.starts[i - 1] - 1] == "catch":
                params = {code[code.starts[i - 1] + 1]: {()}}
            values = Bindings(values, initial=params)
        elif token in {"let", "const", "var"} and WORD.fullmatch(code[i + 1]):
            limit = scope_ends[-1] if scope_ends else stop
            name = code[i + 1]
            values.local[name] = (receiver_values(code, i + 3, code.expression_end(i + 3, limit), values)
                                  if code[i + 2] == "=" else {()})
        if not WORD.fullmatch(token) or code[i - 1] in {".", "?.", "function"} or code[i + 1] == ":":
            continue
        refs, end = code.references(i, values)
        returned, after = code.references(i, values, calls=True)
        for paths, end_of_reference in ((refs, end), (returned if after != end else (), after)):
            for ref in paths:
                if ref[0] in initial or isinstance(ref[0], tuple) or ref[0] not in {token, "null", "undefined"}:
                    if end_of_reference > i + 1 or values.binding(token) is None:
                        yield i, end_of_reference, ref, values


def targets(ref, objects, trail=frozenset()):
    """Follow only declared receiver edges, never unrelated same-named methods."""
    if not ref:
        return
    yield ref
    if len(ref) == 1 or ref[0] not in objects:
        return
    key, member, *tail = ref
    if (key, member) in trail:
        return
    trail = trail | {(key, member)}
    obj = objects[key]
    if tail and tail[0] is CALL_RESULT:
        for result in obj.returns.get(member, ()):
            yield from targets((result, *tail[1:]), objects, trail)
    for edge in obj.fields.get(member, ()):
        yield from targets(edge + tuple(tail), objects, trail)
    if obj.type in objects:
        yield from targets((obj.type, member, *tail), objects, trail)


def assigned(code, i, end):
    return code[end] in ASSIGNMENTS or code[i - 1] in {"++", "--", "delete"}


def object_graph(documents):
    objects = {}
    for doc in documents.values():
        code = doc.code
        for body in doc.bodies:
            ref, _ = code.object_type(next(i for i in range(body - 1, -1, -2) if code[i - 1] != "."))
            obj = objects[doc.path, body] = Object(doc.types(ref, documents))
            for i in code.level(body + 1, code.ends[body]):
                if code[i] == "property":
                    obj.fields[code[code.declaration_name(i)]]
                if code[i] == "signal":
                    obj.signals.add(code[i + 1])
                if code[i] == "function" and WORD.fullmatch(code[i + 1]) and code[i + 2] == "(":
                    obj.methods[code[i + 1]] = method_body(code, i, code.ends[body])
    environments = {}
    for doc in documents.values():
        globals_ = imported_values(doc, documents)
        ids = defaultdict(dict)
        for body, (_, scope) in doc.bodies.items():
            for name, start, end in doc.code.bindings(body):
                if name == "id" and start + 1 == end:
                    ids[id(scope.maps[0])][doc.code[start]] = {((doc.path, body),)}
        for body in doc.bodies:
            key = doc.path, body
            environments[key] = object_values(doc, body, objects, globals_, ids)
            collect_receivers(doc, body, environments[key], objects, documents)
    return objects, environments


def collect_receivers(doc, body, initial, objects, documents):
    code = doc.code
    key = doc.path, body
    obj = objects[key]
    loader = obj.type in {"QtQuick.Loader", "QtQml.Loader"}
    if loader:
        initial["item"] = bare_receiver(key, "item")
        obj.fields["item"].add((key, "sourceComponent", "<content>"))
    if obj.type in {"QtQuick.Component", "QtQml.Component"}:
        for i in code.level(body + 1, code.ends[body]):
            _, child = code.object_type(i)
            if child in doc.bodies and code[child] == "{":
                obj.fields["<content>"].add(((doc.path, child),))
    for name, start, end in code.bindings(body):
        if name in obj.fields or loader and name == "sourceComponent":
            obj.fields[name].update(ref for ref in code.value(start, end, initial) if isinstance(ref, tuple) and ref)
        if loader and name == "source":
            for literal in code.value(start, end, initial):
                if isinstance(literal, str):
                    child = documents.get(posixpath.normpath(posixpath.join(posixpath.dirname(doc.path), literal)))
                    if child:
                        obj.fields["item"].add(((child.path, child.root),))
        if name.startswith("on") and code[start] == "{":
            collect_assignments(code, start + 1, code.ends[start], initial, objects)
        elif name.startswith("on"):
            collect_assignments(code, start, end, initial, objects)
    for start, params in obj.methods.values():
        collect_assignments(code, start + 1, code.ends[start], initial | params, objects)


def collect_assignments(code, start, stop, initial, objects):
    for _, end, lhs, values in references(code, start, stop, initial):
        if len(lhs) != 2 or lhs[0] not in objects or code[end] != "=":
            continue
        limit = code.expression_end(end + 1, stop)
        for ref in code.value(end + 1, limit, values):
            if isinstance(ref, tuple) and ref and isinstance(ref[0], tuple):
                objects[lhs[0]].fields[lhs[1]].add(ref)


def index_closures(doc, objects):
    """Separate literal return-object methods and their named lexical helpers."""
    code = doc.code
    contexts = {}
    for key in ((doc.path, body) for body in doc.bodies):
        obj = objects[key]
        for factory, (body, _) in obj.methods.items():
            span = tuple(code.level(body + 1, code.ends[body]))
            returned = []
            for i in span:
                if code[i] != "return" or code[i + 1] != "{":
                    continue
                result = doc.path, i + 1
                members = Object(None)
                for j in code.level(i + 2, code.ends[i + 1]):
                    if WORD.fullmatch(code[j]) and code[j + 1] == ":" and code[j + 2] == "function" and code[j + 3] == "(":
                        members.methods[code[j]] = method_body(code, j + 1, code.ends[i + 1])
                if members.methods:
                    objects[result] = members
                    obj.returns[factory].add(result)
                    returned.append(result)
            if not returned:
                continue
            helpers = doc.path, body
            objects[helpers] = Object(None)
            for i in span:
                if code[i] == "function" and code[i - 1] not in {"=", ":", "return"} and WORD.fullmatch(code[i + 1]) and code[i + 2] == "(":
                    objects[helpers].methods[code[i + 1]] = method_body(code, i, code.ends[body])
            locals_ = {name: bare_receiver(helpers, name) for name in objects[helpers].methods}
            children = {closure for node in returned + [helpers] for closure, _ in objects[node].methods.values()}
            contexts[key, factory] = key, locals_, children
            for node in returned + [helpers]:
                for member in objects[node].methods:
                    contexts[node, member] = key, locals_, ()
    return contexts


def script_bindings(path, imports, scripts):
    return {alias: {(("script", target),)} for alias, target in script_imports(path, imports).items()
            if target in scripts}


def call_arguments(code, start, values):
    end = code.ends[start]
    first = start + 1
    for i in code.level(first, end):
        if code[i] == ",":
            yield receiver_values(code, first, i, values)
            first = i + 1
    if first < end:
        yield receiver_values(code, first, end, values)


def script_parameter_writes(scripts):
    """Summarize writes through formal parameters, including direct forwarding."""
    writes = defaultdict(set)
    callers = defaultdict(list)
    for path, text in scripts.items():
        try:
            imports, tokens = split_imports(source_tokens(text, path), path)
            code = Code(tokens, path)
            sites = function_sites(code, imports, {}, False)
        except Refused:
            continue  # The lexical graph only models statically resolved scripts.
        initial = script_bindings(path, imports, scripts)
        initial.update({key[len(path) + 1:]: {(("script", path), key[len(path) + 1:])} for key in sites})
        for key, site in sites.items():
            identity = path, key[len(path) + 1:]
            params_end = code.ends[site.start + 2]
            params = [code[i] for i in range(site.start + 3, params_end, 2)]
            if any(not WORD.fullmatch(name) for name in params) or any(
                code[i] != "," for i in range(site.start + 4, params_end, 2)
            ):
                continue  # Do not guess positions for default, rest or destructured parameters.
            bound = initial | {name: {(("param", i),)} for i, name in enumerate(params)}
            body = code.starts[site.limit - 1]
            for i, end, ref, values in references(code, body + 1, site.limit - 1, bound):
                owner, *members = ref
                start = end + (code[end] == "?.")
                if not isinstance(owner, tuple):
                    continue
                if owner[0] == "param" and members and (assigned(code, i, end) or
                        code[start] == "(" and members[-1] in COLLECTION_WRITES):
                    writes[identity].add(owner[1])
                elif owner[0] == "script" and len(members) == 1 and code[start] == "(":
                    for arg, refs in enumerate(call_arguments(code, start, values)):
                        for target in refs:
                            if isinstance(target, tuple) and target and isinstance(target[0], tuple) and target[0][0] == "param":
                                callers[(owner[1], members[0]), arg].append((identity, target[0][1]))
    pending = deque((identity, index) for identity, indices in writes.items() for index in indices)
    while pending:
        for caller, index in callers[pending.popleft()]:
            if index not in writes[caller]:
                writes[caller].add(index)
                pending.append((caller, index))
    return writes


def effects_for_method(doc, body, params, objects, documents, initial, closures, script_writes):
    code = doc.code
    for i, end, ref, values in references(code, body + 1, code.ends[body], initial | params, closures):
        if isinstance(ref[0], tuple) and ref[0][0] == "script":
            start = end + (code[end] == "?.")
            if len(ref) == 2 and code[start] == "(":
                indices = script_writes.get((ref[0][1], ref[1]), ())
                if any(index in indices and any(isinstance(arg, tuple) and arg and arg[0] in objects for arg in args)
                       for index, args in enumerate(call_arguments(code, start, values))):
                    yield None
            continue
        if isinstance(ref[0], tuple) and ref[0][0] == "import" and len(ref) > 1 and ref[1]:
            module = ref[0][1]
            alias = next(alias for target, alias in doc.imports if target == module and alias)
            origin = doc.types((alias, ref[1]), documents)
            if origin is None:
                continue
            ref = (origin, *ref[2:])
        for target in targets(ref, objects):
            receiver, *members = target
            if not members:
                continue
            owned = receiver in objects
            if (owned or receiver in NATIVE_EFFECTS) and assigned(code, i, end):
                yield None
            if code[end + (code[end] == "?.")] != "(":
                continue
            method = members[-1]
            if owned and len(members) == 1 and method in objects[receiver].methods:
                yield receiver, method
            elif (owned and len(members) == 1 and method in objects[receiver].signals
                  or owned and len(members) > 1 and method in COLLECTION_WRITES
                  or len(members) == 1 and method in NATIVE_EFFECTS.get(objects[receiver].type if owned else receiver, ())):
                yield None


def revision_effect_tables(sources, function_writes=None):
    documents = {path: Document(path, text) for path, text in sorted(sources.items())
                 if path.startswith(("Commons/", "Services/")) and path.endswith(".qml")}
    scripts = {path: text for path, text in sources.items() if path.endswith((".js", ".mjs"))}
    script_writes = script_parameter_writes(scripts)
    objects, environments = object_graph(documents)
    imported_scripts = {doc.path: script_bindings(doc.path, doc.imports, scripts) for doc in documents.values()}
    contexts = {}
    for doc in documents.values():
        contexts.update(index_closures(doc, objects))
    callers = defaultdict(set)
    mutators = set()
    for key, obj in objects.items():
        for name, (body, params) in obj.methods.items():
            method = key, name
            owner, locals_, closures = contexts.get(method, (key, {}, ()))
            initial = imported_scripts[key[0]] | environments[owner] | locals_
            for callee in effects_for_method(documents[key[0]], body, params, objects, documents,
                                              initial, closures, script_writes):
                if callee is None:
                    mutators.add(method)
                else:
                    callers[callee].add(method)
    queue = deque(mutators)
    while queue:
        for method in callers[queue.popleft()] - mutators:
            mutators.add(method)
            queue.append(method)
    if function_writes is not None:
        for (file, body), method in mutators:
            code = documents[file].code
            if body not in code.object_starts:
                continue  # The old admission table also indexes JS return objects and closures.
            token = code.tokens[code.object_starts[body]]
            function_writes.add(f"{declaration_key(file, token[0] + 1, token.column)}.{method}")
    result = defaultdict(dict)
    returned = defaultdict(dict)
    for doc in documents.values():
        if doc.singleton and doc.path.startswith("Services/"):
            name = PurePosixPath(doc.path)
            module = "qs." + ".".join(name.parent.parts)
            key = doc.path, doc.root
            result[module][name.stem] = sorted(method for method in objects[key].methods if (key, method) in mutators)
            for factory, nodes in sorted(objects[key].returns.items()):
                methods = sorted({method for node in nodes for method in objects[node].methods if (node, method) in mutators})
                if methods:
                    returned[module].setdefault(name.stem, {})[factory] = methods
    return result, returned


def effect_tables(sources, function_writes=None, supported_sources=()):
    """Union effects by public identity; source-location receipts stay at the pin."""
    services, returned = revision_effect_tables(sources, function_writes)
    include_singleton_inventory(services, (sources,))
    for release in supported_sources:
        older_services, older_returned = revision_effect_tables(release)
        include_singleton_inventory(services, (release,))
        for module, singletons in older_services.items():
            for name, methods in singletons.items():
                services[module][name] = sorted(set(services[module][name]).union(methods))
        for module, singletons in older_returned.items():
            for name, factories in singletons.items():
                receiver = returned[module].setdefault(name, {})
                for factory, methods in factories.items():
                    receiver[factory] = sorted(set(receiver.get(factory, ())).union(methods))
    return services, returned


def service_effects(sources):
    return effect_tables(sources)[0]


def function_receipts(sources, known_changes=()):
    """Index pinned shell functions and reflection hazards, not live objects."""
    reflections = {}
    owners = {}
    sites = {}
    exposed = set()
    for file, text in sorted(sources.items()):
        try:
            tokens = source_tokens(text.replace("\r\n", "\n").replace("\r", "\n"), file)
            reflections[file] = not reflection_hazards(tokens)
            imports, tokens = split_imports(tokens, file)
            code = Code(tokens, file)
            exposed.update(exposed_scripts(code, imports))
            qml = file.endswith(".qml")
            objects = code.qml_objects(lambda ref: ("", ref[-1], ()), lambda _: ()) if qml else {}
            for key, site in function_sites(code, imports, objects, qml).items():
                sites[key] = site
                owners[key] = file
        except Refused:
            reflections[file] = False
    functions = defaultdict(dict)
    for key, effect in classify_functions(sites, known_changes=known_changes, exposed=exposed).items():
        file = owners[key]
        functions[file][key[len(file) + 1:]] = effect
    return functions, reflections


def include_singleton_inventory(services, source_trees):
    """Union declarations without changing the pin's inferred service effects."""
    for sources in source_trees:
        for path, text in sources.items():
            if path.startswith(("Commons/", "Services/")) and SINGLETON_PRAGMA.search(text):
                name = PurePosixPath(path)
                module = "qs." + ".".join(name.parent.parts)
                services.setdefault(module, {}).setdefault(name.stem, [])


def version_tuple(version):
    return tuple(map(int, version.split(".")))


def supported_release_refs(git, pin, minimum):
    """Use Atmosphera's version-matched release tags reachable from the pin."""
    floor_tag = "v" + minimum
    if not RELEASE.fullmatch(floor_tag):
        raise ValueError(f"invalid Playground minimum shell version: {minimum}")
    if git("rev-parse", "--is-shallow-repository").strip() != b"false":
        raise ValueError("fetch complete Atmosphera history and release tags")
    releases = {}
    floor = version_tuple(minimum)
    for tag in git("tag", "--merged", pin, "--list", "v*").decode().splitlines():
        match = RELEASE.fullmatch(tag)
        if not match or version_tuple(match[1]) < floor:
            continue
        ref = f"refs/tags/{tag}"
        marker = git("show", f"{ref}:VERSION", optional=True)
        if marker is not None and marker.strip() == match[1].encode():
            releases[version_tuple(match[1])] = ref
    if floor not in releases:
        raise ValueError(f"required Atmosphera release {floor_tag} was not found in the pin's history; fetch release tags")
    return [releases[key] for key in sorted(releases)]


def pinned_sources(archive, suffixes=(".qml",)):
    with tarfile.open(fileobj=BytesIO(archive), mode="r:") as tar:
        return {entry.name: tar.extractfile(entry).read().decode("utf-8-sig")
                for entry in tar if entry.isfile() and entry.name.endswith(suffixes)}


def source_paths(tree, suffixes):
    return [path for path in tree.decode().split("\0") if path.endswith(suffixes)]


def render(pin, services, returned, functions, reflections):
    def table(entries):
        return ",\n".join(f"    {json.dumps(module)}: {{\n" + ",\n".join(
            f"      {json.dumps(name)}: {json.dumps(methods, sort_keys=True)}" for name, methods in sorted(singletons.items())
        ) + "\n    }" for module, singletons in sorted(entries.items()))
    function_rows = ",\n".join(f"    {json.dumps(file)}: {json.dumps(rows, sort_keys=True)}" for file, rows in sorted(functions.items()))
    reflection_rows = ",\n".join(f"    {json.dumps(file)}: {json.dumps(flag)}" for file, flag in sorted(reflections.items()))
    return ('{\n  "shell_ref": ' + json.dumps(pin) + ',\n  "services": {\n' + table(services)
            + '\n  },\n  "returned": {\n' + table(returned) + '\n  },\n  "functions": {\n' + function_rows
            + '\n  },\n  "reflectionSafe": {\n' + reflection_rows + '\n  }\n}\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shell_source", type=Path, help="Atmosphera Git repository with release tags and full history")
    parser.add_argument("--check", action="store_true", help="check the installed table instead of writing to stdout")
    args = parser.parse_args()
    plugin = Path(__file__).resolve().parent
    pin = (plugin.parent / ".github/atmosphera-ref").read_text().strip()
    minimum = json.loads((plugin / "manifest.json").read_text())["minAtmospheraVersion"]
    shell_source = args.shell_source

    def git(*args, optional=False):
        result = subprocess.run(["git", "-C", str(shell_source), *args], capture_output=True)
        if result.returncode:
            if optional:
                return None
            raise ValueError(result.stderr.decode().strip())
        return result.stdout

    try:
        releases = supported_release_refs(git, pin, minimum)
        suffixes = (".qml", ".js", ".mjs")
        def read_sources(ref):
            paths = source_paths(git("ls-tree", "-r", "--name-only", "-z", ref), suffixes)
            return pinned_sources(git("archive", ref, "--", *paths), suffixes)

        pinned = read_sources(pin)
        release_sources = (read_sources(ref) for ref in releases if git("rev-parse", f"{ref}^{{commit}}").decode().strip() != pin)
        function_writes = set()
        services, returned = effect_tables(pinned, function_writes, release_sources)
        functions, reflections = function_receipts(pinned, function_writes)
    except ValueError as exc:
        parser.error(str(exc))
    output = render(pin, services, returned, functions, reflections)
    if args.check:
        if (plugin / "service_effects.json").read_bytes() != output.encode():
            parser.error("service_effects.json differs from the pinned shell")
    else:
        print(output, end="")


if __name__ == "__main__":
    main()
