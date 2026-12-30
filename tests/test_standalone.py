"""End-to-end installs with no Control files, no network and no live session."""
import json
from pathlib import Path
import shutil
import tempfile
import tomllib

from harness import Desktop, FULL, ROOT, QML
import scene


@FULL
class Standalone(Desktop):
    def setUp(self):
        super().setUp()
        self.env["GIT_ALLOW_PROTOCOL"] = "file"
        self.source = self.home / "Local git"
        self.cli = self.bin / "revelation"
        self.config = self.home / "config/revelation"
        self.runtime = self.home / "config/kiroshi-control.json"
        self.bar = self.config / "bar.toml"
        for name in ("sudo", "gh", "pacman", "qs"):
            scene.stub(self.home / "bin" / name, 'echo "$0" >> "$HOME/unexpected"; exit 72')
        self.addCleanup(self.assert_no_external_commands)

    def assert_no_external_commands(self):
        self.assertFalse((self.home / "unexpected").exists())

    def clone(self, *parts):
        for key in parts:
            repo = "revelation-" + key
            self.command("git", "clone", "-q", "--no-local", ROOT.parent / repo, self.source / repo)
        return self.source / repo / "install.sh"

    def test_local_install_config_and_remove_without_control_or_sources(self):
        script = self.clone("core", "services", "bar")
        plan = json.loads(self.command(script, "--offline", "--plan"))
        self.assertEqual(plan["resolved"], ["core", "services", "bar"])
        self.assertFalse(self.profile.exists())
        self.assertFalse(self.cli.exists())
        self.command(script, "--offline")
        self.assertEqual(self.manager("check")["requested"], ["bar"])
        self.assertEqual({p.name for p in self.config.iterdir()}, {"bar.toml", "services.toml", "common.toml"})
        self.assertFalse((self.home / "data/revelation/control").exists())
        self.assertFalse((self.bin / "revelation-control").exists())
        self.assertFalse((self.bin / "kiroshi-control").exists())
        self.assertFalse((self.cli.resolve().parent / "manager/setup.py").exists())
        for file in ("Launcher.qml", "DesktopWidgets.qml", "Panels.qml", "Wallpaper.qml", "Notif.qml"):
            self.assertFalse((self.profile / file).exists())
        self.assertFalse(self.runtime.exists())
        self.assertEqual(self.command(self.cli, "config", "path", "bar").strip(), str(self.bar))
        text = self.bar.read_text().replace('style = "classic"', 'style = "compact"')
        self.bar.write_text(text)
        self.command(self.cli, "config", "check")
        self.assertFalse(self.runtime.exists())
        self.manager("config", "sync")
        self.assertEqual(json.loads(self.runtime.read_bytes()), {"barStyle": "compact"})
        # Simulate changing a different preference from the shell or GUI.
        self.runtime.write_text('{"barStyle":"spacious","foo":99}')
        text = text.replace('position = "top"', 'position = "bottom"')
        self.bar.write_text(text)
        self.manager("config", "sync")
        current = dict(barStyle="spacious", barEdge="bottom", foo=99)
        self.assertEqual(json.loads(self.runtime.read_bytes()), current)
        stamp = self.runtime.stat().st_mtime_ns
        self.assertEqual(self.manager("config", "sync")["changed"], [])
        self.assertEqual(self.runtime.stat().st_mtime_ns, stamp)
        self.assertEqual(tomllib.loads(self.command(self.cli, "config", "show", "bar"))["style"], "spacious")
        self.manager("config", "apply", "bar")
        self.assertEqual(json.loads(self.runtime.read_bytes())["barStyle"], "compact")
        # Edits in any selected file are validated as a group.
        original = self.runtime.read_bytes()
        self.bar.write_text('position="top"\n')
        other = self.config / "services.toml"
        former = other.read_bytes()
        other.write_text("ping = \n")
        self.assertIn("services.toml", self.manager("config", "sync", fail=True))
        self.assertEqual(self.runtime.read_bytes(), original)
        other.write_bytes(former)
        self.bar.write_text('layout.center=["clock"]\nlayout.left=["clock"]\n')
        self.assertIn("clock", self.manager("config", "apply", fail=True))
        self.assertEqual(self.runtime.read_bytes(), original)
        self.bar.write_text(text + "\n# My hand-written comment\n")
        self.command(script, "--offline")
        self.assertTrue(self.bar.read_text().endswith("# My hand-written comment\n"))
        shutil.rmtree(self.source)
        self.manager("config", "check")
        self.manager("check")
        self.assertEqual(self.manager("remove", "bar")["kind"], "empty")
        self.assertTrue(self.bar.is_file())
        self.assertEqual(self.manager("rollback")["requested"], ["bar"])

    def test_github_bootstrap_uses_pinned_files_only(self):
        # Rewrite only the two exact GitHub fetch URLs to local repos. Git
        # itself is also forbidden to use any protocol except file.
        script = self.clone("bar")
        repo = self.home / "my bar"
        script.parent.rename(repo)
        script = repo / "install.sh"
        self.command("git", "-C", repo, "remote", "set-url", "origin", "git@github.com:example/revelation-bar.git")
        self.assertIn("Missing revelation-core", self.command(script, "--offline", fail=True))
        self.assertFalse(self.profile.exists())
        self.env["TEST_MIRROR"] = str(ROOT.parent)
        git = self.home / "bin/git"
        git.write_text("""#!/usr/bin/python3 -IB
import os
import sys
import pathlib
args = sys.argv[1:]
if "fetch" in args:
    url, pin = args[-2:]
    name = url.split("/")[-1].removesuffix(".git")
    assert name in ("revelation-core", "revelation-services")
    assert url == "https://github.com/example/" + name + ".git"
    with (pathlib.Path.home()/"fetched").open("a") as log:
        print(name, pin, file=log)
    args[-2] = os.environ["TEST_MIRROR"] + "/" + name
    args[args.index("protocol.file.allow=never")] = "protocol.file.allow=always"
os.execv("/usr/bin/git", ["git"] + args)
""")
        git.chmod(0o755)
        self.command(script)
        lines = (self.home / "fetched").read_text().splitlines()
        self.assertEqual(lines, [f"revelation-{key} " + self.command(
            "git", "-C", ROOT.parent / ("revelation-" + key), "rev-parse", "HEAD").strip()
            for key in ("core", "services")])
        source = json.loads((self.cli.resolve().parent / "standalone.json").read_text())["repositories"]
        self.assertEqual(source["bar"], str(repo))
        self.assertEqual(source["services"], "https://github.com/example")
        self.assertEqual(self.manager("check")["requested"], ["bar"])
        self.assertFalse((self.home / "data/revelation/control").exists())
        self.assertEqual(len(list(self.config.glob("*.toml"))), 3)

    def test_core_cli_gui_coexist_and_legacy_requires_consent(self):
        self.legacy()
        script = self.clone("core")
        self.assertIn("migrate", self.command(script, "--offline", fail=True))
        self.assertEqual((self.profile / "Bar.qml").read_text(), "old Bar.qml")
        self.command(script, "--offline", "--migrate")
        old = self.manager("check")["generation"]
        self.bundle("--source", self.source)
        self.assertEqual(self.manager("check")["generation"], old)
        self.command(script, "--offline")
        self.assertEqual(self.manager("check")["generation"], old)
        self.assertEqual(self.manager("rollback")["kind"], "legacy")

    def test_unrelated_executable_is_preserved(self):
        script = self.clone("core")
        self.bin.mkdir(parents=True)
        self.cli.write_text("unrelated")
        self.assertIn("already exists", self.command(script, "--offline", fail=True))
        self.assertEqual(self.cli.read_text(), "unrelated")
        self.assertFalse(self.profile.exists())

    def test_unrelated_incomplete_repository_does_not_block(self):
        script = self.clone("bar", "core")
        self.command(script, "--offline")
        self.assertEqual(self.manager("check")["requested"], ["core"])
        self.assertFalse(self.bar.exists())
        editor = self.home / "bin/write-toml"
        scene.stub(editor, "echo 'language = \"en\"' > \"$1\"")
        self.env["EDITOR"] = "write-toml"
        self.command(self.cli, "config", "edit", "common")
        self.assertEqual(json.loads(self.runtime.read_bytes())["language"], "en")

    def test_independent_installer_retains_existing_parts(self):
        self.bundle("--source", ROOT.parent)
        self.manager("install", "widgets")
        widget = self.profile / "DesktopWidgets.qml"
        before = widget.read_bytes()
        shutil.rmtree(self.home / "data/revelation/control")
        self.manager("check")
        self.manager("config", "check", "widgets")
        self.command(self.clone("core", "services", "bar"), "--offline")
        self.assertEqual(self.manager("check")["requested"], ["widgets", "bar"])
        self.assertEqual(widget.read_bytes(), before)
        self.assertTrue(self.bar.exists())
        self.assertEqual(self.manager("remove", "bar")["requested"], ["widgets"])
        self.assertEqual(widget.read_bytes(), before)

    @QML
    def test_running_bar_live_reload_after_atomic_save(self):
        self.command(self.clone("core", "services", "bar"), "--offline")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            env, entry = scene.stage(root, self.profile, {})
            # Real config and CLI. The test window and all device helpers
            # remain isolated in the offscreen scene.
            for name in ("HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"):
                env[name] = self.env[name]
            scene.stub(root / "bin/xdg-open", 'printf "%s" "$1" > "$HOME/opened"')
            fixture = ROOT / "tests/check-toml.qml"
            shutil.copy2(fixture, entry.parent / "TomlTest.qml")
            entry.write_text(entry.read_text().rsplit("}", 1)[0] + "    TomlTest {}\n}\n")
            log = scene.run_scene(env, entry)
            self.assertIn("TOML ready", log, log)
            self.assertEqual((self.home / "opened").read_text(), str(self.bar))
            self.assertEqual(json.loads(self.runtime.read_bytes())["barHeight"], 51)
