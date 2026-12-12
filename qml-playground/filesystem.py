"""Filesystem-only operations. Git is invoked directly by QML Process."""

import ctypes
import errno
import hashlib
import json
import os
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


def rename_linux(parent, source, target, flags, source_parent=None):
    # Linux renameat2(2); both names are relative to the verified directory.
    rename = getattr(ctypes.CDLL(None, use_errno=True), "renameat2", None)
    if rename is None:
        raise OSError(errno.ENOSYS, os.strerror(errno.ENOSYS))
    rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
    rename.restype = ctypes.c_int
    if rename(parent if source_parent is None else source_parent, os.fsencode(source),
              parent, os.fsencode(target), flags) != 0:
        code = ctypes.get_errno()
        raise OSError(code, os.strerror(code))


def publish_no_replace(parent, source, target):
    try:
        rename_linux(parent, source, target, 1)  # RENAME_NOREPLACE
    except OSError as error:
        if error.errno == errno.EEXIST:
            raise UserFileChanged("The file changed on disk") from error
        if error.errno in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):
            raise UserFileChanged("This folder's filesystem can't be written safely by the Playground.") from error
        raise


def publish_exchange(parent, source, target, source_parent):
    try:
        rename_linux(parent, source, target, 2, source_parent)  # RENAME_EXCHANGE
    except OSError as error:
        if error.errno == errno.ENOENT:
            raise UserFileChanged("The file changed on disk") from error
        if error.errno in (errno.ENOSYS, errno.EINVAL, errno.EOPNOTSUPP):
            raise UserFileChanged("This folder's filesystem can't be written safely by the Playground.") from error
        raise


def inode_identity(info):
    # Strings keep 64-bit inode numbers exact across the QML JSON boundary.
    return [str(info.st_dev), str(info.st_ino)]


def at_stat(parent, name):
    try:
        return os.stat(name, dir_fd=parent, follow_symlinks=False)
    except FileNotFoundError:
        return None


def inspect_user_exchange(target, proof, cleanup=None):
    missing = None if cleanup is None else {"outcome": "missing"}
    name = proof["directory"]
    if (len(name) != 44 or not name.startswith(".playground-")
            or any(char not in "0123456789abcdef" for char in name[12:])):
        raise ValueError("Expected a Playground exchange directory")
    try:
        scratch = open_user_parent(target.parent / name)
    except (FileNotFoundError, NotADirectoryError):
        return missing
    try:
        if inode_identity(os.fstat(scratch)) != proof["owner"]:
            return missing
        info = at_stat(scratch, "file")
        if info is None or inode_identity(info) == proof["staged"]:
            return missing
        # The private slot contains a different inode: the exchange ran,
        # independently of whether the staged inode is still at the live path.
        os.fsync(scratch)
        sync_dir(target.parent)
        path = str(target.parent / name / "file")
        content = None
        if stat.S_ISREG(info.st_mode):
            raw = read_user_bytes(scratch, "file")
            if raw is None:
                return missing
            try:
                content = raw.decode("utf-8")
            except UnicodeDecodeError:
                pass
        if content is None:
            if cleanup is not None:
                return {"outcome": "retained", "path": path}
            return {"kind": "non-text", "path": path}
        result = {"kind": "text", "path": path, "content": content,
                  "hash": file_digest(content.encode("utf-8")), "inode": inode_identity(info)}
        if cleanup is None:
            return result
        if cleanup != {key: result[key] for key in ("hash", "inode")}:
            return {"outcome": "retained", "path": path}
        # The caller has made these bytes reachable in history. As with a
        # save by rename, an open writer still refers to the old inode.
        os.unlink("file", dir_fd=scratch)
        os.fsync(scratch)
        (target.parent / name).rmdir()
        sync_dir(target.parent)
        return {"outcome": "removed"}
    finally:
        os.close(scratch)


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


def write_user_file(path, content, expected=None, before=_UNCHECKED, journal=None):
    target = Path(path).resolve()
    if expected is not None and target != expected:
        raise UserFileChanged("The file destination changed")
    parent = open_user_parent(target.parent)
    try:
        info = at_stat(parent, target.name or ".")
        if info is not None and not stat.S_ISREG(info.st_mode):
            raise ValueError("Expected a regular file")

        sibling = "." + target.name + ".playground-tmp"
        # An existing sibling is not ours to write or remove.
        if at_stat(parent, sibling) is not None:
            raise FileExistsError("A Playground scratch file is already in this folder")
        if before is _UNCHECKED:
            before = file_digest(read_user_bytes(parent, target.name))
        name = None if before is None else ".playground-" + uuid4().hex
        scratch = parent
        if name is not None:
            os.mkdir(name, mode=0o700, dir_fd=parent)
            scratch = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
            sibling = "file"
        staged = None
        try:
            fd = os.open(sibling, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=scratch)
            with os.fdopen(fd, "wb") as output:
                staged = inode_identity(os.fstat(fd))
                if info is not None:
                    os.fchmod(output.fileno(), stat.S_IMODE(info.st_mode))
                output.write(content)
                output.flush()
                os.fsync(output.fileno())
            if name is not None:
                proof = {"directory": name, "owner": inode_identity(os.fstat(scratch)), "staged": staged}
                os.fsync(scratch)
                os.fsync(parent)
                if journal is not None:
                    intent_path, intent = journal
                    write_sidecar(intent_path, dict(intent, exchange=proof))
            check_user_destination(path, target, parent, before)
            if name is None:
                publish_no_replace(parent, sibling, target.name)
            else:
                publish_exchange(parent, sibling, target.name, scratch)
                os.fsync(scratch)
            os.fsync(parent)
            if name is not None and journal is None:
                displaced = inspect_user_exchange(target, proof)
                if displaced.get("hash") == before:
                    inspect_user_exchange(target, proof, {key: displaced[key] for key in ("hash", "inode")})
        finally:
            remaining = at_stat(scratch, sibling)
            # Never clean up the displaced inode, even if the helper was
            # interrupted in between the syscall and the following statement.
            if remaining is not None and inode_identity(remaining) == staged:
                os.unlink(sibling, dir_fd=scratch)
                if name is not None:
                    os.rmdir(name, dir_fd=parent)
            if scratch != parent:
                os.close(scratch)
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
    elif op == "remove-preview":
        if root.exists():
            shutil.rmtree(root)
    elif op == "write":
        replace(edit_path(root, rel), json.load(sys.stdin))
    elif op == "write-user-file":
        payload = json.load(sys.stdin)
        if isinstance(payload, dict):
            try:
                journal = (Path(payload["journal"]), payload["intent"]) if "journal" in payload else None
                write_user_file(root, payload["content"].encode("utf-8"), Path(rel), payload["before"], journal)
            except (UserFileChanged, FileExistsError) as error:
                print(json.dumps({"refused": str(error)}))
            else:
                print("{}")
        else:
            write_user_file(root, payload.encode("utf-8"), Path(rel) if rel else None)
    elif op == "inspect-user-exchange":
        print(json.dumps(inspect_user_exchange(root, json.load(sys.stdin))))
    elif op == "clear-user-exchange":
        payload = json.load(sys.stdin)
        print(json.dumps(inspect_user_exchange(root, payload["proof"], payload["cleanup"])))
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
