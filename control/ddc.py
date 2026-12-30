"""One-shot DDC/CI controls for external monitors. No resident bus polling."""
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys

INPUTS = {1: "VGA 1", 2: "VGA 2", 3: "DVI 1", 4: "DVI 2",
          15: "DisplayPort 1", 16: "DisplayPort 2", 17: "HDMI 1", 18: "HDMI 2"}
LEVELS = ("10", "12")


class Failure(Exception):
    pass


def invoke(*args, timeout=12, partial=False):
    try:
        job = subprocess.run(["ddcutil", *args], env={**os.environ, "LC_ALL": "C"},
                             stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout,
                             text=True, encoding="utf-8", errors="replace")
    except FileNotFoundError:
        raise Failure("missing") from None
    except subprocess.TimeoutExpired:
        raise Failure("timeout") from None
    except OSError:
        raise Failure("access") from None
    # A partial query can return useful data alongside an unsupported code
    # or an inaccessible second bus. A banner alone isn't a useful result.
    if partial and re.search(r"(?im)^[ \t]*(?:display\s+\d+\b|VCP\s+[\da-f]{2}\s)", job.stdout):
        return job.stdout
    message = (job.stdout + "\n" + job.stderr).lower()
    if any(s in message for s in ("permission denied", "insufficient permissions", "inaccessible",
                                  "access denied", "lack of permissions")):
        raise Failure("access")
    if job.returncode and not (args[0] == "detect" and "no displays found" in message):
        raise Failure("io")
    return job.stdout


def parse_displays(text):
    """Keep the bus and an opaque identity, without showing display serials."""
    displays = []
    for block in re.split(r"(?im)^(?=[ \t]*(?:invalid display|display\s+\d+)\b)", text):
        if not re.match(r"(?i)^\s*display\s+\d+\b", block):
            continue
        addr = re.search(r"/dev/i2c-(\d+)\b", block)
        if not addr:
            continue
        bus = int(addr[1])
        connector = re.search(r"(?im)^\s*DRM connector:[ \t]*(\S+)", block)
        output = re.sub(r"^card\d+-", "", connector[1]) if connector else ""
        if output.lower().startswith(("edp", "lvds", "dsi")):
            continue
        monitor = re.search(r"(?im)^\s*Monitor:[ \t]*(.*)$", block)
        identity = monitor[1].strip() if monitor else ""
        model = identity.split(":")[1] if ":" in identity else identity
        key = hashlib.sha256(f"{bus}\n{output}\n{identity}".encode()).hexdigest()[:24]
        label = "  ·  ".join(s for s in (model[:80].strip(), output, f"I²C {bus}") if s)
        displays.append(dict(bus=bus, key=key, name=label))
    return displays


def detect():
    try:
        raw = invoke("detect", "--brief", timeout=18, partial=True)
    except Failure as e:
        if str(e) == "io" and not any(Path("/dev").glob("i2c-*")):
            raise Failure("module") from None
        raise
    monitors = parse_displays(raw)
    if not monitors:
        if re.search(r"permission|inaccessible|access denied", raw, re.I):
            raise Failure("access")
        if not any(Path("/dev").glob("i2c-*")):
            raise Failure("module")
        raise Failure("none")
    return monitors


def features(text):
    levels = {}
    source = None
    for line in text.splitlines():
        columns = line.strip().split()
        if len(columns) < 4 or columns[0] != "VCP":
            continue
        code, form = columns[1:3]
        if code in LEVELS and form == "C" and len(columns) == 5:
            if all(re.fullmatch(r"\d{1,5}", v) for v in columns[3:]):
                current, maximum = map(int, columns[3:])
                if 0 <= current <= maximum <= 65535 and maximum:
                    levels[code] = dict(code=code, value=current, maximum=maximum)
        elif code == "60" and form in ("SNC", "CNC", "NC"):
            value = re.fullmatch(r"(?:0?x)?([a-f\d]{1,2})", columns[-1], re.I)
            if value:
                source = int(value[1], 16)
    return levels, source


def sources(text):
    # --terse returns MCCS syntax. Only parse 60(...) inside vcp(...), never
    # an unrelated table of values or the similarly numbered timing feature.
    vcp = re.search(r"\bvcp\s*\(((?:[^()]|\([^()]*\))*)\)", text, re.I)
    if not vcp:
        return []
    entries = re.finditer(r"\b([0-9a-f]{2})\b(?:\s*\(([^()]*)\))?", vcp[1], re.I)
    for entry in entries:
        if entry[1] == "60" and entry[2]:
            values = [int(v, 16) for v in entry[2].split() if re.fullmatch("[0-9a-fA-F]{2}", v)]
            return list(dict.fromkeys(v for v in values if 0 < v < 255))
    return []


def read_inputs(bus):
    return sources(invoke("capabilities", "--terse", "--bus", str(bus), timeout=10))


def read_display(bus):
    raw = invoke("getvcp", "10", "12", "60", "--terse", "--bus", str(bus), partial=True)
    levels, source = features(raw)
    try:
        choices = read_inputs(bus)
    except Failure:
        choices = []  # A slow or missing capabilities string must not disable brightness.
    return dict(levels=list(levels.values()), source=source,
                inputs=[dict(value=v, name=INPUTS.get(v, f"VCP 0x{v:02X}")) for v in choices])


def command(args):
    if args != ["scan"] and not (len(args) == 2 and args[0] == "read"
                                  or len(args) == 4 and args[0] == "set"):
        raise Failure("invalid")
    if args[0] == "set" and (args[2] not in (*LEVELS, "60") or not re.fullmatch(r"\d{1,5}", args[3])):
        raise Failure("invalid")
    # A bus number may have been reused since the controls were displayed.
    devices = detect()
    selected = devices[0] if args[0] == "scan" else next((d for d in devices if d["key"] == args[1]), None)
    if not selected:
        raise Failure("changed")
    bus = selected["bus"]
    if args[0] != "set":
        try:
            details = read_display(bus)
        except Failure as e:
            # Keep the selector usable if just one monitor fails a VCP query.
            details = {"error": str(e)}
        return dict(devices=devices, selected=selected["key"], **details)
    code, value = args[2], int(args[3])
    if code == "60":
        if value not in read_inputs(bus):
            raise Failure("unsupported")
        # Changing input can immediately disconnect the DDC channel.
        invoke("setvcp", "60", f"0x{value:02x}", "--bus", str(bus), "--noverify")
        return {"sent": True}
    levels, _ = features(invoke("getvcp", code, "--terse", "--bus", str(bus)))
    level = levels.get(code)
    if not level or value > level["maximum"]:
        raise Failure("unsupported")
    if value != level["value"]:
        invoke("setvcp", code, str(value), "--bus", str(bus), "--verify")
    return dict(code=code, value=value)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        print(json.dumps(command(sys.argv[1:])))
    except Failure as e:
        print(json.dumps({"error": str(e)}))
