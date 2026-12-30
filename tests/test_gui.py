import json
from pathlib import Path
import shutil
import tempfile
import unittest

from harness import build_environment, FULL, QML, ROOT
import scene


@QML
@FULL
class UserInterface(unittest.TestCase):
    def window(self, script, legacy=False):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        home = Path(temp.name)
        env, entry = scene.stage(home, ROOT / "control", dict(language="ru"))
        for name in ("revelation.py", "catalog.json"):
            shutil.copyfile(ROOT / name, home / name)
        for folder in ("manager", "control"):
            shutil.copytree(ROOT / folder, home / folder)
        # The real manager runs in the throwaway HOME. Other helpers can't
        # connect to the desktop or launch user applications.
        scene.stub(home / "bin/python3", """
for arg in "$@"; do
    case "$arg" in */revelation.py) exec /usr/bin/python3 "$@" ;; esac
done
exit 0""")
        env.update(PATH=f"{home}/bin:/usr/bin:/bin", REVELATION_SOURCE=str(ROOT.parent),
                   GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null", **build_environment())
        if legacy:
            old = home / "quickshell/kiroshi"
            old.mkdir(parents=True)
            for filename in ("Bar.qml", "Ui.qml", "WidgetPrefs.qml", "shell.qml"):
                (old / filename).write_text("old " + filename)
        test = (ROOT / "tests" / script).read_text()
        entry.write_text(entry.read_text().replace("id: win\n", "id: win\n" + test + "\n", 1))
        self.assertIn("Module GUI ready", scene.run_scene(env, entry, timeout=60))
        return home

    def test_install_remove_and_rollback(self):
        home = self.window("check-control-modules.qml")
        metadata = json.loads((home / "quickshell/kiroshi/.revelation.json").read_text())
        self.assertEqual(metadata["requested"], ["bar", "widgets"])

    def test_existing_desktop_and_migration(self):
        home = self.window("check-migration.qml", legacy=True)
        self.assertEqual((home / "quickshell/kiroshi/Bar.qml").read_text(), "old Bar.qml")
