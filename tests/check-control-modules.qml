        Timer {
            property int step: 0
            property int ticks: 0
            interval: 90; running: true; repeat: true
            function check(value, hint) {
                if (!value) { Qt.quit(); throw new Error("Module check " + hint) }
            }
            function find(key) {
                navigate.destination = key
                return navigate.findItem(contentColumn)
            }
            onTriggered: {
                check(++ticks < 260, "timeout at " + step)
                if (inventory.busy) return
                check(!inventory.failure, inventory.failure)
                if (!inventory.ready) return
                switch (step++) {
                case 0:
                    check(win.page === 10 && inventory.cards.length === 11, "standalone")
                    check(inventory.state.kind === "empty" && !win.pageAvailable(0), "clean profile")
                    check(!find("applyModules").enabled, "empty selection")
                    check(find("module-bar").width > 155, "module card width")
                    find("module-bar").click()
                    break
                case 1:
                    check(inventory.resolved.length === 3 && inventory.chosen[0] === "bar", "bar dependencies")
                    check(find("applyModules").enabled, "install enabled")
                    find("applyModules").click()
                    break
                case 2:
                    check(inventory.has("bar") && !inventory.has("widgets"), "bar only")
                    win.goTo("bar")
                    break
                case 3:
                    check(win.page === 5, "editor")
                    win.goTo("desktop")
                    break
                case 4:
                    check(win.page === 10 && inventory.highlight === "widgets", "missing module link")
                    find("module-widgets").click()
                    find("applyModules").click()
                    break
                case 5:
                    check(inventory.has("bar") && inventory.has("widgets"), "second module")
                    find("module-bar").click()
                    find("applyModules").click()
                    check(!inventory.busy && inventory.has("bar"), "confirm removal")
                    find("applyModules").click()
                    break
                case 6:
                    check(!inventory.has("bar") && inventory.has("widgets"), "widgets without bar")
                    check(!win.pageAvailable(5), "no bar settings")
                    find("rollbackModules").click()
                    find("rollbackModules").click()
                    break
                case 7:
                    check(inventory.has("bar") && inventory.has("widgets"), "rollback")
                    WidgetPrefs.save("language","en")
                    break
                case 8:
                    check(find("applyModules").text === "Apply", "translated controls")
                    win.goTo("appearance")
                    break
                case 9:
                    check(!!find("jump-motion") && !find("jump-borders"), "only bar animation settings")
                    check(!find("jump-wallpaper") && !find("paletteInput"), "no wallpaper editor")
                    win.goTo("wallpaper")
                    break
                case 10:
                    check(win.page === 10 && inventory.highlight === "wallpapers", "wallpaper link")
                    win.goTo("tools")
                    break
                case 11:
                    check(!!find("jump-presentation") && !find("jump-screenshot") && !find("jump-typing"), "services only")
                    win.goTo("ascii")
                    break
                case 12:
                    check(!!find("asciiLowBattery") && !find("asciiVolume") && !find("asciiMusic"), "ASCII filters")
                    win.goTo("screenshot")
                    break
                case 13:
                    check(win.page === 10 && inventory.highlight === "tools", "tools link")
                    console.log("Module GUI ready")
                    Qt.quit()
                }
            }
        }
