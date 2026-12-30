import QtQuick
import Quickshell
import Quickshell.Io

// The control app is bundled independently from the main shell, so keep this
// small output selector beside shell.qml instead of importing the shell tree.
Loader {
    id: lookup
    required property bool requested
    readonly property bool mango: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
        || (Quickshell.env("XDG_CURRENT_DESKTOP") || "").toLowerCase().split(":").includes("mango")
    active: requested && mango && Quickshell.screens.length > 1
    readonly property bool ready: !active || item?.finished === true
    readonly property var target: {
        if (!mango)
            return Quickshell.screens[0] || null
        return Quickshell.screens.find(s => s.name === item?.outputName) || Quickshell.screens[0] || null
    }
    sourceComponent: Component {
        Process {
            id: request
            property string outputName: ""
            property bool finished: false
            command: ["mmsg", "get", "last_open_surface"]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        request.outputName = JSON.parse(text).monitor || ""
                    } catch (e) {
                        console.warn("Life Vision Revelation Control: Mango не сообщил активный монитор")
                    }
                    request.finished = true
                }
            }
            property Timer deadline: Timer {
                interval: 500
                running: !request.finished
                onTriggered: {
                    request.running = false
                    request.finished = true
                }
            }
        }
    }
}
