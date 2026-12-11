#!/usr/bin/env python3
"""Generate value inspector hints and native read data from pinned sources."""

import argparse
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import tarfile


QT_CODE_LICENCE = "LGPL-3.0-only OR GPL-2.0-only OR GPL-3.0-only"
QT_DOCS_LICENCE = "GFDL-1.3-no-invariants-only"
QT_NOTICE = "Copyright (C) The Qt Company Ltd."
QML_BLOCK = re.compile(r"/\*![\s\S]*?\*/")
QT_TYPE = re.compile(r"(?m)^\s*\\qml(?:value)?type\s+(\w+)")
QT_MODULE = re.compile(r"(?m)^\s*\\inqmlmodule\s+([\w.]+)")
# The same inline commands that plain_qdoc handles can start a continuation
# line. Other commands end the brief, as does an empty line.
QT_BRIEF = re.compile(r"(?m)^\s*\\brief\s+([\s\S]+?)(?=\n[ \t]*(?:\n|\\(?!(?:l|c|b|e)\b)[A-Za-z])|\s*\*/)")
QML_ROOT = re.compile(r"^\s*(?:\w+\.)*[A-Z]\w*\s*\{")
QML_COMPONENT = re.compile(r"^\s*component\s+([A-Z]\w*)\s*:")
QS_ELEMENT = re.compile(r"^\s*QML_(?:ELEMENT\b|NAMED_ELEMENT\((\w+)\))", re.M)
CPP_CLASS = re.compile(r"^\s*(?:class|struct)\s+(?:\w+_EXPORT\s+)?(\w+)(?:\s+final\b)?\s*(?::[^;{}]+)?\s*\{", re.M)
CPP_NATIVE_CLASS = re.compile(r"(?:^|[;{}])\s*(?:class|struct)\s+(?:\w+_EXPORT\s+)?(\w+)(?:\s+final\b)?\s*(?::([^;{}]+))?\s*(?=\{)", re.M)
CPP_COMMENT_OR_LITERAL = re.compile(r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
CPP_GETTER = re.compile(r"\b(\w+)\s*::\s*(\w+)\s*\(\s*(?:void\s*)?\)\s*(?:const\s*)?(?:noexcept\s*)?\{")
CPP_MEMBER_CALL = re.compile(r"\b(\w+)\s*\(")
DEFERRED_CALLS = frozenset(("quickBeginDeferred", "quickCompleteDeferred", "qmlExecuteDeferred",
                            "executeDeferred", "completeDeferred", "beginDeferred"))


def cpp_mask(source, literals=False):
    """Erase comments and optionally literals while preserving source offsets."""
    return CPP_COMMENT_OR_LITERAL.sub(
        lambda m: re.sub(r"[^\n]", " ", m[0]) if literals or m[0].startswith("/") else m[0], source)


def cpp_block(source, start, opening="{", closing="}"):
    """Return the offsets of the balanced body at an opening delimiter."""
    depth = 0
    for index in range(start, len(source)):
        if source[index] == opening:
            depth += 1
        elif source[index] == closing:
            depth -= 1
            if not depth:
                return start + 1, index
    return start + 1, len(source)


def cpp_native_classes(source):
    """Collect native properties, aliases of foreign classes, and declared lazy names."""
    text = cpp_mask(source)
    code = cpp_mask(source, literals=True)
    previous_end = 0
    for match in CPP_NATIVE_CLASS.finditer(code):
        # QML registration and Q_PROPERTY belong to the enclosing class only.
        if match.start() < previous_end:
            continue
        start, end = cpp_block(code, match.end())
        previous_end = end
        body = code[start:end]
        properties = {}
        for prop in re.finditer(r"\bQ_PROPERTY\s*(?=\()", body):
            first, last = cpp_block(body, prop.end(), "(", ")")
            declaration = body[first:last]
            names = re.search(r"\b(\w+)\s+(?=READ\b|MEMBER\b|BINDABLE\b)", declaration)
            if names:
                read = re.search(r"\bREAD\s+(\w+)", declaration)
                properties[names[1]] = read[1] if read else None
        info = text[start:end]
        deferred = re.findall(r'Q_CLASSINFO\s*\(\s*"DeferredPropertyNames"\s*,\s*"([^"]*)"\s*\)', info)
        immediate = re.findall(r'Q_CLASSINFO\s*\(\s*"ImmediatePropertyNames"\s*,\s*"([^"]*)"\s*\)', info)
        lazy = {name.strip() for names in deferred for name in names.split(",") if name.strip()}
        if immediate:
            lazy.update(properties.keys() - {name.strip() for names in immediate for name in names.split(",")})
        element = QS_ELEMENT.search(body)
        foreign = re.search(r"\bQML_FOREIGN\s*\(\s*(?:\w+::)*(\w+)\s*\)", body)
        inline_calls = {}
        for method in re.finditer(r"\b(\w+)\s*\(\s*\)\s*(?:const\s*)?(?:noexcept\s*)?\{", body):
            first, last = cpp_block(body, method.end() - 1)
            inline_calls.setdefault(method[1], set()).update(CPP_MEMBER_CALL.findall(body[first:last]))
        yield match[1], {
            "bases": [base.split("::")[-1] for base in re.findall(r"\b(?:public|protected|private)\s+([\w:]+)", match[2] or "")],
            "properties": properties, "lazy": lazy, "calls": inline_calls,
            "qml": (element[1] or match[1]) if element else None, "foreign": foreign[1] if foreign else None,
        }


def cpp_getter_calls(source):
    """Read call names in out-of-line getter and helper bodies, excluding comments and strings."""
    code = cpp_mask(source, literals=True)
    for match in CPP_GETTER.finditer(code):
        start, end = cpp_block(code, match.end() - 1)
        yield match[1], match[2], set(CPP_MEMBER_CALL.findall(code[start:end]))


def native_read_table(sources):
    """Map each exported QML name to known and lazy properties, including bases."""
    classes, calls = {}, {}
    for path, source in sources:
        if path.endswith((".h", ".hpp")):
            for name, facts in cpp_native_classes(source):
                classes.setdefault(name, []).append(facts)
        if path.endswith((".cpp", ".h", ".hpp")):
            for owner, method, names in cpp_getter_calls(source):
                calls.setdefault(owner, {}).setdefault(method, set()).update(names)

    def collect(name, visiting):
        known, lazy = set(), set()
        if name in visiting:
            return known, lazy
        for facts in classes.get(name, ()):
            for base in facts["bases"] + ([facts["foreign"]] if facts["foreign"] else []):
                inherited, blocked = collect(base, visiting | {name})
                known.update(inherited)
                lazy.update(blocked)
            known.update(facts["properties"])
            lazy.update(facts["lazy"])
            graph = calls.get(name, {})
            # Qt controls commonly defer via QQuickFooPrivate::executeX().
            private = calls.get(name + "Private", {})
            blocking_methods = set(DEFERRED_CALLS)
            while True:
                blocked = {method for table in (graph, private, facts["calls"])
                           for method, targets in table.items() if not targets.isdisjoint(blocking_methods)}
                if blocked <= blocking_methods:
                    break
                blocking_methods.update(blocked)
            lazy.update(prop for prop, getter in facts["properties"].items() if getter in blocking_methods)
        return known, lazy

    exports = {}
    for name, definitions in classes.items():
        for facts in definitions:
            if facts["qml"]:
                known, lazy = collect(name, set())
                exports.setdefault(facts["qml"], []).append((known, lazy))
    # A name exported by several modules cannot be disambiguated by spelling
    # alone. Only the common properties are known; any lazy variant blocks it.
    return {name: {"properties": sorted(set.intersection(*(known for known, _ in rows))),
                   "lazy": sorted(set.union(*(lazy for _, lazy in rows)))}
            for name, rows in exports.items()}


def first_sentence(text):
    """Take the first sentence without changing its punctuation or words."""
    text = " ".join(text.split())
    stop = re.search(r"[.!?](?=\s+(?:[A-Z]|`|\")|$)", text)
    return text[:stop.end()] if stop else text


def plain_qdoc(text):
    """Keep the displayed words of inline QDoc links and emphasis."""
    text = re.sub(r"\\l\s*\{[^}]*\}\s*\{([^}]*)\}", r"\1", text)
    text = re.sub(r"\\(?:c|e|b|l)\s*\{([^}]*)\}", r"\1", text)
    text = re.sub(r"\\(?:c|e|b|l)\s+", "", text)
    return " ".join(text.split())


def qt_briefs(source):
    """Read paired type/module/brief directives, one QDoc block at a time."""
    for block in QML_BLOCK.findall(source):
        type_name, module, brief = (pattern.search(block) for pattern in (QT_TYPE, QT_MODULE, QT_BRIEF))
        if type_name and module and brief:
            text = first_sentence(plain_qdoc(brief[1]))
            if text and not re.search(r"\\[A-Za-z]", text):
                yield f"qt:{module[1]}/{type_name[1]}", text


def quickshell_briefs(source):
    """Use the nearest doc block on each QML-exported C++ class."""
    classes = list(CPP_CLASS.finditer(source))
    for i, match in enumerate(classes):
        stop = classes[i + 1].start() if i + 1 < len(classes) else len(source)
        element = QS_ELEMENT.search(source, match.end(), stop)
        if not element:
            continue
        lines = []
        for line in reversed(source[:match.start()].rstrip().splitlines()):
            doc = re.fullmatch(r"\s*///(!?)[ \t]*(.*)", line)
            if not doc:
                break
            lines.append((doc[1], doc[2]))
        lines.reverse()
        text = next((text for bang, text in lines if bang and text), "") or first_sentence(" ".join(text for _, text in lines))
        text = re.sub(r"@@(?:\w+\.)?(\w+)", r"\1", text)
        if text:
            yield f"quickshell:{element[1] or match[1]}", text


def shell_header_hint(path, source):
    """Read only adjacent line comments at the root or an inline declaration."""
    comments = []
    found_root = False
    for line in source.splitlines():
        content = line.strip()
        if content.startswith("//"):
            comment = content[2:].strip()
            if comment.startswith(("SPDX-", "Copyright")):
                comments.clear()
            else:
                comments.append(comment)
            continue
        component = QML_COMPONENT.match(line)
        name = component[1] if component else None
        if not found_root and QML_ROOT.match(line):
            found_root = True
            name = PurePosixPath(path).stem
        if name and comments:
            text = first_sentence(" ".join(comments))
            if text:
                yield f"shell:{name}", text
        comments.clear()


def git(repository, *args):
    return subprocess.check_output(["git", "-C", str(repository), *args])


def archive_sources(repository, ref, paths, suffixes):
    """Read blobs from the pin, independent of the clone's working tree."""
    with subprocess.Popen(["git", "-C", str(repository), "archive", ref, "--", *paths], stdout=subprocess.PIPE) as archive:
        with tarfile.open(fileobj=archive.stdout, mode="r|") as stream:
            for entry in stream:
                if entry.isfile() and entry.name.endswith(suffixes):
                    yield entry.name, stream.extractfile(entry).read().decode("utf-8-sig")
        if archive.wait():
            raise ValueError(f"Cannot archive {ref} from {repository}")


def qt_hint_tables(sources):
    code, docs = {}, {}
    for path, source in sources:
        for key, text in qt_briefs(source):
            target, licence = (docs, QT_DOCS_LICENCE) if path.endswith(".qdoc") else (code, QT_CODE_LICENCE)
            if "SPDX-License-Identifier:" in source and licence not in source:
                continue  # Never assign a licence contrary to the source header.
            target.setdefault(key, {"text": text, "file": path, "licence": licence})
    return code, docs


def render(refs, hints, notices, licence=None):
    table = {"format": 1, "refs": refs, "notices": notices, "hints": hints}
    if licence:
        table["licence"] = licence
    return (json.dumps(table, sort_keys=True, ensure_ascii=False, indent=2) + "\n").encode()


def generate(plugin, qtdeclarative, quickshell, shell):
    pins = plugin.parent / ".github"
    refs = {key: (pins / f"{name}-ref").read_text().strip() for key, name in (
        ("qt", "qt"), ("quickshell", "quickshell"), ("shell", "atmosphera"))}
    code, docs = qt_hint_tables(archive_sources(qtdeclarative, refs["qt"], ["src"], (".cpp", ".qdoc")))
    native_suffixes = (".cpp", ".h", ".hpp")
    native = {origin + "-" + name: facts
              for origin, repo in (("qt", qtdeclarative), ("quickshell", quickshell))
              for name, facts in native_read_table(archive_sources(repo, refs[origin], ["src"], native_suffixes)).items()}
    hints = json.loads((plugin / "type_hints_js.json").read_text(encoding="utf-8"))
    hints.update(code)
    for path, source in archive_sources(quickshell, refs["quickshell"], ["src"], (".hpp",)):
        for key, text in quickshell_briefs(source):
            hints.setdefault(key, {"text": text, "file": path})
    shell_paths = [path for path in git(shell, "ls-tree", "-r", "--name-only", "-z", refs["shell"]).decode().split("\0")
                   if path.endswith(".qml")]
    ambiguous = set()
    for path, source in archive_sources(shell, refs["shell"], shell_paths, (".qml",)):
        for key, text in shell_header_hint(path, source):
            if key in hints and hints[key]["file"] != path:
                ambiguous.add(key)
            hints.setdefault(key, {"text": text, "file": path})
    for key in ambiguous:
        del hints[key]
    return {
        "type_hints.json": render(refs, hints, {"qt": f"{QT_NOTICE} {QT_CODE_LICENCE}",
                                                 "quickshell": "Copyright the Quickshell contributors. LGPL-3.0",
                                                 "shell": "Atmosphera, GPL-3.0"}),
        "type_hints.qt-docs.json": render(refs, docs, {"qt": QT_NOTICE}, QT_DOCS_LICENCE),
        "lazy_properties.json": (json.dumps({"format": 1, "refs": refs, "types": native}, sort_keys=True, indent=2) + "\n").encode(),
        "GFDL-1.3.txt": git(qtdeclarative, "show", f"{refs['qt']}:LICENSES/{QT_DOCS_LICENCE}.txt"),
    }


def write_outputs(output, outputs, check):
    if check:
        return [name for name, data in outputs.items() if not (output / name).is_file() or (output / name).read_bytes() != data]
    for name, data in outputs.items():
        (output / name).write_bytes(data)
    return []


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("qtdeclarative", "quickshell", "shell"):
        parser.add_argument(f"--{name}", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, help="write or check the generated files here (default: plugin directory)")
    parser.add_argument("--check", action="store_true", help="fail if the pinned output differs, without writing")
    args = parser.parse_args()
    plugin = Path(__file__).resolve().parent
    outputs = generate(plugin, args.qtdeclarative, args.quickshell, args.shell)
    different = write_outputs(args.output_dir or plugin, outputs, args.check)
    if different:
        parser.error("pinned inspector data differs: " + ", ".join(different))


if __name__ == "__main__":
    main()
