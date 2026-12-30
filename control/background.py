"""A private stdin sampler for Control. Exits when the page closes."""
import json
import os
from pathlib import Path
import runpy
import shlex
import subprocess
import sys
import time

CLOCK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
GENERIC = {"sh", "zsh", "bash", "fish", "env", "python", "python3", "ruby", "java", "node",
           "electron", "wine", "flatpak", "gtk-launch", "qs", "quickshell", "systemctl", "xdg-open"}


def names(value):
    name = value.casefold().removesuffix(".desktop")
    return {name, name.rsplit(".", 1)[-1]} - GENERIC - {""}


def catalog(apps):
    entries = {}
    for app in apps:
        try:
            cmd = shlex.split(app["command"])
        except ValueError:
            continue
        if cmd and Path(cmd[0]).name == "env":
            cmd.pop(0)
            while cmd and ("=" in cmd[0] or cmd[0].startswith("-")):
                cmd.pop(0)
        exe = Path(cmd[0]).name.casefold() if cmd else ""
        aliases = names(app["id"]) | names(app["wm"])
        if exe not in GENERIC and exe and not exe.startswith(("python", "electron")):
            aliases.add(exe)
        info = dict(id=app["id"], name=app["name"], ru=app["ru"], aliases=aliases)
        for key in aliases:
            entries.setdefault(key, info)
    return entries


def processes(root=Path("/proc")):
    rows = []
    now = time.time()
    boot = now - float((root / "uptime").read_text().split()[0])
    for path in root.iterdir():
        if not path.name.isdecimal():
            continue
        try:
            if path.stat().st_uid != os.getuid():
                continue
            raw = (path / "stat").read_bytes()
            head, tail = raw.rsplit(b")", 1)
            fields = tail.split()
            if fields[0] in (b"Z", b"X"):
                continue
            comm = head.partition(b"(")[2].decode(errors="replace")
            try:
                exe = Path(os.readlink(path / "exe")).name.removesuffix(" (deleted)")
            except OSError:
                exe = ""
            start = int(fields[19])
            rows.append(dict(pid=int(path.name), start=start, born=(boot+start/CLOCK)*1000,
                             cpu=int(fields[11])+int(fields[12]), rss=max(0, int(fields[21]))*PAGE,
                             exe=exe, comm=comm))
        except (OSError, ValueError, IndexError):
            continue  # process exited while reading it
    return rows


def run_json(*args):
    data = subprocess.run(args, capture_output=True, check=True, timeout=1.5)
    return json.loads(data.stdout)


def windows(tracking):
    if tracking:
        try:
            state = run_json("qs", "-c", "kiroshi", "ipc", "call", "kiroshiTools", "recentApps")
            if isinstance(state, dict) and isinstance(state.get("open"), list) and isinstance(state.get("closed"), list):
                return state["open"], state["closed"], True
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
    state = run_json("mmsg", "get", "all-clients")
    clients = state.get("clients") if isinstance(state, dict) else state
    if not isinstance(clients, list):
        raise ValueError("no client list")
    opened = []
    for client in clients:
        if not isinstance(client, dict) or not any(k in client for k in ("appid", "app_id", "pid")):
            raise ValueError("unknown client format")
        opened.append({"pid": client.get("pid", 0), "app": client.get("appid") or client.get("app_id") or ""})
    return opened, [], False


def summarize(entries, rows, opened, closed, previous, elapsed):
    live = {w["pid"] for w in opened}
    active = set()
    for w in opened:
        active.update(names(w["app"]))
    for proc in rows:
        if proc["pid"] in live:
            active.update({proc["exe"].casefold(), proc["comm"].casefold()} - GENERIC - {""})
    recent = {w["pid"]: w for w in closed if w["pid"]}
    # Some Mango builds only expose an app_id. Keep this weaker match
    # separate from confirmed same-PID observations in the UI.
    by_name = {}
    for w in closed:
        if not w["pid"]:
            for alias in names(w["app"]):
                by_name[alias] = max(w["at"], by_name.get(alias, 0))
    groups = {}
    for proc in rows:
        pid = proc["pid"]
        event = recent.get(pid)
        if event and proc["born"] > event["at"]:
            event = None  # PID recycled since the last window disappeared
        exe, comm = proc["exe"].casefold(), proc["comm"].casefold()
        app = entries.get(exe) or entries.get(comm)
        if not event and not app:
            continue
        aliases = (app["aliases"] if app else set()) | (names(event["app"]) if event else set())
        if pid in live or active.intersection(aliases):
            continue
        name = (event["app"] or proc["comm"]) if event else ""
        key = app["id"] if app else "pid:" + str(pid)
        group = groups.setdefault(key, dict(name=app["name"] if app else name, ru=app["ru"] if app else name,
                                             pid=pid, count=0, at=0, rss=0, cpu=None))
        if event and event["at"] > group["at"]:
            group.update(at=event["at"], pid=pid)
        if not group["at"] and not event:
            guessed = max((by_name.get(alias, 0) for alias in aliases), default=0)
            if guessed and proc["born"] <= guessed:
                group["matchedAt"] = max(guessed, group.get("matchedAt", 0))
        group["count"] += 1
        group["rss"] += proc["rss"]
        old = previous.get((pid, proc["start"]))
        if old is not None and elapsed > 0:
            group["cpu"] = (group["cpu"] or 0) + 100*max(0, proc["cpu"]-old)/(CLOCK*elapsed)
    return list(groups.values())


def main():
    # -I keeps user-installed modules off the import path. Only load our sibling.
    session = runpy.run_path(str(Path(__file__).with_name("session.py")))
    entries = catalog(session["applications"](include_exec=True))
    last, before = {}, 0
    for line in sys.stdin:
        try:
            opened, closed, tracking = windows(line.strip() == "track")
            samples = processes()
            now = time.monotonic()
            result = dict(ok=True, tracking=tracking,
                          rows=summarize(entries, samples, opened, closed, last, now-before))
            last = {(r["pid"], r["start"]): r["cpu"] for r in samples}
            before = now
        except (ValueError, OSError, TypeError, KeyError, AttributeError, subprocess.SubprocessError):
            result, last = dict(ok=False), {}
        print(json.dumps(result), flush=True)


if __name__ == "__main__":
    main()
