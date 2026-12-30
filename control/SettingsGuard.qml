import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: guard
    readonly property string token: WidgetPrefs.values._barTrial?.token || ""
    readonly property bool pending: !!token
    readonly property bool busy: job.running || Object.keys(queue).length > 0
    property var queue: ({})
    property double now: Date.now()
    readonly property int seconds: Math.max(0,Math.ceil(((WidgetPrefs.values._barTrial?.expires || 0)-now)/1000))
    property string notice: ""
    property bool hadTrial: false
    onTokenChanged: {
        now = Date.now()
        if (!token && hadTrial && !job.running) notice = "restored"
        hadTrial = !!token
    }
    onNoticeChanged: if (notice) hide.restart()
    readonly property Timer hide: Timer { interval: 5500; onTriggered: guard.notice = "" }
    readonly property Timer countdown: Timer {
        running: guard.pending
        interval: 250
        repeat: true
        onTriggered: {
            guard.now = Date.now()
            // Also recover a pending trial left behind by a reboot.
            if (!guard.busy && guard.now > WidgetPrefs.values._barTrial.expires + 1500)
                guard.finish("revert")
        }
    }
    function protects(key) {
        return /^(bar|ascii|panel|border)/.test(key)
            || ["minimalBar","autoHideBar","conditionalModules","interfaceFont","accent","opacity",
                "widgetOrder","monitorWidgets","edgeWave","pauseCovered","adaptivePalette","customBorders"].includes(key)
            || WidgetPrefs.catalog.some(item => item[0] === key)
    }
    function submit(changes) {
        if (WidgetPrefs.values.safeSettings !== true || !Object.keys(changes).some(protects)) return false
        queue = Object.assign({},queue,changes)
        Qt.callLater(flush)
        return true
    }
    function flush() {
        if (job.running || !Object.keys(queue).length) return
        const request = queue
        queue = ({})
        run("apply",JSON.stringify(request))
    }
    function run(action, body) {
        notice = ""
        job.body = body
        job.result = ""
        job.exec(["python3","-I",Quickshell.shellPath("guard.py"),action,token])
    }
    function finish(action) {
        if (pending && !busy) run(action,"")
    }
    readonly property Process job: Process {
        property string body
        property string result
        stdinEnabled: true
        onStarted: if (body) write(body+"\n")
        stdout: StdioCollector { onStreamFinished: guard.job.result = text.trim() }
        onExited: code => {
            const outcome = code ? "failed" : result
            WidgetPrefs.storage.reload()
            if (!["applied","stale"].includes(outcome)) guard.notice = outcome || "failed"
            Qt.callLater(guard.flush)
        }
    }
    readonly property string message: {
        if (notice === "offline")
            return WidgetPrefs.label("Бар не ответил. Проверь, запущена ли обновлённая оболочка.",
                                     "No response from the bar. Check that the updated shell is running.")
        if (notice === "kept") return WidgetPrefs.label("Настройки сохранены","Settings kept")
        if (notice === "restored") return WidgetPrefs.label("Предыдущие настройки восстановлены","Previous settings restored")
        if (notice) return WidgetPrefs.label("Изменения не применены","Changes could not be applied")
        return ""
    }
}
