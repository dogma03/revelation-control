"""Register the Control application without creating a Quickshell profile."""
import json
import os
from pathlib import Path
import re
import tempfile

from . import catalog
from .cli import BIN, LAUNCHER_LOCK, check_launcher, stage_cli
from .common import DATA, HOME, ROOT, SOURCE, atomic, locked, tr
from .sources import normalize


def link(path, destination):
    if path.is_symlink() and path.resolve() == destination:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        item = Path(tmp) / "link"
        item.symlink_to(destination)
        os.replace(item, path)


def install(source):
    apps = DATA / "revelation/control"
    if ROOT.parent != apps.resolve() or not re.fullmatch("[0-9a-f]{64}", ROOT.name):
        raise ValueError(tr("Используй ./install.sh или .run install.", "Use ./install.sh or .run install."))
    src = normalize(source) if source else None
    binaries = HOME / ".local/bin"
    icons = DATA / "icons/hicolor/scalable/apps"
    desktop = DATA / "applications/kiroshi-control.desktop"
    targets = {binaries / "revelation-control": ROOT / "revelation-control"}
    alias = binaries / "kiroshi-control"
    with locked(LAUNCHER_LOCK):
        check_launcher()
        for name in targets:
            if (name.is_symlink() or name.exists()) and not (name.is_symlink() and name.resolve().is_relative_to(apps.resolve())):
                raise ValueError(tr("Файл уже занят", "Launcher already exists") + f" {name}")
        targets[BIN] = stage_cli(catalog.load())
        if (not alias.exists() and not alias.is_symlink()) or (alias.is_symlink() and alias.resolve().is_relative_to(apps.resolve())):
            targets[alias] = ROOT / "revelation-control"
        executable = str(binaries / "revelation-control")
        if "\n" in executable or "\r" in executable:
            raise ValueError("Invalid launcher path")
        quoted = re.sub(r'([\\$"\x60])', r'\\\1', executable).replace("%", "%%").replace("\\", "\\\\")
        entry = ('[Desktop Entry]\nType=Application\nName=Life Vision Revelation Control\n'
                 f'Exec="{quoted}"\nIcon=kiroshi-control\nCategories=Settings;\n')
        saved = DATA / "revelation/previous.desktop"
        if desktop.is_file() and desktop.read_text() != entry and not saved.exists():
            atomic(saved, desktop.read_text())
        for path, target in targets.items():
            link(path, target)
        atomic(icons / "kiroshi-control.svg", (ROOT / "control/kiroshi-control.svg").read_text(), 0o644)
        atomic(desktop, entry, 0o644)
        if src:
            atomic(SOURCE, json.dumps(dict(source=src)) + "\n")
    print(tr("Установлен только Control. Открыть модули", "Only Control was installed. Open modules"))
    print("~/.local/bin/revelation-control --section modules")
