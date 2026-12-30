import QtQuick
import Quickshell
import Quickshell.Io

Process {
    id: job
    property var request: ({})
    property string error: ""
    signal completed(var reply)
    function run(data) {
        if (running) return
        error = ""
        request = data
        running = true
    }
    command: ["python3","-I",Quickshell.shellPath("maintenance.py")]
    stdinEnabled: true
    onStarted: write(JSON.stringify(request)+"\n")
    stdout: StdioCollector { id: out }
    onExited: code => {
        let result = null
        try { if (!code) result = JSON.parse(out.text) } catch(e) {}
        error = result ? result.error || "" : "failed"
        if (!error) completed(result)
    }
}
