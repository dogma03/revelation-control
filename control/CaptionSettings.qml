pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "jump-captions"
    required property var theme
    required property bool inViewport
    spacing: 9
    readonly property bool installing: setup.running
    readonly property bool blocked: WidgetPrefs.presenting || session.data?.state === "private"
    readonly property bool online: !!session.data && !session.offline && !blocked
    readonly property bool listening: session.data?.active === true
    readonly property var sources: blocked ? [] : info?.streams || []
    readonly property var outputs: [""].concat(Quickshell.screens.map(s => s.name).filter(name => !!name))
    readonly property var sizes: [16,20,24,28,34]
    property var info: null
    property string chosenKey: ""
    property string phase: ""
    property string problem: ""
    property int downloaded: 0
    readonly property int selected: sources.findIndex(s => s.key === chosenKey)

    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Action: PageAction { theme: page.theme }
    component Choice: PageChoice {
        theme: page.theme
        compact: true
        Layout.fillWidth: true
        Layout.minimumWidth: 60
        Layout.preferredWidth: 160
    }

    function refresh() {
        if (inViewport && !blocked && !probe.running) probe.running = true
    }
    function selectStream() {
        const key = session.data?.key
        if (key && (listening || !chosenKey)) chosenKey = key
        if (!chosenKey && !key && sources.length === 1) chosenKey = sources[0].key
    }
    function setupLabel(step) {
        switch (step) {
        case "python": return WidgetPrefs.label("Подготовка Python","Setting up Python")
        case "libraries": return WidgetPrefs.label("Установка библиотек","Installing libraries")
        case "speech": return WidgetPrefs.label("Загрузка Whisper","Downloading Whisper")
        case "translation": return WidgetPrefs.label("Загрузка русского перевода","Downloading Russian translation")
        case "verify": return WidgetPrefs.label("Проверка распознавания и перевода","Checking recognition and translation")
        case "busy": return WidgetPrefs.label("Установка уже запущена","Setup already running")
        case "storage": return WidgetPrefs.label("Проверь свободное место и права на запись","Check free space and write permissions")
        default: return WidgetPrefs.label("Установка моделей","Installing models")
        }
    }
    onBlockedChanged: {
        if (blocked) { chosenKey = ""; info = null }
        else refresh()
    }
    onInViewportChanged: if (inViewport) Qt.callLater(refresh)
    Component.onCompleted: Qt.callLater(refresh)

    ShellQuery {
        id: session
        active: page.inViewport && !WidgetPrefs.presenting
        method: "captions"
        argument: "status"
        interval: 2200
        onDataChanged: page.selectStream()
    }
    Process {
        id: probe
        command: ["python3","-IB",page.theme.modules.profile+"captions.py","probe"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (page.blocked) return
                try { page.info = JSON.parse(text) }
                catch(e) { page.info = {error:"pipewire"} }
                page.selectStream()
            }
        }
    }
    Process {
        id: setup
        command: ["python3","-IB",page.theme.modules.profile+"caption-setup.py"]
        stdout: SplitParser {
            onRead: raw => {
                let data
                try { data = JSON.parse(raw) } catch(e) { return }
                if (data.error) page.problem = data.error
                if (data.state) page.phase = data.state
                page.downloaded = data.mb || 0
            }
        }
        onExited: code => {
            if (code && !page.problem && page.phase) page.problem = page.phase
            page.phase = ""
            page.refresh()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.Wrap
            font.pixelSize: 17
            font.bold: true
            color: page.theme.accent
            text: page.width < 490 ? WidgetPrefs.label("Субтитры","Live captions")
                : WidgetPrefs.label("Субтитры в реальном времени","Live captions")
        }
        Action {
            objectName: "captionPreview"
            visible: !page.listening
            enabled: page.online && !session.busy
            text: WidgetPrefs.label("Пример","Preview")
            onClicked: session.send("preview")
        }
        Action {
            objectName: "captionToggle"
            marked: page.listening
            enabled: page.online && !session.busy && (page.listening || (!!page.info?.ready && !page.installing
                && page.selected >= 0 && session.data?.state !== "stopping"))
            text: page.listening ? WidgetPrefs.label("Выключить","Stop") : WidgetPrefs.label("Включить","Start")
            onClicked: session.send(page.listening ? "stop" : ["start", page.chosenKey,
                                           WidgetPrefs.captionLanguage, WidgetPrefs.captionTarget].join(":"))
        }
    }
    Hint {
        text: WidgetPrefs.label(
            "Включи видео и выбери его поток. Речь обрабатывается на компьютере с задержкой в несколько секунд. Браузер может объединять звук вкладок.",
            "Play a video and pick its audio stream. Speech is processed locally with a delay of a few seconds. Browsers may combine audio from multiple tabs.")
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !page.blocked
        Label { text: WidgetPrefs.label("Звук","Audio") }
        Choice {
            objectName: "captionSource"
            enabled: !probe.running && !page.listening && page.sources.length > 0
            model: page.sources.map(s => (s.playing ? "▶  " : "Ⅱ  ") + s.name + "  ·  #" + s.node)
            currentIndex: page.selected
            displayText: currentIndex >= 0 ? currentText : page.sources.length
                ? WidgetPrefs.label("Выбери приложение","Choose an app")
                : WidgetPrefs.label("Нет потоков воспроизведения","No playback streams")
            onActivated: i => page.chosenKey = page.sources[i].key
        }
        Action {
            objectName: "captionRefresh"
            enabled: !probe.running
            text: WidgetPrefs.label("Обновить","Refresh")
            onClicked: page.refresh()
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 12
        rowSpacing: 4
        Label { text: WidgetPrefs.label("Язык речи","Spoken language") }
        Label { text: WidgetPrefs.label("Язык субтитров","Caption language") }
        Choice {
            objectName: "captionLanguage"
            enabled: !page.listening
            model: WidgetPrefs.label(
                "Автоматически|Английский|Русский|Немецкий|Испанский|Французский|Итальянский|Португальский|Украинский|Польский|Турецкий|Японский|Корейский|Китайский|Арабский|Хинди|Нидерландский|Чешский|Шведский|Финский",
                "Automatic|English|Russian|German|Spanish|French|Italian|Portuguese|Ukrainian|Polish|Turkish|Japanese|Korean|Chinese|Arabic|Hindi|Dutch|Czech|Swedish|Finnish").split("|")
            currentIndex: WidgetPrefs.captionLanguages.indexOf(WidgetPrefs.captionLanguage)
            onActivated: i => WidgetPrefs.save("captionLanguage", WidgetPrefs.captionLanguages[i])
        }
        Choice {
            objectName: "captionTarget"
            enabled: !page.listening
            model: WidgetPrefs.label("Русский|Английский|Оригинал","Russian|English|Original").split("|")
            currentIndex: ["ru","en","original"].indexOf(WidgetPrefs.captionTarget)
            onActivated: i => WidgetPrefs.save("captionTarget", ["ru","en","original"][i])
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: 3
        rowSpacing: 4
        columnSpacing: 12
        Label { text: WidgetPrefs.label("Расположение","Position") }
        Label { text: WidgetPrefs.label("Размер","Size") }
        Label { text: WidgetPrefs.label("Экран","Display") }
        Choice {
            objectName: "captionPosition"
            model: WidgetPrefs.label(page.width < 440 ? "Выше панели|Внизу|Вверху" : "Над панелью игры|Внизу|Вверху",
                                     "Above game HUD|Bottom|Top").split("|")
            currentIndex: ["hud","bottom","top"].indexOf(WidgetPrefs.captionPosition)
            onActivated: i => WidgetPrefs.save("captionPosition", ["hud","bottom","top"][i])
        }
        Choice {
            objectName: "captionSize"
            Layout.preferredWidth: 90
            model: page.sizes.map(n => n + WidgetPrefs.label(" пкс", " px"))
            currentIndex: page.sizes.indexOf(WidgetPrefs.captionSize)
            onActivated: i => WidgetPrefs.save("captionSize", page.sizes[i])
        }
        Choice {
            objectName: "captionOutput"
            model: page.outputs.map(name => name || WidgetPrefs.label("Активный","Active"))
            currentIndex: Math.max(0, page.outputs.indexOf(WidgetPrefs.captionOutput))
            onActivated: i => WidgetPrefs.save("captionOutput", page.outputs[i])
        }
    }
    Hint {
        objectName: "captionStatus"
        visible: !!text
        color: page.theme.accent
        text: page.blocked ? WidgetPrefs.captionMessage("private")
            : session.offline ? WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
            : WidgetPrefs.captionMessage(page.info?.error || session.data?.state)
    }
    RowLayout {
        Layout.fillWidth: true
        visible: page.installing || !!page.problem || (page.info && !page.info.ready) || session.data?.state === "models"
        Hint {
            text: page.installing ? page.setupLabel(page.phase) + (page.downloaded ? " · " + page.downloaded + WidgetPrefs.label(" МБ"," MB") : "…")
                : page.info?.uv === false || page.problem === "uv" ? WidgetPrefs.label("Установи uv и обнови список · sudo pacman -S --needed uv","Install uv and refresh · sudo pacman -S --needed uv")
                : page.problem ? WidgetPrefs.label("Ошибка · ","Error · ") + page.setupLabel(page.problem)
                : WidgetPrefs.label("Для первого запуска скачай Whisper, переводчик и библиотеки. Потребуется несколько сотен МБ.",
                                    "Download Whisper, the translator and libraries once. Several hundred MB are required.")
        }
        Action {
            objectName: "captionInstall"
            enabled: page.installing || (!!page.info?.uv && !page.listening && !probe.running)
            text: page.installing ? WidgetPrefs.label("Отменить","Cancel")
                : page.info?.ready ? WidgetPrefs.label("Переустановить","Reinstall") : WidgetPrefs.label("Скачать модели","Download models")
            onClicked: {
                page.problem = ""
                page.downloaded = 0
                page.phase = page.installing ? "" : "python"
                setup.running = !page.installing
            }
        }
    }
}
