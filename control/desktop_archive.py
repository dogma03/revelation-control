"""Private, portable desktop backup. Only explicitly mapped regular files cross the boundary."""
from datetime import datetime
import io
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import signal
import stat
import subprocess
import sys
import tarfile
import tempfile
from urllib.parse import unquote, urlsplit

HOME = Path.home()
CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or HOME / ".config")
DATA = Path(os.getenv("XDG_DATA_HOME") or HOME / ".local/share")
STATE = Path(os.getenv("XDG_STATE_HOME") or HOME / ".local/state") / "kiroshi"
WAL = Path(os.getenv("PYWAL_CACHE_DIR") or Path(os.getenv("XDG_CACHE_HOME") or HOME / ".cache") / "wal")
GALLERY = HOME / "Wallpapers"
MANIFEST = "revelation-desktop.json"
VERSION = {"format": "revelation-desktop", "version": 1}
IMAGES = {".jpg", ".jpeg", ".png", ".webp"}
FONTS = {".otf", ".ttf", ".ttc", ".otc", ".woff", ".woff2", ".pcf"}
MANGO = {".conf", ".ini", ".json", ".toml"}
PREFS = "settings/kiroshi-control.json"
# Never activate a personal lock picture, monitoring, screen capture or USB lighting on import.
LOCAL_OPT_INS = ("asciiPhoto", "memoryTracking", "keyboardLight", "lightHi75", "lightAllKeyboards")
SELECTED = "state/wallpaper"
FILES = {
    PREFS: CONFIG / "kiroshi-control.json",
    "settings/kiroshi-palettes.json": CONFIG / "kiroshi-palettes.json",
    "settings/kiroshi-terminal-seconds": CONFIG / "kiroshi-terminal-seconds",
    "settings/mango-colors.conf": CONFIG / "wal/templates/mango-colors.conf",
    **{f"state/{key}": STATE / key for key in (
        "notification-rules.json", "wallpaper-preset", "wallpaper-filter", "wallpaper", "interface-colors.json",
        "workspace.json")},
}
TREES = {
    "mango": (CONFIG / "mango", MANGO),
    "kiroshi-mango": (CONFIG / "kiroshi-mango", MANGO),
    "Wallpapers": (GALLERY, IMAGES),
    "fonts": (DATA / "fonts", FONTS),
    "legacy-fonts": (HOME / ".fonts", FONTS),
}
MAX_FILES = 50000
MAX_TOTAL = 32 * 1024**3
MAX_FILE = 1024**3
MAX_CONFIG = 8 * 1024**2


class ArchiveError(ValueError):
    pass


def location(value):
    if value.startswith("file:"):
        link = urlsplit(value)
        if link.netloc not in ("", "localhost") or link.query or link.fragment or not link.path.startswith("/"):
            raise ArchiveError("location")
        return Path(unquote(link.path))
    if "://" in value:
        raise ArchiveError("location")
    return Path(value).expanduser().absolute()


def target(name):
    path = PurePosixPath(name)
    if (not path.parts or len(name) > 4096 or len(path.parts) > 96 or str(path) != name
            or path.is_absolute() or ".." in path.parts or "\\" in name or not name.isprintable()):
        raise ArchiveError("path")
    if name in FILES:
        return FILES[name]
    tree, *parts = path.parts
    if tree not in TREES or not parts or path.suffix.lower() not in TREES[tree][1]:
        raise ArchiveError("path")
    return TREES[tree][0].joinpath(*parts)


def check_destination(path):
    if not path.is_absolute() or ".." in path.parts or any(p.is_symlink() for p in (path, *path.parents)):
        raise ArchiveError("link")
    if path.exists() and not path.is_file():
        raise ArchiveError("conflict")


def remap(raw, exporting):
    # Replace longer paths first. Preserve relative includes and custom text.
    roots = [(str(CONFIG), "@REVELATION_CONFIG@"), (str(WAL), "@REVELATION_WAL@"),
             (str(DATA), "@REVELATION_DATA@"), (str(HOME), "@REVELATION_HOME@")]
    for source, marker in sorted(roots, key=lambda pair: -len(pair[0])):
        if len(source) < 2:
            continue
        before, after = (source, marker) if exporting else (marker, source)
        raw = raw.replace(os.fsencode(before) + b"/", os.fsencode(after) + b"/")
    return raw


def installed_fonts(prefs):
    family = prefs.get("interfaceFont")
    names = {"JetBrainsMono Nerd Font Mono", family if isinstance(family, str) else ""}
    for name in sorted(names):
        if not name or len(name) > 512:
            continue
        try:
            path = Path(subprocess.check_output(["fc-match", "-f", "%{file}", "--", name],
                                                stderr=subprocess.DEVNULL, timeout=4, text=True))
            if path.is_absolute() and path.suffix.lower() in FONTS and path.is_file():
                yield path.resolve()
        except (OSError, ValueError, subprocess.SubprocessError):
            continue


