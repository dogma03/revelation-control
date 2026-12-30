"""Manage only Revelation's own optional brightness and desktop tool bindings."""
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import tempfile

BINDINGS = {"XF86MonBrightnessUp": "+5%", "XF86MonBrightnessDown": "5%-"}


def config_path():
    root = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    override = os.getenv("KIROSHI_MANGO_CONFIG")
    if override:
        return Path(override).expanduser()
    session = root / "kiroshi-mango/config.conf"
    return session if session.is_file() else root / "mango/config.conf"


def signatures(block):
    # A binding installed before the rename still belongs to this control.
    return block, block.replace("# Revelation ", "# Kiroshi ", 1)


def binding(key, delta):
    return (f"# Revelation brightness {key}\n"
            f"bind=NONE,{key},spawn,brightnessctl -q -c backlight set {delta}\n")


def edit(text, action):
    newline = "\r\n" if "\r\n" in text else "\n"
    blocks = [binding(k, v).replace("\n", newline) for k, v in BINDINGS.items()]
    own = [part for block in blocks for part in signatures(block) if re.search("^" + re.escape(part), text, re.M)]
    missing = [binding(k, v) for k, v in BINDINGS.items() if not re.search(
        rf"^\s*bind\w*\s*=\s*none\s*,\s*{k}\s*,", text, re.I | re.M)]
    if action == "add" and missing:
        addition = "".join(missing).replace("\n", newline)
        # Preserve the final line exactly, including the absence of a newline.
        text = text + addition if text.endswith("\n") else addition + text
    elif action == "remove":
        for part in own:
            text = re.sub("^" + re.escape(part), "", text, flags=re.M)
    return text, "remove" if own else "add" if missing else "bound"


TOOLS = {"S": "scan", "E": "edit", "G": "scroll", "U": "captions", "Z": "hold", "D": "inspect", "W": "overview"}


def tool_binding(key):
    prefix = f"SUPER+SHIFT,{key},spawn,qs -c kiroshi ipc call kiroshiTools run "
    # Mango treats press + release as a shared binding. Both sides must
    # opt into that pairing, while all other shortcuts remain exclusive.
    flags = "nc" if key == "Z" else "n"
    lines = f"# Revelation tools {key}\nbind{flags}={prefix}{TOOLS[key]}\n"
    if key == "Z":
        lines += f"bindrc={prefix}release\n"
    return lines


def tool_edit(text, action):
    newline = "\r\n" if "\r\n" in text else "\n"
    blocks = {k: tool_binding(k).replace("\n", newline) for k in TOOLS}
    own = [part for block in blocks.values() for part in signatures(block) if re.search("^" + re.escape(part), text, re.M)]
    busy = set()
    for modifiers, key in re.findall(r"^\s*bind\w*\s*=\s*([^,\n]+),\s*([^,\n]+),", text, re.I | re.M):
        if {m.strip().upper() for m in modifiers.split("+")} == {"SUPER", "SHIFT"}:
            busy.add(key.strip().upper())
    missing = [k for k in TOOLS if k not in busy]
    if action == "add" and missing:
        addition = "".join(blocks[k] for k in missing)
        text = text + addition if text.endswith("\n") else addition + text
    if action == "remove":
        for part in own:
            text = re.sub("^" + re.escape(part), "", text, flags=re.M)
    return text, "remove" if own else "add" if missing else "bound"


def correction_edit(text, action):
    newline = "\r\n" if "\r\n" in text else "\n"
    block = ("# Revelation layout correction\n"
             "bindr=SUPER+SHIFT,X,spawn,qs -c kiroshi ipc call kiroshiTools run correct\n").replace("\n", newline)
    pattern = "^" + re.escape(block)
    if re.search(pattern, text, re.M):
        return (re.sub(pattern, "", text, flags=re.M) if action == "remove" else text), "remove"
    for mods in re.findall(r"^\s*bind\w*\s*=\s*([^,\n]+),\s*x\s*,", text, re.I | re.M):
        if {m.strip().upper() for m in mods.split("+")} == {"SUPER", "SHIFT"}:
            return text, "bound"
    if action == "add":
        text = text + block if text.endswith("\n") else block + text
    return text, "add"


def manage(action, tools=False, correction=False):
    path = config_path().resolve()
    if not path.is_file():
        return {"mode": "missing"}
    source = path.read_bytes().decode("utf-8")
    transform = correction_edit if correction else tool_edit if tools else edit
    updated, mode = transform(source, action)
    if not tools and not correction and (mode == "add" or action == "add") and not shutil.which("brightnessctl"):
        return {"mode": "tool"}
    if source != updated:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as out:
            tmp = Path(out.name)
            try:
                os.fchmod(out.fileno(), stat.S_IMODE(path.stat().st_mode))
                out.write(updated)
                out.flush()
                os.fsync(out.fileno())
                if source != path.read_bytes().decode("utf-8"):
                    raise OSError("configuration changed")
                os.replace(tmp, path)
            finally:
                tmp.unlink(missing_ok=True)
        mode = transform(updated, "status")[1]
    result = {"mode": mode, "changed": source != updated, "path": str(path)}
    if correction:
        result["wtype"] = bool(shutil.which("wtype"))
    if tools:
        normalized = updated.replace("\r\n", "\n")
        available = tool_edit(normalized, "add")[0]
        result["assigned"] = [k for k in TOOLS if any(s in normalized for s in signatures(tool_binding(k)))]
        result["available"] = [k for k in TOOLS if any(s in available for s in signatures(tool_binding(k)))]
    return result


if __name__ == "__main__":
    try:
        print(json.dumps(manage(sys.argv[1] if len(sys.argv) > 1 else "status", "tools" in sys.argv[2:], "correction" in sys.argv[2:])))
    except (OSError, UnicodeError):
        print(json.dumps({"mode": "error"}))
