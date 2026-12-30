"""Prepare a private, bounded glyph grid. The lock screen never opens a user photo."""
import json
import math
import os
from pathlib import Path
import stat
import sys
import tempfile
from urllib.parse import unquote, urlsplit

TARGET = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "kiroshi/saver-photo.json"
CELL_ASPECT = 0.6
MAX_PIXELS = 48_000_000


def source_path(url):
    parts = urlsplit(url)
    if (parts.scheme != "file" or parts.netloc not in ("", "localhost")
            or parts.query or parts.fragment or not parts.path.startswith("/")):
        raise ValueError("local file required")
    return Path(unquote(parts.path))


def grid_size(width, height):
    # A 16:9 photo gets a 320 × 108 grid. Tall photos keep their aspect too.
    scale = min(320 / width, 160 / (height * CELL_ASPECT))
    return max(1, round(width * scale)), max(1, round(height * scale * CELL_ASPECT))


def encode(pixel):
    r, g, b = pixel
    peak = max(pixel)
    if peak < 11:
        return "0000000"
    # The glyph provides the density, so boost dark and saturated inks to
    # compensate for the black spaces between strokes. Preserve the hue.
    light = (0.24 * r + 0.60 * g + 0.16 * b) / 255
    glyph = min(15, 1 + round(14 * math.sqrt(0.63 * light + 0.37 * peak / 255)))
    gain = min(255 / peak, 1.33 + 0.48 * (1 - light))
    return f"{glyph:x}{round(r * gain):02x}{round(g * gain):02x}{round(b * gain):02x}"


def convert(path):
    from PIL import Image, ImageOps

    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NONBLOCK), "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > 96 * 1024 * 1024:
            raise ValueError("invalid photo file")
        with Image.open(stream, formats=("JPEG", "PNG", "WEBP")) as photo:
            if photo.width * photo.height > MAX_PIXELS:
                raise ValueError("photo too large")
            photo.draft("RGB", (960, 960))
            photo.thumbnail((1280, 1280), Image.Resampling.LANCZOS)
            image = ImageOps.exif_transpose(photo)
            cols, rows = grid_size(*image.size)
            resized = image.convert("RGBA").resize((cols, rows), Image.Resampling.LANCZOS)
            flat = Image.new("RGB", (cols, rows))
            flat.paste(resized, mask=resized.getchannel("A"))
            cells = "".join(encode(flat.getpixel((x, y))) for y in range(rows) for x in range(cols))
    if not cells.strip("0"):
        raise ValueError("no visible characters")
    return {"version": 1, "cols": cols, "rows": rows, "cells": cells}


def store(data, target):
    target.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Replace only after decoding completed. Keep the previous scene on failure.
    with tempfile.NamedTemporaryFile(mode="w", dir=target.parent, delete=False, encoding="ascii") as file:
        temporary = Path(file.name)
        try:
            json.dump(data, file, separators=(",", ":"))
            file.flush()
            os.replace(temporary, target)
        finally:
            temporary.unlink(missing_ok=True)


def main(action, url=None):
    if action == "set" and url is None:
        url = json.loads(sys.stdin.readline(65536))
    if action == "set" and url:
        store(convert(source_path(url)), TARGET)
    elif action == "remove" and url is None:
        TARGET.unlink(missing_ok=True)
    else:
        return 1
    return 0


if __name__ == "__main__":
    try:
        code = main(*sys.argv[1:])
    except ImportError:
        code = 2
    except Exception:
        # Neither the source path nor embedded photo metadata belongs in logs.
        code = 1
    sys.exit(code)
