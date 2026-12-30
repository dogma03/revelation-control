"""A reproducible, portable Control bundle. No shell or module payloads."""
from pathlib import Path
import gzip
import hashlib
import os
import platform
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
HEADER = r'''#!/bin/sh
set -eu
[ "$(uname -m)" = "@ARCH@" ] || { echo "Requires @ARCH@" >&2; exit 1; }
root="${XDG_DATA_HOME:-$HOME/.local/share}/revelation/control"
dir="$root/@HASH@"
mkdir -p "$root"
if [ ! -x "$dir/revelation-control" ]; then
    work=$(mktemp -d "$root/.extract.XXXXXXXX")
    trap 'rm -rf -- "$work"' EXIT
    tail -n +@LINE@ "$0" > "$work/archive"
    (cd "$work" && echo "@HASH@  archive" | sha256sum -c --status)
    mkdir "$work/app"
    tar -xzf "$work/archive" -C "$work/app"
    mv -T "$work/app" "$dir" || test -x "$dir/revelation-control"
    rm -rf -- "$work"
    trap - EXIT
fi
if [ "$#" -eq 1 ] && [ "$1" = install ]; then
    target=$(dirname "$(realpath "$0")")
    if [ "${target##*/}" = target ] && [ -d "$target/../../revelation-core/.git" ]; then
        set -- install --source "$(realpath "$target/../..")"
    fi
fi
exec "$dir/revelation-control" "$@"
exit 1
'''


def clean(info):
    info.mtime = info.uid = info.gid = 0
    info.uname = info.gname = ""
    info.mode = 0o755 if info.mode & 0o111 else 0o644
    return info


def bundle():
    files = {n: ROOT / n for n in ("revelation-control", "revelation.py", "catalog.json")}
    for folder in ("control", "manager"):
        for p in (ROOT / folder).iterdir():
            if p.suffix in (".qml", ".py", ".js", ".svg"):
                files[str(p.relative_to(ROOT))] = p
    files["bin/kiroshi-control"] = ROOT / "target/release/kiroshi-control"
    output = ROOT / "target/kiroshi-control.run"
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        payload = Path(tmp) / "control.tar.gz"
        with gzip.GzipFile(filename=str(payload), mode="wb", mtime=0) as compressed:
            with tarfile.open(fileobj=compressed, mode="w") as archive:
                for name, path in sorted(files.items()):
                    if not path.is_file() or path.is_symlink():
                        raise ValueError(str(path))
                    archive.add(path, arcname=name, filter=clean)
        data = payload.read_bytes()
        header = HEADER.replace("@ARCH@", platform.machine()).replace("@HASH@", hashlib.sha256(data).hexdigest())
        header = header.replace("@LINE@", str(header.count("\n") + 1))
        ready = Path(tmp) / "bundle"
        ready.write_bytes(header.encode() + data)
        ready.chmod(0o755)
        os.replace(ready, output)
    print(output)


if __name__ == "__main__":
    bundle()
