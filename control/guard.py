"""Run a 15-second appearance trial independently of Control and Quickshell."""
import fcntl
import json
import os
from pathlib import Path
import secrets
import select
import signal
import subprocess
import sys
import tempfile
import time

CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "kiroshi-control.json"
TRIAL = "_barTrial"
DELAY = 15


def read():
    if CONFIG.is_symlink():
        raise ValueError("link")
    data = json.loads(CONFIG.read_text())
    if not isinstance(data, dict):
        raise ValueError("config")
    return data


def save(data):
    with tempfile.NamedTemporaryFile(mode="w", dir=CONFIG.parent, delete=False, encoding="utf-8") as tmp:
        try:
            json.dump(data, tmp, ensure_ascii=False, indent=2, allow_nan=False)
            tmp.flush()
            os.fsync(tmp.fileno())
            os.replace(tmp.name, CONFIG)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def health():
    try:
        check = subprocess.run(["qs", "-c", "kiroshi", "ipc", "call", "kiroshiTools", "barStatus"],
                               capture_output=True, check=True, timeout=1.2, text=True)
        return check.stdout.strip().split()
    except (OSError, subprocess.SubprocessError, UnicodeError):
        return []


def shell_instance(pid):
    # Only the main profile on this user's display can be restarted. In
    # particular, never signal the separate lock, the greeter, or Control.
    proc = Path("/proc") / str(pid)
    try:
        display = os.getenv("WAYLAND_DISPLAY")
        if not display or pid <= 1 or proc.stat().st_uid != os.getuid():
            return None
        if (proc / "exe").resolve().name not in ("qs", "quickshell"):
            return None
        if os.fsencode("WAYLAND_DISPLAY="+display) not in (proc / "environ").read_bytes().split(b"\0"):
            return None
        args = (proc / "cmdline").read_bytes().rstrip(b"\0").split(b"\0")[1:]
        if not any(k in (b"-c", b"--config") and v == b"kiroshi" for k, v in zip(args, args[1:])):
            return None
        if {b"ipc", b"--path", b"-p", b"kill"}.intersection(args):
            return None
        return (proc / "stat").read_bytes().rsplit(b")", 1)[1].split()[19].decode()
    except (OSError, ValueError, IndexError):
        return None


def recover(pid, start):
    if not start:
        return
    time.sleep(0.7)  # let FileView load the restored layout
    response = health()
    if response and response != ["missing"]:
        return
    try:
        handle = os.pidfd_open(pid)
    except ProcessLookupError:
        handle = None
    if handle is not None:
        try:
            if shell_instance(pid) != start:
                return
            signal.pidfd_send_signal(handle, signal.SIGTERM)
            if not select.select([handle], [], [], 2)[0]:
                return
        finally:
            os.close(handle)
    subprocess.Popen(["qs", "-n", "-d", "-c", "kiroshi"], stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def remaining(trial):
    # CLOCK_BOOTTIME includes suspend. The wall-clock limit also covers reboot.
    return min(trial["until"] - time.clock_gettime(time.CLOCK_BOOTTIME),
               trial["expires"]/1000 - time.time(), DELAY)


def rollback(data):
    trial = data.pop(TRIAL)
    for key, value in trial["applied"].items():
        if key not in data or data[key] != value:
            continue  # an independent writer has since updated this key
        if key in trial["before"]:
            data[key] = trial["before"][key]
        else:
            del data[key]
    save(data)


def spawn_watch(group, pid, start):
    subprocess.Popen([sys.executable, "-I", str(Path(__file__).resolve()), "watch", group, str(pid), start or "-"],
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True, close_fds=True)


def lock():
    file = (CONFIG.parent / ".kiroshi-trial.lock").open("a")
    fcntl.flock(file, fcntl.LOCK_EX)
    return file


def apply(changes):
    if not isinstance(changes, dict) or not changes or TRIAL in changes or "safeSettings" in changes:
        return "failed"
    with lock():
        data = read()
        trial = data.get(TRIAL)
        if trial and remaining(trial) <= 0:
            rollback(data)
            return "restored"
        if data.get("safeSettings") is not True:
            return "disabled"
        if not trial:
            state = health()
            if len(state) != 3 or state[0] != "ok" or not state[1].isdigit():
                return "offline"
            pid = int(state[1])
            trial = {"group": secrets.token_hex(12), "before": {}, "applied": {}}
            # The worker takes the same lock before reading. No settings are
            # published unless launching the independent process succeeded.
            spawn_watch(trial["group"], pid, shell_instance(pid))
        for key, value in changes.items():
            if key not in trial["applied"] and key in data:
                trial["before"][key] = data[key]
            trial["applied"][key] = value
        trial.update(token=secrets.token_hex(12), expires=int((time.time()+DELAY)*1000),
                     until=time.clock_gettime(time.CLOCK_BOOTTIME)+DELAY)
        data.update(changes)
        data[TRIAL] = trial
        save(data)
        return "applied"


def finish(action, token):
    # IPC can time out. Never hold the rollback lock while waiting for it.
    state = health() if action == "keep" else []
    with lock():
        data = read()
        trial = data.get(TRIAL)
        if not trial or trial["token"] != token:
            return "stale"
        if action == "revert" or remaining(trial) <= 0:
            rollback(data)
            return "restored"
        if action == "keep" and len(state) == 3 and state[0] == "ok" and state[2] == token:
            del data[TRIAL]
            save(data)
            return "kept"
        return "offline"


def watch(group, pid, start):
    while True:
        with lock():
            data = read()
            trial = data.get(TRIAL)
            if not trial or trial["group"] != group:
                return
            delay = remaining(trial)
            if delay <= 0:
                rollback(data)
                break
        time.sleep(min(delay, 1))
    if start != "-":
        recover(pid, start)


def main():
    action = sys.argv[1]
    try:
        if action == "watch":
            watch(sys.argv[2], int(sys.argv[3]), sys.argv[4])
            return
        if action == "apply":
            result = apply(json.loads(sys.stdin.readline(2_000_000)))
        elif action in ("keep", "revert"):
            result = finish(action, sys.argv[2])
        else:
            result = "failed"
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        result = "failed"
    print(result)


if __name__ == "__main__":
    main()
