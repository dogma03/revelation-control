import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    FileView {
        id: editor
        path: Quickshell.env("XDG_CONFIG_HOME") + "/revelation/bar.toml"
        atomicWrites: true
        blockWrites: true
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        property int ticks: 0
        onTriggered: {
            ticks++
            if (ticks === 4) {
                Ui.openSettings()
                editor.setText('height = 51\nposition = "bottom"\nclock_format = "HH:mm:ss"\n[layout]\ncenter = ["clock"]\n')
            }
            if (ticks === 14) {
                if (Theme.barHeight !== 51 || Theme.barPosition !== "bottom" || !Ui.barsReady() ||
                    WidgetPrefs.barGroups[1][0] !== "clock" || !/^\d\d:\d\d:\d\d$/.test(Ui.barWindows[0].clockText(new Date()))) {
                    Qt.quit()
                    throw new Error("First TOML change did not reach the bar")
                }
                editor.setText('height = "invalid"\n')
            }
            if (ticks === 21) {
                if (Theme.barHeight !== 51) {
                    Qt.quit()
                    throw new Error("Invalid TOML changed the bar")
                }
                editor.setText('height = 51\nposition = "top"\n[layout]\nright = ["volume", "clock"]\n')
            }
            if (ticks > 21 && Theme.barPosition === "top" && Theme.barHeight === 51 &&
                WidgetPrefs.barGroups[2][1] === "clock" && Ui.barsReady()) {
                console.log("TOML ready")
                Qt.quit()
            }
            if (ticks === 55) Qt.quit()
        }
    }
}
