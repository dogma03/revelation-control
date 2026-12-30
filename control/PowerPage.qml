pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland as Wayland
import Quickshell.Services.Mpris

SettingsPage {
    id: page
    required property var probe
    required property var switchPower
    required property var powerWriter
    required property var chargeWriter

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }
    component AsciiField: PageField { theme: page.theme }

    retain: forecastTime.text !== WidgetPrefs.batteryTarget || external.writing
    SettingCheck {
        objectName: "jump-lid"
        visible: page.theme.modules.has("lock")
        text: WidgetPrefs.label("Блокировать и усыплять при закрытии крышки","Lock and suspend when the lid closes")
        checked: WidgetPrefs.sleepOnLid
        onClicked: WidgetPrefs.save("sleepOnLid", checked)
    }
    Hint {
        visible: page.theme.modules.has("lock")
        text: WidgetPrefs.label("Работает и с внешним монитором. После сна появится заставка. Нажми клавишу для ввода пароля. Если отключить, крышкой управляет система.",
            "Works with an external monitor too. On resume, press a key on the screensaver to enter your password. Turn off to leave lid handling to the system.")
    }
    SettingCheck {
        visible: page.theme.modules.has("services")
        text: WidgetPrefs.label("Отключить заставку при бездействии", "Disable the idle screensaver")
        checked: WidgetPrefs.preventIdle
        onClicked: WidgetPrefs.save("preventIdle", checked)
    }
    Label {
        visible: page.theme.modules.has("services")
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: page.theme.muted
        text: WidgetPrefs.label("Экран останется включённым. Блокировка вручную и перед сном сохранится.",
            "The screen stays awake. Manual locking and locking before sleep still work.")
    }

    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.has("services") && page.theme.page === 3 && !WidgetPrefs.preventIdle
        sourceComponent: ColumnLayout {
            spacing: 8
            Section { text: WidgetPrefs.label("Пауза заставки", "Pause screensaver") }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Action { text: WidgetPrefs.label("15 минут","15 minutes"); onClicked: page.theme.sendTool("pause:15",false) }
                Action { text: WidgetPrefs.label("1 час","1 hour"); onClicked: page.theme.sendTool("pause:60",false) }
                Action {
                    text: WidgetPrefs.label("До конца воспроизведения","Until playback ends")
                    onClicked: page.theme.sendTool("pause:media" + (sources.visible && sources.currentValue ? ":" + sources.currentValue : ""),false)
                }
                Action { text: WidgetPrefs.label("Снять паузу","Resume"); onClicked: page.theme.sendTool("pause:stop",false) }
            }
            Choice {
                id: sources
                Layout.fillWidth: true
                visible: !WidgetPrefs.presenting && count > 1
                Accessible.name: WidgetPrefs.label("Источник воспроизведения","Media player")
                model: WidgetPrefs.presenting ? [] : Mpris.players.values.filter(p => p.isPlaying)
                textRole: "identity"
                valueRole: "dbusName"
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !WidgetPrefs.presenting
                Choice {
                    id: program
                    Layout.fillWidth: true
                    Accessible.name: WidgetPrefs.label("Открытая программа", "Open application")
                    model: WidgetPrefs.presenting ? [] : Array.from(new Set(Wayland.ToplevelManager.toplevels.values
                        .map(w => w.appId).filter(id => !!id))).sort()
                    displayText: currentText || WidgetPrefs.label("Нет открытых приложений","No open applications")
                }
                Action {
                    enabled: !!program.currentText
                    text: WidgetPrefs.label("До закрытия программы","Until the app closes")
                    onClicked: page.theme.sendTool("pause:app:"+program.currentText,false)
                }
            }
            Hint {
                text: page.theme.pauseLabel ? WidgetPrefs.label("Пауза · ", "Paused · ") + (WidgetPrefs.presenting ? "●" : page.theme.pauseLabel)
                    : WidgetPrefs.label("Заставка снова включится при паузе, смене записи или остановке плеера MPRIS.",
                        "The MPRIS pause ends when playback pauses, stops or the track changes.")
            }
        }
    }
    RowLayout {
        objectName: "jump-forecast"
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: WidgetPrefs.label("Прогноз заряда к", "Battery forecast at") }
        AsciiField {
            id: forecastTime
            objectName: "forecastTime"
            text: WidgetPrefs.batteryTarget
            placeholderText: "18:00"
            implicitWidth: 90
            maximumLength: 5
            validator: RegularExpressionValidator { regularExpression: /(?:[01]\d|2[0-3]):[0-5]\d/ }
            onAccepted: if (acceptableInput) WidgetPrefs.save("batteryTarget",text)
        }
        Action {
            text: WidgetPrefs.label("Сохранить","Save")
            enabled: forecastTime.acceptableInput && forecastTime.text !== WidgetPrefs.batteryTarget
            onClicked: WidgetPrefs.save("batteryTarget",forecastTime.text)
        }
    }
    Hint {
        text: WidgetPrefs.label("Укажи время в формате ЧЧ:ММ. Открой батарею в баре во время разрядки. При известном расходе увидишь прогноз для текущей нагрузки. Прошедшее время означает завтра.",
            "Use HH:MM. Open the battery panel while discharging to see the estimate at the current load when power data is available. Past times mean tomorrow.")
    }
    RowLayout {
        Layout.fillWidth: true
        SettingCheck {
            objectName: "batteryHistory"
            text: WidgetPrefs.label("Заряд и расход по режимам за сутки", "24-hour charge and draw by mode")
            checked: WidgetPrefs.batteryHistory
            onClicked: WidgetPrefs.save("batteryHistory", checked)
        }
        ClearLog { theme: page.theme; journal: "battery" }
    }
    RowLayout {
        Layout.fillWidth: true
        SettingCheck {
            text: WidgetPrefs.label("История износа за год", "One year of battery health")
            checked: WidgetPrefs.healthHistory
            onClicked: WidgetPrefs.save("healthHistory",checked)
        }
        ClearLog { theme: page.theme; journal: "wear" }
    }
    Hint {
        text: WidgetPrefs.label("Графики открываются нажатием на батарею в баре. Заряд и мощность сохраняются раз в пять минут, ёмкость и циклы — раз в день.",
            "Click the battery in the bar to see charts. Charge and draw are logged every five minutes, capacity and cycles once per day.")
    }
    Hint { visible: !!text; color: page.theme.accent; text: page.theme.toolMessage }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Section { objectName: "jump-refresh"; text: WidgetPrefs.label("Частота встроенного экрана","Internal display refresh rate") }
    Hint {
        visible: WidgetPrefs.maximumSaving
        text: WidgetPrefs.label("Максимальная экономия временно снижает частоту до ближайшей к 60 Гц. Выбранные ниже частоты сохраняются.",
            "Maximum saving temporarily lowers the rate to the closest mode to 60 Hz. Your choices below are kept.")
    }
    RowLayout {
        Layout.fillWidth: true
        SettingCheck {
            objectName: "autoRefresh"
            enabled: !!WidgetPrefs.refreshPlan || rates.supported
            checked: !!WidgetPrefs.refreshPlan
            text: WidgetPrefs.label("Переключать при смене питания","Switch when power changes")
            onClicked: { if (checked) rates.save(); else WidgetPrefs.save("refreshPlan",null) }
        }
        Item { Layout.fillWidth: true }
        Action {
            text: WidgetPrefs.label("Проверить","Detect")
            enabled: page.theme.modules.has("services") && !rates.running
            onClicked: rates.running = true
        }
    }
    Process {
        id: rates
        running: page.theme.modules.has("services") && page.theme.page === 3
        command: ["python3","-I",page.theme.modules.profile+"scripts/display-rate.py","probe"]
        property var panel: null
        property string error: ""
        readonly property bool supported: (panel?.rates.length || 0)>1
        readonly property var list: (panel?.rates || []).map(rate =>
            String(Math.round(rate/10)/100)+WidgetPrefs.label(" Гц"," Hz"))
        function save() {
            if (!supported || fromBattery.currentIndex<0 || fromAC.currentIndex<0) return
            WidgetPrefs.save("refreshPlan",{name:panel.name,width:panel.width,height:panel.height,
                battery:panel.rates[fromBattery.currentIndex],ac:panel.rates[fromAC.currentIndex]})
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let data = {error:"failed"}
                try { data = JSON.parse(text) } catch (e) {}
                rates.error = data.error || ""
                rates.panel = data.panels?.[0] || null
                if (!rates.supported) return
                const options = rates.panel.rates
                const plan = WidgetPrefs.refreshPlan
                const low = options.reduce((a,b) => Math.abs(b-60000)<Math.abs(a-60000)?b:a)
                fromBattery.currentIndex = options.indexOf(options.includes(plan?.battery) ? plan.battery : low)
                fromAC.currentIndex = options.indexOf(options.includes(plan?.ac) ? plan.ac : options[options.length-1])
            }
        }
    }
    Flow {
        Layout.fillWidth: true
        visible: rates.supported
        spacing: 8
        Label { height: 32; text: WidgetPrefs.label("От батареи","Battery") }
        Choice {
            id: fromBattery
            implicitWidth: 130
            Accessible.name: WidgetPrefs.label("Частота от батареи","On battery")
            model: rates.list
            onActivated: if (WidgetPrefs.refreshPlan) rates.save()
        }
        Label { height: 32; text: WidgetPrefs.label("От сети","Plugged in") }
        Choice {
            id: fromAC
            implicitWidth: 130
            Accessible.name: WidgetPrefs.label("Частота от сети","Plugged in")
            model: rates.list
            onActivated: if (WidgetPrefs.refreshPlan) rates.save()
        }
    }
    Hint {
        text: rates.running ? WidgetPrefs.label("Проверяю режимы…","Reading display modes…")
            : rates.error==="missing" ? WidgetPrefs.label("Установи пакет wlr-randr.","Install wlr-randr.")
            : rates.error ? WidgetPrefs.label("Не удалось получить режимы экрана.","Could not read display modes.")
            : !rates.supported ? WidgetPrefs.label("Для текущего разрешения нужны две поддерживаемые частоты.","Two supported rates at the current resolution are required.")
            : rates.panel.name+"   "+rates.panel.width+" × "+rates.panel.height+"   ·   "
              + WidgetPrefs.label("Внешние мониторы сохраняют свои режимы.","External displays keep their modes.")
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    ExternalMonitor { id: external; theme: page.theme; Layout.fillWidth: true }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Section { objectName: "jump-performance"; text: WidgetPrefs.label("Производительность","Performance") }
    Repeater {
        model: [
            ["maximum",WidgetPrefs.label("Включает тихий профиль и экономию ЦП, отключает Boost, виджеты и подсветку клавиатуры. Яркость до 30%, частота около 60 Гц. Может потребоваться пароль.",
                "Uses quiet firmware and a power-efficient CPU profile. Turns off Boost, widgets and keyboard lights. Targets 30% brightness or less and 60 Hz. May require a password.")],
            ["ultra",WidgetPrefs.label("Отключает CPU Boost, виджеты и эффекты OpenRGB. Метрики раз в минуту, в открытой панели раз в 5 с.",
                "Disables CPU Boost, widgets and OpenRGB effects. Metrics update every minute, or every 5 seconds in an open panel.")],
            ["eco",WidgetPrefs.label("Метрики раз в 30 с, в открытой панели раз в 3 с. Спектр отключён, заставка блокировки статична.",
                "Metrics update every 30 seconds, or every 3 seconds in an open panel. Spectrum is off and the lock screen is static.")],
            ["balanced",WidgetPrefs.label("Метрики раз в 8 с на рабочем столе и раз в секунду в панели. Спектр и анимации включены.",
                "Metrics update every 8 seconds on the desktop and every second in an open panel. Spectrum and animations are enabled.")],
            ["performance",WidgetPrefs.label("Графики обновляются раз в 2 с на рабочем столе и раз в секунду в панели.",
                "Charts update every 2 seconds on the desktop and every second in an open panel.")]
        ]
        RowLayout {
            id: powerRow
            required property var modelData
            Layout.fillWidth: true
            Action {
                objectName: "power-" + powerRow.modelData[0]
                Layout.preferredWidth: 204
                text: WidgetPrefs.powerNames[powerRow.modelData[0]]
                marked: WidgetPrefs.powerMode === powerRow.modelData[0]
                enabled: !page.theme.powerBusy
                onClicked: page.theme.selectPower(powerRow.modelData[0])
            }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: powerRow.modelData[1]; color: page.theme.muted }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Hint {
        visible: WidgetPrefs.maximumSaving
        text: WidgetPrefs.label("На паузе смена обоев, проверка пакетов, наблюдение за памятью и приложениями. Выбери другой режим для возврата настроек.",
            "Wallpaper rotation, package checks, memory and app tracking are paused. Choose another mode to restore settings.")
    }
    Hint {
        objectName: "powerResult"
        visible: !!text
        color: page.theme.accent
        text: page.powerWriter.running ? WidgetPrefs.label("Применяю настройки ноутбука…","Applying laptop settings…") : page.theme.powerError
    }
    Action {
        objectName: "retryPower"
        visible: !page.theme.powerBusy && (page.theme.needsTuning || page.theme.needsRestore)
        text: page.theme.needsRestore ? WidgetPrefs.label("Вернуть настройки ноутбука","Restore laptop settings")
            : WidgetPrefs.label("Применить экономию к ноутбуку","Apply saving to laptop")
        onClicked: page.theme.selectPower(WidgetPrefs.powerMode)
    }
    Hint {
        objectName: "powerEpp"
        visible: WidgetPrefs.maximumSaving && page.theme.firmware.eppTotal > 0
        text: WidgetPrefs.label("Экономный режим ЦП (EPP)  ·  ","CPU power preference (EPP)  ·  ")
            + (page.theme.firmware.eppSaving || 0) + " / " + (page.theme.firmware.eppTotal || 0)
    }
    Label {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        visible: WidgetPrefs.ultraSaving || !!page.theme.firmware.boostManaged
        text: page.theme.firmware.boostEnabled === false ? WidgetPrefs.label("CPU Boost отключён.", "CPU Boost is off.")
            : page.theme.firmware.boostEnabled === true ? WidgetPrefs.label("CPU Boost включён.", "CPU Boost is on.")
            : WidgetPrefs.label("Драйвер не предоставляет общий переключатель CPU Boost.", "The driver has no global CPU Boost switch.")
    }
    Label {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: page.theme.firmware.active ? WidgetPrefs.label("Текущий профиль ноутбука: ", "Current laptop profile: ") + page.theme.profileName(page.theme.firmware.active)
                                  : WidgetPrefs.label("Профили прошивки ACPI недоступны. Режим оболочки действует самостоятельно.", "ACPI firmware profiles unavailable. The shell profile is still active.")
    }
    Label {
        Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted
        visible: !!page.theme.firmware.active && !WidgetPrefs.maximumSaving
        text: page.theme.firmwareTarget ? WidgetPrefs.label("Для смены профиля прошивки может потребоваться пароль администратора.", "Changing the firmware profile may require an administrator password.")
                                 : WidgetPrefs.label("Прошивка не предлагает профиль для выбранного режима.", "The firmware has no matching profile.")
    }
    Action {
        visible: !!page.theme.firmwareTarget && !WidgetPrefs.maximumSaving && !page.theme.needsRestore
        text: page.switchPower.running ? WidgetPrefs.label("Применяется…", "Applying…") : WidgetPrefs.label("Применить к ноутбуку · ", "Apply to laptop · ") + page.theme.profileName(page.theme.firmwareTarget)
        enabled: !page.theme.powerBusy && page.theme.firmware.active !== page.theme.firmwareTarget
        onClicked: { page.theme.powerError = ""; page.switchPower.running = true }
    }
    Section { objectName: "jump-charge"; text: WidgetPrefs.label("Предел заряда", "Charge limit") }
    Label {
        visible: !page.probe.running && !(page.theme.firmware.batteries || []).length
        text: WidgetPrefs.label("Драйвер батареи не предоставляет настройку предела заряда.", "The battery driver has no charge limit control.")
        Layout.fillWidth: true
        wrapMode: Text.Wrap
    }
    Repeater {
        model: page.theme.firmware.batteries || []
        ColumnLayout {
            id: batteryRow
            required property var modelData
            Label { text: batteryRow.modelData.name + WidgetPrefs.label(" · текущий предел ", " · current limit ") + batteryRow.modelData.limit + "%" }
            RowLayout {
                Repeater {
                    model: [60, 80, 100]
                    Action {
                        required property int modelData
                        text: modelData + "%"
                        marked: batteryRow.modelData.limit === modelData
                        enabled: !marked && !page.theme.powerBusy
                        onClicked: {
                            page.theme.powerError = ""
                            page.chargeWriter.exec([Quickshell.env("KIROSHI_CONTROL_BIN"), "charge-set",
                                               batteryRow.modelData.name, String(modelData)])
                        }
                    }
                }
            }
        }
    }
}
