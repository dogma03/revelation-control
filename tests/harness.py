"""Throwaway XDG trees for CLI and QML tests, without host session access."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from manager import catalog

ITEMS = catalog.load()
SIBLINGS = all((ROOT.parent / f"revelation-{key}/.git").exists() for key in ITEMS)
FULL = unittest.skipUnless(SIBLINGS, "requires sibling module checkouts")
QML = unittest.skipUnless(shutil.which("qs"), "requires Quickshell")


def build_environment():
    return dict(CARGO_HOME=os.getenv("CARGO_HOME") or str(Path.home() / ".cargo"),
                RUSTUP_HOME=os.getenv("RUSTUP_HOME") or str(Path.home() / ".rustup"))


def isolated(home):
    return dict(HOME=str(home), XDG_CONFIG_HOME=str(home / "config"),
                XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
                XDG_STATE_HOME=str(home / "state"), XDG_RUNTIME_DIR=str(home),
                DBUS_SESSION_BUS_ADDRESS=f"unix:path={home}/stub",
                DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/stub",
                KIROSHI_LANGUAGE="en", PATH=f"{home}/bin:/usr/bin:/bin",
                GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null",
                LANG="C.UTF-8", **build_environment())


class Desktop(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="revelation test ")
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.env = isolated(self.home)
        self.profile = self.home / "config/quickshell/kiroshi"
        self.bin = self.home / ".local/bin"
        self.cli = ROOT / "revelation.py"
        (self.home / "bin").mkdir()

    def command(self, *args, fail=False):
        result = subprocess.run(list(map(str, args)), env=self.env, cwd=self.home, timeout=120,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode != 0, fail, f"{args!r}\n{result.stdout}\n{result.stderr}")
        self.assertNotIn("Traceback", result.stderr)
        return result.stderr if fail else result.stdout

    def manager(self, action, *args, fail=False):
        out = self.command(self.cli, action, "--json", *args, fail=fail)
        return out if fail else json.loads(out)

    def bundle(self, *args):
        source = ROOT / "target/kiroshi-control.run"
        if not source.is_file():
            self.skipTest("run make control-bundle first")
        plain = self.home / "installer.run"
        shutil.copy2(source, plain)
        self.command(plain, "install", *args)
        self.cli = self.bin / "revelation"
        self.assertTrue(self.cli.is_file())

    def legacy(self):
        self.profile.mkdir(parents=True)
        for name in ("shell.qml", "Bar.qml", "Ui.qml", "WidgetPrefs.qml", "extra.conf"):
            (self.profile / name).write_text("old " + name)
        locker = self.profile / "kiroshi-lock/lock"
        locker.parent.mkdir()
        locker.write_text("original locker")
        locker.chmod(0o755)
