"""Exercise installed module combinations without a live desktop, hardware or bus."""
import json
import re
import shutil
import subprocess

PANEL = """import QtQuick
import Quickshell
FloatingWindow {
    id: layer
    property bool focusable
    property int exclusiveZone
    property int exclusionMode
    component Sides: QtObject {
        property bool top
        property bool bottom
        property bool left
        property bool right
    }
    component Edges: QtObject {
        property int top
        property int bottom
        property int left
        property int right
    }
    property Sides anchors: Sides {}
    property Edges margins: Edges {}
}
"""
# Emulate compositor stretching of opposite Wayland anchors.
STRETCH = """
    Binding {
        target: layer
        property: "implicitWidth"
        when: layer.anchors.left && layer.anchors.right
        value: Math.max(1, (layer.screen?.width || 0) - layer.margins.left - layer.margins.right)
    }
    Binding {
        target: layer
        property: "implicitHeight"
        when: layer.anchors.top && layer.anchors.bottom
        value: Math.max(1, (layer.screen?.height || 0) - layer.margins.top - layer.margins.bottom)
    }
"""
def stub(path, body="exit 0"):
    path.write_text("#!/bin/sh\n" + body + "\n")
    path.chmod(0o700)


def stage(home, source, settings):
    cmd = home / "bin"
    cmd.mkdir()
    apps = home / "data/applications"
    apps.mkdir(parents=True)
    for name in ("qs", "mmsg", "bash", "sh", "python3", "hyprctl", "wl-paste", "df",
                 "notify-send", "wlr-randr", "cava", "ping", "pw-dump", "gdbus"):
        stub(cmd / name)
    stub(cmd / "control", """echo '{"active":"","targets":{}}'""")
    env = dict(HOME=str(home), XDG_DATA_HOME=str(home / "data"), XDG_DATA_DIRS=str(home / "share"),
               XDG_CONFIG_HOME=str(home), XDG_RUNTIME_DIR=str(home), XDG_CACHE_HOME=str(home / "cache"),
               XDG_STATE_HOME=str(home / "state"), LANG="C.UTF-8", PATH=str(cmd),
               DBUS_SESSION_BUS_ADDRESS=f"unix:path={home}/stub", DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/stub",
               QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_FORCE_STDERR_LOGGING="1",
               KIROSHI_CONTROL_BIN=str(cmd / "control"), MANGO_INSTANCE_SIGNATURE="test")
    (home / "kiroshi-control.json").write_text(json.dumps({"asciiBoot": False, **(settings or {})}))
    profile = home / "app"
    profile.mkdir()
    for path in source.iterdir():
        if path.suffix not in (".qml", ".js"):
            continue
        text = path.read_text()
        if "PanelWindow {" in text:
            text = "\n".join(line for line in text.splitlines() if "WlrLayershell." not in line)
            text = text.replace("PanelWindow {", "TestPanel {")
        (profile / path.name).write_text(text)
    display = home / "screen.json"
    display.write_text(json.dumps({"screens": [{"name": "test", "width": 1600, "height": 900}]}))
    env["QT_QPA_PLATFORM"] = f"offscreen:configfile={display}"
    panel = PANEL.rsplit("}", 1)[0] + STRETCH + "}\n"
    (profile / "TestPanel.qml").write_text(panel)
    for key in ("tags", "layout", "telemetry", "audio", "wallpaper-list", "palette", "calc"):
        stub(profile / ("kiroshi-" + key))
    entry = profile / "shell.qml"
    return env, entry


def run_scene(env, entry, timeout=12):
    qs = shutil.which("qs")
    if not qs:
        raise RuntimeError("Не найден Quickshell (qs)")
    result = subprocess.run([qs, "--path", entry], env=env, timeout=timeout, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
    if result.returncode or "Configuration Loaded" not in log or re.search(
            r"ERROR qml|ERROR: Failed to load|WARN scene|Binding loop|ReferenceError|TypeError|SyntaxError", log):
        raise RuntimeError(log[-4000:])
    return log
