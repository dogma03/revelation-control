"""A single wakeup measurement in Control, without a background sampler."""
import json
import os
from pathlib import Path
import sys
import time

HZ = os.sysconf("SC_CLK_TCK")


def counters(task):
    # A scheduler wakeup makes a task runnable. CPU idle-state transitions
    # are separate, machine-wide counters and cannot be assigned to this task.
    try:
        values = {}
        for line in (task / "sched").read_bytes().splitlines():
            key, _, value = line.partition(b":")
            field = key.strip().rsplit(b".", 1)[-1]
            if field in (b"nr_wakeups", b"nr_voluntary_switches") and value.strip().isdigit():
                values[field] = int(value)
        if b"nr_voluntary_switches" in values:
            return values.get(b"nr_wakeups"), values[b"nr_voluntary_switches"]
    except OSError:
        pass
    for line in (task / "status").read_bytes().splitlines():
        if line.startswith(b"voluntary_ctxt_switches:"):
            return None, int(line.split()[-1])
    raise ValueError("missing counters")


def tasks(proc=Path("/proc")):
    rows = {}
    for process in proc.iterdir():
        if not process.name.isdecimal() or int(process.name) == os.getpid():
            continue
        try:
            if process.stat().st_uid != os.getuid():
                continue
            try:
                name = (process / "exe").readlink().name.removesuffix(" (deleted)")
            except OSError:
                name = (process / "comm").read_text(errors="replace").strip()
            name = "".join(c for c in name if c.isprintable())[:80] or "?"
            for task in (process / "task").iterdir():
                try:
                    fields = (task / "stat").read_bytes().rsplit(b")", 1)[1].split()
                    if fields[0] in (b"Z", b"X"):
                        continue
                    # Include thread birth time so a recycled TID cannot spike the count.
                    key = (name, int(process.name), int(task.name), int(fields[19]))
                    direct, voluntary = counters(task)
                    rows[key] = (direct, voluntary, int(fields[11]) + int(fields[12]))
                except (OSError, ValueError, IndexError):
                    continue
        except (OSError, ValueError):
            continue  # Another process exited or became inaccessible.
    return rows


def idle_states(root=Path("/sys/devices/system/cpu")):
    states = {}
    for path in root.glob("cpu[0-9]*/cpuidle/state[0-9]*"):
        try:
            states[path] = (int((path / "usage").read_text()), int((path / "time").read_text()))
        except (OSError, ValueError):
            continue
    return states


def idle_report(first, last, seconds):
    cores = set()
    entries = micros = 0
    for path in first.keys() & last.keys():
        count, duration = (b - a for a, b in zip(first[path], last[path]))
        if count < 0 or duration < 0:
            continue
        cores.add(path.parent.parent)
        entries += count
        micros += duration
    if not cores:
        return None
    return dict(rate=round(entries / seconds, 1),
                percent=min(100, round(micros / (seconds * 10000 * len(cores)), 1)))


def report(first, last, seconds):
    matched = first.keys() & last.keys()
    if not matched or seconds <= 0:
        return dict(ok=False)
    # Do not mix two different counters in one ranking if schedstats was
    # switched on/off mid-sample or is inaccessible on some threads.
    direct = all(first[k][0] is not None and last[k][0] is not None for k in matched)
    column = 0 if direct else 1
    apps = {}
    for key in matched:
        name, pid, _, _ = key
        count = last[key][column] - first[key][column]
        ticks = last[key][2] - first[key][2]
        if count < 0 or ticks < 0:
            continue
        app = apps.setdefault(name, dict(name=name, count=0, ticks=0, pids=set()))
        app["pids"].add(pid)
        app["count"] += count
        app["ticks"] += ticks
    rows = sorted((a for a in apps.values() if a["count"]),
                  key=lambda a: (-a["count"], -a["ticks"], a["name"]))
    return dict(ok=bool(apps), direct=direct, seconds=round(seconds, 1), apps=len(apps),
                rate=round(sum(a["count"] for a in rows) / seconds, 1),
                rows=[dict(name=a["name"], processes=len(a["pids"]), count=a["count"],
                           rate=round(a["count"] / seconds, 2),
                           cpu=round(a["ticks"] * 100 / (seconds * HZ), 2))
                      for a in rows[:15]])


def measure(seconds):
    # Two scans of thousands of threads can take longer than reading the
    # idle counters. Time each pair separately at the midpoints of the scans.
    start = time.monotonic()
    first = tasks()
    before_start = time.monotonic()
    first_at = (start + before_start) / 2
    before = idle_states()
    before_at = (before_start + time.monotonic()) / 2
    time.sleep(seconds)
    after_start = time.monotonic()
    after = idle_states()
    start = time.monotonic()
    after_at = (after_start + start) / 2
    last = tasks()
    last_at = (start + time.monotonic()) / 2
    result = report(first, last, last_at - first_at)
    result["idle"] = idle_report(before, after, after_at - before_at)
    return result


if __name__ == "__main__":
    try:
        duration = int(sys.argv[1])
        print(json.dumps(measure(duration) if duration in (5, 15, 30) else dict(ok=False)))
    except (IndexError, OSError, ValueError):
        print('{"ok":false}')
