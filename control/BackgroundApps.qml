pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "backgroundApps"
    required property var theme
    readonly property bool active: theme.visible && !theme.minimized && !WidgetPrefs.presenting
    property var report: null
    property bool byMemory: false
    property bool pending: false
    readonly property var rows: (report?.rows || []).slice().sort((a,b) =>
        byMemory ? b.rss-a.rss : (b.cpu || 0)-(a.cpu || 0) || b.rss-a.rss)
    spacing: 9
    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }

    function sample() {
        if (!active || pending || !reader.running) return
        pending = true
        reader.write(WidgetPrefs.backgroundTracking && !WidgetPrefs.maximumSaving ? "track\n" : "read\n")
    }
    onActiveChanged: if (!active) report = null
    Process {
        id: reader
        stdinEnabled: true
        running: page.active
        command: ["python3","-I",Quickshell.shellPath("background.py")]
        onStarted: page.sample()
        onExited: {
            page.pending = false
            if (page.active) page.report = {ok:false}
        }
        stdout: SplitParser {
            onRead: line => {
                page.pending = false
                if (!page.active) return
                try { page.report = JSON.parse(line) }
                catch(e) { page.report = {ok:false} }
            }
        }
    }
    Timer {
        running: page.active
        repeat: true
        interval: WidgetPrefs.maximumSaving ? 30000 : 3000
        onTriggered: page.sample()
    }
    RowLayout {
        Action {
            objectName: "backgroundTracking"
            marked: WidgetPrefs.backgroundTracking
            text: WidgetPrefs.backgroundTracking ? WidgetPrefs.label("Отслеживание включено","Tracking on")
                                                 : WidgetPrefs.label("Отслеживать закрытие окон","Track closed windows")
            onClicked: WidgetPrefs.save("backgroundTracking",!WidgetPrefs.backgroundTracking)
        }
        Item { Layout.fillWidth: true }
        Action { text: WidgetPrefs.label("ЦП","CPU"); marked: !page.byMemory; onClicked: page.byMemory = false }
        Action { text: WidgetPrefs.label("Память","Memory"); marked: page.byMemory; onClicked: page.byMemory = true }
    }
    Hint {
        text: WidgetPrefs.label("Здесь видны твои приложения без открытых окон. Свёрнутые окна и окна на других тегах считаются открытыми.",
                                "Your apps without open windows. Minimized windows and windows on other tags still count as open.")
    }
    Hint {
        text: WidgetPrefs.label("Отслеживание запоминает закрытие последнего окна процесса на 6 часов. Только в памяти, без заголовков. Блокировка, демонстрация экрана, максимальная экономия и отключение очищают историю.",
                                "Tracking remembers when a process lost its last window for 6 hours. In memory only, without titles. Locking, screen sharing, maximum saving or disabling tracking clears it.")
    }
    Hint {
        visible: WidgetPrefs.backgroundTracking && !!page.report?.ok && !page.report.tracking
        text: WidgetPrefs.maximumSaving ? WidgetPrefs.label("Отслеживание приостановлено на время максимальной экономии.","Tracking is paused during maximum saving.")
              : WidgetPrefs.label("Ожидаю связь с оболочкой. Доступен только текущий список.","Waiting for Shell. Only the current list is available.")
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: page.theme.accent
        text: !page.report ? WidgetPrefs.label("Проверяю окна…","Checking windows…")
            : !page.report.ok ? WidgetPrefs.label("Не удалось прочитать окна MangoWM или процессы.","Cannot read MangoWM windows or processes.")
            : !page.rows.length ? WidgetPrefs.label("Фоновых приложений не обнаружено.","No background apps detected.")
            : WidgetPrefs.label("Приложений без окон  ·  ","Apps without windows  ·  ")+page.rows.length
    }
    Repeater {
        model: page.rows
        Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 58
            color: page.theme.surface
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.bold: true
                        text: WidgetPrefs.label(row.modelData.ru,row.modelData.name)
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: row.modelData.at ? page.theme.accent : page.theme.muted
                        font.pixelSize: 12
                        text: (row.modelData.at ? WidgetPrefs.label("После закрытия в ","Closed at ")+Qt.formatTime(new Date(row.modelData.at),"HH:mm")
                                               : row.modelData.matchedAt ? WidgetPrefs.label("По имени · закрыто в ","Name match · closed at ")+Qt.formatTime(new Date(row.modelData.matchedAt),"HH:mm")
                                               : WidgetPrefs.label("Без окна","No window"))+"  ·  PID "+row.modelData.pid
                              +(row.modelData.count > 1 ? "  +"+(row.modelData.count-1) : "")
                    }
                }
                Label {
                    text: (row.modelData.cpu === null ? "—" : row.modelData.cpu.toLocaleString(WidgetPrefs.locale,"f",1)+"%")
                    color: page.byMemory ? page.theme.ink : page.theme.accent
                }
                Label {
                    Layout.preferredWidth: 125
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(row.modelData.rss/1048576)+WidgetPrefs.label(" МиБ"," MiB")
                    color: page.byMemory ? page.theme.accent : page.theme.ink
                }
            }
        }
    }
    Hint {
        visible: !!page.rows.length
        text: WidgetPrefs.label("100% соответствует одному ядру. Память показана как сумма RSS, общие страницы могут учитываться несколько раз. Приложения распознаются по исполняемым файлам.",
                                "100% is one core. Summed RSS may count shared pages more than once. Apps are matched by executable.")
    }
}
