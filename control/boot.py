"""Read systemd boot timings for the system and user managers on demand."""
import json
import os
import re
import subprocess

PART = re.compile(r"(\d+(?:\.\d+)?)(min|ms|us|µs|s|h|d)\b")
SCALE = {"d": 86400000, "h": 3600000, "min": 60000, "s": 1000, "ms": 1, "us": .001, "µs": .001}


def duration(text):
    return round(sum(float(value)*SCALE[unit] for value, unit in PART.findall(text)), 3)


def times(text):
    line = next((item for item in text.splitlines() if "finished in " in item), "")
    if not line:
        return {}
    span = line.split("finished in ", 1)[1]
    pieces = re.findall(r"([^+=()]+)\s*\(([^()]+)\)", span)
    result = {phase: duration(value) for value, phase in pieces if PART.search(value)}
    if PART.search(span):
        result["total"] = duration(span.split("=")[-1])
    return result


def slow_units(text):
    rows = []
    for line in text.splitlines():
        fields = line.split()
        if len(fields) < 2 or not all(PART.fullmatch(f) for f in fields[:-1]):
            continue
        ms = duration(" ".join(fields[:-1]))
        if ms > 0 and "." in fields[-1]:
            rows.append({"unit": fields[-1][:192], "ms": ms})
    return sorted(rows, key=lambda r: -r["ms"])


def chain(text):
    rows = []
    for line in text.splitlines():
        fields = line.lstrip(" └├│─|\x60+-").split()
        if not fields or not re.fullmatch(r"\S+\.[a-z]+", fields[0]):
            continue
        stamp, _, span = " ".join(fields[1:]).partition("+")
        rows.append(dict(unit=fields[0][:192], at=duration(stamp) if "@" in stamp else None,
                         ms=duration(span) if span else None))
    return rows[:25]


def report(user):
    result = {}
    for operation, key, parse in (("time", "time", times), ("blame", "slow", slow_units),
                                  ("critical-chain", "chain", chain)):
        command = ["systemd-analyze", "--no-pager"]
        if user:
            command.append("--user")
        try:
            output = subprocess.run(command+[operation], check=True, timeout=3, capture_output=True, text=True,
                                    errors="replace", env=dict(os.environ, LC_ALL="C", SYSTEMD_COLORS="0"))
            result[key] = parse(output.stdout)
        except (OSError, subprocess.SubprocessError, ValueError, OverflowError):
            result[key] = parse("")
    # XDG app units may fall outside the manager's 20 longest jobs.
    if user:
        result["apps"] = [row for row in result["slow"] if row["unit"].startswith("app-")
                          or row["unit"].endswith("@autostart.service")][:20]
    result["slow"] = result["slow"][:20]
    result["ok"] = any(result.values())
    return result


if __name__ == "__main__":
    print(json.dumps({"system": report(False), "user": report(True)}))
