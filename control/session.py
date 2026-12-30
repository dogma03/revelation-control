"""Edit selected MangoWM shortcuts, pointer settings and login items. Never run config commands."""
import configparser
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile

CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "kiroshi"
MODS = ("SUPER", "CTRL", "ALT", "SHIFT")
KEYS = set(("grave minus equal BackSpace Tab bracketleft bracketright backslash semicolon apostrophe Return "
            "comma period slash space Escape Caps_Lock Insert Delete Home End Prior Next Left Right Up Down "
            "Print Pause Scroll_Lock Control_L Control_R Alt_L Alt_R Shift_L Shift_R Super_L Super_R "
            "XF86AudioRaiseVolume XF86AudioLowerVolume XF86AudioMute "
            "XF86AudioMicMute XF86AudioPlay XF86AudioNext XF86AudioPrev XF86MonBrightnessUp XF86MonBrightnessDown").split())
KEYS.update("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
KEYS.update(f"F{i}" for i in range(1, 25))
NORMAL_KEYS = {key.lower(): key for key in KEYS}
NORMAL_KEYS.update({"page_up": "Prior", "page_down": "Next"})
PRESETS = {
    "launcher": "spawn,qs -c kiroshi ipc call kiroshi toggleLauncher",
    "terminal": "spawn,kitty --single-instance",
    "control": "spawn,gtk-launch kiroshi-control.desktop",
    "overview": "spawn,qs -c kiroshi ipc call kiroshiTools run overview",
    "scan": "spawn,qs -c kiroshi ipc call kiroshiTools run scan",
    "scroll": "spawn,qs -c kiroshi ipc call kiroshiTools run scroll",
    "captions": "spawn,qs -c kiroshi ipc call kiroshiTools run captions",
    "layout": "switch_keyboard_layout",
    "fullscreen": "togglefullscreen",
    "floating": "togglefloating",
}
BIND = re.compile(r"^(\s*bind([a-z]*)\s*=\s*)([^,\r\n]+),([^,\r\n]+),(.+)$", re.I)
DISABLED = "# Revelation paused: "
LOGIN_MARK = "# Revelation autostart "
KEY_MARK = "# Revelation shortcut "
START = re.compile(r"^\s*exec_once\s*=\s*(.+)$", re.I)
DESKTOP = re.compile(r"[a-zA-Z0-9_][a-zA-Z0-9_.+-]{0,234}\.desktop")
INCLUDE = re.compile(r"^\s*source\s*=\s*(.+?)\s*$", re.I)
PAD_MODE = "trackpad_send_events_mode"
PAD_MARK = "# Revelation external mouse"
PAD = re.compile(r"^\s*(disable_trackpad|trackpad_send_events_mode)\s*=\s*([^#\s]+)\s*(?:#.*)?$", re.I)
LIMIT = 2_000_000


class Problem(Exception):
    pass


def config_path():
    override = os.getenv("KIROSHI_MANGO_CONFIG")
    if override:
        return Path(override).expanduser().resolve()
    session = CONFIG / "kiroshi-mango/config.conf"
    return (session if session.is_file() else CONFIG / "mango/config.conf").resolve()


def read(path, limit=LIMIT):
    if not path.is_file() or path.stat().st_size > limit:
        raise Problem("unreadable")
    with path.open("rb") as file:
        data = file.read(limit + 1)
    if len(data) > limit or b"\0" in data:
        raise Problem("unreadable")
    return data.decode("utf-8")


def digest(data):
    return hashlib.sha256(data.encode("utf-8")).hexdigest()


def atomic(path, text, mode=0o600):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent, delete=False) as out:
        tmp = Path(out.name)
        try:
            os.fchmod(out.fileno(), mode)
            out.write(text)
            out.flush()
            os.fsync(out.fileno())
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def write_change(path, before, after):
    if before == after:
        return
    if path.is_symlink() or (path.exists() and path.stat().st_uid != os.getuid()):
        raise Problem("readonly")
    if len(after.encode()) > LIMIT:
        raise Problem("unreadable")
    mode = stat.S_IMODE(path.stat().st_mode) & 0o777 if path.exists() else 0o600
    backup = dict(path=str(path), before=before, after=digest(after), mode=mode)
    if (read(path) if path.exists() else None) != before:
        raise Problem("changed")
    atomic(STATE / "last-session-edit.json", json.dumps(backup, ensure_ascii=False))
    if (read(path) if path.exists() else None) != before:
        raise Problem("changed")
    atomic(path, after, mode)


