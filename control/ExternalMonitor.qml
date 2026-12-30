pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: panel
    required property var theme
    objectName: "jump-ddc"
    spacing: 9
    property var devices: []
    property string key: ""
    property var dataSet: null
    property var confirmInput: null
    property string status: ""
    readonly property bool busy: job.running
    readonly property bool writing: busy && job.writing
    readonly property bool available: !WidgetPrefs.presenting && !busy
    signal applied(string code, int value)

    component Label: PageLabel { theme: panel.theme }
    component Action: PageAction { theme: panel.theme }
    component Hint: Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: panel.theme.muted
    }
    function run(args) {
        if (!available) return
        confirmInput = null
        status = ""
        job.writing = args[0] === "set"
        if (!job.writing) dataSet = null
        if (args[0] === "scan") { devices = []; key = "" }
        job.exec(["python3", "-I", Quickshell.shellPath("ddc.py")].concat(args))
    }
    function receive(result) {
        if (WidgetPrefs.presenting || job.cancelled) return
        if (result.devices) {
            devices = result.devices
            key = result.selected
        }
        if (result.error) {
            status = result.error
            if (["changed","none","module","missing"].includes(status)) {
                devices = []
                dataSet = null
                key = ""
            }
        } else if (result.sent) {
            status = "sent"
            dataSet = null
            devices = []
            key = ""
        } else if (result.code) {
            applied(result.code, result.value)
            status = "ok"
        } else {
            dataSet = result
            status = !result.levels.length && !result.inputs.length ? "unsupported" : ""
        }
    }
    Connections {
        target: WidgetPrefs
        function onPresentingChanged() {
            if (!WidgetPrefs.presenting) return
            job.cancelled = true
            if (job.running && !job.writing) job.running = false
            panel.devices = []
            panel.dataSet = null
            panel.key = ""
            panel.status = ""
            panel.confirmInput = null
        }
    }
    onVisibleChanged: if (!visible) confirmInput = null
    Process {
        id: job
        property bool writing: false
        property bool cancelled: false
        onStarted: cancelled = false
        stdout: StdioCollector { id: response }
        onExited: code => {
            let result = null
            if (!code) {
                try { result = JSON.parse(response.text) } catch (e) {}
            }
            panel.receive(result || {error:"io"})
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: WidgetPrefs.label("Внешний монитор · DDC/CI","External monitor · DDC/CI")
            wrapMode: Text.Wrap
            color: panel.theme.accent
            font.pixelSize: 17
            font.bold: true
        }
        Action {
            objectName: "detectMonitors"
            enabled: panel.available || panel.busy && !panel.writing
            text: panel.busy && !panel.writing ? WidgetPrefs.label("Остановить", "Stop")
                : panel.devices.length ? WidgetPrefs.label("Обновить", "Refresh") : WidgetPrefs.label("Найти мониторы", "Find monitors")
            onClicked: {
                if (!panel.busy) { panel.run(panel.key ? ["read", panel.key] : ["scan"]); return }
                job.cancelled = true
                job.running = false
            }
        }
    }
    Hint {
        text: WidgetPrefs.label("Включи DDC/CI в меню монитора. Проверка запускается вручную. Встроенный экран ноутбука управляется отдельно.",
            "Enable DDC/CI in the monitor menu. Scanning runs on demand. The built-in panel is controlled separately.")
    }
    PageChoice {
        id: displays
        objectName: "ddcMonitor"
        theme: panel.theme
        Layout.fillWidth: true
        visible: panel.devices.length > 0
        enabled: panel.available
        model: panel.devices.map(d => d.name)
        currentIndex: panel.devices.findIndex(d => d.key === panel.key)
        onActivated: i => {
            const target = panel.devices[i]
            panel.key = target.key
            panel.run(["read",target.key])
        }
    }
    Repeater {
        model: panel.dataSet?.levels || []
        RowLayout {
            id: row
            required property var modelData
            property int committed: modelData.value
            Layout.fillWidth: true
            spacing: 12
            Label {
                id: title
                Layout.preferredWidth: 116
                text: row.modelData.code === "10" ? WidgetPrefs.label("Яркость","Brightness") : WidgetPrefs.label("Контрастность","Contrast")
                wrapMode: Text.Wrap
            }
            C.Slider {
                id: level
                objectName: "ddcLevel" + row.modelData.code
                Accessible.name: title.text
                Layout.fillWidth: true
                enabled: panel.available
                from: 0; to: row.modelData.maximum; stepSize: 1
                snapMode: C.Slider.SnapAlways
                value: row.committed
                background: Rectangle {
                    x: level.leftPadding
                    y: (level.height-height)/2
                    width: level.availableWidth; height: 4
                    color: panel.theme.line
                    Rectangle {
                        width: parent.width*level.visualPosition; height: parent.height
                        color: panel.theme.accent
                    }
                }
                handle: Rectangle {
                    x: level.leftPadding + (level.availableWidth-width)*level.visualPosition
                    y: (level.height-height)/2
                    implicitWidth: 10; implicitHeight: 20
                    color: level.visualFocus ? panel.theme.ink : panel.theme.accent
                }
            }
            Label {
                Layout.preferredWidth: 44
                horizontalAlignment: Text.AlignRight
                text: Math.round(100*level.value/level.to)+"%"
            }
            Action {
                objectName: "ddcSet" + row.modelData.code
                enabled: panel.available && level.value !== row.committed
                text: WidgetPrefs.label("Применить","Apply")
                Accessible.name: text + " · " + title.text
                onClicked: panel.run(["set",panel.key,row.modelData.code,String(Math.round(level.value))])
            }
            Connections {
                target: panel
                function onApplied(code, value) {
                    if (row.modelData.code === code) row.committed = value
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: inputs.model.length > 0
        Label { Layout.preferredWidth: 116; text: WidgetPrefs.label("Вход","Input") }
        PageChoice {
            id: inputs
            objectName: "ddcInput"
            theme: panel.theme
            Layout.fillWidth: true
            enabled: panel.available
            model: (panel.dataSet?.inputs || []).map(s => s.name)
            currentIndex: panel.dataSet?.inputs.findIndex(s => s.value === panel.dataSet.source) ?? -1
            displayText: currentIndex < 0 ? WidgetPrefs.label("Выбери вход", "Select an input") : currentText
            onActivated: panel.confirmInput = null
        }
        Action {
            objectName: "ddcSwitch"
            enabled: panel.available && inputs.currentIndex >= 0 && !panel.confirmInput
                && panel.dataSet?.inputs[inputs.currentIndex]?.value !== panel.dataSet?.source
            text: WidgetPrefs.label("Переключить","Switch")
            onClicked: panel.confirmInput = panel.dataSet.inputs[inputs.currentIndex]
        }
    }
    Hint {
        visible: !!panel.dataSet && !inputs.model.length
        text: WidgetPrefs.label("Монитор не сообщил список входов.", "The monitor did not report input options.")
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: !!panel.confirmInput
        Hint {
            color: panel.theme.ink
            text: WidgetPrefs.label("Переключить на ", "Switch to ") + (panel.confirmInput?.name || "")
                + WidgetPrefs.label("? Изображение может пропасть. Для возврата может потребоваться кнопка на самом мониторе.",
                    "? You may lose the picture. You may need the monitor's own buttons to switch back.")
        }
        RowLayout {
            Action {
                objectName: "ddcConfirm"
                text: WidgetPrefs.label("Да, сменить вход","Yes, switch input")
                onClicked: if (panel.confirmInput) panel.run(["set", panel.key, "60", String(panel.confirmInput.value)])
            }
            Action {
                text: WidgetPrefs.label("Отмена","Cancel")
                onClicked: panel.confirmInput = null
            }
        }
    }
    Hint {
        objectName: "ddcStatus"
        Layout.fillWidth: true
        visible: !!text
        color: panel.theme.accent
        text: {
            if (WidgetPrefs.presenting) return WidgetPrefs.label("Мониторы скрыты на время демонстрации.", "Monitors are hidden while sharing.")
            if (panel.busy) return panel.writing ? WidgetPrefs.label("Применяю…","Applying…")
                : WidgetPrefs.label("Проверяю доступ и возможности монитора…","Checking access and monitor capabilities…")
            switch (panel.status) {
            case "": return ""
            case "ok": return WidgetPrefs.label("Настройка применена.", "Setting applied.")
            case "sent": return WidgetPrefs.label("Команда смены входа отправлена. Для продолжения найди мониторы заново.",
                "Input switch sent. Scan again to continue.")
            case "missing": return WidgetPrefs.label("Установи ddcutil и перезагрузи компьютер.", "Install ddcutil and reboot.")
            case "module": return WidgetPrefs.label("Нет устройств I²C. Проверь модуль ядра i2c-dev.", "No I²C devices. Check the i2c-dev kernel module.")
            case "none": return WidgetPrefs.label("Внешние мониторы DDC/CI не обнаружены.", "No external DDC/CI monitors found.")
            case "access": return WidgetPrefs.label("Нет доступа к I²C. Проверь правила udev из пакета ddcutil.", "No I²C access. Check ddcutil's udev rules.")
            case "timeout": return WidgetPrefs.label("Монитор долго не отвечает. Проверь кабель и DDC/CI.", "Monitor timed out. Check the cable and DDC/CI.")
            case "changed": return WidgetPrefs.label("Подключение изменилось. Повтори поиск.", "Connection changed. Scan again.")
            case "unsupported": return WidgetPrefs.label("Настройка недоступна для этого монитора.", "Setting unavailable on this monitor.")
            default: return WidgetPrefs.label("Ошибка связи с монитором. Проверь подключение и повтори поиск.", "Monitor communication failed. Check the connection and scan again.")
            }
        }
    }
}
