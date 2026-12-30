"""Build actual Git checkouts in a temporary profile and test independent compositions."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from harness import Desktop, FULL, QML, ITEMS, ROOT, isolated
from manager import catalog, profile
import scene


@FULL
class Transactions(Desktop):
    def test_migration_rollback_and_locker(self):
        self.legacy()
        before = profile.fingerprint(self.profile)
        self.bundle("--source", ROOT.parent)
        self.assertEqual(self.manager("status")["kind"], "legacy")
        new = self.manager("migrate", "core")
        self.assertEqual(new["requested"], ["core"])
        launcher = self.profile / "kiroshi-lock/lock"
        self.assertIn("exec hyprlock", launcher.read_text())
        self.assertTrue(os.access(launcher, os.X_OK))
        self.assertEqual(self.manager("rollback")["kind"], "legacy")
        self.assertEqual(profile.fingerprint(self.profile), before)
        self.assertEqual(self.manager("rollback")["generation"], new["generation"])
        self.manager("set", "--empty")
        self.assertTrue(launcher.exists())
        # A third change must never garbage-collect the original profile.
        vault = self.profile.parent / ".revelation"
        copies = list(vault.glob("generation-*/extra.conf"))
        self.assertEqual(len(copies), 1)
        self.assertEqual(profile.fingerprint(copies[0].parent), before)

    def test_bad_checkout_and_local_changes_do_not_destroy_previous_profile(self):
        first = self.manager("install", "core")
        before = profile.fingerprint(self.profile)
        source = self.home / "source"
        bad = source / "revelation-core"
        bad.mkdir(parents=True)
        (bad / "module.json").write_text("{}")
        self.command("git", "init", "-q", "-b", "main", bad)
        self.assertIn("Missing local repository", self.manager("install", "bar", "--source", source,
                                                                "--expect", first["generation"], fail=True))
        self.assertEqual(profile.fingerprint(self.profile), before)
        self.assertEqual(self.manager("check")["generation"], first["generation"])
        self.assertIn("Profile changed", self.manager("set", "--empty", "--expect", "stale", fail=True))
        (self.profile / "Theme.qml").write_text("local change")
        for action in (("check",), ("rollback",), ("update",), ("set", "--empty")):
            self.assertIn("Theme.qml", self.manager(*action, fail=True))
        self.assertEqual((self.profile / "Theme.qml").read_text(), "local change")

    def test_bad_archive_or_manifest_and_replacement_versions(self):
        self.manager("install", "core")
        source = self.home / "repos"
        repo = source / "revelation-core"
        self.command("git", "clone", "-q", "--no-local", ROOT.parent / "revelation-core", repo)
        old = self.manager("check")
        self.manager("source", source)

        def commit():
            self.command("git", "-C", repo, "add", "-A")
            self.command("git", "-C", repo, "-c", "user.name=test", "-c", "user.email=test@invalid",
                         "commit", "-qm", "fixture")

        link = repo / "profile/Outside"
        link.symlink_to("/dev/null")
        commit()
        self.assertIn("archive", self.manager("update", "core", fail=True))
        link.unlink()
        manifest = repo / "module.json"
        previous = manifest.read_text()
        manifest.write_text(json.dumps({**json.loads(previous), "api": 999}))
        commit()
        self.assertIn("Invalid module", self.manager("update", "core", fail=True))
        self.assertEqual(self.manager("check")["generation"], old["generation"])
        manifest.write_text(previous)
        theme = repo / "profile/Theme.qml"
        theme.write_text(theme.read_text() + "\n// committed fixture\n")
        commit()
        theme.write_text("uncommitted draft")
        version = self.manager("update", "core")["generation"]
        self.assertNotEqual(version, old["generation"])
        self.assertIn("// committed fixture", (self.profile / "Theme.qml").read_text())
        self.assertEqual(self.manager("update")["generation"], version)
        self.assertEqual(self.manager("rollback")["generation"], old["generation"])

    def test_incomplete_inventory_cannot_authorize_removal(self):
        self.manager("install", "core")
        marker = self.profile / profile.MARKER
        data = json.loads(marker.read_text())
        del data["hashes"]
        marker.write_text(json.dumps(data))
        self.assertIn("inventory", self.manager("remove", "core", fail=True))
        self.assertTrue((self.profile / "shell.qml").is_file())


@FULL
class Combinations(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.home = Path(tmp.name)
        cls.env = isolated(cls.home)
        cls.full = cls.home / "config/quickshell/kiroshi"
        subprocess.run([ROOT / "revelation.py", "install", "--source", ROOT.parent,
                        *catalog.feature_ids(ITEMS)], env=cls.env, cwd=cls.home, check=True,
                       stdout=subprocess.DEVNULL, timeout=360)
        cls.state = profile.inspect(cls.full)
        profile.verify(cls.full, cls.state)

    def test_helpers_and_optional_locker(self):
        self.assertEqual(set(self.state["modules"]), set(ITEMS))
        for row in ITEMS.values():
            for name in row["binaries"]:
                self.assertTrue(os.access(self.full / name, os.X_OK), name)
            for target, source in row["copies"].items():
                self.assertEqual((self.full / target).read_bytes(), (self.full / source).read_bytes())
        self.assertTrue(os.access(self.full / "kiroshi-lock/lock", os.X_OK))

    @QML
    def test_preview_uses_the_installed_lock_files(self):
        with tempfile.TemporaryDirectory() as home:
            env, entry = scene.stage(Path(home), self.full / "kiroshi-lock", {})
            entry = entry.with_name("Preview.qml")
            timer = 'Timer { interval: 300; running: true; onTriggered: { console.log("Preview ready"); Qt.quit() } }'
            entry.write_text(entry.read_text().rsplit("}", 1)[0] + timer + "\n}\n")
            self.assertIn("Preview ready", scene.run_scene(env, entry))

    @unittest.skipUnless(Path("/usr/lib/qt6/bin/qmltestrunner").is_file(), "requires QtTest")
    def test_pointer_and_volume_use_their_respective_repositories(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            (home / "profile").mkdir()
            for name in ("BarPointer.qml", "VolumeInput.qml"):
                shutil.copy2(self.full / name, home / "profile")
            script = home / "tests/tst_bar_pointer.qml"
            script.parent.mkdir()
            shutil.copy2(ROOT / "tests/check-bar-pointer.qml", script)
            env = isolated(home)
            subprocess.run(["/usr/lib/qt6/bin/qmltestrunner","-platform","offscreen","-input",script],
                           env=env, cwd=home, timeout=15, check=True)

    def test_use_installed_parts_even_after_source_is_disconnected(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            env = isolated(home)
            dst = home / "config/quickshell/kiroshi"
            shutil.copytree(self.full, dst)
            saved = home / "data/revelation/source.json"
            saved.parent.mkdir(parents=True)
            saved.write_text(json.dumps({"source": str(home / "unplugged")}))

            def call(*args, fail=False):
                result = subprocess.run([ROOT / "revelation.py", *args, "--json"], env=env,
                                        text=True, cwd=home, capture_output=True, timeout=20)
                self.assertEqual(result.returncode != 0, fail, result.stderr)
                if not fail:
                    return json.loads(result.stdout)

            result = call("set", "widgets")
            self.assertTrue((dst / "DesktopWidgets.qml").exists())
            self.assertFalse((dst / "Bar.qml").exists())
            self.assertFalse((dst / "kiroshi-tray-close").exists())
            self.assertFalse((dst / "scripts/keyboard-light.py").exists())
            call("remove", "services", fail=True)
            call("update", "widgets", fail=True)
            self.assertEqual(call("check")["generation"], result["generation"])
            self.assertEqual(call("remove", "widgets")["kind"], "empty")
            self.assertFalse((dst / "shell.qml").exists())
            self.assertIn("exec wpctl", (dst / "kiroshi-audio").read_text())
            self.assertTrue(os.access(dst / "kiroshi-lock/lock", os.X_OK))
            self.assertEqual(call("rollback")["generation"], result["generation"])

    @QML
    def test_individual_modules_and_combinations(self):
        cases = list(ITEMS) + ["bar widgets", "bar panels", "notifications bar", "wallpapers panels",
                               "widgets lighting", "lock tools", "lighting captions tools",
                               "panels notifications", "all"]
        for case in cases:
            with self.subTest(case=case), tempfile.TemporaryDirectory() as home, tempfile.TemporaryDirectory() as out:
                ids = catalog.feature_ids(ITEMS) if case == "all" else case.split()
                changes = profile.plan(ITEMS, self.state, "set", ids)
                with patch.object(profile, "PROFILE", self.full):
                    profile.assemble(Path(out), ITEMS, self.state, changes, None)
                options = dict(privacyIndicator=False, asciiBoot=False, autoPresentation=False,
                               preventIdle=case == "services", pauseCovered=case == "widgets",
                               inbox=1, cpu=2, uptime=1)
                env, entry = scene.stage(Path(home), Path(out), options)
                if case == "widgets":
                    env.pop("MANGO_INSTANCE_SIGNATURE")
                test = "check-coverage.qml" if case == "widgets" else "check-profile.qml"
                check = (ROOT / "tests" / test).read_text()
                entry.write_text(entry.read_text().rsplit("}", 1)[0] + check + "}\n")
                self.assertIn("Profile ready", scene.run_scene(env, entry))
