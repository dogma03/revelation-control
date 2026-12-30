"""Read-only CompX status queries for the VXE R1 SE+ 1K receiver and cable (3554:f58e/f58f)."""
import fcntl
import json
import os
from pathlib import Path
import re
import select
import struct
import time

# Protocol reference: github.com/tunkyothedev/vxe-control, crates/vxe-protocol.
# Vendor page FF02, usage 2, application collection, report 8.
CONTROL = bytes.fromhex("06 02 ff 09 02 a1 01 85 08")
QUERY = {4: bytes([8, 4]) + bytes(14) + b"\x49", 3: bytes([8, 3]) + bytes(14) + b"\x4a"}


def receivers(root=Path("/sys/class/hidraw")):
    found = []
    for node in sorted(root.glob("hidraw*")):
        if not re.fullmatch("hidraw[0-9]+", node.name):
            continue
        device = node / "device"
        try:
            match = re.search(r"^HID_ID=0003:00003554:0000(F58[EF])$", (device / "uevent").read_text(), re.I | re.M)
            if not match:
                continue
            if (device / "../bInterfaceNumber").read_text().strip() != "01":
                continue
            descriptor = (device / "report_descriptor").read_bytes()
            if CONTROL not in descriptor:
                continue
            controls = descriptor.split(CONTROL, 1)[1].split(b"\xc0", 1)[0]
            if all(part in controls for part in (b"\x75\x08\x95\x10", b"\x81\x00", b"\x91\x00")):
                found.append((node.name, int(match[1], 16)))
        except (OSError, UnicodeError):
            continue
    return sorted(found, key=lambda item: -item[1])


def response(raw, cmd):
    # Some firmware sends status on input report 9 or pads the transfer.
    raw = raw[:17]
    if cmd not in QUERY or len(raw) != 17 or raw[0] not in (8, 9) or raw[1] != cmd or sum(raw) % 256 != 0x55:
        return None
    if cmd == 4 and (raw[6] > 100 or raw == QUERY[4]):
        return None
    return raw[6]


def request(fd, cmd):
    data = QUERY[cmd]
    if os.write(fd, data) != len(data):
        return None
    until = time.monotonic() + .45
    while (left := until - time.monotonic()) > 0:
        if not select.select([fd], [], [], left)[0]:
            break
        try:
            packet = os.read(fd, 64)
        except BlockingIOError:
            continue
        if not packet:
            break
        value = response(packet, cmd)
        if value is not None:
            return value
    return None


def probe(name, product):
    fd = os.open("/dev/" + name, os.O_RDWR | os.O_NONBLOCK | os.O_CLOEXEC | os.O_NOFOLLOW)
    try:
        # HIDIOCGRAWINFO. Check the actual open descriptor again after hotplug.
        info = fcntl.ioctl(fd, 0x80084803, bytes(8))
        if struct.unpack("=IHH", info) != (3, 0x3554, product):
            return {"status": "missing"}
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if product == 0xF58E and request(fd, 3) == 0:
            return {"status": "asleep"}
        level = request(fd, 4)
        if level is None:
            return {"status": "timeout"}
        return {"status": "ok", "level": level}
    finally:
        os.close(fd)


def sample():
    result = {"status": "missing"}
    for name, product in receivers():
        try:
            result = probe(name, product)
            if result["status"] == "ok":
                return dict(result, wired=product == 0xF58F)
        except PermissionError:
            result = {"status": "permission"}
        except BlockingIOError:
            result = {"status": "busy"}
        except FileNotFoundError:
            result = {"status": "unavailable"}
        except OSError:
            result = {"status": "error"}
    return result


if __name__ == "__main__":
    print(json.dumps(sample()))