def portable_preferences(raw):
    """Keep capture and other personal opt-ins local, even for older archives."""
    prefs = json.loads(raw)
    if not isinstance(prefs, dict) or "_barTrial" in prefs:
        raise ArchiveError("trial")
    if any(key in prefs for key in LOCAL_OPT_INS):
        for key in LOCAL_OPT_INS:
            prefs.pop(key, None)
        raw = json.dumps(prefs, ensure_ascii=False, indent=2).encode()
    return raw, prefs


def sources():
    items, prefs = {}, {}
    for name, source in FILES.items():
        if name == SELECTED or not source.is_file() or source.is_symlink():
            continue
        if source.stat().st_size > MAX_CONFIG:
            raise ArchiveError("size")
        if name == PREFS:
            items[name], prefs = portable_preferences(source.read_bytes())
        else:
            items[name] = source
    for group, (directory, extensions) in TREES.items():
        if not directory.is_dir():
            continue
        for base, dirs, files in os.walk(directory, followlinks=False):
            dirs[:] = sorted(d for d in dirs if not (Path(base) / d).is_symlink())
            for file in sorted(files):
                path = Path(base) / file
                if path.suffix.lower() in extensions and not path.is_symlink() and path.is_file():
                    items[group + "/" + path.relative_to(directory).as_posix()] = path
                    if len(items) > MAX_FILES:
                        raise ArchiveError("size")
    custom = os.getenv("KIROSHI_MANGO_CONFIG")
    if custom:
        custom = Path(custom)
        if custom.is_file() and not custom.is_symlink() and custom not in items.values():
            name = "kiroshi-mango/config.conf"
            if name in items:
                name = "kiroshi-mango/custom-session.conf"
                while name in items:
                    name = "kiroshi-mango/_" + PurePosixPath(name).name
            items[name] = custom
    fonts = {p.resolve() for key, p in items.items() if key.startswith(("fonts/", "legacy-fonts/"))}
    for path in installed_fonts(prefs):
        if path not in fonts:
            fonts.add(path)
            items.setdefault("fonts/Revelation/" + path.name, path)
    if FILES[SELECTED].is_file() and not FILES[SELECTED].is_symlink():
        current = Path(FILES[SELECTED].read_text().strip())
        if current.is_absolute() and current.is_file() and current.suffix.lower() in IMAGES:
            selected = next((name for name, path in items.items() if name.startswith("Wallpapers/")
                             and path.resolve() == current.resolve()), None)
            if not selected:
                selected = "Wallpapers/Revelation/" + current.name
                while selected in items:
                    selected = "Wallpapers/Revelation/_" + PurePosixPath(selected).name
                items[selected] = current.resolve()
            items[SELECTED] = (selected + "\n").encode()
    return items


def file_limit(name):
    return MAX_FILE if name.startswith(("Wallpapers/", "fonts/", "legacy-fonts/")) else MAX_CONFIG


def write_member(archive, name, stream, size):
    info = tarfile.TarInfo(name)
    info.mode = 0o600
    info.size = size
    info.mtime = int(datetime.now().timestamp())
    archive.addfile(info, stream)


