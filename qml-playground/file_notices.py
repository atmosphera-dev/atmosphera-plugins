"""Standalone source notices; never part of the admission verdict."""

import json
import sys

from preview_admission import Refused, source_tokens


def plugin_api_lines(text, file):
    try:
        tokens = source_tokens(text, file)
    except Refused:
        return []
    result = set()
    for index, (line, token) in enumerate(tokens):
        if token != "pluginApi":
            continue
        if file.endswith(".qml") and index >= 2 and tokens[index - 2][1] == "property":
            continue
        result.add(line + 1)
    return sorted(result)


if __name__ == "__main__":
    sources = json.load(sys.stdin)
    print(json.dumps({file: plugin_api_lines(text, file) for file, text in sources.items()}))
