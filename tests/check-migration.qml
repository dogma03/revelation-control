        Timer {
            property int step: 0
            property int ticks: 0
            property var pages: ["desktop", "openrgb", "shell", "power", "diagnostics",
                                 "bar", "panels", "ascii", "tools", "resources", "shortcuts", "modules"]
            interval: 130; running: true; repeat: true
            function check(value, hint) {
                if (!value) { Qt.quit(); throw new Error("Migration " + hint) }
            }
            function find(key) {
                navigate.destination = key
                return navigate.findItem(contentColumn)
            }
            onTriggered: {
                check(++ticks < 380, "timeout")
                if (inventory.busy) return
                check(!inventory.failure, inventory.failure)
                if (!inventory.ready) return
                if (step < pages.length) {
                    check(inventory.legacy && inventory.chosen.length === 11, "legacy mode")
                    if (pages[step - 1] === "openrgb") check(!!find("jump-borders") && !!find("paletteInput"), "appearance options")
                    if (pages[step - 1] === "tools") check(!!find("jump-screenshot") && !!find("jump-typing"), "optional tools")
                    const key = pages[step++]
                    win.goTo(key)
                    check(win.page === Settings.find(key)[1], "editor " + key)
                    return
                }
                switch (step++ - pages.length) {
                case 0:
                    find("clearModules").click()
                    check(!find("applyModules").enabled, "require selection")
                    find("module-widgets").click()
                    find("applyModules").click()
                    check(inventory.legacy && !inventory.busy, "require confirmation")
                    find("applyModules").click()
                    break
                case 1:
                    check(!inventory.legacy && inventory.has("widgets") && !inventory.has("bar"), "selected widgets")
                    find("rollbackModules").click()
                    find("rollbackModules").click()
                    break
                case 2:
                    check(inventory.legacy && find("startModules").enabled, "launch restored legacy desktop")
                    console.log("Module GUI ready")
                    Qt.quit()
                }
            }
        }
