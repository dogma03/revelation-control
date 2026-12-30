"""Pack or restore only wallpaper images and portable Revelation preferences."""
from io import BytesIO
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from desktop_archive import MAX_CONFIG, portable_preferences


home = Path.home()
gallery = home / "Wallpapers"
state = Path(os.getenv("XDG_STATE_HOME") or home / ".local/state") / "kiroshi"
config = Path(os.getenv("XDG_CONFIG_HOME") or home / ".config")
files = {"preferences.json": config / "kiroshi-control.json"}
files["custom-palettes.json"] = config / "kiroshi-palettes.json"
for name in ("notification-rules.json", "wallpaper-filter", "wallpaper-preset"):
    files[name] = state / name
images = {".png", ".jpeg", ".jpg", ".webp"}


def pack(output):
    with tempfile.TemporaryDirectory(dir=output.parent) as work:
        archive = Path(work) / "personal.tar.gz"
        with tarfile.open(archive, "w:gz", compresslevel=1) as tar:
            for name, path in files.items():
                if path.is_file() and not path.is_symlink():
                    if name == "preferences.json":
                        if path.stat().st_size > MAX_CONFIG:
                            raise ValueError("Слишком большой файл настроек")
                        raw, _ = portable_preferences(path.read_bytes())
                        info = tar.gettarinfo(path, name)
                        info.size = len(raw)
                        tar.addfile(info, BytesIO(raw))
                    else:
                        tar.add(path, name)
            for path in gallery.rglob("*"):
                if path.is_file() and not path.is_symlink() and path.suffix.lower() in images:
                    tar.add(path, path.relative_to(home))
            if (state / "wallpaper").is_file():
                selected = Path((state / "wallpaper").read_text().strip()).resolve()
                if selected.is_relative_to(gallery) and selected.is_file():
                    choice = Path(work) / "selected"
                    choice.write_text(str(selected.relative_to(gallery)))
                    tar.add(choice, "selected")
        archive.chmod(0o600)
        archive.replace(output)


def restore(source):
    with tarfile.open(source, "r:gz") as tar:
        if tar.firstmember and tar.firstmember.name == "revelation-desktop.json":
            helper = Path(__file__).with_name("desktop_archive.py")
            subprocess.run([sys.executable, "-I", str(helper), "seed", str(source)], check=True)
            return
        for member in tar:
            name = Path(member.name)
            if not member.isfile() or ".." in name.parts or name.is_absolute():
                raise ValueError(f"Некорректный путь в копии: {name}")
            stream = tar.extractfile(member)
            if member.name == "selected":
                selected = (gallery / stream.read(4096).decode()).resolve()
                if not selected.is_relative_to(gallery.resolve()):
                    raise ValueError("Некорректный путь выбранных обоев")
                stream = BytesIO((str(selected) + "\n").encode())
                dest = state / "wallpaper"
            elif member.name in files:
                dest = files[member.name]
                if member.name == "preferences.json":
                    if not 0 <= member.size <= MAX_CONFIG:
                        raise ValueError("Слишком большой файл настроек")
                    raw, _ = portable_preferences(stream.read())
                    stream = BytesIO(raw)
            elif name.parts[0] == "Wallpapers" and name.suffix.lower() in images:
                dest = home / name
                if not dest.resolve().is_relative_to(gallery.resolve()):
                    raise ValueError("Обои за пределами галереи")
            else:
                raise ValueError(f"Неизвестный файл в копии: {name}")
            dest.parent.mkdir(parents=True, exist_ok=True)
            if not dest.exists():
                with tempfile.NamedTemporaryFile(dir=dest.parent) as temp:
                    shutil.copyfileobj(stream, temp)
                    temp.flush()
                    try:
                        os.link(temp.name, dest)
                    except FileExistsError:
                        pass


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("pack", "restore"))
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    (pack if args.action == "pack" else restore)(args.archive)
