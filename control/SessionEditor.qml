pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "sessionEditor"
    required property var theme
    readonly property bool startup: theme.systemTopic === "autostart"
    property var dataSet: ({})
    property string messageCode: ""
    property string selectedKey: "R"
    property string modifiers: "SUPER"
    property var editing: null
    readonly property var modKeys: ["SUPER","CTRL","ALT","SHIFT"]
    readonly property var presets: [
        ["launcher",WidgetPrefs.label("Лаунчер","Launcher")],
        ["terminal",WidgetPrefs.label("Терминал","Terminal")],
        ["control","Life Vision Revelation Control"],
        ["overview",WidgetPrefs.label("Обзор окон","Window overview")],
        ["scan",WidgetPrefs.label("Сканер","Scanner")],
        ["scroll",WidgetPrefs.label("Длинный снимок","Scrolling screenshot")],
        ["captions",WidgetPrefs.label("Субтитры","Live captions")],
        ["layout",WidgetPrefs.label("Смена раскладки","Next keyboard layout")],
        ["fullscreen",WidgetPrefs.label("Полный экран","Toggle fullscreen")],
        ["floating",WidgetPrefs.label("Плавающее окно","Toggle floating")]
    ]
    function presetName(key) {
        const option = presets.find(p => p[0] === key)
        return option ? option[1] : ""
    }
    readonly property var names: ({
        switch_keyboard_layout:presetName("layout"), togglefullscreen:presetName("fullscreen"), togglefloating:presetName("floating"),
        focusdir:WidgetPrefs.label("Фокус","Focus"), move_client:WidgetPrefs.label("Переместить окно","Move window"),
        quit:WidgetPrefs.label("Выход из сеанса","Log out"), killclient:WidgetPrefs.label("Закрыть окно","Close window"),
        view:WidgetPrefs.label("Открыть тег","View tag"), tag:WidgetPrefs.label("Окно на тег","Send to tag"),
        reload_config:WidgetPrefs.label("Перезагрузить конфигурацию","Reload configuration"),
        focusstack:WidgetPrefs.label("Выбор окна","Switch windows"), focusmon:WidgetPrefs.label("Выбор монитора","Switch monitors"),
        minimized:WidgetPrefs.label("Свернуть окно","Minimize window"), restore_minimized:WidgetPrefs.label("Вернуть окно","Restore window"),
        tagmon:WidgetPrefs.label("На другой монитор","Send to monitor"), movewin:WidgetPrefs.label("Сдвинуть окно","Move window"),
        resizewin:WidgetPrefs.label("Изменить размер","Resize window"), switch_layout:WidgetPrefs.label("Сменить раскладку окон","Switch tiling layout"),
        togglemaximizescreen:WidgetPrefs.label("Развернуть окно","Maximize window"), togglegaps:WidgetPrefs.label("Переключить отступы","Toggle gaps"),
        incgaps:WidgetPrefs.label("Изменить отступы","Change gaps"), spawn:WidgetPrefs.label("Запустить","Launch")
    })
    function description(item) {
        const preset = presetName(item.preset)
        if (preset) return preset
        const detail = ({
            left: WidgetPrefs.label("влево","left"), right: WidgetPrefs.label("вправо","right"),
            up: WidgetPrefs.label("вверх","up"), down: WidgetPrefs.label("вниз","down"),
            next: WidgetPrefs.label("следующее","next"), prev: WidgetPrefs.label("предыдущее","previous")
        })[item.detail] || item.detail
        return (names[item.action] || item.action) + (detail ? " · "+detail : "")
    }
    readonly property var shortcuts: (dataSet.bindings || []).map(item => Object.assign({},item,{label:description(item)}))
    readonly property var mapped: {
        const keys = Object.create(null)
        for (const entry of shortcuts) {
            if (entry.mods !== modifiers) continue
            if (!keys[entry.key]) keys[entry.key] = []
            keys[entry.key].push(entry)
        }
        return keys
    }
    readonly property var assigned: mapped[selectedKey] || []
    readonly property string current: shortcut(modifiers, selectedKey)
    readonly property bool unchanged: !!editing && modifiers === editing.mods && selectedKey === editing.key
    readonly property var filtered: {
        const query = keySearch.text.trim().toLowerCase()
        if (!query) return shortcuts.filter(row => row.mods === modifiers)
        return shortcuts.filter(row => (shortcut(row.mods,row.key)+" "+row.label+" "+row.action).toLowerCase().includes(query))
    }
    readonly property var apps: (dataSet.apps || []).filter(app => {
        const term = appSearch.text.trim().toLowerCase()
        return (app.name+" "+app.ru+" "+app.id).toLowerCase().includes(term)
    })
    spacing: 8
    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    function shortcut(mods, key) { return (mods === "NONE" ? "" : mods + "+") + key }
    function changeModifier(code) {
        const mods = modifiers.split("+")
        modifiers = modKeys.filter(m => m === code ? !mods.includes(m) : mods.includes(m)).join("+") || "NONE"
    }
    function send(action, change) {
        if (job.running) return
        messageCode = ""
        job.request = Object.assign({action,apps:startup,revision:dataSet.revision},change || {})
        job.running = true
    }
    function refresh() { send("read") }
    function select(row) { modifiers = row.mods; selectedKey = row.key }
    function explain(code) {
        switch (code) {
        case "changed": return WidgetPrefs.label("Файл изменился. Обнови список перед редактированием.","The file changed. Refresh before editing.")
        case "conflict": return WidgetPrefs.label("Сочетание занято. Выбери другое.","Shortcut in use. Choose another one.")
        case "duplicate": return WidgetPrefs.label("Программа уже в автозагрузке MangoWM.","Already in MangoWM startup.")
        case "invalid": return WidgetPrefs.label("Не удалось проверить клавишу или приложение.","The key or app could not be verified.")
        case "gtk": return WidgetPrefs.label("Для запуска программ нужен gtk-launch из пакета gtk3.","Install gtk3 for gtk-launch.")
        case "offline": return WidgetPrefs.label("Нет связи с MangoWM. Настройки вступят в силу при следующем входе.","MangoWM is unavailable. Changes take effect at next login.")
        case "readonly": return WidgetPrefs.label("Эта запись доступна только для чтения.","This entry is read-only.")
        case "saved": return WidgetPrefs.label("Сохранено. Для применения нажми «Перечитать конфиг».","Saved. Use Reload config to apply.")
        case "login": return WidgetPrefs.label("Готово. Изменение вступит в силу при следующем входе.","Saved. Takes effect at next login.")
        case "undo": return WidgetPrefs.label("Восстановлена предыдущая версия файла.","Previous file restored.")
        case "reload": return WidgetPrefs.label("Конфигурация MangoWM перечитана.","MangoWM configuration reloaded.")
        case "": return ""
        default: return WidgetPrefs.label("Не удалось прочитать или сохранить настройки сеанса.","Could not read or save session settings.")
        }
    }
    Process {
        id: job
        command: ["python3","-I",Quickshell.shellPath("session.py")]
        property var request: ({})
        stdinEnabled: true
        onStarted: write(JSON.stringify(request)+"\n")
        stdout: StdioCollector { id: response }
        onExited: code => {
            let result = {}
            try { result = JSON.parse(response.text) } catch(e) {}
            if (code || !result.ok) page.messageCode = result.error || "failed"
            else if (request.action === "reload") page.messageCode = "reload"
            else {
                page.dataSet = result
                page.editing = null
                page.messageCode = request.action === "read" ? "" : request.action === "undo" ? "undo" :
                    ["add","toggle","xdg","removeStartup"].includes(request.action) ? "login" : "saved"
            }
            if (page.startup && !request.apps && request.action !== "reload") Qt.callLater(page.refresh)
        }
    }
    Component.onCompleted: refresh()
    onStartupChanged: if (startup && dataSet.path && !dataSet.apps?.length) refresh()
    Flow {
        Layout.fillWidth: true
        spacing: 5
        enabled: !job.running
        Action { text: WidgetPrefs.label("Обновить","Refresh"); onClicked: page.refresh() }
        Action {
            objectName: "reloadMango"
            visible: !page.startup && !!page.dataSet.revision
            text: WidgetPrefs.label("Перечитать конфиг","Reload config")
            onClicked: page.send("reload")
        }
        Action {
            objectName: "undoSession"
            visible: !!page.dataSet.undo
            text: WidgetPrefs.label("Отменить правку · ","Undo edit · ")+page.dataSet.undoFile
            onClicked: page.send("undo",{undo:page.dataSet.undo})
        }
    }
    Hint {
        visible: !!page.dataSet.path
        text: !page.dataSet.revision ? WidgetPrefs.label("Не удалось прочитать конфиг MangoWM · ","Cannot read MangoWM config · ")+page.dataSet.path
            : page.dataSet.path + (page.dataSet.partial ? WidgetPrefs.label(" · часть подключённых файлов недоступна"," · some included files are unavailable") : "")
        font.pixelSize: 11
    }
    Hint {
        color: page.theme.accent
        visible: job.running || !!page.messageCode
        text: job.running ? WidgetPrefs.label("Обработка…","Working…") : page.explain(page.messageCode)
    }
    component Search: C.TextField {
        Layout.fillWidth: true
        font.family: page.theme.mono
        font.pixelSize: 13
        padding: 8
        color: page.theme.ink
        selectionColor: page.theme.accent
        selectedTextColor: page.theme.color
        placeholderTextColor: page.theme.muted
        selectByMouse: true
        background: Rectangle { color: page.theme.surface; border.color: parent.activeFocus ? page.theme.accent : page.theme.line }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: !page.startup && !!page.dataSet.revision
        spacing: 8
        Hint {
            text: WidgetPrefs.label("Выбери модификаторы и клавишу. Обводка показывает занятые сочетания. Поиск внизу охватывает все привязки.",
                                    "Pick modifiers and a key. Outlined keys have bindings. Search below covers all shortcuts.")
        }
        Flow {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: page.modKeys
                Action {
                    required property string modelData
                    objectName: "mod-"+modelData
                    text: modelData
                    marked: page.modifiers.split("+").includes(modelData)
                    onClicked: page.changeModifier(modelData)
                }
            }
            Action {
                text: WidgetPrefs.label("Без модификаторов","No modifiers")
                marked: page.modifiers === "NONE"
                onClicked: page.modifiers = "NONE"
            }
        }
        KeyboardMap {
            Layout.fillWidth: true
            theme: page.theme
            mapped: page.mapped
            selected: page.selectedKey
            onChosen: code => page.selectedKey = code
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.bold: true
            color: page.theme.accent
            text: page.editing ? page.shortcut(page.editing.mods,page.editing.key)+" → "+page.current+"  ·  "+page.editing.label
                               : page.current+"  ·  "+(page.assigned.length ? page.assigned.map(r=>r.label).join(" / ") :
                                     WidgetPrefs.label("Свободно","Available"))
        }
        Hint {
            visible: !!page.editing
            text: page.unchanged ? WidgetPrefs.label("Выбери новое сочетание на клавиатуре выше.","Pick a new combination above.")
                : page.assigned.length ? page.explain("conflict") : WidgetPrefs.label("Готово к переносу","Ready to reassign")
        }
        Hint {
            visible: page.modifiers === "NONE" && !page.assigned.length
            text: WidgetPrefs.label("Клавиша без модификаторов может стать недоступной при вводе текста.",
                                    "An unmodified key may become unavailable for normal typing.")
        }
        RowLayout {
            enabled: !job.running
            visible: !!page.editing
            Action {
                objectName: "moveShortcut"
                text: WidgetPrefs.label("Сохранить сочетание","Save shortcut")
                marked: true
                enabled: !page.unchanged && !page.assigned.length
                onClicked: page.send("move",{line:page.editing.line,mods:page.modifiers,key:page.selectedKey})
            }
            Action { text: WidgetPrefs.label("Отмена","Cancel"); onClicked: { page.select(page.editing); page.editing = null } }
        }
        RowLayout {
            visible: !page.editing && page.assigned.length > 0
            Action {
                objectName: "editShortcut"
                enabled: !job.running && !page.assigned[0]?.readOnly
                text: WidgetPrefs.label("Переназначить","Reassign")
                onClicked: page.editing = page.assigned[0]
            }
            Action {
                objectName: "removeShortcut"
                visible: !!page.assigned[0]?.owned
                enabled: !job.running
                text: WidgetPrefs.label("Снять назначение","Remove binding")
                onClicked: page.send("removeShortcut",{line:page.assigned[0].line})
            }
            Hint {
                visible: !!page.assigned[0]?.readOnly
                text: WidgetPrefs.label("Подключённый файл · только чтение","Included file · read-only")
            }
        }
        RowLayout {
            visible: !page.editing && !page.assigned.length
            enabled: !job.running
            PageChoice {
                id: preset
                theme: page.theme
                Layout.fillWidth: true
                model: page.presets.map(item=>item[1])
            }
            Action {
                objectName: "bindShortcut"
                text: WidgetPrefs.label("Назначить","Bind")
                onClicked: page.send("bind",{mods:page.modifiers,key:page.selectedKey,preset:page.presets[preset.currentIndex][0]})
            }
        }
        Search {
            id: keySearch
            objectName: "findShortcut"
            placeholderText: WidgetPrefs.label("Поиск по клавише, программе или действию","Find a key, app or action")
        }
        Hint { visible: !page.filtered.length; text: WidgetPrefs.label("Привязок не найдено","No matching bindings") }
        Repeater {
            model: page.filtered
            RowLayout {
                id: binding
                required property var modelData
                Label {
                    Layout.preferredWidth: Math.min(205,page.width*0.36)
                    elide: Text.ElideRight
                    color: page.theme.accent
                    text: page.shortcut(binding.modelData.mods,binding.modelData.key)
                }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: binding.modelData.label + (binding.modelData.flags.includes("r") ?
                            WidgetPrefs.label(" · отпускание"," · release") : "")
                }
                Action {
                    text: binding.modelData.readOnly ? binding.modelData.origin : WidgetPrefs.label("Выбрать","Select")
                    enabled: !page.editing
                    Layout.maximumWidth: 140
                    onClicked: {
                        page.select(binding.modelData)
                        page.theme.goTo("shortcuts")
                    }
                }
            }
        }
    }
    ColumnLayout {
        visible: page.startup
        Layout.fillWidth: true
        spacing: 9
        Label { text: "MangoWM · exec_once"; font.bold: true; color: page.theme.accent }
        Hint {
            text: WidgetPrefs.label("Программы запускаются при следующем входе. Службы блокировки, авторизации и оболочки защищены. Подключённые файлы доступны только для чтения.",
                                    "Programs run at next login. Locking, authentication and shell services are protected. Included files are read-only.")
        }
        Search {
            id: appSearch
            objectName: "findStartup"
            visible: !!page.dataSet.revision
            placeholderText: WidgetPrefs.label("Найти установленную программу","Find an installed application")
        }
        RowLayout {
            visible: !!page.dataSet.revision
            PageChoice {
                id: app
                objectName: "startupApp"
                theme: page.theme
                Layout.fillWidth: true
                model: page.apps.map(row => WidgetPrefs.language === "ru" ? row.ru : row.name)
                enabled: page.apps.length > 0
            }
            Action {
                objectName: "addStartup"
                text: WidgetPrefs.label("Добавить","Add")
                enabled: !job.running && !!page.apps[app.currentIndex]
                onClicked: page.send("add",{app:page.apps[app.currentIndex].id})
            }
        }
        Hint { visible: !page.apps.length && !!appSearch.text; text: WidgetPrefs.label("Ничего не найдено","No matches") }
        Repeater {
            model: page.dataSet.startup || []
            StartupRow { xdg: false }
        }
        Label { text: WidgetPrefs.label("Автозагрузка XDG","XDG Autostart"); font.bold: true; color: page.theme.accent }
        Hint {
            text: WidgetPrefs.label("Эти записи зависят от поддержки XDG в сеансе. Изменения системных записей сохраняются только для твоего пользователя.",
                                    "These entries require XDG autostart support in your session. Changes to system entries affect only your account.")
        }
        Repeater {
            model: page.dataSet.xdg || []
            StartupRow { xdg: true }
        }
        Hint { visible: !page.dataSet.xdg?.length; text: WidgetPrefs.label("Нет записей для этого сеанса","No entries for this session") }
    }
    component StartupRow: RowLayout {
        id: itemRow
        required property var modelData
        required property bool xdg
        readonly property var appInfo: modelData.app ? page.dataSet.apps?.find(entry => entry.id === modelData.app) : null
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: (itemRow.appInfo ? WidgetPrefs.label(itemRow.appInfo.ru,itemRow.appInfo.name) :
                   itemRow.xdg && WidgetPrefs.language === "ru" ? itemRow.modelData.ru : itemRow.modelData.name)
                  + (itemRow.xdg ? "" : "  ·  "+itemRow.modelData.origin+" "+(itemRow.modelData.line+1))
        }
        Label {
            color: itemRow.modelData.enabled ? page.theme.accent : page.theme.muted
            text: itemRow.modelData.enabled ? WidgetPrefs.label("Включено","Enabled") : WidgetPrefs.label("Отключено","Disabled")
        }
        Action {
            objectName: itemRow.xdg ? "xdg-"+itemRow.modelData.id : "startup-"+itemRow.modelData.line
            enabled: !job.running && !itemRow.modelData.readOnly
            text: itemRow.modelData.readOnly ? WidgetPrefs.label("Защищено","Protected")
                  : itemRow.modelData.enabled ? WidgetPrefs.label("Отключить","Disable") : WidgetPrefs.label("Включить","Enable")
            onClicked: itemRow.xdg ? page.send("xdg",{id:itemRow.modelData.id,revision:itemRow.modelData.revision})
                                   : page.send("toggle",{line:itemRow.modelData.line})
        }
        Action {
            visible: !itemRow.xdg && !!itemRow.modelData.owned
            enabled: !job.running
            text: WidgetPrefs.label("Убрать","Remove")
            onClicked: page.send("removeStartup",{line:itemRow.modelData.line})
        }
    }
}
