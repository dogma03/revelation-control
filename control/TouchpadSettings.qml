pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: pad
    required property var theme
    property var result: ({})
    property string note: ""
    spacing: 6

    function query(change) {
        if (job.running) return
        note = ""
        job.request = change === undefined ? {action:"readTouchpad"}
            : {action:"setTouchpad", enabled:change, revision:result.revision}
        job.running = true
    }
    Component.onCompleted: query()
    Process {
        id: job
        property var request
        command: ["python3","-I",Quickshell.shellPath("session.py")]
        stdinEnabled: true
        onStarted: write(JSON.stringify(request)+"\n")
        stdout: StdioCollector { id: reply }
        onExited: code => {
            let response = {}
            try { if (!code) response = JSON.parse(reply.text) } catch (e) {}
            pad.result = response
            pad.note = response.error || response.reason || (!response.ok ? "failed"
                : request.action === "setTouchpad" ? (response.sent ? "saved" : "login") : "")
        }
    }
    RowLayout {
        Layout.fillWidth: true
        OptionCheck {
            objectName: "externalMouse"
            theme: pad.theme
            enabled: !job.running && !!pad.result.ok && !pad.result.reason
            checked: pad.result.enabled === true
            // Wait for the validated file write before displaying the new state.
            nextCheckState: () => checkState
            text: WidgetPrefs.label("Отключать тачпад при подключении внешней мыши","Disable the touchpad when an external mouse is connected")
            onClicked: pad.query(!checked)
        }
        PageAction {
            theme: pad.theme
            enabled: !job.running
            text: WidgetPrefs.label("Обновить","Refresh")
            onClicked: pad.query()
        }
    }
    PageLabel {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: pad.theme.muted
        theme: pad.theme
        text: WidgetPrefs.label("MangoWM вернёт тачпад при отключении последней мыши. USB-приёмник может считаться мышью даже во время её сна.",
                                "MangoWM restores the touchpad when the last mouse disconnects. A USB receiver may count as a mouse even while the mouse sleeps.")
    }
    PageLabel {
        objectName: "touchpadStatus"
        Layout.fillWidth: true
        visible: !!pad.note
        wrapMode: Text.Wrap
        theme: pad.theme
        color: pad.theme.accent
        text: {
            switch (pad.note) {
            case "disabled": return WidgetPrefs.label("Тачпад отключён в конфигурации MangoWM.","The touchpad is disabled in your MangoWM configuration.")
            case "readonly": return WidgetPrefs.label("Проверь подключённые файлы и настройки тачпада в MangoWM.","Check your included MangoWM files and touchpad settings.")
            case "changed": return WidgetPrefs.label("Файл изменился. Нажми «Обновить» и повтори.","The file changed. Refresh and try again.")
            case "saved": return WidgetPrefs.label("Сохранено. Если тачпад не переключился, войди в сеанс заново.","Saved. Sign in again if the touchpad did not switch.")
            case "login": return WidgetPrefs.label("Сохранено. Настройка применится при следующем входе.","Saved. Takes effect at next login.")
            case "": return ""
            default: return WidgetPrefs.label("Не удалось прочитать или записать конфигурацию MangoWM.","Could not read or write the MangoWM configuration.")
            }
        }
    }
}
