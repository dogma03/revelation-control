import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: meter
    property bool automatic: false
    readonly property bool watching: automatic && WidgetPrefs.settingsLoaded && WidgetPrefs.moduleAssigned("mouseBattery")
        && !WidgetPrefs.minimalBar && !WidgetPrefs.sessionLocked
    readonly property bool busy: reader.running
    property string status: ""
    property int level: -1
    property bool wired: false
    property double last: 0
    readonly property string label: level >= 0 ? level+"%" : "—"
    readonly property string message: {
        switch(status) {
        case "ok": return (wired ? WidgetPrefs.label("Кабель","Wired") : WidgetPrefs.label("Донгл","Receiver"))+" · "+level+"%"
        case "missing": return WidgetPrefs.label("Мышь и приёмник не найдены","Mouse and receiver not found")
        case "permission": return WidgetPrefs.label("Нет доступа к HID. Установи правило 70-revelation-vxe.rules и переподключи устройство.",
                                                    "No HID access. Install 70-revelation-vxe.rules and reconnect the device.")
        case "unavailable": return WidgetPrefs.label("Интерфейс HID недоступен","HID interface unavailable")
        case "busy": return WidgetPrefs.label("Идёт другой опрос. Повтори проверку.","Another query is running. Try again.")
        case "asleep": return WidgetPrefs.label("Мышь спит или выключена","Mouse asleep or off")
        case "timeout": return WidgetPrefs.label("Нет ответа. Подвигай мышью и проверь снова.","No reply. Move the mouse and retry.")
        case "": return WidgetPrefs.label("Нажми «Проверить» для чтения заряда","Use Check to read the battery")
        default: return WidgetPrefs.label("Не удалось прочитать заряд мыши","Failed to read the mouse battery")
        }
    }
    onWatchingChanged: if (!watching) { level = -1; status = ""; last = 0 }
    function read() {
        if (busy || (automatic && !watching) || Date.now()-last < 1200) return
        last = Date.now()
        reader.running = true
    }
    readonly property Timer poll: Timer {
        interval: WidgetPrefs.maximumSaving ? 900000 : WidgetPrefs.savingPower ? 300000 : 60000
        repeat: true
        triggeredOnStart: true
        running: meter.watching
        onTriggered: meter.read()
    }
    readonly property Process reader: Process {
        command: ["python3","-I",Quickshell.shellPath("vxe.py")]
        stdout: StdioCollector { id: reply }
        onExited: code => {
            if (meter.automatic && !meter.watching) return
            let r = {}
            try { if (!code) r = JSON.parse(reply.text) } catch(e) {}
            meter.level = r.status === "ok" && Number.isInteger(r.level) && r.level >= 0 && r.level <= 100 ? r.level : -1
            meter.wired = r.wired === true
            meter.status = (meter.level < 0 && r.status === "ok") ? "error" : (r.status || "error")
        }
    }
}
