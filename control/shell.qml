pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "." as Revelation
import "SettingsIndex.js" as Settings

ShellRoot {
    id: root
    property bool outputRequested: true

    IpcHandler {
        target: "kiroshi-control"
        function openSection(key: string): void {
            show()
            win.goTo(key)
        }
        function show() {
            root.outputRequested = false
            Qt.callLater(() => root.outputRequested = true)
            win.visible = true
            win.minimized = false
            win.contentItem.Window.window?.requestActivate()
        }
    }

    Revelation.ActiveOutput {
        id: controlOutput
        requested: root.outputRequested
    }

    FloatingWindow {
        id: win
        onClosed: Qt.quit()
        title: "Life Vision Revelation Control"
        implicitWidth: Math.min(920, Math.max(360, (screen?.width || 968) - 48))
        implicitHeight: Math.min(720, Math.max(360, (screen?.height || 800) - 80))
        screen: controlOutput.target
        Revelation.ControlPalette { id: theme }
        color: theme.background
        readonly property color accent: theme.accent
        readonly property var lightColors: WidgetPrefs.lightColors(theme.rawAccent,theme.wal.scheme)
        readonly property color ink: theme.ink
        readonly property color muted: theme.muted
        readonly property color surface: theme.surface
        readonly property color line: theme.line
        readonly property color hoverColor: theme.hover
        readonly property string mono: WidgetPrefs.interfaceFont
        property int page: 10
        readonly property alias modules: inventory
        readonly property bool guarding: guard.pending || guard.busy
        Revelation.ModuleStore {
            id: inventory
            onReadyChanged: if (ready && pendingSection) {
                const key = pendingSection
                pendingSection = ""
                Qt.callLater(() => win.goTo(key))
            }
        }
        function pageAvailable(index) {
            if (index === 0) return inventory.has("widgets")
            if (index === 5) return inventory.has("bar") || inventory.has("panels")
            if (index === 7) return inventory.has("tools") || inventory.has("captions") || inventory.has("services")
            return true
        }
        property string systemTopic: "shortcuts"
        property bool treeView: false
        property bool panelEditor: false
        property bool pagesReady: false
        readonly property alias colors: theme
        readonly property alias viewport: scroll.contentItem
        // URL-based loading also defers parsing and compiling the page. Only
        // keep it alive if there is an unsaved draft or a pending operation.
        component PageSlot: Loader {
            id: slot
            required property int number
            required property string file
            property bool editor: false
            property var parameters: ({})
            readonly property bool selected: win.pagesReady && win.page === number
                && (number !== 5 || editor === win.panelEditor)
            Layout.fillWidth: true
            visible: selected
            active: false
            function releaseIfIdle() {
                if (!selected && !item?.retain) active = false
            }
            Connections {
                target: slot.item
                ignoreUnknownSignals: true
                // A background job can finish after we leave. Give it time to
                // publish a result or draft before deciding whether to unload.
                function onRetainChanged() {
                    if (!slot.selected) Qt.callLater(slot.releaseIfIdle)
                }
            }
            onSelectedChanged: {
                if (selected && !active) {
                    setSource(file, Object.assign({theme: win}, parameters))
                    active = true
                } else releaseIfIdle()
            }
        }
        function goTo(key) {
            const topic = Settings.find(key)
            if (!topic) return
            if (!inventory.ready && key !== "modules") { inventory.pendingSection = key; return }
            const needs = ({panels:"panels",motion:inventory.hasMotion ? "" : "panels",
                bar:"bar",mouse:"bar",mousebattery:"bar",privacy:"bar",
                openrgb:"lighting",captions:"captions",rules:"tools",typing:"tools",borders:"tools",
                interaction:inventory.has("wallpapers") ? "widgets" : "wallpapers",
                wallpaper:"wallpapers",palettes:"wallpapers",workspace:"tools",terminal:"tools",
                screenshot:"tools",scrollshot:"tools",photo:"lock",lid:"lock"})[key]
                || (topic[1] === 0 ? "widgets" : "")
            if ((needs && !inventory.has(needs)) || !pageAvailable(topic[1])) {
                inventory.highlight = needs || "tools"
                page = 10
                navigate.destination = "module-"+inventory.highlight
                navigate.restart()
                return
            }
            inventory.highlight = ""
            if (topic[1] === 5) panelEditor = key === "panels"
            if (topic[1] === 9) systemTopic = key
            if (key === "tree" || key === "disk") treeView = key === "tree"
            page = topic[1]
            navigate.destination = ({ping:"pingEnabled",energy:"batteryHistory"})[key] || "jump-"+key
            navigate.restart()
        }
        Timer {
            id: navigate
            property string destination: ""
            // Wait for the destination page's loader and layout pass.
            interval: 70
            function findItem(parent) {
                if (parent.objectName === destination) return parent
                for (const item of parent.children) {
                    if (!item.visible) continue
                    const found = findItem(item)
                    if (found) return found
                }
                return null
            }
            onTriggered: {
                const item = findItem(contentColumn)
                const view = scroll.contentItem
                const y = item ? item.mapToItem(contentColumn,0,0).y - 12 : 0
                view.contentY = Math.max(0,Math.min(y,view.contentHeight-view.height))
            }
        }
        Revelation.SettingsGuard { id: guard }
        Component.onCompleted: {
            WidgetPrefs.changeGuard = Qt.binding(() => inventory.has("bar") ? guard : null)
            goTo(Quickshell.env("KIROSHI_SECTION") || "")
            pagesReady = true
        }

        property var firmware: ({active:"", targets:{}})
        property string powerError: ""
        readonly property string firmwareTarget: firmware.targets?.[WidgetPrefs.powerMode] || ""
        readonly property bool powerBusy: probe.running || switchPower.running || powerWriter.running || chargeWriter.running
        readonly property bool needsTuning: WidgetPrefs.maximumSaving && (firmware.boostEnabled === true
            || (!!firmwareTarget && firmwareTarget !== firmware.active) || firmware.eppSaving < firmware.eppTotal)
        readonly property bool needsRestore: !WidgetPrefs.maximumSaving && (!!firmware.maximumManaged
            || (!!firmware.boostManaged && !WidgetPrefs.ultraSaving))
        onPageChanged: {
            navigate.stop()
            toolMessage = ""
            if (page === 3) { probe.running = true; idleQuery.running = inventory.has("services") }
            Qt.callLater(() => scroll.contentItem.contentY = 0)
        }
        Process {
            id: probe
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-status"]
            stdout: SplitParser {
                onRead: line => {
                    try { win.firmware = JSON.parse(line) }
                    catch(e) { win.powerError = WidgetPrefs.label("Не удалось прочитать состояние питания", "Could not read power status") }
                }
            }
        }
        Process {
            id: switchPower
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-set", WidgetPrefs.powerMode]
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = WidgetPrefs.label("Системный режим не применён", "System profile was not applied")
                probe.running = true
            }
        }
        function profileName(key) {
            const labels = {"low-power":"Экономия", quiet:"Тихий", cool:"Охлаждение",
                balanced:"Сбалансированный", "balanced-performance":"Баланс и скорость", performance:"Производительность"}
            return WidgetPrefs.label(labels[key] || key, key)
        }
        function selectPower(mode) {
            if (powerBusy || !WidgetPrefs.powerModes.includes(mode)) return
            powerError = ""
            const maximum = mode === "maximum" || WidgetPrefs.maximumSaving || !!firmware.maximumManaged
            const boost = mode === "ultra" ? firmware.boostEnabled === true : !!firmware.boostManaged
            // Display, lighting and shell changes work even without an authorization agent.
            if (maximum || !boost) WidgetPrefs.save("powerMode", mode)
            if (maximum && WidgetPrefs.powerMode !== mode) return
            if (maximum || boost) {
                powerWriter.mode = mode
                powerWriter.saved = maximum
                powerWriter.exec([Quickshell.env("KIROSHI_CONTROL_BIN"), "power-mode", mode])
            }
        }
        Process {
            id: powerWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            property string mode: ""
            property bool saved: false
            onExited: code => {
                if (code === 0) {
                    if (!saved) WidgetPrefs.save("powerMode", mode)
                } else if (mode === "maximum") {
                    win.powerError = WidgetPrefs.label("Оболочка перешла в режим экономии. Не все настройки ноутбука применены. Проверь авторизацию polkit.",
                        "Shell power saving is on. Some laptop settings were not applied. Check polkit authorization.")
                } else {
                    win.powerError = WidgetPrefs.label("Не удалось изменить все настройки ноутбука. Проверь авторизацию polkit и повтори попытку.",
                        "Could not change all laptop settings. Check polkit authorization and retry.")
                }
                probe.running = true
            }
        }
        Process {
            id: chargeWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = WidgetPrefs.label("Не удалось изменить предел заряда", "Could not change the charge limit")
                probe.running = true
            }
        }
        component Label: Revelation.PageLabel { theme: win }
        component Action: Revelation.PageAction { theme: win }
        component Choice: Revelation.PageChoice { theme: win; compact: true }
        component Section: Label { font.pixelSize: 17; font.bold: true; color: win.accent }
        readonly property bool toolBusy: toolCall.running || minimizeDelay.running || clearWait.running
        property string toolMessage: ""
        property string pauseLabel: ""
        function sendTool(action, minimize) {
            if (toolBusy) return
            clearWait.tries = 0
            toolMessage = ""
            toolCall.action = action
            toolCall.reply = ""
            toolCall.minimize = minimize
            if (minimize) {
                minimized = true
                minimizeDelay.restart()
            } else toolCall.running = true
        }
        Timer {
            id: minimizeDelay
            interval: 250
            onTriggered: toolCall.running = true
        }
        Timer {
            id: clearWait
            interval: 180
            property int tries: 0
            onTriggered: {
                toolCall.action = "cleared:" + toolCall.action.split(":")[1]
                toolCall.reply = ""
                toolCall.running = true
            }
        }
        Process {
            id: toolCall
            property string action
            property string reply
            property bool minimize: false
            command: ["qs","-c","kiroshi","ipc","call","kiroshiTools","run",action]
            stdout: StdioCollector { onStreamFinished: toolCall.reply = text.trim() }
            onExited: code => {
                if (action.startsWith("clear:") || action.startsWith("cleared:")) {
                    if (!code && reply === "pending" && clearWait.tries++ < 8) {
                        win.toolMessage = WidgetPrefs.label("Очистка истории…","Clearing history…")
                        clearWait.restart()
                    } else {
                        win.toolMessage = !code && reply === "ok" ? WidgetPrefs.label("История очищена","History cleared")
                            : WidgetPrefs.label("Не удалось подтвердить очистку истории","Could not confirm history deletion")
                    }
                    return
                }
                if (!code && reply === "ok") {
                    if (action.startsWith("pause:")) idleRefresh.restart()
                    return
                }
                if (minimize) win.minimized = false
                const errors = {
                    "private": WidgetPrefs.label("Заверши демонстрацию экрана", "Turn off presentation mode"),
                    "no-mango": WidgetPrefs.label("Нужен сеанс MangoWM", "Requires MangoWM"),
                    "no-history": WidgetPrefs.label("Сначала включи учёт времени", "Enable activity tracking first"),
                    "no-player": WidgetPrefs.label("Нет активного плеера MPRIS", "No active MPRIS player"),
                    "no-app": WidgetPrefs.label("Приложение уже закрыто", "The application has closed"),
                    "permanent": WidgetPrefs.label("Заставка уже отключена", "The screensaver is already disabled")
                }
                win.toolMessage = errors[reply] || WidgetPrefs.label("Запусти обновлённую оболочку Revelation.", "Start the updated Revelation shell.")
            }
        }
        Timer { id: idleRefresh; interval: 100; onTriggered: idleQuery.running = true }
        Timer {
            running: win.page === 3 && !!win.pauseLabel && win.visible && !win.minimized
            interval: 15000
            repeat: true
            onTriggered: idleQuery.running = true
        }
        Process {
            id: idleQuery
            command: ["qs","-c","kiroshi","ipc","call","kiroshiTools","run","pause:status"]
            stdout: StdioCollector { onStreamFinished: win.pauseLabel = text.trim() === "off" ? "" : text.trim() }
            onExited: code => { if (code !== 0) win.pauseLabel = "" }
        }
        property var backupSections: ({})
        property var chosenSections: []
        property string backupUrl: ""
        property string backupMessage: ""
        readonly property var sectionNames: ({ascii:WidgetPrefs.label("Оформление ASCII", "ASCII effects"), widgets:WidgetPrefs.label("Расположение виджетов", "Widget positions"), appearance:WidgetPrefs.label("Оформление и анимации", "Appearance and animations"),
                                              power:WidgetPrefs.label("Режим питания Revelation", "Revelation power mode"), notifications:WidgetPrefs.label("Правила уведомлений", "Notification rules")})
        function runBackup(action, url) {
            backupMessage = ""
            backupJob.action = action
            backupJob.exec(["python3", Quickshell.shellPath("backup.py"), action, url].concat(
                action === "restore" ? chosenSections : []))
        }
        Process {
            id: backupJob
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            property string action
            stdout: SplitParser {
                onRead: line => {
                    if (backupJob.action === "inspect") {
                        win.backupSections = JSON.parse(line)
                        win.chosenSections = Object.keys(win.backupSections)
                    }
                }
            }
            stderr: SplitParser { onRead: line => win.backupMessage = line }
            onExited: code => {
                if (code !== 0) {
                    if (!win.backupMessage) win.backupMessage = WidgetPrefs.label("Не удалось выполнить операцию с копией", "Backup operation failed")
                } else if (action !== "inspect") {
                    win.backupMessage = action === "save" ? WidgetPrefs.label("Копия сохранена", "Backup saved") : WidgetPrefs.label("Выбранные разделы восстановлены", "Selected sections restored")
                    win.backupSections = ({})
                }
            }
        }
        Connections {
            target: WidgetPrefs
            function onLanguageChanged() {
                inventory.message = ""
                win.powerError = ""
                win.backupMessage = ""
                const hadReport = !!win.diagnosticReport
                win.diagnosticReport = ""
                if (hadReport && win.page === 4) diagnostics.running = true
            }
        }
        property string diagnosticReport: ""
        Process {
            id: diagnostics
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "diagnostics"]
            stdout: StdioCollector {
                onStreamFinished: if (text.trim()) win.diagnosticReport = text.trim()
            }
            stderr: StdioCollector {
                onStreamFinished: if (text.trim()) win.diagnosticReport = text.trim()
            }
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: win.width < 560 ? 14 : 26
            spacing: 14
            Label {
                text: win.title.toUpperCase()
                color: win.accent
                font.family: win.mono
                font.letterSpacing: 2
                font.bold: true
            }
            RowLayout {
                visible: guard.pending || !!guard.message
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: (guard.pending ? WidgetPrefs.label("Откат через ", "Reverting in ") + guard.seconds
                        + WidgetPrefs.label(" с  ", " s  ") : "") + guard.message
                    color: win.accent
                }
                Action {
                    objectName: "revertTrial"
                    visible: guard.pending
                    enabled: !guard.busy
                    text: WidgetPrefs.label("Вернуть", "Revert")
                    onClicked: guard.finish("revert")
                }
                Action {
                    objectName: "confirmTrial"
                    visible: guard.pending
                    enabled: !guard.busy && guard.seconds > 0
                    marked: true
                    text: WidgetPrefs.label("Оставить", "Keep")
                    onClicked: guard.finish("keep")
                }
            }
            RowLayout {
                Label { text: WidgetPrefs.label("Язык интерфейса", "Interface language") }
                Choice {
                    Accessible.name: WidgetPrefs.label("Язык интерфейса", "Interface language")
                    model: [WidgetPrefs.label("Русский", "Russian"), WidgetPrefs.label("Английский", "English")]
                    currentIndex: WidgetPrefs.language === "en" ? 1 : 0
                    onActivated: index => WidgetPrefs.save("language", index === 1 ? "en" : "ru")
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 4
                Action {
                    objectName: "modulesTab"
                    text: WidgetPrefs.label("Модули","Modules")
                    leftPadding: 7; rightPadding: 7
                    marked: win.page === 10
                    onClicked: win.goTo("modules")
                }
                Repeater {
                    model: [WidgetPrefs.label("Рабочий стол", "Desktop"),WidgetPrefs.label("Оформление", "Appearance"),WidgetPrefs.label("Оболочка", "Shell"),WidgetPrefs.label("Питание", "Power"),WidgetPrefs.label("Диагностика", "Diagnostics"),WidgetPrefs.label("Бар", "Bar"),"ASCII",WidgetPrefs.label("Инструменты","Tools"),WidgetPrefs.label("Ресурсы","Resources"),WidgetPrefs.label("Система","System")]
                    Action {
                        required property string modelData
                        required property int index
                        text: modelData
                        leftPadding: 5; rightPadding: 5
                        marked: win.page === index
                        visible: win.pageAvailable(index)
                        onClicked: {
                            if (index === 5) win.panelEditor = !inventory.has("bar")
                            win.page = index
                        }
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
            C.ScrollView {
                id: scroll
                palette.window: win.color
                palette.base: win.surface
                palette.button: win.surface
                palette.text: win.ink
                palette.windowText: win.ink
                palette.buttonText: win.ink
                palette.highlight: win.accent
                palette.highlightedText: win.color
                palette.mid: win.line
                palette.toolTipBase: win.surface
                palette.toolTipText: win.ink
                Layout.fillHeight: true
                Layout.fillWidth: true
                contentWidth: availableWidth
                C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
                ColumnLayout {
                    id: contentColumn
                    width: scroll.availableWidth
                    spacing: 12
                    Section { text: [WidgetPrefs.label("Виджеты", "Widgets"),WidgetPrefs.label("Внешний вид", "Appearance"),WidgetPrefs.label("Управление оболочкой", "Shell controls"),WidgetPrefs.label("Питание и производительность", "Power and performance"),WidgetPrefs.label("Диагностика оболочки", "Shell diagnostics"),WidgetPrefs.label("Настройка бара", "Bar settings"),WidgetPrefs.label("Режим ASCII", "ASCII mode"),WidgetPrefs.label("Инструменты Revelation","Revelation tools"),WidgetPrefs.label("Ресурсы Revelation","Revelation resources"),WidgetPrefs.label("Система","System"),WidgetPrefs.label("Модули Revelation","Revelation modules")][win.page] }
                    RowLayout {
                        visible: win.page === 5
                        Action {
                            visible: inventory.has("bar")
                            text: WidgetPrefs.label("Модули бара","Bar modules")
                            marked: !win.panelEditor
                            onClicked: win.goTo("bar")
                        }
                        Action {
                            visible: inventory.has("panels")
                            text: WidgetPrefs.label("Выпадающие панели","Drop-down panels")
                            marked: win.panelEditor
                            onClicked: win.goTo("panels")
                        }
                    }
                    PageSlot { number: 10; file: "ModulesPage.qml" }
                    PageSlot { number: 0; file: "WidgetsPage.qml" }
                    PageSlot { number: 1; file: "AppearancePage.qml" }
                    PageSlot {
                        number: 2
                        file: "ShellPage.qml"
                        parameters: ({guard: guard, backupJob: backupJob})
                    }
                    PageSlot {
                        number: 3
                        file: "PowerPage.qml"
                        parameters: ({probe: probe, switchPower: switchPower, powerWriter: powerWriter, chargeWriter: chargeWriter})
                    }
                    PageSlot {
                        number: 4
                        file: "DiagnosticsPage.qml"
                        parameters: ({diagnostics: diagnostics})
                    }
                    PageSlot { number: 5; file: "BarPage.qml" }
                    PageSlot { number: 6; file: "AsciiPage.qml" }
                    PageSlot { number: 7; file: "ToolsPage.qml" }
                    PageSlot { number: 8; file: "ResourcesPage.qml" }
                    PageSlot { number: 9; file: "SystemPage.qml" }
                    PageSlot { number: 5; editor: true; file: "PanelDesigner.qml" }
                    Label { visible: !!text; text: WidgetPrefs.message; color: win.accent }
                }
            }
        }
    }
}
