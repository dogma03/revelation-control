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
            tools["git"](folder, "-c", "user.email=local@example.invalid", "-c", "user.name=Test",
                         "commit", "--allow-empty", "-qm", "base")

    def test_single_module_archive_includes_only_required_repositories(self):
        pack = tools["pack"]
        root = self.repos[0].parent
        items = []
        for repo in self.repos:
            name = repo.name.removeprefix("revelation-")
            items.append(dict(id=name, requires=[] if name == "core" else ["core"]))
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
        git("update-ref", "refs/remotes/origin/main", "HEAD")
        plan = tools["publication"]
        self.assertEqual(len(plan(self.repos, "example")), 2)
        git("commit", "--allow-empty", "-qm", "change")
        self.assertFalse(plan(self.repos, "example")[0].create)
        self.assertEqual(len(plan(self.repos, "example", missing_only=True, batch=1)), 1)
        git("remote", "set-url", "origin", "https://example.invalid/wrong")
        with self.assertRaises(ValueError):
            plan(self.repos, "example")


class ReleaseRequests(unittest.TestCase):
    """Use real temp worktrees and in-memory GitHub responses. No remote I/O."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.repos = [self.root / ("revelation-" + key) for key in ("core", "services", "bar")]
        for repo in [self.root, *self.repos]:
            subprocess.run(["git", "init", "-q", "-b", "main", repo], check=True)
            tools["git"](repo, "-c", "user.name=Test", "-c", "user.email=local@example.invalid",
                         "commit", "--allow-empty", "-qm", "fixture")
        self.state = self.root / ".git/revelation-publish/github.com-example.json"
        self.args = SimpleNamespace(public=True, owner="example", execute=True, missing_only=False,
                                    interval=90, batch=None)
        self.now = 1_800_000_000
        self.requests, self.pushed, self.replies, self.waited = [], [], [], []
        self.protocol = "https"
        self.real_run = subprocess.run
        self.enterContext(patch.dict(os.environ, GIT_ALLOW_PROTOCOL="file", GH_DEBUG="api"))
        self.enterContext(patch.dict(tools["publish"].__globals__, ROOT=self.root))
        self.enterContext(patch("time.time", lambda: self.now))
        self.enterContext(patch("time.sleep", self.sleep))
        self.enterContext(patch("subprocess.run", self.offline))
        self.output = self.enterContext(contextlib.redirect_stdout(io.StringIO()))

    def sleep(self, delay):
        self.waited.append(delay)
        self.now += delay

    def offline(self, args, **kwargs):
        if args[0] == "git":
            if "push" in args:
                repo = Path(args[2])
                self.pushed.append(repo.name)
                tools["git"](repo, "update-ref", "refs/remotes/origin/main", "main")
                return subprocess.CompletedProcess(args, 0, "", "")
            return self.real_run(args, **kwargs)
        self.assertEqual(args[0], "gh")
        if args[1] == "config":
            self.assertEqual(args[2:], ["get", "git_protocol", "--host", "github.com"])
            return subprocess.CompletedProcess(args, 0, self.protocol + "\n", "")
        self.assertEqual(args[1:6], ["api", "--hostname", "github.com", "--include", "--method"])
        self.assertNotIn("GH_DEBUG", kwargs["env"])
        self.requests.append(args[6:])
        self.assertTrue(self.replies, args)
        status, data, headers = self.replies.pop(0)
        text = f"HTTP/2.0 {status} status\r\n" + "".join(f"{k}: {v}\r\n" for k, v in headers.items())
        text += "\r\n" + json.dumps(data)
        return subprocess.CompletedProcess(args, int(status >= 400), text, "")

    def send(self):
        tools["publish"](self.repos, self.args)
        self.assertFalse(self.replies)

    def created(self, key):
        self.replies.extend([(200, {"login": "example"}, {}),
                             (201, {"full_name": "example/revelation-" + key,
                                    "visibility": "public", "private": False}, {})])

    def limited(self, headers):
        self.replies.extend([(200, {"login": "example"}, {}),
                             (403, {"message": "You have exceeded a secondary rate limit "
                                               "and have been temporarily blocked from content creation."}, headers)])

    def test_first_failure_blocks_new_process_and_backoff_doubles(self):
        self.limited({"X-GitHub-Request-Id": "ABCD:1234", "X-RateLimit-Remaining": "100",
                      "X-RateLimit-Reset": str(self.now + 10), "Secret": "never-save"})
        with self.assertRaisesRegex(ValueError, "ABCD:1234"):
            self.send()
        saved = self.state.read_text()
        self.assertNotIn("never-save", saved)
        self.assertEqual(json.loads(saved)["retry_at"], self.now + 3600)
        self.assertEqual(self.state.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.requests[-1], ["POST", "user/repos", "--raw-field", "name=revelation-core",
                                            "--field", "private=false"])
        self.assertEqual(len(self.requests), 2)
        self.requests.clear()
        self.now += 1625  # the 27 min 5 s interval between the two reported failures
        self.args.execute = False
        self.send()
        self.assertIn("1975", self.output.getvalue())
        self.args.execute = True
        with self.assertRaisesRegex(ValueError, "Запросы не отправлены"):
            self.send()
        self.assertEqual(self.requests, [])
        self.assertEqual(self.waited, [])
        self.assertEqual(self.state.read_text(), saved)
        self.assertFalse(self.pushed)
        self.now += 1975
        self.limited({})
        with self.assertRaisesRegex(ValueError, "7200"):
            self.send()
        self.assertEqual(len(self.requests), 2)
        self.assertEqual(json.loads(self.state.read_text())["retry_at"], self.now + 7200)

    def test_throttle_persists_after_batch_and_resume(self):
        self.args.batch = 1
        self.args.execute = False
        self.send()
        self.assertFalse(self.state.parent.exists())
        self.assertFalse(self.requests)
        self.args.execute = True
        self.created("core")
        self.send()
        self.now += 25
        self.args.batch = None
        self.limited({"retry-after": "345"})
        with self.assertRaisesRegex(ValueError, "Retry-After"):
            self.send()
        self.assertEqual(self.waited, [65])
        self.assertEqual(self.pushed, ["revelation-core"])
        self.assertEqual(json.loads(self.state.read_text())["retry_at"], self.now + 345)
        self.now += 345
        self.created("services")
        self.created("bar")
        self.send()
        self.assertEqual(self.waited, [65, 90])
        self.assertEqual(self.pushed, ["revelation-core", "revelation-services", "revelation-bar"])
        self.assertEqual(json.loads(self.state.read_text()), {"last_created": self.now})
        self.send()  # no new requests when origin/main is current
        self.assertEqual(len(self.requests), 8)

    def test_429_during_visibility_check_obeys_the_later_reset(self):
        tools["git"](self.repos[0], "remote", "add", "origin", "https://github.com/example/revelation-core.git")
        self.replies.append((429, {"message": "Try again later."},
                             {"Retry-After": "11", "x-ratelimit-remaining": "0",
                              "X-RateLimit-Reset": str(self.now + 500)}))
        with self.assertRaisesRegex(ValueError, "X-RateLimit-Reset"):
            self.send()
        self.assertEqual(json.loads(self.state.read_text())["retry_at"], self.now + 500)
        self.assertEqual(self.requests, [["GET", "repos/example/revelation-core"]])
        self.assertFalse(self.pushed)

    def test_permissions_403_is_not_a_rate_limit(self):
        self.replies.extend([(200, {"login": "example"}, {}),
                             (403, {"message": "Resource not accessible"}, {"x-ratelimit-remaining": "77"})])
        with self.assertRaisesRegex(ValueError, "Resource not accessible"):
            self.send()
        self.assertFalse(self.state.exists())
        self.assertFalse(self.pushed)
        self.assertEqual(tools["git"](self.repos[0], "remote"), "")

    def test_existing_repository_resumes_push_without_another_creation(self):
        repo = self.repos[0]
        self.repos = [repo]
        tools["git"](repo, "remote", "add", "origin", "https://github.com/example/revelation-core.git")
        self.replies.append((200, {"full_name": "example/revelation-core",
                                   "visibility": "public", "private": False}, {}))
        self.send()
        self.send()
        self.assertEqual(self.requests, [["GET", "repos/example/revelation-core"]])
        self.assertEqual(self.pushed, ["revelation-core"])
        self.assertFalse(self.state.exists())

    def test_private_ssh_and_exact_batch(self):
        self.protocol = "ssh"
        self.args.public = False
        self.args.batch = 1
        self.args.missing_only = True
        self.args.interval = 180
        self.args.execute = False
        self.send()
        self.assertIn("--private --missing-only --batch 1 --interval 180 --execute", self.output.getvalue())
        self.assertNotIn("revelation-services", self.output.getvalue())
        self.args.execute = True
        self.replies.extend([(200, {"login": "example"}, {}),
                             (201, {"full_name": "example/revelation-core", "visibility": "private",
                                    "private": True}, {})])
        self.send()
        self.assertEqual(self.requests[-1][-1], "private=true")
        self.assertEqual(tools["git"](self.repos[0], "remote", "get-url", "origin"),
                         "git@github.com:example/revelation-core.git")

    def test_parallel_run_and_changed_worktree_stop_before_network_io(self):
        api = tools["github_api"]
        with api.exclusive(self.state.parent / "publish.lock"), self.assertRaisesRegex(ValueError, "уже выполняется"):
            self.send()
        (self.repos[0] / "changed").write_text("local draft")
        with self.assertRaisesRegex(ValueError, "Изменился репозиторий"):
            self.send()
        self.assertFalse(self.requests)
        self.assertFalse(self.pushed)

    def test_never_creates_under_another_account_or_pushes_wrong_visibility(self):
        self.replies.extend([(200, {"login": "other"}, {}), (404, {"message": "Not Found"}, {})])
        with self.assertRaisesRegex(ValueError, "Not Found"):
            self.send()
        self.assertEqual(self.requests, [["GET", "user"], ["GET", "orgs/example"]])
        self.replies.extend([(200, {"login": "other"}, {}), (200, {"login": "Example"}, {}),
                             (201, {"full_name": "Example/revelation-core", "private": True,
                                    "visibility": "private"}, {})])
        with self.assertRaisesRegex(ValueError, "Different visibility"):
            self.send()
        self.assertEqual(self.requests[-1][:2], ["POST", "orgs/example/repos"])
        self.assertFalse(self.pushed)
        self.assertEqual(tools["git"](self.repos[0], "remote"), "")