def restorable(main):
    try:
        item = json.loads(read(STATE / "last-session-edit.json", LIMIT * 6 + 4096))
        path = Path(item["path"])
        if path != main and not (path.parent == CONFIG / "autostart" and DESKTOP.fullmatch(path.name)):
            return None
        if item["before"] is None and path == main:
            return None
        if path.is_symlink() or not path.is_file() or path.stat().st_uid != os.getuid():
            return None
        if item["after"] != digest(read(path)):
            return None
        return item
    except (OSError, ValueError, TypeError, KeyError, Problem):
        return None


def chord(modifiers, key):
    parts = {s.strip().upper() for s in modifiers.split("+")}
    parts = {"CTRL" if s == "CONTROL" else s for s in parts}
    if parts == {"NONE"}:
        parts = set()
    mods = [m for m in MODS if m in parts] + sorted(parts.difference(MODS))
    name = key.strip()
    canonical = NORMAL_KEYS.get(name.lower(), name)
    return "+".join(mods) or "NONE", canonical


def protected(command):
    # The session, its authentication agent and automatic locking must not
    # disappear when the user disables an ordinary startup application.
    return bool(re.search(r"(^|[/\s\"'])(qs|quickshell|swayidle|hypridle|dbus-update-activation-environment|"
                          r"polkit[^/\s]*|kiroshi-mode|kiroshi-session|mango)(?:$|[\s\"'])", command, re.I))


def program(command):
    try:
        args = shlex.split(command)
    except ValueError:
        args = []
    if not args:
        return "…"
    name = Path(args[0]).name
    if name == "gtk-launch" and len(args) > 1:
        return args[1].removesuffix(".desktop")
    if name in ("qs", "quickshell") and "ipc" in args:
        return "Revelation · " + args[-1][:60]
    return name[:90]


def parse_config(main, trackpad=None):
    bindings, startups, visited = [], [], set()
    partial = False
    revision = hashlib.sha256()
    lines = []

    def parse(path, depth):
        nonlocal partial
        if path in visited:
            return
        if depth > 8 or len(visited) >= 32:
            partial = True
            return
        visited.add(path)
        try:
            data = read(path)
        except (OSError, Problem, UnicodeError):
            if path == main:
                raise Problem("missing")
            partial = True
            return
        revision.update(os.fsencode(path) + b"\0" + data.encode() + b"\0")
        rows = data.splitlines(keepends=True)
        if path == main:
            lines.extend(rows)
        for index, row in enumerate(rows):
            line = row.rstrip("\r\n")
            marker = rows[index-1].rstrip("\r\n") if index else ""
            include = INCLUDE.match(line)
            if include:
                name = include[1].strip("\"'")
                name = name.replace("$HOME/", str(Path.home()) + "/").replace("$XDG_CONFIG_HOME/", str(CONFIG) + "/")
                try:
                    parse((path.parent / Path(name).expanduser()).resolve(), depth + 1)
                except (OSError, RuntimeError, ValueError):
                    partial = True
                continue
            if trackpad is not None and (option := PAD.match(line)):
                trackpad[option[1].lower()] = (option[2], index if path == main else -1)
            match = BIND.match(line)
            if match:
                mods, key = chord(match[3], match[4])
                action, _, param = match[5].partition(",")
                action = action.strip()
                detail = program(param) if action.lower() == "spawn" else param.strip()[:70]
                preset = next((k for k, v in PRESETS.items() if match[5].rstrip(",") == v), "")
                owned = bool(preset and marker == KEY_MARK+preset and not match[2] and path == main)
                bindings.append(dict(line=index, origin=path.name, readOnly=path != main, preset=preset, owned=owned,
                                     mods=mods, key=key, flags=match[2].lower(), action=action[:90], detail=detail))
            enabled = not line.startswith(DISABLED)
            start = START.match(line.removeprefix(DISABLED))
            if start:
                cmd = start[1].strip()
                managed = re.fullmatch(r"gtk-launch\s+([a-zA-Z0-9_][a-zA-Z0-9_.+-]*\.desktop)", cmd)
                owned = bool(managed and marker == LOGIN_MARK+managed[1] and path == main)
                startups.append(dict(line=index, origin=path.name, enabled=enabled, name=program(cmd), owned=owned,
                                     readOnly=path != main or protected(cmd), app=managed[1] if managed else ""))
    parse(main, 0)
    return lines, bindings, startups, revision.hexdigest(), partial


