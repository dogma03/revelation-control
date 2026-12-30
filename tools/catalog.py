#!/usr/bin/env python3
"""Pin the published module contract to a set of local Git commits."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from manager.catalog import resolve, validate
from manager.common import ROOT, atomic, run

ORDER = "bar widgets panels launcher notifications wallpapers lighting captions tools osd lock services core".split()


def committed(repo, path):
    return subprocess.check_output(["git", "-C", repo, "show", "HEAD:" + path]).decode("utf-8")


def generated(repo, name, text, *, check, mode=0o644):
    dest = repo / name
    if dest.is_symlink():
        raise ValueError(f"Unexpected symlink {dest}")
    if dest.is_file() and dest.read_text() == text and dest.stat().st_mode & 0o777 == mode:
        return
    if check:
        raise SystemExit(f"{dest} is out of date. Run tools/repos.py commit after editing the original.")
    if run("git", "status", "--porcelain", "--", name, cwd=repo):
        raise ValueError(f"Local edits to generated file {dest}. Keep edits in the source repository.")
    atomic(dest, text, mode)


def installer(repo, check=False):
    """Pin dependencies first. Neither dependency refers back to the module."""
    key = repo.name.removeprefix("revelation-")
    if key == "core" or key not in ORDER:
        return
    core, services = (repo.parent / ("revelation-" + k) for k in ("core", "services"))
    manifest = json.loads((repo / "module.json").read_text())
    validate(key, manifest)
    needs = manifest["requires"]
    if needs not in (["core"], ["services"]):
        raise ValueError(f"Unknown bootstrap dependencies for {key}")
    text = (committed(core, "tools/installer.sh.in").replace("@MODULE@", key)
            .replace("@CORE@", run("git", "rev-parse", "HEAD", cwd=core))
            .replace("@SERVICES@", run("git", "rev-parse", "HEAD", cwd=services)
                     if "services" in needs else ""))
    generated(repo, "install.sh", text, check=check, mode=0o755)


def sync_runtime(source, catalog, check):
    # A Control-only checkout ships a snapshot for its own GUI and CLI.
    # No module ever reads files from the Control checkout.
    core = source / "revelation-core"
    files = run("git", "ls-tree", "-r", "--name-only", "HEAD", "manager", cwd=core)
    for path in files.splitlines():
        if path.endswith(".py") and path != "manager/setup.py":
            generated(ROOT, path, committed(core, path), check=check)
    generated(ROOT, "revelation.py", committed(core, "revelation.py"), check=check, mode=0o755)
    for key, row in catalog.items():
        repo = source / ("revelation-" + key)
        for name in row["shared"]:
            generated(ROOT, "control/" + name, committed(repo, "profile/" + name), check=check)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT.parent)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    catalog = {}
    for key in ORDER:
        repo = args.source / ("revelation-" + key)
        if not (repo / ".git").exists():
            raise SystemExit(f"No checkout at {repo}")
        rev = run("git", "rev-parse", "--verify", "HEAD", cwd=repo)
        manifest = json.loads(run("git", "show", f"{rev}:module.json", cwd=repo))
        validate(key, manifest)
        catalog[key] = dict(manifest, revision=rev)
        installer(repo, check=True)
    resolve(ORDER, catalog)
    sync_runtime(args.source, catalog, args.check)
    text = json.dumps(dict(api=1, modules=list(catalog.values())), indent=2, ensure_ascii=False) + "\n"
    generated(ROOT, "catalog.json", text, check=args.check)
    print(f"{len(ORDER)} module revisions verified")


if __name__ == "__main__":
    main()
