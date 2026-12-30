#!/usr/bin/env python3
"""Maintain independent local checkouts. Publishing is opt-in and never forced."""
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tarfile
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalog as release

ROOT = Path(__file__).resolve().parents[1]
REPOS = ["core", "services"] + [k for k in release.ORDER if k not in ("core", "services")] + [
    "session", "greeter", "control"]


def call(*cmd, cwd=None, display=False):
    cmd = list(map(str, cmd))
    if display:
        print(shlex.join(cmd), flush=True)
    subprocess.run(cmd, cwd=cwd, check=True)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", repo, *args], text=True).strip()


def local():
    repos = [ROOT.parent / ("revelation-" + key) for key in REPOS]
    for repo in repos:
        if (repo.is_symlink() or not (repo / ".git").exists()
                or Path(git(repo, "rev-parse", "--show-toplevel")).resolve() != repo):
            raise ValueError(f"Missing checkout {repo}")
        if git(repo, "branch", "--show-current") != "main":
            raise ValueError(f"Expected local main in {repo}")
    return repos


def check(repos):
    for repo in repos:
        if git(repo, "status", "--porcelain"):
            raise ValueError(f"Uncommitted changes in {repo}")
        call("git", "-C", repo, "fsck", "--no-dangling", "--no-progress")
        print(f"{repo.name:<28} {git(repo, 'rev-parse', '--short', 'HEAD')}")
    call(sys.executable, "-B", ROOT / "tools/catalog.py", "--check")


def commit(repos, message):
    for repo in repos:
        # Commit the release pins last. The original monorepo is never selected.
        if repo == ROOT:
            call(sys.executable, "-B", ROOT / "tools/catalog.py")
        else:
            release.installer(repo)
        if git(repo, "status", "--porcelain"):
            call("git", "-C", repo, "add", "--all")
            call("git", "-C", repo, "diff", "--cached", "--check")
            call("git", "-C", repo, "commit", "-m", message)
        else:
            print(f"{repo.name} clean")


def test(repos):
    """Run the same tests from each checkout that can be run independently."""
    for repo in repos:
        print(f"Testing {repo.name}", flush=True)
        if repo == ROOT:
            call("make", "test", cwd=repo)
            continue
        if (repo / "Cargo.toml").is_file():
            call("cargo", "test", "--offline", "--locked", "--all-targets", cwd=repo)
        if any((repo / "tests").glob("test_*.py")):
            call(sys.executable, "-IB", "-m", "unittest", "discover", "-s", "tests", cwd=repo)
        if any((repo / "tests").glob("tst_*.qml")):
            call("/usr/lib/qt6/bin/qmltestrunner", "-input", "tests", "-platform", "offscreen", cwd=repo)


def publication(repos, owner, visibility, *, missing_only=False, batch=None):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9-]{0,38}", owner):
        raise ValueError("Invalid GitHub owner")
    plan, created = [], 0
    for repo in repos:
        name = f"{owner}/{repo.name}"
        if "origin" in git(repo, "remote").splitlines():
            urls = git(repo, "remote", "get-url", "--push", "--all", "origin").splitlines()
            accepted = [f"{prefix}{name}{suffix}" for prefix in ("https://github.com/", "git@github.com:")
                        for suffix in (".git", "")]
            if len(urls) != 1 or urls[0] not in accepted:
                raise ValueError(f"Unexpected remote for {repo.name}")
            tracking = git(repo, "for-each-ref", "--format=%(objectname)", "refs/remotes/origin/main")
            if missing_only or tracking == git(repo, "rev-parse", "main"):
                continue
            plan.append((name, ["git", "-C", str(repo), "push", "--set-upstream", "origin", "main"]))
        else:
            if batch is not None and created >= batch:
                print("Batch complete. Rerun the command for the remaining projects.")
                break
            created += 1
            plan.append((name, ["gh", "repo", "create", name, "--" + visibility,
                                "--source", str(repo), "--remote", "origin", "--push"]))
    return plan


