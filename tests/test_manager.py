import copy
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch

from harness import Desktop, ITEMS, ROOT
from manager import catalog, profile, sources


class FirstInstall(Desktop):
    def test_standalone_bundle_and_dry_run(self):
        for name in ("git", "cargo", "sudo", "qs", "pacman"):
            program = self.home / "bin" / name
            program.write_text('#!/bin/sh\necho "$0" >> "$HOME/unexpected"\nexit 77\n')
            program.chmod(0o755)
        self.bundle()
        self.bundle()  # second run is safe
        self.assertFalse((self.home / "config").exists())
        self.assertEqual(self.manager("status")["source"], "")
        self.assertEqual(self.manager("list")["kind"], "empty")
        plan = self.manager("install", "bar", "--plan")
        self.assertEqual(plan["resolved"], ["core", "services", "bar"])
        self.assertNotIn("lighting", plan["automatic"])
        self.assertNotIn("openrgb", plan["packages"])
        self.assertFalse(self.profile.parent.exists())
        self.assertFalse((self.home / "unexpected").exists())
        self.assertEqual(self.command(self.bin / "revelation-control", "modules", "list", "--json"),
                         self.command(self.cli, "list", "--json"))
        root = (self.bin / "revelation-control").resolve().parent
        command = self.cli.resolve().parent
        self.assertEqual(command.parent, self.home / "data/revelation/cli")
        self.assertFalse((command / "control").exists())
        self.assertFalse((command / "manager/setup.py").exists())
        self.assertTrue((root / "control/ModulesPage.qml").is_file())
        self.assertEqual([p.relative_to(root).as_posix() for p in root.rglob("shell.qml")],
                         ["control/shell.qml"])
        for name in ("Bar.qml", "DesktopWidgets.qml", "Panels.qml", "keyboard-light.py",
                     "kiroshi-telemetry", "kiroshi-palette", "captions.py", "LidSleep.qml"):
            self.assertFalse(list(root.rglob(name)), name)
        desktop = (self.home / "data/applications/kiroshi-control.desktop").read_text()
        self.assertIn(f'Exec="{self.bin}/revelation-control"', desktop)
        self.assertIn("Set the modules location", self.manager("install", "bar", fail=True))
        self.assertFalse(self.profile.exists())
        self.assertFalse((self.home / "unexpected").exists())

    def test_install_keeps_old_profile_and_preferences(self):
        self.legacy()
        before = profile.fingerprint(self.profile)
        desktop = self.home / "data/applications/kiroshi-control.desktop"
        desktop.parent.mkdir(parents=True)
        desktop.write_text("old launch entry")
        prefs = self.home / "config/kiroshi-control.json"
        prefs.write_text('{"language":"ru"}')
        self.bin.mkdir(parents=True)
        (self.bin / "kiroshi-control").write_text("existing alias")
        self.bundle()
        self.assertEqual((self.bin / "kiroshi-control").read_text(), "existing alias")
        self.assertEqual((self.home / "data/revelation/previous.desktop").read_text(), "old launch entry")
        self.assertEqual(self.manager("list")["kind"], "legacy")
        self.assertIn("migrate", self.manager("install", "bar", fail=True))
        self.assertEqual(set(self.manager("migrate", "--plan")["resolved"]), set(ITEMS))
        self.assertEqual(prefs.read_text(), '{"language":"ru"}')
        self.assertEqual(profile.fingerprint(self.profile), before)

    def test_refuse_to_overwrite_unrelated_user_launchers(self):
        self.bin.mkdir(parents=True)
        (self.bin / "revelation").write_text("mine")
        bundle = ROOT / "target/kiroshi-control.run"
        if not bundle.is_file():
            self.skipTest("run make control-bundle first")
        self.assertIn("already exists", self.command(bundle, "install", fail=True))
        self.assertEqual((self.bin / "revelation").read_text(), "mine")
        self.assertFalse((self.bin / "revelation-control").exists())

    def test_do_not_adopt_foreign_profile_or_symlink(self):
        self.profile.mkdir(parents=True)
        (self.profile / "shell.qml").write_text("unrelated")
        self.assertIn("Unrecognized profile", self.manager("migrate", fail=True))
        folder = self.profile.rename(self.home / "foreign")
        self.profile.symlink_to(folder)
        self.assertIn("symlink", self.manager("set", "core", fail=True))
        self.assertEqual((folder / "shell.qml").read_text(), "unrelated")

    def test_invalid_actions_and_sources(self):
        for args in [("migrate",), ("remove",), ("set",), ("install",), ("install", "unlisted"),
                     ("update",), ("rollback",), ("start",), ("source", self.home),
                     ("source", "https://wrong.invalid/user"), ("source", "https://github.com/org/repo")]:
            with self.subTest(args=args):
                self.manager(*args, fail=True)
        self.assertFalse(self.profile.exists())
        self.manager("source", "https://github.com/example/")
        self.assertEqual(self.manager("list")["source"], "https://github.com/example")

    def test_stop_without_files_uses_only_the_exact_running_profile(self):
        qs = self.home / "bin/qs"
        qs.write_text('#!/bin/sh\nif [ "$1" = list ]; then cat "$HOME/list"; exit; fi\necho "$*" >> "$HOME/stops"\n')
        qs.chmod(0o755)
        (self.home / "list").write_text(json.dumps([
            dict(config_path=str(self.profile / "shell.qml"), pid=745),
            dict(config_path=str(self.profile / "kiroshi-lock/shell.qml"), pid=746),
            dict(config_path=str(self.home / "control/shell.qml"), pid=747)]))
        self.manager("stop")
        self.assertEqual((self.home / "stops").read_text(), "kill --pid 745\n")


