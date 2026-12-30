"""Offline tests. Even the simulated --execute path has no real gh, push or sleep."""
import contextlib
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import tarfile
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
tools = runpy.run_path(str(ROOT / "tools/repos.py"))


class Publish(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repos = [Path(temp.name) / f"revelation-{key}" for key in ("core", "bar", "widgets")]
        for folder in self.repos:
            subprocess.run(["git", "init", "-q", "-b", "main", folder], check=True)
        self.args = SimpleNamespace(public=True, owner="example", execute=False, missing_only=False,
                                    interval=90, batch=None)

    def test_single_module_archive_includes_only_required_repositories(self):
        pack = tools["pack"]
        root = self.repos[0].parent
        items = []
        for repo in self.repos:
            name = repo.name.removeprefix("revelation-")
            items.append(dict(id=name, requires=[] if name == "core" else ["core"]))
            tools["git"](repo, "-c", "user.email=local@example.invalid", "-c", "user.name=Test",
                         "commit", "--allow-empty", "-qm", "fixture")
        (root / "catalog.json").write_text(json.dumps(dict(modules=items)))
        with patch.dict(pack.__globals__, ROOT=root), contextlib.redirect_stdout(io.StringIO()):
            pack(self.repos, "bar")
        with tarfile.open(root / "target/revelation-bar-local.tar.gz", "r:gz") as archive:
            archive.extractall(root, filter="data")
        result = root / "revelation-bar-local"
        self.assertEqual({path.stem for path in (result / "bundles").glob("*")},
                         {"revelation-core", "revelation-bar"})
        restored = subprocess.check_output([result / "restore.sh"], cwd=root,
                                           env=dict(os.environ, GIT_ALLOW_PROTOCOL="file"), text=True)
        self.assertEqual(restored.strip(), "./revelation-bar/install.sh --offline")
        self.assertTrue((result / "revelation-bar/.git").exists())
        self.assertFalse((result / "revelation-widgets").exists())
        self.assertFalse((result / "revelation-control").exists())

    def test_origin_and_tracking_revision(self):
        folder = self.repos[0]
        def git(*args):
            return tools["git"](folder, "-c", "user.email=local@example.invalid", "-c", "user.name=Test", *args)
        git("remote", "add", "origin", "https://github.com/example/revelation-core.git")
        git("commit", "--allow-empty", "-qm", "base")
        git("update-ref", "refs/remotes/origin/main", "HEAD")
        plan = tools["publication"]
        self.assertEqual(len(plan(self.repos, "example", "public")), 2)
        git("commit", "--allow-empty", "-qm", "change")
        self.assertEqual(plan(self.repos, "example", "public")[0][1][0], "git")
        self.assertEqual(len(plan(self.repos, "example", "public", missing_only=True, batch=1)), 1)
        git("remote", "set-url", "origin", "https://example.invalid/wrong")
        with self.assertRaises(ValueError):
            plan(self.repos, "example", "public")

    def test_throttle_and_stop(self):
        publish = tools["publish"]
        # Freeze the real, local-only plan before mocking all child processes.
        plan = tools["publication"](self.repos, "example", "public")
        ok = SimpleNamespace(returncode=0, stderr="")
        limited = SimpleNamespace(returncode=1, stderr="HTTP 403: secondary rate limit")
        with (patch.dict(os.environ), patch.dict(publish.__globals__, publication=lambda *a, **k: plan),
              patch("subprocess.run") as run, patch("time.sleep") as wait,
              contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO())):
            publish(self.repos, self.args)
            run.assert_not_called()
            wait.assert_not_called()
            self.args.execute = True
            run.side_effect = [ok, ok, limited]
            with self.assertRaisesRegex(ValueError, "Retry-After"):
                publish(self.repos, self.args)
            wait.assert_called_once_with(90)
            self.assertEqual(run.call_count, 3)
            self.assertEqual(run.call_args_list[-1].args[0][3], "example/revelation-bar")
