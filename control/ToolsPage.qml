pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "." as Revelation

SettingsPage {
    id: page
    retain: captions.installing

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }
    component AsciiField: PageField { theme: page.theme }
    component ToolAction: Action {
        required property string command
        objectName: "tool-" + command
        enabled: page.theme.modules.has("tools") && !WidgetPrefs.presenting && !page.theme.toolBusy
        onClicked: page.theme.sendTool(command, true)
    }

    Section { objectName: "jump-presentation"; text: WidgetPrefs.label("Режим демонстрации","Presentation mode") }
    SettingCheck {
        objectName: "presenting"
        text: WidgetPrefs.label("Скрывать личное во время трансляции экрана", "Hide personal details while sharing the screen")
        checked: WidgetPrefs.autoPresentation
        onClicked: WidgetPrefs.save("autoPresentation", checked)
    }
    Hint {
        text: WidgetPrefs.label(
            "При показе экрана через PipeWire в Discord или браузере Revelation скрывает уведомления, заголовки, буфер обмена и личные виджеты. После показа они возвращаются. Отдельные вкладки браузера могут быть не видны PipeWire.",
            "Revelation hides notifications, titles, clipboard entries and personal widgets when Discord or a browser shares a screen over PipeWire. They return when sharing stops. Browser tab sharing may bypass PipeWire.")
    }
    Hint {
        visible: WidgetPrefs.autoPresentation
        color: WidgetPrefs.presenting ? page.theme.accent : page.theme.muted
        text: WidgetPrefs.presenting ? WidgetPrefs.label("Идёт трансляция · личные данные скрыты", "Sharing · personal details hidden")
            : WidgetPrefs.shareState === "unavailable" ? WidgetPrefs.label("PipeWire недоступен · трансляции не определяются", "PipeWire unavailable · sharing detection paused")
            : WidgetPrefs.shareState === "idle" ? WidgetPrefs.label("Нет активной трансляции", "No active screen share")
            : WidgetPrefs.label("Ожидание ответа оболочки", "Waiting for the shell")
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    CaptionSettings { id: captions; visible: page.theme.modules.has("captions"); theme: page.theme; inViewport: page.inView(captions); Layout.fillWidth: true }
    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.has("tools")
        sourceComponent: ColumnLayout {
            spacing: 12
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
            Section { objectName: "jump-screenshot"; text: WidgetPrefs.label("Оптика", "Optics") }
            Flow {
                objectName: "jump-scrollshot"
                Layout.fillWidth: true
                spacing: 6
                ToolAction { command: "edit"; text: WidgetPrefs.label("Редактор снимков", "Edit screenshot") }
                ToolAction { command: "scroll"; text: WidgetPrefs.label("Длинный снимок", "Scrolling screenshot") }
                ToolAction { command: "scan"; text: WidgetPrefs.label("Сканер", "Scanner") }
                ToolAction { command: "color"; text: WidgetPrefs.label("Пипетка", "Pick color") }
                ToolAction { command: "lens"; text: WidgetPrefs.label("Линза", "Magnifier") }
                ToolAction { command: "inspect"; text: WidgetPrefs.label("Данные окна", "Inspect window") }
                ToolAction { command: "overview"; text: WidgetPrefs.label("Обзор окон", "Window overview") }
                Action {
                    text: WidgetPrefs.label("Закрыть", "Dismiss")
                    onClicked: page.theme.sendTool("close",false)
                }
            }
            Hint {
                text: WidgetPrefs.label(
                    "Выдели область для распознавания текста или QR-кода. Цвет копируется кликом. Закреплённый снимок можно двигать и масштабировать колёсиком. Линза увеличивает кадр на момент запуска. Esc закрывает инструмент.",
                    "Select a region for OCR or QR. Click a pixel to copy its color. Drag a pinned image and use the wheel to zoom. The magnifier uses a snapshot. Esc closes the tool.")
            }
            Hint {
                text: WidgetPrefs.label("Длинный снимок · выдели текст или страницу на одном экране без неподвижных панелей. Медленно прокручивай вниз с перекрытием. Enter откроет редактор, Esc отменит захват.",
                    "Scrolling screenshot · select content on one display, excluding fixed bars. Scroll down slowly with overlap. Enter opens the editor, Esc cancels.")
            }
            RowLayout {
                Layout.fillWidth: true
                Label { text: WidgetPrefs.label("Сочетания MangoWM", "MangoWM shortcuts"); color: page.theme.accent }
                Item { Layout.fillWidth: true }
                Action {
                    visible: keys.mode === "remove" && keys.missing.length > 0
                    text: WidgetPrefs.label("Добавить ", "Add ") + "Super + Shift + " + keys.missing.join(", ")
                    enabled: !keys.running
                    onClicked: keys.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),"add","tools"])
                }
                Action {
                    id: keyAction
                    objectName: "toolShortcuts"
                    text: keys.mode === "remove" ? WidgetPrefs.label("Убрать сочетания", "Remove shortcuts")
                        : keys.mode === "bound" ? WidgetPrefs.label("Клавиши заняты", "Already assigned")
                        : WidgetPrefs.label("Добавить сочетания", "Add shortcuts")
                    enabled: !keys.running && ["add","remove"].includes(keys.mode)
                    onClicked: keys.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),keys.mode,"tools"])
                }
            }
            Process {
                id: keys
                property string mode: ""
                property var letters: []
                property var missing: []
                property bool changed: false
                command: ["python3","-I",Quickshell.shellPath("brightness-keys.py"),"status","tools"]
                running: true
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const data = JSON.parse(text)
                            keys.mode = data.mode
                            keys.changed = keys.changed || !!data.changed
                            keys.letters = (data.mode === "remove" ? data.assigned : data.available) || []
                            keys.missing = (data.available || []).filter(k => !(data.assigned || []).includes(k))
                        } catch (e) { keys.mode = "error" }
                    }
                }
            }
            Hint {
                text: {
                    if (["missing","error"].includes(keys.mode))
                        return WidgetPrefs.label("Конфигурация MangoWM недоступна","MangoWM configuration unavailable")
                    const names = {S:WidgetPrefs.label("сканер","scanner"), E:WidgetPrefs.label("редактор снимков","edit screenshot"),
                                   G:WidgetPrefs.label("длинный снимок","scrolling screenshot"),
                                   U:WidgetPrefs.label("субтитры","live captions"),
                                   Z:WidgetPrefs.label("линза при удержании","hold for magnifier"),
                                   D:WidgetPrefs.label("данные окна","inspect window"), W:WidgetPrefs.label("обзор","overview")}
                    const labels = keys.letters.map(key => key+" · "+names[key])
                    return (labels.length ? "Super + Shift +  " + labels.join("    ") + "\n" : "")
                        + (keys.changed ? WidgetPrefs.label("Перезагрузи конфигурацию MangoWM один раз или войди в сеанс заново.",
                                                          "Reload MangoWM configuration once or sign in again.")
                            : WidgetPrefs.label("Занятые сочетания в config.conf пропускаются.", "Existing shortcuts in config.conf are skipped."))
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
            Section { objectName: "jump-rules"; text: WidgetPrefs.label("Правила для приложений", "Application rules") }
            Hint {
                text: WidgetPrefs.label(
                    "Выбери открытое приложение или введи его точный app_id. Правило действует при открытии новых окон в MangoWM. Если монитора нет, окно останется на текущем.",
                    "Choose a running app or enter its exact app_id. Rules apply to new windows in MangoWM. If a screen is disconnected, the current screen is used.")
            }
            Process {
                id: appList
                property var names: []
                command: ["mmsg","get","all-clients"]
                running: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE") && !WidgetPrefs.presenting
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const data = JSON.parse(text)
                            const ids = (data.clients || data).map(c => c.appid || c.app_id).filter(Boolean)
                            appList.names = ids.filter((v,i) => ids.indexOf(v) === i).sort()
                        } catch (e) { appList.names = [] }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !WidgetPrefs.presenting && !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
                Choice {
                    objectName: "runningApps"
                    Layout.fillWidth: true
                    model: [WidgetPrefs.label("Из открытых окон…","From open windows…")].concat(appList.names)
                    onActivated: i => { if (i > 0) ruleApp.text = appList.names[i-1]; currentIndex = 0 }
                }
                Action {
                    enabled: !appList.running
                    text: WidgetPrefs.label("Обновить", "Refresh")
                    onClicked: appList.running = true
                }
            }
            RowLayout {
                Layout.fillWidth: true
                AsciiField {
                    id: ruleApp
                    objectName: "ruleApp"
                    Layout.fillWidth: true
                    placeholderText: "app_id"
                    maximumLength: 255
                    readonly property string app: text.trim()
                    readonly property bool existing: WidgetPrefs.windowRules.some(rule => rule.app === app)
                }
                Choice {
                    id: ruleTag
                    objectName: "ruleTag"
                    implicitWidth: 98
                    model: [1,2,3,4,5,6,7,8,9].map(t => WidgetPrefs.label("Тег ", "Tag ")+t)
                }
                Choice {
                    id: ruleOutput
                    objectName: "ruleOutput"
                    readonly property var outputs: [""].concat(Quickshell.screens.map(s => s.name).filter(Boolean))
                    model: outputs.map(name => name || WidgetPrefs.label("Текущий", "Current"))
                    Accessible.name: WidgetPrefs.label("Монитор","Screen")
                }
                Action {
                    objectName: "saveRule"
                    text: ruleApp.existing ? WidgetPrefs.label("Изменить","Update") : WidgetPrefs.label("Добавить","Add")
                    enabled: !!ruleApp.app && !/[\u0000-\u001f\u007f]/.test(ruleApp.app) && ruleTag.currentIndex >= 0
                        && ruleOutput.currentIndex >= 0 && (ruleApp.existing || WidgetPrefs.windowRules.length < 96)
                    onClicked: {
                        const rules = WidgetPrefs.windowRules.filter(rule => rule.app !== ruleApp.app)
                        rules.push({app:ruleApp.app,tag:ruleTag.currentIndex+1,output:ruleOutput.outputs[ruleOutput.currentIndex]})
                        WidgetPrefs.save("windowRules",rules)
                        ruleApp.clear()
                    }
                }
            }
            Repeater {
                model: WidgetPrefs.presenting ? [] : WidgetPrefs.windowRules
                RowLayout {
                    id: ruleRow
                    required property var modelData
                    Layout.fillWidth: true
                    Action {
                        Layout.fillWidth: true
                        text: ruleRow.modelData.app
                        onClicked: {
                            ruleApp.text = ruleRow.modelData.app
                            ruleTag.currentIndex = ruleRow.modelData.tag-1
                            ruleOutput.currentIndex = Math.max(0,ruleOutput.outputs.indexOf(ruleRow.modelData.output))
                        }
                    }
                    Label {
                        text: WidgetPrefs.label("Тег ", "Tag ") + ruleRow.modelData.tag
                            + (ruleRow.modelData.output ? " · "+ruleRow.modelData.output : "")
                    }
                    Action {
                        text: WidgetPrefs.label("Удалить", "Remove")
                        onClicked: WidgetPrefs.save("windowRules",WidgetPrefs.windowRules.filter(r => r.app !== ruleRow.modelData.app))
                    }
                }
            }
            Section { objectName: "jump-workspace"; text: WidgetPrefs.label("Расположение окон","Workspace restore") }
            Process {
                id: workspace
                property var result: ({})
                property int count: 0
                property string action: "status"
                command: ["python3","-I",page.theme.modules.profile+"scripts/workspace.py",action]
                running: page.theme.modules.has("tools")
                function invoke(op) { action = op; running = true }
                stdout: StdioCollector {
                    onStreamFinished: {
                        let response = {}
                        try { response = JSON.parse(text) } catch(e) { response.status="failed" }
                        workspace.result = response
                        if (response.status === "cleared") {
                            workspace.count = 0
                            WidgetPrefs.save("restoreWorkspace",false)
                        } else if (response.count !== undefined) workspace.count = response.count
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                enabled: page.theme.modules.has("tools") && !workspace.running && !WidgetPrefs.presenting
                Action {
                    objectName: "saveWorkspace"
                    text: workspace.count ? WidgetPrefs.label("Обновить снимок","Replace snapshot") : WidgetPrefs.label("Сохранить окна","Save workspace")
                    onClicked: workspace.invoke("save")
                }
                Action {
                    enabled: workspace.count > 0
                    text: WidgetPrefs.label("Восстановить","Restore")
                    onClicked: workspace.invoke("restore")
                }
                Action {
                    id: eraseWorkspace
                    enabled: workspace.count > 0
                    property bool armed: false
                    text: armed ? WidgetPrefs.label("Подтвердить","Confirm") : WidgetPrefs.label("Забыть","Forget")
                    onClicked: { if (armed) workspace.invoke("clear"); armed = !armed }
                    Timer { running: eraseWorkspace.armed; interval: 4000; onTriggered: eraseWorkspace.armed = false }
                }
            }
            SettingCheck {
                objectName: "restoreWorkspace"
                text: WidgetPrefs.label("Восстанавливать при входе в MangoWM","Restore when signing in to MangoWM")
                enabled: page.theme.modules.has("tools") && !workspace.running && (workspace.count>0 || checked)
                checked: WidgetPrefs.restoreWorkspace
                onClicked: WidgetPrefs.save("restoreWorkspace",checked)
            }
            Hint {
                text: WidgetPrefs.label("Сохраняются приложения, теги, мониторы и геометрия плавающих окон. При восстановлении отсутствующие программы открываются через их ярлыки. Документы и вкладки восстанавливает само приложение.",
                    "Saves apps, tags, displays and floating window geometry. Missing apps open via their desktop entries. Reopening tabs and documents is up to each app.")
            }
            Hint {
                color: page.theme.accent
                text: {
                    if (WidgetPrefs.presenting) return "•••"
                    if (workspace.running) return WidgetPrefs.label("Обработка…","Working…")
                    const r = workspace.result
                    if (r.status === "restored") return WidgetPrefs.label("Окон восстановлено · ","Windows restored · ")+r.placed+" / "+r.count
                        +WidgetPrefs.label("    Запущено приложений · ","    Launched · ")+r.started
                    if (r.status === "status" || r.status === "saved")
                        return WidgetPrefs.label("Окон в снимке · ","Saved windows · ")+workspace.count
                            +(r.apps?.length ? "   "+r.apps.join(" · ") : "")
                    return ({"no-mango":WidgetPrefs.label("Нужен сеанс MangoWM","Requires MangoWM"),
                        empty:WidgetPrefs.label("Нет доступных окон","No eligible windows"),
                        busy:WidgetPrefs.label("Восстановление уже идёт","Restore already in progress"),
                        cleared:WidgetPrefs.label("Снимок удалён","Snapshot deleted")})[r.status]
                        || WidgetPrefs.label("Проверь доступ к MangoWM и файлу снимка","Check MangoWM and snapshot access")
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
            Section { objectName: "jump-terminal"; text: WidgetPrefs.label("Команды терминала", "Terminal commands") }
            Process {
                id: terminal
                property var state: ({})
                property string action: "status"
                readonly property var choices: [5,10,30,60,120,300]
                function update(op, seconds) {
                    action = op
                    exec(["python3","-I",page.theme.modules.profile+"scripts/terminal-notify.py",op,String(seconds || 10)])
                }
                Component.onCompleted: if (page.theme.modules.has("tools")) update("status",10)
                stdout: StdioCollector {
                    onStreamFinished: {
                        try { terminal.state = JSON.parse(text) }
                        catch (e) { terminal.state = {error:"write"} }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: WidgetPrefs.label("Уведомлять о завершении команд zsh от", "Notify when a zsh command runs for at least")
                    wrapMode: Text.Wrap
                }
                Choice {
                    id: terminalDelay
                    objectName: "terminalDelay"
                    implicitWidth: 106
                    model: terminal.choices.map(n => n + WidgetPrefs.label(" с", " s"))
                    currentIndex: terminal.choices.indexOf(terminal.state.seconds || 10)
                    enabled: !terminal.running && !!terminal.state.installed
                    onActivated: i => { if (terminal.state.active) terminal.update("enable",terminal.choices[i]) }
                }
                Action {
                    objectName: "terminalToggle"
                    enabled: !terminal.running && (!!terminal.state.installed || !!terminal.state.active)
                    text: terminal.state.active ? WidgetPrefs.label("Отключить","Disable") : WidgetPrefs.label("Включить","Enable")
                    onClicked: terminal.update(terminal.state.active ? "disable" : "enable",terminal.choices[terminalDelay.currentIndex])
                }
            }
            Hint {
                text: {
                    const state = terminal.state
                    if (state.error === "link") return WidgetPrefs.label("Символическая ссылка. Файл не изменён.", "Symbolic link. File left unchanged.")
                    if (state.error === "changed") return WidgetPrefs.label("Блок Revelation изменён вручную. Проверь .zshrc.", "Revelation block was edited manually. Check .zshrc.")
                    if (state.error) return WidgetPrefs.label("Не удалось настроить zsh.", "Could not configure zsh.")
                    if (!state.installed) return WidgetPrefs.label("Сначала обнови оболочку.", "Update the shell first.")
                    return (state.active ? WidgetPrefs.label("Включено для новых терминалов. ", "Enabled for new terminals. ")
                        : WidgetPrefs.label("Включение добавит загрузку обработчика в ", "Enabling adds a hook to ") + state.file + ". ")
                        + WidgetPrefs.label("В уведомлении только длительность и код выхода. При отключении блок удаляется.",
                                            "Only the duration and exit code are shown. Disabling removes the block.")
                }
            }
        }
    }
    Section { objectName: "jump-headphones"; text: WidgetPrefs.label("Наушники", "Headphones") }
    SettingCheck {
        objectName: "pauseHeadphones"
        text: WidgetPrefs.label("Ставить воспроизведение на паузу при отключении наушников",
            "Pause playback when headphones disconnect")
        checked: WidgetPrefs.values.pauseHeadphones === true
        onClicked: WidgetPrefs.save("pauseHeadphones",checked)
    }
    Hint {
        text: WidgetPrefs.label("Для плееров MPRIS. Пауза срабатывает и при переключении с наушников на динамики. Автозапуска при подключении нет.",
            "For MPRIS players. Switching from headphones to speakers also pauses playback. Reconnecting never resumes it.")
    }
    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.has("bar")
        sourceComponent: ColumnLayout {
            spacing: 12
            Section { objectName: "jump-privacy"; text: WidgetPrefs.label("Приватность","Privacy") }
            SettingCheck {
                objectName: "privacyIndicator"
                checked: WidgetPrefs.privacyIndicator
                text: WidgetPrefs.label("Индикатор микрофона, камеры и захвата экрана","Mic, camera and screen capture indicator")
                onClicked: WidgetPrefs.save("privacyIndicator",checked)
            }
            Hint {
                text: !WidgetPrefs.moduleAssigned("privacy")
                    ? WidgetPrefs.label("Добавь «Доступ к устройствам» в редакторе бара.", "Move “Capture indicator” out of Hidden in the bar editor.")
                    : WidgetPrefs.label("Нажми на индикатор в баре, чтобы узнать приложение. Доступны потоки PipeWire и открытые камеры V4L2. Прямые захваты экрана без PipeWire могут быть невидимы.",
                        "Click the indicator to see apps. Includes PipeWire streams and open V4L2 cameras. Screen capture outside PipeWire may be invisible.")
            }
        }
    }
    Section { objectName: "jump-touchpad"; text: WidgetPrefs.label("Тачпад · MangoWM","Touchpad · MangoWM") }
    Revelation.TouchpadSettings { theme: page.theme; Layout.fillWidth: true }
    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.has("tools")
        sourceComponent: ColumnLayout {
            spacing: 12
            Section { objectName: "jump-typing"; text: WidgetPrefs.label("Раскладка клавиатуры","Keyboard layout") }
            SettingCheck {
                objectName: "rememberLayout"
                text: WidgetPrefs.label("Запоминать US / RU для каждого приложения","Remember US / RU per application")
                checked: WidgetPrefs.rememberLayout
                onClicked: WidgetPrefs.save("rememberLayout",checked)
            }
            Hint {
                text: WidgetPrefs.label("Для MangoWM с двумя раскладками US и RU. Выбери язык в окне один раз. До выхода из сеанса он будет возвращаться при переключении приложений.",
                                        "For MangoWM with US and RU layouts. Select a language in each app once. It follows the app for this session.")
            }
            Action {
                objectName: "correctShortcut"
                enabled: !correction.running && ["add","remove"].includes(correction.mode)
                text: (correction.mode === "remove" ? WidgetPrefs.label("Убрать","Remove")
                    : correction.mode === "bound" ? WidgetPrefs.label("Занято","In use")
                    : WidgetPrefs.label("Добавить","Add")) + "  Super + Shift + X"
                onClicked: correction.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),correction.mode,"correction"])
            }
            Process {
                id: correction
                property string mode: ""
                property bool wtype: false
                property bool changed: false
                command: ["python3","-I",Quickshell.shellPath("brightness-keys.py"),"status","correction"]
                running: true
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const data = JSON.parse(text)
                            correction.mode = data.mode
                            correction.wtype = !!data.wtype
                            correction.changed = correction.changed || !!data.changed
                        } catch (e) { correction.mode = "error" }
                    }
                }
            }
            Hint {
                text: WidgetPrefs.label("Выдели строку в редакторе и нажми сочетание. Например, ghbdtn → привет. Требуется выделение Wayland PRIMARY. В терминале и для нескольких строк результат копируется.",
                    "Select a line in an editor and press the shortcut. For example, руддщ → hello. Requires a Wayland PRIMARY selection. Terminal and multiline results are copied.")
                    + (correction.wtype ? "" : WidgetPrefs.label("\nБез wtype доступно только копирование.","\nWithout wtype only copying is available."))
                    + (correction.changed ? WidgetPrefs.label("\nПеречитай конфигурацию MangoWM или войди в сеанс заново.","\nReload MangoWM configuration or sign in again.") : "")
                    + (["missing","error"].includes(correction.mode) ? WidgetPrefs.label("\nКонфигурация MangoWM недоступна.","\nMangoWM configuration unavailable.") : "")
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Section { objectName: "jump-activity"; text: WidgetPrefs.label("Время в приложениях","App activity") }
    RowLayout {
        Layout.fillWidth: true
        SettingCheck {
            objectName: "activityTracking"
            checked: WidgetPrefs.activityTracking
            text: WidgetPrefs.label("Учитывать время в фокусе","Track time in focus")
            onClicked: WidgetPrefs.save("activityTracking", checked)
        }
        ToolAction {
            command: "activity"
            text: WidgetPrefs.label("Сегодня", "Today")
            visible: WidgetPrefs.activityTracking
        }
        ClearLog { theme: page.theme; journal: "activity" }
    }
    Hint {
        text: WidgetPrefs.label(
            "Только за сегодня. В локальный файл попадают идентификаторы приложений и суммарное время. Учёт приостанавливается при блокировке, демонстрации экрана, максимальной экономии и после минуты бездействия.",
            "Today only. The local file contains app IDs and total time. Tracking pauses when locked, sharing the screen, using maximum saving or idle for one minute.")
    }
    Hint { visible: !!text; color: page.theme.accent; text: page.theme.toolMessage }
}
