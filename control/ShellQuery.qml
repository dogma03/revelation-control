import QtQuick
import Quickshell.Io

// Poll one JSON endpoint only while its Control page is visible.
QtObject {
    id: query
    required property bool active
    required property string method
    required property int interval
    property int initialDelay: 0
    property string argument: ""
    property var data: null
    property bool offline: false
    property bool ready: false
    readonly property bool busy: job.running
    function send(action = argument) {
        if (!active || busy || !ready) return
        retry.stop()
        job.reply = ""
        job.command = ["qs","-c","kiroshi","ipc","call","kiroshiTools",method].concat(action ? [action] : [])
        job.running = true
        timeout.restart()
    }
    function start() {
        if (!active || !ready) return
        if (!initialDelay) send()
        else { retry.interval = initialDelay; retry.restart() }
    }
    Component.onCompleted: { ready = true; start() }
    onActiveChanged: {
        if (active) start()
        else retry.stop()
    }
    readonly property Process job: Process {
        property string reply
        stdout: StdioCollector { onStreamFinished: job.reply = text.trim() }
        onExited: code => {
            query.timeout.stop()
            let parsed = null
            try { if (!code) parsed = JSON.parse(reply) } catch(e) {}
            query.offline = !parsed || typeof parsed !== "object"
            query.data = query.offline ? null : parsed
            if (parsed?.pending && query.active) {
                query.retry.interval = 400
                query.retry.restart()
            }
        }
    }
    readonly property Timer timeout: Timer {
        interval: 3500
        onTriggered: if (query.busy) query.job.running = false
    }
    readonly property Timer retry: Timer { interval: 400; onTriggered: query.send() }
    readonly property Timer poll: Timer {
        interval: query.interval
        running: query.active
        repeat: true
        onTriggered: query.send()
    }
}
