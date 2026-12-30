pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// One command at a time. The selection is a draft until the user applies it.
// No periodic status process and no downloads when opening Control.
QtObject {
    id: store
    property var state: null
    property var chosen: []
    property string operation: ""
    property string failure: ""
    property string message: ""
    property string pendingSection: ""
    property string highlight: ""
    readonly property bool busy: operation !== ""
    readonly property bool ready: !!state
    readonly property bool legacy: state?.kind === "legacy"
    readonly property bool hasMotion: has("bar") || has("launcher") || has("panels")
    readonly property bool hasWallpaperEffects: has("wallpapers") && has("widgets")
    readonly property var catalog: state?.modules || []
    readonly property var cards: catalog.filter(m => !["core","services"].includes(m.id))
    readonly property var installed: catalog.filter(m => m.installed).map(m => m.id)
    readonly property var requested: legacy ? cards.map(m => m.id) : state?.requested || []
    readonly property var resolved: {
        const result = new Set()
        function visit(key) {
            if (result.has(key)) return
            result.add(key)
            const row = store.catalog.find(m => m.id === key)
            if (row) for (const dep of row.requires) visit(dep)
        }
        for (const key of chosen) visit(key)
        return Array.from(result)
    }
    readonly property var removed: (legacy ? cards.map(m => m.id) : installed).filter(k => !resolved.includes(k))
    readonly property var added: resolved.filter(k => !installed.includes(k))
    readonly property bool dirty: chosen.length !== requested.length || chosen.some(k => !requested.includes(k))
    readonly property string profile: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME")+"/.config")
                                      + "/quickshell/kiroshi/"
    function has(key) { return legacy || installed.includes(key) }
    function names(keys) {
        return catalog.filter(m => keys.includes(m.id)).map(m => WidgetPrefs.label(m.title[0],m.title[1])).join(", ")
    }
    function select(key, checked) {
        message = ""
        chosen = checked ? chosen.concat([key]) : chosen.filter(k => k !== key)
    }
    function invoke(action, args = []) {
        if (busy) return
        failure = ""
        message = ""
        operation = action
        const check = ["set","update","rollback","migrate","start","stop"].includes(action)
            ? ["--expect",state.generation] : []
        process.exec(["python3","-IB",Quickshell.shellPath("../revelation.py"),action,"--json"].concat(check,args))
    }
    function apply() {
        if (legacy && !chosen.length) return
        invoke(legacy ? "migrate" : "set", chosen.length ? chosen : ["--empty"])
    }
    function complete(result) {
        if (operation === "source") {
            state = Object.assign({}, state, {source: result.source})
            message = WidgetPrefs.label("Источник сохранён.","Source saved.")
            return
        }
        if (operation === "stop") {
            message = WidgetPrefs.label("Оболочка остановлена.","Shell stopped.")
            return
        }
        if (operation === "start") {
            message = WidgetPrefs.label("Оболочка запущена.","Shell started.")
            return
        }
        if (!Array.isArray(result?.modules)) throw new Error("Invalid catalog")
        state = result
        chosen = requested.slice()
        if (operation !== "status")
            message = state.kind === "empty"
                ? WidgetPrefs.label("Остался только Control. Если оболочка ещё работает, нажми «Остановить».",
                                    "Only Control remains. Click Stop if the shell is still running.")
                : WidgetPrefs.label("Профиль готов. Нажми «Запустить», чтобы применить его в сеансе.",
                                    "Profile ready. Click Start to apply it to the session.")
    }
    readonly property Process process: Process {
        environment: ({KIROSHI_LANGUAGE:WidgetPrefs.language})
        stdout: StdioCollector { id: answer }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            try {
                if (code !== 0) throw new Error(errors.text.trim() || WidgetPrefs.label("Команда завершилась с ошибкой.","Command failed."))
                store.complete(JSON.parse(answer.text))
            } catch (e) { store.failure = String(e.message || e).slice(-1400) }
            store.operation = ""
        }
    }
    Component.onCompleted: invoke("status")
}
