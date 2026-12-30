#!/usr/bin/env python3
"""Pin the published module contract to a set of local Git commits."""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from manager.catalog import resolve, validate
from manager.common import ROOT, atomic, run

ORDER = "bar widgets panels launcher notifications wallpapers lighting captions tools osd lock services core".split()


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
    resolve(ORDER, catalog)
    text = json.dumps(dict(api=1, modules=list(catalog.values())), indent=2, ensure_ascii=False) + "\n"
    dest = ROOT / "catalog.json"
    if args.check:
        if dest.read_text() != text:
            raise SystemExit("Refresh catalog with python3 -IB tools/catalog.py")
    else:
        atomic(dest, text, 0o644)
    print(f"{len(ORDER)} module revisions verified")


if __name__ == "__main__":
    main()
