"""Filesystem-only operations. Git is invoked directly by QML Process."""

import hashlib
import json
import os
import re
import shutil
import stat
import sys
import tempfile
from uuid import uuid4
from pathlib import Path


def edit_path(root, rel):
    parts = rel.split("/")
    if "\0" in rel or any(part.lower() in ("", ".", "..", ".git") for part in parts):
        raise ValueError("Expected a relative plugin file path")
    path = root.joinpath(*parts)
    chain = [root.joinpath(*parts[:i]) for i in range(len(parts) + 1)]
    if any(part.is_symlink() for part in chain):
        raise ValueError("Cannot edit through a symlink")
    if any(part.exists() and not part.is_dir() for part in chain[:-1]):
        raise ValueError("Expected a plugin directory")
    return path


def regular_or_missing(path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(info.st_mode):
        raise ValueError("Expected a regular file")
    return info


def sync_dir(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def durable_mkdir(path):
    if path.is_dir():
        return
    durable_mkdir(path.parent)
    path.mkdir(mode=0o700, exist_ok=True)
    sync_dir(path.parent)


def replace(path, text, durable=False):
    if not isinstance(text, str):
        raise ValueError("Expected text")
    info = regular_or_missing(path)
    mode = stat.S_IMODE(info.st_mode) if info else 0o600 if durable else 0o644
    fd, temp = tempfile.mkstemp(prefix=".playground-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as output:
            os.fchmod(output.fileno(), mode)
            output.write(text)
            if durable:
                output.flush()
                os.fsync(output.fileno())
        os.replace(temp, path)
        if durable:
            sync_dir(path.parent)
    finally:
        Path(temp).unlink(missing_ok=True)


def open_user_parent(path):
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    parent = os.open(path.anchor, flags)
    try:
        for part in path.parts[1:]:
            child = os.open(part, flags, dir_fd=parent)
            os.close(parent)
            parent = child
        return parent
    except BaseException:
        os.close(parent)
        raise


def read_user_bytes(parent, name):
    try:
        fd = os.open(name or ".", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
    except FileNotFoundError:
        return None
    with os.fdopen(fd, "rb") as source:
        if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
            raise ValueError("Expected a regular file")
        return source.read()


def file_digest(content):
    return hashlib.sha256(content).hexdigest() if content is not None else None


def nearest_existing_directory(path):
    while path != path.parent and not path.is_dir():
        path = path.parent
    return path


def user_file_watch_directories(folders):
    watched = {}
    for path in folders:
        nearest = nearest_existing_directory(path)
        watched[nearest] = None
        # FileView reports directory events only for watch targets that still
        # exist. Also watch the containing directory when the parent can vanish.
        if nearest == path:
            watched[nearest.parent] = None
    return list(watched)


def user_file_snapshot(path):
    try:
        parent = open_user_parent(path.parent)
    except FileNotFoundError:
        return {"hash": None, "content": None}
    try:
        content = read_user_bytes(parent, path.name)
        return {"hash": file_digest(content), "content": content.decode("utf-8") if content is not None else None}
    finally:
        os.close(parent)


_UNCHECKED = object()


class UserFileChanged(ValueError):
    """The guarded write did not reach the replacement step."""


def at_stat(parent, name):
    try:
        return os.stat(name, dir_fd=parent, follow_symlinks=False)
    except FileNotFoundError:
        return None


def check_user_destination(path, target, parent, before):
    if Path(path).resolve() != target:
        raise UserFileChanged("The file destination changed")
    latest_parent = open_user_parent(target.parent)
    try:
        if not os.path.samestat(os.fstat(parent), os.fstat(latest_parent)):
            raise UserFileChanged("The file destination changed")
        if before is not _UNCHECKED and file_digest(read_user_bytes(parent, target.name)) != before:
            raise UserFileChanged("The file changed on disk")
    finally:
        os.close(latest_parent)


def write_user_file(path, content, expected=None, before=_UNCHECKED):
    target = Path(path).resolve()
    if expected is not None and target != expected:
        raise UserFileChanged("The file destination changed")
    parent = open_user_parent(target.parent)
    try:
        info = at_stat(parent, target.name or ".")
        if info is not None and not stat.S_ISREG(info.st_mode):
            raise ValueError("Expected a regular file")

        if before is _UNCHECKED:
            before = file_digest(read_user_bytes(parent, target.name))
        sibling = ".playground-" + uuid4().hex
        fd = os.open(sibling, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=parent)
        published = False
        try:
            with os.fdopen(fd, "wb") as output:
                if info is not None:
                    os.fchmod(output.fileno(), stat.S_IMODE(info.st_mode))
                output.write(content)
                output.flush()
                os.fsync(output.fileno())
            # Match ordinary editor saves: a write after this check but before
            # replacement can be overwritten. The replacement itself is atomic.
            check_user_destination(path, target, parent, before)
            os.replace(sibling, target.name, src_dir_fd=parent, dst_dir_fd=parent)
            published = True
            os.fsync(parent)
        finally:
            if not published:
                try:
                    os.unlink(sibling, dir_fd=parent)
                except FileNotFoundError:
                    pass
    finally:
        os.close(parent)


def read_text(root, rel, optional=False):
    path = edit_path(root, rel)
    if regular_or_missing(path) is None:
        if optional:
            return None
        raise ValueError("Expected a regular file")
    return path.read_bytes().decode("utf-8")


def list_files(root):
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Expected a plugin directory")
    return sorted(
        path.relative_to(root).as_posix()
        for folder, dirs, files in os.walk(root)
        for file in files
        if file.lower() != ".git" and (path := Path(folder) / file).is_file() and not path.is_symlink()
    )


def inspection_shell(root):
    # Listing is cheap. Keep the editor's GUI thread out of bulk parsing:
    # only types the live inspector can certify need declaration bodies here.
    certified = {"Services/Plugins/PluginSurfaceApi.qml", "Services/Theming/PluginThemeSource.qml"}
    paths = []
    sources = {}
    for folder, dirs, files in os.walk(root):
        dirs[:] = sorted(name for name in dirs if not name.startswith("."))
        for file in sorted(files):
            if not file.endswith(".qml"):
                continue
            rel = (Path(folder) / file).relative_to(root).as_posix()
            path = Path(folder) / file
            if path.is_symlink() or not path.is_file():
                continue
            paths.append(rel)
            if rel not in certified:
                continue
            try:
                sources[rel] = read_text(root, rel)
            except (OSError, ValueError):
                continue
    return {"paths": paths, "sources": sources}


def snapshot_ignored(folder, names):
    ignored = []
    for name in names:
        if name.lower() == ".git":
            ignored.append(name)
            continue
        mode = (Path(folder) / name).lstat().st_mode
        if not stat.S_ISREG(mode) and not stat.S_ISDIR(mode):
            raise ValueError("Preview snapshot requires regular files and directories")
    return ignored


def copy_preview(source, destination):
    if source.is_symlink() or not source.is_dir():
        raise ValueError("Expected a plugin directory")
    # Claim the fresh name before copying. Failure may only remove our copy.
    destination.mkdir(mode=0o700)
    try:
        shutil.copytree(source, destination, symlinks=True, dirs_exist_ok=True, ignore=snapshot_ignored)
    except (OSError, ValueError):
        shutil.rmtree(destination)
        raise


def read_neighbour(folder, rel):
    path = edit_path(folder.resolve(), rel)
    parent = open_user_parent(path.parent)
    try:
        content = read_user_bytes(parent, path.name)
        if content is None:
            raise FileNotFoundError(path)
        return content.decode("utf-8")
    finally:
        os.close(parent)


def is_neighbour_code(name):
    return name == "qmldir" or Path(name).suffix in (".qml", ".js", ".mjs")


def copy_neighbour(parent, name, target, code):
    limit = 50_000_000
    too_large = "non-code file exceeds 50 MB"
    try:
        info = at_stat(parent, name)
        if info is None or not stat.S_ISREG(info.st_mode):
            return False, None
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent)
    except OSError as error:
        return False, str(error)
    try:
        try:
            info = os.fstat(fd)
        except OSError as error:
            return False, str(error)
        if not stat.S_ISREG(info.st_mode):
            return False, None
        if not code and info.st_size > limit:
            return False, too_large

        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("wb") as output:
            while True:
                try:
                    data = os.read(fd, 1024 * 1024)
                except OSError as error:
                    skipped = str(error)
                    break
                if not data:
                    return True, None
                if not code and output.tell() + len(data) > limit:
                    skipped = too_large
                    break
                output.write(data)
        # Only source failures are optional. Let destination failures surface.
        target.unlink()
        return False, skipped
    finally:
        os.close(fd)


def log_neighbour_skip(path, reason):
    print(f"Skipping preview neighbour {path}: {reason}", file=sys.stderr)


def stage_user_file(destination, entry, text):
    folder = entry.parent.resolve()
    neighbours = []
    try:
        parent = open_user_parent(folder)
    except FileNotFoundError:
        parent = None
    except OSError as error:
        log_neighbour_skip(folder, str(error))
        parent = None
    if parent is not None:
        try:
            def skip_directory(error):
                log_neighbour_skip(folder, str(error))

            for subdir, dirs, names, fd in os.fwalk(".", dir_fd=parent, follow_symlinks=False, onerror=skip_directory):
                relative = Path(subdir)
                top = relative == Path(".")
                dirs[:] = [name for name in dirs if not name.startswith(".")
                           and not (top and name == entry.name)
                           and folder / relative / name != destination]
                for name in names:
                    if top and name == entry.name:
                        continue
                    code = is_neighbour_code(name)
                    if not top and not code:
                        continue
                    path = folder / relative / name
                    copied, error = copy_neighbour(fd, name, destination / relative / name, code)
                    if error:
                        log_neighbour_skip(path, error)
                    if copied and code:
                        neighbours.append(str(path))
        finally:
            os.close(parent)
    replace(edit_path(destination, entry.name), text)
    return sorted(neighbours)


def overlay(root, changes):
    # Only called on disposable worktrees. Validate the entire shape before
    # touching even that tree; it becomes visible only after this call exits.
    if not isinstance(changes, dict):
        raise ValueError("Expected a map of changed plugin files")
    paths = {edit_path(root, rel): content for rel, content in changes.items()}
    for path, content in paths.items():
        regular_or_missing(path)
        if content is not None and not isinstance(content, str):
            raise ValueError("Expected text or a deletion")
        if any(parent in paths for parent in path.parents):
            raise ValueError("Expected separate plugin file paths")
    for path, content in paths.items():
        if content is None:
            path.unlink(missing_ok=True)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            replace(path, content)


def read_sidecar(path):
    if regular_or_missing(path) is None:
        return None
    value = json.loads(path.read_bytes())
    if not isinstance(value, dict):
        raise ValueError("Expected sidecar data")
    return value


def write_sidecar(path, value):
    if not isinstance(value, dict):
        raise ValueError("Expected sidecar data")
    durable_mkdir(path.parent)
    replace(path, json.dumps(value) + "\n", durable=True)


def clear_sidecar(path):
    if regular_or_missing(path) is not None:
        path.unlink()
        sync_dir(path.parent)


def forget_file_versions(slot):
    if read_sidecar(slot / "write-intent") is not None:
        raise ValueError("Recover the pending file write before forgetting versions")
    history = slot / "history"
    clear_sidecar(slot / "draft")
    try:
        shutil.rmtree(history)
    except FileNotFoundError:
        pass
    else:
        sync_dir(slot)


def sweep_staged_roots(data, inventory):
    if not data.is_absolute() or ".." in data.parts:
        raise ValueError("Expected an absolute Playground data directory")
    slots = r"[A-Za-z0-9_-]+-[0-9a-f]{6}"
    number = r"[1-9][0-9]*"
    records = [record.split("\0") for record in inventory.split("\0\0") if record.startswith("worktree ")]
    registered = {record[0][9:]: record[1:] for record in records}

    def directories(parent, pattern):
        try:
            fd = open_user_parent(parent)
        except (FileNotFoundError, NotADirectoryError):
            return
        try:
            for name in os.listdir(fd):
                if re.fullmatch(pattern, name):
                    try:
                        mode = os.stat(name, dir_fd=fd, follow_symlinks=False).st_mode
                    except FileNotFoundError:
                        continue
                    if stat.S_ISDIR(mode):
                        yield fd, name
        finally:
            os.close(fd)

    removed = 0
    for group, slot_pattern, inner, pattern in (("preview", slots, "", "applied-" + number),
            ("files", r"file:[0-9a-f]{32}", "rev", number)):
        base = data / group
        for _, slot in directories(base, slot_pattern):
            parent = base / slot / inner
            for fd, name in directories(parent, pattern):
                if str(parent / name) not in registered:
                    try:
                        shutil.rmtree(name, dir_fd=fd)
                    except FileNotFoundError:
                        continue
                    removed += 1

    # Include even missing worktrees, but never send Git a symlink or a path
    # outside this repository's detached draft-preview namespace.
    worktrees = []
    prefix = str(data / "preview") + "/"
    for path, fields in registered.items():
        if not path.startswith(prefix) or "detached" not in fields:
            continue
        match = re.fullmatch(slots + "/" + number + r"-([0-9a-f]{12})", path[len(prefix):])
        if not match or not any(field.startswith("HEAD " + match[1]) for field in fields):
            continue
        try:
            fd = open_user_parent(Path(path))
        except FileNotFoundError:
            pass
        except NotADirectoryError:
            continue
        else:
            try:
                info = os.stat(".git", dir_fd=fd, follow_symlinks=False)
                if not stat.S_ISREG(info.st_mode):
                    continue
            except FileNotFoundError:
                pass  # Let Git diagnose an incomplete checkout without a backlink.
            finally:
                os.close(fd)
        worktrees.append(path)
    return removed, worktrees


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
        replace(root, str(number), durable=True)
        print(number)
    elif op in ("read", "read-optional"):
        print(json.dumps(read_text(root, rel, optional=op == "read-optional")))
    elif op == "real-path":
        print(json.dumps(str(root.resolve())))
    elif op == "user-file-watch-directories":
        folders = [root, Path(rel).parent] if rel else [root]
        print(json.dumps([str(path) for path in user_file_watch_directories(folders)]))
    elif op == "read-user-file":
        print(json.dumps(read_text(root.parent, root.name)))
    elif op == "user-file-snapshot":
        print(json.dumps(user_file_snapshot(root)))
    elif op == "user-file-digest":
        print(json.dumps(file_digest(json.load(sys.stdin).encode("utf-8"))))
    elif op == "read-sources":
        print(json.dumps({path: read_text(root, path) for path in json.load(sys.stdin)}))
    elif op == "list-files":
        print(json.dumps(list_files(root)))
    elif op == "inspection-shell":
        print(json.dumps(inspection_shell(root)))
    elif op == "copy-preview":
        copy_preview(root, Path(rel))
    elif op == "sweep-staged-roots":
        print(json.dumps(sweep_staged_roots(root, json.load(sys.stdin))))
    elif op == "stage-user-file":
        print(json.dumps(stage_user_file(root, Path(rel), json.load(sys.stdin))))
    elif op == "read-neighbour":
        print(json.dumps(read_neighbour(root, rel)))
    elif op == "remove-preview":
        if root.exists():
            shutil.rmtree(root)
    elif op == "write":
        replace(edit_path(root, rel), json.load(sys.stdin))
    elif op == "write-user-file":
        payload = json.load(sys.stdin)
        if isinstance(payload, dict):
            try:
                write_user_file(root, payload["content"].encode("utf-8"), Path(rel), payload["before"])
            except (UserFileChanged, FileExistsError) as error:
                print(json.dumps({"refused": str(error)}))
            else:
                print("{}")
        else:
            write_user_file(root, payload.encode("utf-8"), Path(rel) if rel else None)
    elif op == "overlay":
        overlay(root, json.load(sys.stdin))
    elif op == "read-sidecar":
        print(json.dumps(read_sidecar(root)))
    elif op == "write-sidecar":
        write_sidecar(root, json.load(sys.stdin))
    elif op == "clear-sidecar":
        clear_sidecar(root)
    elif op == "forget-file-versions":
        forget_file_versions(root)
    else:
        raise ValueError("Unknown filesystem operation")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