def desktop_info(path):
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.optionxform = str
    parser.read_string(read(path, 262144))
    entry = parser["Desktop Entry"]
    if entry.get("Type", "Application") != "Application":
        raise Problem("invalid")
    return entry


def applications(include_exec=False):
    dirs = [os.getenv("XDG_DATA_HOME") or str(Path.home() / ".local/share")]
    dirs.extend((os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"))
    seen, apps = set(), []
    for root in dirs:
        if not Path(root).is_absolute():
            continue
        for path in (Path(root) / "applications").glob("*.desktop"):
            if path.name in seen or not DESKTOP.fullmatch(path.name):
                continue
            seen.add(path.name)
            try:
                entry = desktop_info(path)
                if (entry.getboolean("Hidden", False) or entry.getboolean("NoDisplay", False)
                        or not (entry.get("Exec") or entry.getboolean("DBusActivatable", False))):
                    continue
                name = entry.get("Name", path.stem)[:100]
                info = dict(id=path.name, name=name, ru=entry.get("Name[ru]", name)[:100])
                if include_exec:
                    info.update(command=entry.get("Exec", ""), wm=entry.get("StartupWMClass", ""))
                apps.append(info)
            except (OSError, ValueError, KeyError, Problem, configparser.Error):
                continue
    return sorted(apps, key=lambda a: a["name"].casefold())


def xdg_items():
    dirs = [CONFIG]
    dirs.extend(Path(s) for s in (os.getenv("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if Path(s).is_absolute())
    seen, result = set(), []
    for root in dirs:
        for path in sorted((root / "autostart").glob("*.desktop")):
            if path.name in seen or not DESKTOP.fullmatch(path.name):
                continue
            seen.add(path.name)
            try:
                data = read(path, 262144)
                entry = desktop_info(path)
                if not entry.get("Exec"):
                    continue
                desktops = set((os.getenv("XDG_CURRENT_DESKTOP") or "mango:wlroots").lower().split(":"))
                only = set(filter(None, entry.get("OnlyShowIn", "").lower().split(";")))
                skip = set(entry.get("NotShowIn", "").lower().split(";"))
                if (only and only.isdisjoint(desktops)) or skip.intersection(desktops):
                    continue
                if not entry.getboolean("X-GNOME-Autostart-enabled", True):
                    continue
                name = entry.get("Name", path.stem)[:100]
                result.append(dict(id=path.name, name=name, ru=entry.get("Name[ru]", name)[:100],
                                   enabled=not entry.getboolean("Hidden", False), system=root != CONFIG,
                                   readOnly=protected(entry["Exec"]) or (path.is_symlink() and root == CONFIG),
                                   revision=digest(str(path)+"\0"+data), path=path))
            except (OSError, ValueError, KeyError, Problem, configparser.Error):
                continue
    return result


def edit_hidden(text, hidden):
    newline = "\r\n" if "\r\n" in text else "\n"
    rows = text.splitlines(keepends=True)
    start = next(i for i, row in enumerate(rows) if row.strip() == "[Desktop Entry]")
    end = next((i for i in range(start+1, len(rows)) if rows[i].lstrip().startswith("[")), len(rows))
    replacement = "Hidden=" + ("true" if hidden else "false") + newline
    indices = [i for i in range(start+1, end) if re.match(r"^\s*Hidden\s*=", rows[i])]
    if not indices:
        rows.insert(start+1, replacement)
    else:
        for i in indices:
            rows[i] = replacement
    return "".join(rows)


def modify_config(request, lines, bindings, startups):
    action = request["action"]
    line = request.get("line")
    newline = "\r\n" if any(s.endswith("\r\n") for s in lines) else "\n"

    def append(text):
        if lines and not lines[-1].endswith("\n"):
            lines.append(newline)
        lines.append(text + newline)

    if action in ("removeStartup", "removeShortcut"):
        items = startups if action == "removeStartup" else bindings
        if not any(row["owned"] and not row["readOnly"] and row["line"] == line for row in items):
            raise Problem("readonly")
        del lines[line-1:line+1]
        return
    if action == "toggle":
        item = next((r for r in startups if not r["readOnly"] and r["line"] == line), None)
        if not item:
            raise Problem("readonly")
        lines[line] = DISABLED + lines[line] if item["enabled"] else lines[line].removeprefix(DISABLED)
        return
    if action == "add":
        app = request.get("app")
        if not any(row["id"] == app for row in applications()):
            raise Problem("invalid")
        if any(row["app"] == app for row in startups):
            raise Problem("duplicate")
        if not shutil.which("gtk-launch"):
            raise Problem("gtk")
        append(LOGIN_MARK + app)
        append("exec_once=gtk-launch " + app)
        return
    if action not in {"move", "bind"}:
        raise Problem("invalid")
    mods, key = chord(request["mods"], request["key"])
    if (key not in KEYS or (mods != "NONE" and not set(mods.split("+")).issubset(MODS))):
        raise Problem("invalid")
    targets = []
    if action == "move":
        row = next((r for r in bindings if not r["readOnly"] and r["line"] == line), None)
        if row is None:
            raise Problem("readonly")
        targets = [row]
        if "c" in row["flags"]:
            targets = [item for item in bindings if item["key"] == row["key"] and item["mods"] == row["mods"]
                       and "c" in item["flags"] and not item["readOnly"]]
    if any(row["mods"] == mods and row["key"] == key and row not in targets for row in bindings):
        raise Problem("conflict")
    if action == "bind":
        preset = PRESETS.get(request.get("preset"))
        if not preset:
            raise Problem("invalid")
        append(KEY_MARK + request["preset"])
        append(f"bind={mods},{key},{preset}")
    else:
        for item in targets:
            i = item["line"]
            match = BIND.match(lines[i].rstrip("\r\n"))
            lines[i] = f"{match[1]}{mods},{key}," + lines[i][match.start(5):]


def touchpad(main, request):
    """Let MangoWM/libinput handle hotplug, including when the shell is stopped."""
    options = {}
    lines, _, _, revision, partial = parse_config(main, options)
    mode, index = options.get(PAD_MODE, ("0", None))
    reason = ("disabled" if options.get("disable_trackpad", ("0",))[0] != "0" or mode == "1"
              else "readonly" if index == -1 or mode not in ("0", "2") or partial else "")
    if request["action"] == "readTouchpad":
        return dict(ok=True, enabled=mode == "2", revision=revision, reason=reason)
    if revision != request.get("revision"):
        raise Problem("changed")
    if reason:
        raise Problem(reason)
    if type(request.get("enabled")) is not bool:
        raise Problem("invalid")
    target = "2" if request["enabled"] else "0"
    if mode != target:
        original = "".join(lines)
        if index is None:
            eol = "\r\n" if "\r\n" in original else "\n"
            lines.insert(0, PAD_MARK + eol + PAD_MODE + "=2" + eol)
        elif (target == "0" and index > 0 and lines[index-1].rstrip("\r\n") == PAD_MARK
              and lines[index].rstrip("\r\n") == PAD_MODE + "=2"):
            del lines[index-1:index+1]
        else:
            row = lines[index]
            match = PAD.match(row.rstrip("\r\n"))
            lines[index] = row[:match.start(2)] + target + row[match.end(2):]
        write_change(main, original, "".join(lines))
    result = touchpad(main, {"action":"readTouchpad"})
    # A running compositor may apply this immediately. Some versions only
    # initialize the libinput option at login. Never reload the whole session.
    if os.getenv("MANGO_INSTANCE_SIGNATURE"):
        try:
            out = subprocess.run(["mmsg", "dispatch", f"setoption,{PAD_MODE},{target}"],
                                 capture_output=True, timeout=2)
            reply = json.loads(out.stdout) if out.stdout else {}
            result["sent"] = (not out.returncode and isinstance(reply, dict)
                              and not reply.get("error") and reply.get("success") is not False)
        except (OSError, ValueError, subprocess.SubprocessError):
            result["sent"] = False
    return result


def execute(request):
    main = config_path()
    action = request.get("action", "read")
    if action in ("readTouchpad", "setTouchpad"):
        return touchpad(main, request)
    if action == "reload":
        if not os.getenv("MANGO_INSTANCE_SIGNATURE"):
            raise Problem("offline")
        outcome = subprocess.run(["mmsg", "dispatch", "reload_config"], capture_output=True, timeout=4)
        if outcome.returncode or re.search(rb'"success"\s*:\s*false', outcome.stdout):
            raise Problem("offline")
        return {"ok": True}
    before = restorable(main)
    if action == "undo":
        if not before or request.get("undo") != before["after"]:
            raise Problem("changed")
        path = Path(before["path"])
        if before["before"] is None:
            path.unlink()
        else:
            atomic(path, before["before"], before["mode"] & 0o777)
        (STATE / "last-session-edit.json").unlink(missing_ok=True)
    elif action == "xdg":
        item = next((item for item in xdg_items() if item["id"] == request.get("id")), None)
        if not item or item["revision"] != request.get("revision"):
            raise Problem("changed")
        if item["readOnly"]:
            raise Problem("readonly")
        dest = CONFIG / "autostart" / item["id"]
        text = read(item["path"])
        if digest(str(item["path"])+"\0"+text) != item["revision"]:
            raise Problem("changed")
        write_change(dest, None if item["system"] else text, edit_hidden(text, item["enabled"]))
    elif action != "read":
        lines, bindings, startups, revision, _ = parse_config(main)
        if revision != request.get("revision"):
            raise Problem("changed")
        original = "".join(lines)
        modify_config(request, lines, bindings, startups)
        write_change(main, original, "".join(lines))
    try:
        _, bindings, startups, revision, partial = parse_config(main)
    except Problem:
        bindings, startups, revision, partial = [], [], "", True
    previous = restorable(main)
    return dict(ok=True, path=str(main), revision=revision, bindings=bindings, startup=startups, partial=partial,
                undo=previous["after"] if previous else "", undoFile=Path(previous["path"]).name if previous else "",
                xdg=[{k:v for k,v in item.items() if k != "path"} for item in xdg_items()],
                apps=applications() if request.get("apps") else [])


def run(request):
    if request.get("action", "read") in ("read", "reload", "readTouchpad"):
        return execute(request)
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (STATE / "session-edit.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return execute(request)


if __name__ == "__main__":
    try:
        print(json.dumps(run(json.loads(sys.stdin.readline(32768))), ensure_ascii=False))
    except Problem as exc:
        print(json.dumps(dict(ok=False, error=str(exc))))
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError, subprocess.SubprocessError):
        print('{"ok":false,"error":"failed"}')