def pack(output):
    if not output.name.lower().endswith((".tar.gz", ".tgz")) or output.is_symlink():
        raise ArchiveError("location")
    items = sources()
    if not items:
        raise ArchiveError("empty")
    if len(items) > MAX_FILES:
        raise ArchiveError("size")
    total = 0
    with tempfile.TemporaryDirectory(dir=output.parent) as work:
        temp = Path(work) / "desktop.tar.gz"
        with tarfile.open(temp, "w:gz", compresslevel=1) as archive:
            header = json.dumps(VERSION).encode()
            write_member(archive, MANIFEST, io.BytesIO(header), len(header))
            for name, source in items.items():
                target(name)
                if isinstance(source, bytes):
                    stream = io.BytesIO(source)
                    size = len(source)
                else:
                    stream = os.fdopen(os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb")
                    info = os.fstat(stream.fileno())
                    if not stat.S_ISREG(info.st_mode) or info.st_size > file_limit(name):
                        stream.close()
                        raise ArchiveError("size")
                    size = info.st_size
                with stream:
                    if name.startswith(("mango/", "kiroshi-mango/")):
                        raw = remap(stream.read(), True)
                        size = len(raw)
                        stream = io.BytesIO(raw)
                    total += size
                    if total > MAX_TOTAL or size > file_limit(name):
                        raise ArchiveError("size")
                    write_member(archive, name, stream, size)
        temp.chmod(0o600)
        temp.replace(output)
    return {"files": len(items), "bytes": output.stat().st_size, "path": str(output)}


def identify(path):
    info = path.stat()
    return f"{info.st_dev}-{info.st_ino}-{info.st_mtime_ns}-{info.st_size}"


def prepare(source, staging=None):
    """Validate the entire stream before publishing any file. Never extract names directly."""
    destinations = {}
    selected = ""
    total = conflicts = 0
    version = identify(source)
    with tarfile.open(source, "r:gz") as archive:
        header = archive.next()
        if (not header or header.name != MANIFEST or not header.isfile() or header.size > 1024
                or json.load(archive.extractfile(header)) != VERSION):
            raise ArchiveError("format")
        used = set()
        while (member := archive.next()) is not None:
            name = member.name
            if not member.isfile() or member.issparse() or name in destinations:
                raise ArchiveError("path")
            dest = target(name)
            check_destination(dest)
            if dest in used or dest == source:
                raise ArchiveError("conflict")
            used.add(dest)
            total += member.size
            if len(used) > MAX_FILES or total > MAX_TOTAL or not 0 <= member.size <= file_limit(name):
                raise ArchiveError("size")
            conflicts += int(dest.exists())
            staged = staging / str(len(used)) if staging else None
            destinations[name] = dest, staged
            if file_limit(name) == MAX_CONFIG:
                raw = archive.extractfile(member).read()
                if name == PREFS:
                    raw, _ = portable_preferences(raw)
                elif name == SELECTED:
                    selected = raw.decode().rstrip("\n")
                    if not selected.startswith("Wallpapers/"):
                        raise ArchiveError("path")
                    raw = (str(target(selected)) + "\n").encode()
                elif name.startswith(("mango/", "kiroshi-mango/")):
                    raw = remap(raw, False)
                elif name.endswith(".json"):
                    json.loads(raw)
                if staged:
                    staged.write_bytes(raw)
            elif staged:
                with archive.extractfile(member) as stream, staged.open("xb") as out:
                    shutil.copyfileobj(stream, out, 1024*1024)
                if staged.stat().st_size != member.size:
                    raise ArchiveError("size")
    if selected and selected not in destinations:
        raise ArchiveError("path")
    if not destinations or identify(source) != version:
        raise ArchiveError("changed")
    return {"files": len(destinations), "bytes": total, "conflicts": conflicts, "id": version}, destinations


def publish(source, dest, replace):
    check_destination(dest)
    dest.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.NamedTemporaryFile(dir=dest.parent, delete=False) as temp:
        try:
            with source.open("rb") as src:
                shutil.copyfileobj(src, temp, 1024*1024)
            temp.flush()
            if replace:
                os.replace(temp.name, dest)
            else:
                os.link(temp.name, dest)
        finally:
            Path(temp.name).unlink(missing_ok=True)


def restore(source, reviewed=None):
    # The one-command installer only seeds missing files. Replacing existing
    # settings requires Control's explicit second step for the same archive.
    if reviewed is not None and identify(source) != reviewed:
        raise ArchiveError("changed")
    if FILES[PREFS].exists() and "_barTrial" in json.loads(FILES[PREFS].read_bytes()):
        raise ArchiveError("trial")
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    backup = None
    with tempfile.TemporaryDirectory(dir=STATE) as work:
        summary, items = prepare(source, Path(work))
        if reviewed is not None and summary["id"] != reviewed:
            raise ArchiveError("changed")
        pending = {}
        for name, (dest, staged) in items.items():
            old = None
            if dest.exists():
                if reviewed is None:
                    continue
                if backup is None:
                    backup = Path(tempfile.mkdtemp(prefix="before-import-", dir=STATE))
                old = backup / name
                publish(dest, old, False)
            pending[name] = dest, staged, old
        written = []
        try:
            # Load media before pointers to it, and publish preferences last.
            for name in sorted(pending, key=lambda k: 2 if k == PREFS else 1 if k == SELECTED else 0):
                dest, staged, old = pending[name]
                publish(staged, dest, old is not None)
                written.append((dest, old))
        except (OSError, ArchiveError, KeyboardInterrupt):
            for dest, old in reversed(written):
                if old:
                    publish(old, dest, True)
                else:
                    dest.unlink(missing_ok=True)
            raise
    return {"files": len(pending), "backup": str(backup) if backup else ""}


def main(action, value, *args):
    path = location(value)
    if action == "save":
        return pack(path)
    if action == "inspect":
        return prepare(path)[0]
    if action == "seed":
        return restore(path)
    if action == "restore" and len(args) == 1:
        return restore(path, args[0])
    raise ArchiveError("format")


if __name__ == "__main__":
    # Control closing sends SIGTERM. Let the same rollback path run on exit.
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    try:
        print(json.dumps(main(*sys.argv[1:])))
    except KeyboardInterrupt:
        sys.exit(1)
    except ArchiveError as error:
        print(json.dumps({"error": str(error)}))
        sys.exit(1)
    except (OSError, TypeError, ValueError, tarfile.TarError, EOFError, RecursionError):
        print('{"error":"io"}')
        sys.exit(1)
