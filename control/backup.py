"""Read and restore the user-facing Revelation settings, one section at a time."""
import json
import os
from pathlib import Path
import sys
import tempfile
from urllib.parse import urlsplit, unquote

CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "kiroshi-control.json"
RULES = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "kiroshi/notification-rules.json"

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from manager.validation import GROUPS, label, validate


def read(path, optional=False):
    try:
        with path.open(encoding="utf-8") as file:
            raw = file.read(2_000_001)
    except FileNotFoundError:
        if optional:
            return {}
        raise
    if len(raw) > 2_000_000:
        raise ValueError(label("Файл слишком большой", "File is too large"))
    data = json.loads(raw)
    if not isinstance(data, dict):
        raise ValueError(label("Ожидался объект JSON", "Expected a JSON object"))
    return data


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as file:
        tmp = Path(file.name)
        try:
            json.dump(data, file, ensure_ascii=False, indent=2, allow_nan=False)
            file.flush()
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def main(action, url, *selected):
    location = urlsplit(url)
    if location.scheme != "file" or location.netloc not in ("", "localhost"):
        raise ValueError(label("Выберите локальный файл", "Select a local file"))
    path = Path(unquote(location.path))
    if path.resolve() in (CONFIG.resolve(), RULES.resolve()):
        raise ValueError(label("Выберите отдельный файл для резервной копии", "Choose a separate file for the backup"))
    if action == "save":
        prefs = read(CONFIG, optional=True)
        if "_barTrial" in prefs:
            raise ValueError(label("Сначала заверши проверку настроек", "Finish the settings trial first"))
        sections = {group: {k: prefs[k] for k in keys if k in prefs} for group, keys in GROUPS.items()}
        sections["notifications"] = read(RULES, optional=True)
        validate(sections)
        write(path, {"format": "kiroshi-settings", "version": 1, "sections": sections})
        return
    data = read(path)
    if data.get("format") != "kiroshi-settings" or data.get("version") != 1:
        raise ValueError(label("Неизвестный формат копии Revelation", "Unknown Revelation backup format"))
    sections = data.get("sections")
    validate(sections)
    if action == "inspect":
        print(json.dumps({key: len(entries) for key, entries in sections.items()}))
        return
    if action != "restore" or not selected or set(selected) - sections.keys():
        raise ValueError(label("Выберите разделы для восстановления", "Select sections to restore"))
    if any(group in GROUPS for group in selected):
        prefs = read(CONFIG, optional=True)
        if "_barTrial" in prefs:
            raise ValueError(label("Сначала заверши проверку настроек", "Finish the settings trial first"))
        for group in selected:
            if group in GROUPS:
                for key in GROUPS[group]:
                    prefs.pop(key, None)
                prefs.update(sections[group])
        write(CONFIG, prefs)
    if "notifications" in selected:
        write(RULES, sections["notifications"])


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
