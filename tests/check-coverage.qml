    Timer {
        property int step: 0
        interval: 160; repeat: true; running: true
        function check(value, label) {
            if (!value) { Qt.quit(); throw new Error("Widget coverage " + label) }
        }
        onTriggered: {
            const screen = Quickshell.screens[0]
            if (!step) {
                check(!Modules.has("bar") && !Modules.tools && Theme.barHeight === 0, "isolation")
                check(WidgetPrefs.watchWidgetCoverage && SessionFeed.requested, "subscription")
                SessionFeed.clients = [{output: screen.name, visible:true, visibilityKnown:true, full:true}]
                SessionFeed.ready = true
            } else if (step === 3) {
                check(WidgetPrefs.coveredOutputs.includes(screen.name), "pause when covered")
                SessionFeed.clients = []
            } else if (step > 3) {
                check(!WidgetPrefs.coveredOutputs.includes(screen.name), "resume when visible")
                console.log("Profile ready")
                Qt.quit()
            }
            ++step
        }
    }
