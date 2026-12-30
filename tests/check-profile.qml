    Timer {
        id: check
        property int index: 0
        repeat: true
        interval: 110
        running: true
        onTriggered: {
            const actions = []
            if (Modules.has("launcher")) actions.push(() => Ui.toggleLauncher())
            if (Modules.has("panels")) {
                actions.push(() => Ui.toggleCalendar(), () => Ui.togglePower(),
                    () => Ui.toggleAudio(Ui.focusedScreen), () => Ui.toggleBattery(Ui.focusedScreen),
                    () => Ui.toggleSys(), () => Ui.toggleWifi(), () => Ui.toggleBt(), () => Ui.toggleCapture(Ui.focusedScreen))
                if (Modules.has("wallpapers")) actions.push(() => Ui.toggleWallpaper())
                if (Modules.has("notifications")) actions.push(() => Ui.toggleNotify())
            }
            if (!index) {
                if (Modules.has("bar") !== Ui.barsReady()) {
                    Qt.quit()
                    throw new Error("Unexpected bar availability")
                }
                for (const key of ["services","launcher","captions","tools","notifications","lighting"])
                    if (Modules.has(key) !== !!Modules[key]) {
                        Qt.quit()
                        throw new Error("Invalid service " + key)
                    }
            }
            if (index < actions.length) {
                actions[index++]()
                return
            }
            Ui.closeAll()
            console.log("Profile ready", JSON.stringify(WidgetPrefs.installedParts))
            Qt.quit()
        }
    }
