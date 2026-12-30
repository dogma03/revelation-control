#!/usr/bin/env python3
"""Maintain independent local checkouts. Publishing is opt-in and never forced."""
import argparse
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tarfile
import tempfile
from typing import NamedTuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalog as release
import github_api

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


class Step(NamedTuple):
    name: str
    repo: Path
    revision: str
    create: bool


def origin(repo, name):
    if "origin" not in git(repo, "remote").splitlines():
        return False
    accepted = {f"{prefix}{name}{suffix}" for prefix in ("https://github.com/", "git@github.com:")
                for suffix in (".git", "")}
    urls = git(repo, "remote", "get-url", "--push", "--all", "origin").splitlines()
    if len(urls) != 1 or urls[0] not in accepted:
        raise ValueError(f"Unexpected remote for {repo.name}")
    return True


def publication(repos, owner, *, missing_only=False, batch=None):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9-]{0,38}", owner):
        raise ValueError("Invalid GitHub owner")
    plan, created = [], 0
    for repo in repos:
        name = f"{owner}/{repo.name}"
        revision = git(repo, "rev-parse", "main")
        create = not origin(repo, name)
        if create:
            created += 1
        else:
            tracking = git(repo, "for-each-ref", "--format=%(objectname)", "refs/remotes/origin/main")
            if missing_only or tracking == revision:
                continue
        plan.append(Step(name, repo, revision, create))
        if batch is not None and created >= batch:
            break
    return plan


def verify_step(step, *, needs_origin):
    if (git(step.repo, "status", "--porcelain") or git(step.repo, "branch", "--show-current") != "main"
            or git(step.repo, "rev-parse", "main") != step.revision
            or origin(step.repo, step.name) != needs_origin):
        raise ValueError(f"Изменился репозиторий {step.name}. Сверь план публикации заново.")


def publish(repos, args):
    visibility = "public" if args.public else "private"
    if args.interval < 1 or (args.batch is not None and args.batch < 1):
        raise ValueError("--interval and --batch must be positive integers")
    plan = publication(repos, args.owner, missing_only=args.missing_only, batch=args.batch)
    if not plan:
        print("По локальным данным все выбранные проекты уже опубликованы.")
        return
    git_dir = Path(git(ROOT, "rev-parse", "--path-format=absolute", "--git-common-dir"))
    state = git_dir / "revelation-publish" / f"github.com-{args.owner.lower()}.json"
    creates = sum(step.create for step in plan)
    print(f"Новых репозиториев — {creates}, обновлений — {len(plan) - creates}.", flush=True)
    if not args.execute:
        for step in plan:
            action = f"create {visibility} + push" if step.create else "push"
            print(f"{action:<22} {step.name} main {step.revision[:9]}")
        pause = github_api.GitHub(state).pause()
        if pause:
            print(pause)
        print("Локальный план. Запросы на GitHub не отправлялись.")
        print("Для публикации выполни из revelation-control")
        command = ["python3", "-IB", "tools/repos.py", "publish", "--owner", args.owner, "--" + visibility]
        if args.missing_only:
            command.append("--missing-only")
        if args.batch is not None:
            command.extend(["--batch", str(args.batch)])
        if args.interval != 90:
            command.extend(["--interval", str(args.interval)])
        print(shlex.join(command + ["--execute"]))
        return
    with github_api.exclusive(state.parent / "publish.lock"):
        github = github_api.GitHub(state)
        pause = github.pause()
        if pause:
            raise ValueError("Пауза после ограничения GitHub. Запросы не отправлены. " + pause)
        if creates:
            print(f"Интервал между созданиями репозиториев {args.interval} с.", flush=True)
        for step in plan:
            if step.create:
                github.pace(args.interval)
                verify_step(step, needs_origin=False)
                url = github_api.git_url(step.name)
                print(f"Создание {step.name} ({visibility})", flush=True)
                github.create(step.name, visibility)
                call("git", "-C", step.repo, "remote", "add", "origin", url)
            else:
                github_api.verify_repository(github.api("repos/" + step.name), step.name, visibility)
            verify_step(step, needs_origin=True)
            call("git", "-C", step.repo, "push", "--set-upstream", "origin", "main", display=True)
    print(f"Готово. Опубликовано репозиториев в этом запуске — {len(plan)}.")
    if args.batch or args.missing_only:
        print("Для проверки оставшихся проектов повтори просмотр плана без --execute, --batch и --missing-only.")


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
