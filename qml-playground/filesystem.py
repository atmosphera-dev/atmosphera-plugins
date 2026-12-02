"""Filesystem-only operations. Git is invoked directly by QML Process."""

import json
import os
import stat
import sys
import tempfile
from pathlib import Path


def edit_path(root, rel):
    parts = rel.split("/")
    if any(part in ("", ".", "..") or part.lower() == ".git" for part in parts):
        raise ValueError("Expected a relative plugin file path")
    path = root.joinpath(*parts)
    if root.is_symlink() or any(root.joinpath(*parts[:i]).is_symlink() for i in range(1, len(parts) + 1)):
        raise ValueError("Cannot edit through a symlink")
    return path


def replace(path, text):
    if not isinstance(text, str):
        raise ValueError("Expected text")
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o644
    if path.exists() and not path.is_file():
        raise ValueError("Expected a regular file")
    fd, temp = tempfile.mkstemp(prefix=".playground-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as output:
            os.fchmod(output.fileno(), mode)
            output.write(text)
        os.replace(temp, path)
    finally:
        Path(temp).unlink(missing_ok=True)


def main(op, folder, rel=""):
    root = Path(folder)
    if op == "mkdir":
        root.mkdir(mode=0o700, parents=True, exist_ok=True)
    elif op == "stage":
        print(tempfile.mkdtemp(prefix="snapshot-", dir=root))
    elif op == "rmdir":
        try:
            root.rmdir()
        except FileNotFoundError:
            pass
    elif op == "unlink":
        root.unlink(missing_ok=True)
    elif op == "sequence":
        # Never reuse a QML URL, not even after unforking and reforking.
        number = int(root.read_text()) + 1 if root.exists() else 1
        replace(root, str(number))
        print(number)
    elif op == "read":
        path = edit_path(root, rel)
        if not path.is_file():
            raise ValueError("Expected a regular file")
        print(json.dumps(path.read_bytes().decode("utf-8")))
    elif op == "write":
        replace(edit_path(root, rel), json.load(sys.stdin))
    else:
        raise ValueError("Unknown filesystem operation")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
