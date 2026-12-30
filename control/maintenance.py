"""On-demand local package inventory and SMART reports for Control."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

PACMAN = "/usr/bin/pacman"
SMARTCTL = "/usr/bin/smartctl"
PKEXEC = "/usr/bin/pkexec"
KITTY = "/usr/bin/kitty"
SUDO = "/usr/bin/sudo"
NAME = re.compile(r"[A-Za-z0-9_+@][A-Za-z0-9._+@-]*")
DISK = re.compile(r"(?:nvme[0-9]+n[0-9]+|sd[a-z]+)")


class Problem(Exception):
    pass


def query(*args):
    return subprocess.run([PACMAN, *args], text=True, errors="replace", capture_output=True,
                          timeout=30, env=dict(os.environ, LC_ALL="C"))


def inventory():
    result = query("-Qdtq")
    if result.returncode == 1 and not result.stdout.strip() and not result.stderr.strip():
        return []
    if result.returncode:
        raise Problem("pacman")
    names = sorted(set(result.stdout.splitlines()))
    if not all(NAME.fullmatch(n) for n in names):
        raise Problem("pacman")
    rows = []
    for offset in range(0, len(names), 128):
        group = names[offset:offset+128]
        plan = query("-Rp", "--print-format", "%n|%v|%s", "--", *group)
        if plan.returncode:
            raise Problem("changed")
        for line in plan.stdout.splitlines():
            name, version, size = line.split("|")
            if name not in group or not size.isdecimal():
                raise Problem("changed")
            rows.append({"name": name, "version": version, "size": int(size)})
    if sorted(row["name"] for row in rows) != names:
        raise Problem("changed")
    return sorted(rows, key=lambda item: -item["size"])


def open_removal(items):
    if not isinstance(items, list) or not items or len(items) > 1024:
        raise Problem("invalid")
    current = {row["name"]: row for row in inventory()}
    names = []
    for item in items:
        if not isinstance(item, dict):
            raise Problem("invalid")
        name = item.get("name")
        if not isinstance(name, str) or not NAME.fullmatch(name) or name in names or current.get(name) != item:
            raise Problem("changed")
        names.append(name)
    # No shell, recursive flags, config overrides or unattended confirmation.
    # The system pacman still performs its own checks and asks in the terminal.
    if not all(os.access(tool, os.X_OK) for tool in [KITTY, SUDO, PACMAN]):
        raise Problem("terminal")
    subprocess.Popen([KITTY, "--hold", "--title", "Revelation · pacman", SUDO, PACMAN, "-R", "--", *names],
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)
    return {"opened": True}


def disks(root=Path("/sys/class/block")):
    rows = []
    for device in sorted(root.iterdir()):
        if not DISK.fullmatch(device.name) or (device / "partition").exists():
            continue
        try:
            if (device / "queue/rotational").read_text().strip() != "0":
                continue
            size = int((device / "size").read_text())*512
            if size <= 0:
                continue
            path = device / "device/model"
            model = path.read_text(errors="replace").strip() if path.is_file() else ""
            rows.append(dict(id=device.name, model=model[:90], size=size))
        except (OSError, ValueError):
            continue
    return rows


def number(value):
    if type(value) is int and value >= 0:
        return value
    return None


def smart_report(raw):
    """Expose a fixed set of attributes. Never return the serial or raw logs."""
    nvme = raw.get("nvme_smart_health_information_log") or {}
    passed = (raw.get("smart_status") or {}).get("passed")
    written = number(nvme.get("data_units_written"))
    result = dict(passed=passed if isinstance(passed, bool) else None,
                  used=number(nvme.get("percentage_used")),
                  written=None if written is None else written*512000,
                  hours=number(nvme.get("power_on_hours", (raw.get("power_on_time") or {}).get("hours"))),
                  spare=number(nvme.get("available_spare")), warning=number(nvme.get("critical_warning")),
                  cycles=number(nvme.get("power_cycles", raw.get("power_cycle_count"))),
                  errors=number(nvme.get("media_errors")), unsafe=number(nvme.get("unsafe_shutdowns")),
                  log=number(nvme.get("num_err_log_entries")),
                  temperature=number((raw.get("temperature") or {}).get("current", nvme.get("temperature"))))
    for row in (raw.get("ata_smart_attributes") or {}).get("table", []):
        name = row.get("name", "")
        value = number((row.get("raw") or {}).get("value"))
        if value is None:
            continue
        if name == "Reallocated_Sector_Ct":
            result["reallocated"] = value
        elif name == "Current_Pending_Sector":
            result["pending"] = value
        elif name == "Offline_Uncorrectable":
            result["uncorrectable"] = value
        elif name in {"Percent_Lifetime_Used", "Percentage_Used"}:
            result["used"] = value
        elif name == "Percent_Lifetime_Remain" and type(row.get("value")) is int and 0 <= row["value"] <= 100:
            result["used"] = 100-row["value"]
        elif name == "Host_Writes_32MiB":
            result["written"] = value * 32 * 1048576
        elif name == "Host_Writes_GiB":
            result["written"] = value * 1073741824
    if not nvme:
        result["log"] = number(((raw.get("ata_smart_error_log") or {}).get("summary") or {}).get("count"))
    if all(value is None for value in result.values()):
        raise Problem("unsupported")
    return result


def inspect(device):
    if not isinstance(device, str) or not DISK.fullmatch(device) or device not in [d["id"] for d in disks()]:
        raise Problem("changed")
    if not os.access(SMARTCTL, os.X_OK):
        raise Problem("smartctl")
    if not os.access(PKEXEC, os.X_OK):
        raise Problem("polkit")
    # Only the installed smartctl is elevated, with fixed, read-only options.
    process = subprocess.run([PKEXEC, SMARTCTL, "-j", "-i", "-H", "-A", "-l", "error", "/dev/"+device],
                             timeout=100, capture_output=True)
    if not process.stdout.strip():
        raise Problem("polkit" if process.returncode in (126, 127) else "unsupported")
    # smartctl uses a bit mask. Even a failing drive can return a valid report.
    return smart_report(json.loads(process.stdout))


def run(request):
    action = request["action"]
    if action == "orphans":
        return {"rows": inventory()}
    if action == "remove":
        return open_removal(request.get("items"))
    if action == "disks":
        return {"rows": disks(), "installed": os.access(SMARTCTL, os.X_OK)}
    if action == "smart":
        return {"report": inspect(request.get("device"))}
    raise Problem("invalid")


if __name__ == "__main__":
    try:
        print(json.dumps(run(json.loads(sys.stdin.readline(512000)))))
    except Problem as exc:
        print(json.dumps({"error": str(exc)}))
    except (OSError, ValueError, KeyError, TypeError, AttributeError, subprocess.SubprocessError):
        print('{"error":"failed"}')