def publish(repos, args):
    visibility = "public" if args.public else "private"
    if args.interval < 1 or (args.batch is not None and args.batch < 1):
        raise ValueError("--interval and --batch must be positive integers")
    plan = publication(repos, args.owner, visibility, missing_only=args.missing_only, batch=args.batch)
    if not plan:
        print("No pending projects for the selected options (local Git state).")
        return
    if not args.execute:
        for _, cmd in plan:
            print(shlex.join(cmd))
        print("Preview only. Add --execute to publish.")
        return
    print(f"Interval between repository creations: {args.interval} s", flush=True)
    os.environ["GH_HOST"] = "github.com"
    auth = subprocess.run(["gh", "auth", "status", "--hostname", "github.com", "--active"],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if auth.returncode:
        raise ValueError("Check GitHub CLI authentication with gh auth status --hostname github.com")
    created = False
    for name, cmd in plan:
        if cmd[0] == "git":
            live = subprocess.check_output(
                ["gh", "repo", "view", "github.com/" + name, "--json", "visibility", "--jq", ".visibility"],
                text=True).strip()
            if live.lower() != visibility:
                raise ValueError(f"Different visibility on {name}")
            call(*cmd, display=True)
            continue
        if created:
            print(f"Waiting {args.interval} s before creating {name}…", flush=True)
            time.sleep(args.interval)
        print(shlex.join(cmd), flush=True)
        result = subprocess.run(cmd, stderr=subprocess.PIPE, text=True)
        if result.stderr:
            print(result.stderr.rstrip(), file=sys.stderr)
        if result.returncode:
            if "secondary rate limit" in result.stderr.lower() or "http 429" in result.stderr.lower():
                raise ValueError(
                    f"GitHub временно ограничил запросы на {name}. Публикация остановлена. "
                    "Подожди срок Retry-After или сброс лимита. Если срок не указан, подожди хотя бы минуту, "
                    "при повторе увеличь паузу. Повтори ту же команду для продолжения.")
            raise ValueError(f"Could not create or push {name}. Check the local origin before resuming.")
        created = True


def pack(repos, module=None):
    # Git bundles carry the selected history without .git/config, credentials,
    # installed desktops, caches, user preferences or the original monorepo.
    name = "revelation-local"
    if module:
        manifest = json.loads((ROOT / "catalog.json").read_text())
        items = {row["id"]: row for row in manifest["modules"]}
        required = {"revelation-" + key for key in release.resolve([module], items)}
        repos = [repo for repo in repos if repo.name in required]
        if {repo.name for repo in repos} != required:
            raise ValueError("Missing dependencies for " + module)
        name = "revelation-" + module + "-local"
    target = ROOT / "target"
    target.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target) as tmp:
        work = Path(tmp)
        source = work / name
        bundles = source / "bundles"
        bundles.mkdir(parents=True)
        revisions = {}
        for repo in repos:
            call("git", "-C", repo, "bundle", "create", bundles / (repo.name + ".bundle"), "main")
            revisions[repo.name] = git(repo, "rev-parse", "main")
        (source / "revisions").write_text("".join(f"{name} {rev}\n" for name, rev in revisions.items()))
        restore = source / "restore.sh"
        hint = (f'echo "./revelation-{module}/install.sh --offline"\n' if module else
                'echo "Control: ./revelation-control/install.sh"\n'
                'echo "Bar: ./revelation-bar/install.sh --offline"\n')
        restore.write_text(
            '#!/bin/sh\nset -eu\ncd "$(dirname "$(realpath "$0")")"\n'
            'while read -r name revision; do\n'
            '    case "$name" in *[!a-z0-9-]*|"") exit 1 ;; esac\n'
            '    if [ -e "$name" ] || [ -L "$name" ]; then echo "$name already exists" >&2; exit 1; fi\n'
            '    ref=$(git bundle list-heads "bundles/$name.bundle" refs/heads/main)\n'
            '    [ "$ref" = "$revision refs/heads/main" ] || { echo "Invalid $name" >&2; exit 1; }\n'
            'done < revisions\n'
            'while read -r name revision; do\n'
            '    git clone --quiet --branch main "bundles/$name.bundle" "$name" </dev/null\n'
            '    [ "$(git -C "$name" rev-parse HEAD)" = "$revision" ]\n'
            '    git -C "$name" remote remove origin\n'
            'done < revisions\n' + hint)
        restore.chmod(0o755)
        guide = """# Revelation

В этой папке восстанови локальные репозитории с помощью `./restore.sh`.
Проверь выпуск командой `python3 -IB revelation-control/tools/repos.py check`.

Для отдельного бара без Control в чистом профиле

```bash
./revelation-bar/install.sh --offline
~/.local/bin/revelation start
~/.local/bin/revelation config edit bar
```

Для установки графического приложения

```bash
cd revelation-control
./install.sh
~/.local/bin/revelation-control --section modules
```

Инструкции находятся в revelation-control/README.md и HANDOFF.md.
"""
        if module:
            config = "common" if module == "core" else module
            guide = f"""# Revelation · {module}

Архив содержит выбранный модуль и его зависимости. Нужны Git, Python 3.12+
и системные пакеты, перечисленные в README модулей.

```bash
./restore.sh
./revelation-{module}/install.sh --offline --plan
./revelation-{module}/install.sh --offline
~/.local/bin/revelation start
~/.local/bin/revelation config edit {config}
```

Подробности смотри в revelation-{module}/README.md.
"""
        (source / "README.md").write_text(guide)
        output = target / (source.name + ".tar.gz")

        def portable(info):
            info.uid = info.gid = 0
            info.uname = info.gname = ""
            return info

        with tarfile.open(work / output.name, "w:gz") as archive:
            archive.add(source, arcname=source.name, filter=portable)
        (work / output.name).replace(output)
        print(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("check")
    archive = sub.add_parser("pack")
    archive.add_argument("--module", choices=release.ORDER, help="Include only this module and its dependencies")
    sub.add_parser("test")
    record = sub.add_parser("commit")
    record.add_argument("-m", "--message", required=True)
    upload = sub.add_parser("publish")
    upload.add_argument("--owner", required=True)
    access = upload.add_mutually_exclusive_group(required=True)
    access.add_argument("--private", action="store_true")
    access.add_argument("--public", action="store_true")
    upload.add_argument("--execute", action="store_true")
    upload.add_argument("--interval", type=int, default=90, help="Seconds between new repositories (default 90)")
    upload.add_argument("--batch", type=int, help="Stop before creating more than N repositories in this run")
    upload.add_argument("--missing-only", action="store_true", help="Only create projects with no local origin")
    args = parser.parse_args()
    repos = local()
    if args.action == "commit":
        commit(repos, args.message)
    else:
        check(repos)
        if args.action == "test":
            test(repos)
        if args.action == "publish":
            publish(repos, args)
        if args.action == "pack":
            pack(repos, args.module)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