class Contracts(unittest.TestCase):
    def test_dependency_graph_and_conflicts(self):
        current = dict(kind="empty", requested=[], modules={})
        plan = profile.plan(ITEMS, current, "install", ["widgets", "bar", "widgets"])
        self.assertEqual(plan["resolved"], ["core", "services", "widgets", "bar"])
        current.update(kind="managed", modules=dict.fromkeys(plan["resolved"]), requested=plan["requested"])
        self.assertEqual(profile.plan(ITEMS, current, "remove", ["bar"])["remove"], ["bar"])
        with self.assertRaises(ValueError):
            profile.plan(ITEMS, current, "remove", ["core"])
        items = copy.deepcopy(ITEMS)
        items["core"]["requires"] = ["bar"]
        with self.assertRaises(ValueError):
            catalog.resolve(["bar"], items)

    def test_file_and_manifest_validation(self):
        for path in ("../outside", "a//b", "/abs", "dir/..", "a/./b", ".revelation.json", r"dir\file"):
            with self.subTest(path=path), self.assertRaises(ValueError):
                catalog.safe_path(path)
        item = ITEMS["widgets"].copy()
        item.pop("revision")
        for k, v in (("api", 0), ("entry", "A {}"), ("shared", ["a/b"]), ("exec", "invalid")):
            with self.subTest(k=k), self.assertRaises(ValueError):
                catalog.validate("widgets", {**item, k: v})
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            compose = profile.Composer(out)
            compose.put("a.qml", ROOT / "control/shell.qml", "core")
            (out / "b").symlink_to(out / "a.qml")
            with self.assertRaises(ValueError):
                compose.put("a.qml", ROOT / "control/shell.qml", "widgets")
            with self.assertRaises(ValueError):
                compose.put("b.qml", out / "b", "core")

    def test_remote_uses_the_pinned_revision_and_checks_response(self):
        owner = "https://github.com/example"
        row = ITEMS["core"]
        with patch.object(sources, "run", return_value=row["revision"]) as run:
            _, pin = sources.repository(owner, row, Path("/unused"))
            self.assertEqual(pin, row["revision"])
            fetch = run.call_args_list[1].args
            self.assertEqual(fetch[-2:], (owner + "/revelation-core.git", pin))
            self.assertIn("protocol.file.allow=never", fetch)
        with patch.object(sources, "run", return_value="f" * 40), self.assertRaises(ValueError):
            sources.repository(owner, row, Path("/unused"))

    def test_preferences_are_owned_by_control(self):
        validate = runpy.run_path(str(ROOT / "control/backup.py"))["validate"]
        values = {"captionLanguage":"auto", "captionTarget":"ru", "captionPosition":"hud", "captionSize":24}
        validate({"appearance": values})
        for key, value in (("captionSize", 29), ("captionPosition", "left"), ("captionTarget", "fr"),
                           ("captionLanguage", "xyz"), ("activeKey", "private"), ("captionEnabled", True)):
            with self.assertRaises(ValueError):
                validate({"appearance": {key: value}})
