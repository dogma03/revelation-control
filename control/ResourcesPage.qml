pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell
import Quickshell.Io
import "ResourceMap.js" as Treemap

SettingsPage {
    id: page
    objectName: "jump-resources"
    spacing: 9
    readonly property string script: Quickshell.shellPath("resources.py")
    property var summary: ({rows:[]})
    readonly property bool monitoring: inView(monitorSection)
    readonly property var names: ({
        shell: WidgetPrefs.label("Оболочка · бар, панели, виджеты","Shell · bar, panels, widgets"),
        control: "Life Vision Revelation Control",
        audio: WidgetPrefs.label("Управление звуком","Audio controller"),
        spectrum: WidgetPrefs.label("Спектр музыки","Music spectrum"),
        lock: WidgetPrefs.label("Экран блокировки","Lock screen"),
        wallpaper: WidgetPrefs.label("Обои и палитры","Wallpapers and palettes"),
        windows: WidgetPrefs.label("Окна и мониторы","Windows and displays"),
        widgets: WidgetPrefs.label("Данные виджетов","Widget data"),
        capture: WidgetPrefs.label("Инструменты снимков","Capture tools"),
        telemetry: WidgetPrefs.label("Телеметрия","Telemetry"),
        monitor: WidgetPrefs.label("Монитор ресурсов","Resource monitor")
    })
    readonly property real total: summary.rows.reduce((n,r) => n+r.bytes,0)
    readonly property real cpu: summary.rows.reduce((n,r) => n+(r.cpu || 0),0)
    property var disk: null
    property var expanded: []
    onDiskChanged: expanded = disk?.entries.filter(r => r.children?.length).slice(0,1).map(r => r.url) || []
    readonly property var entries: disk?.entries || []
    property bool cancelled: false
    property string error: ""
    function size(bytes) {
        const i = bytes ? Math.min(4,Math.floor(Math.log(bytes)/Math.log(1024))) : 0
        const units = WidgetPrefs.language === "en" ? ["B","KiB","MiB","GiB","TiB"] : ["Б","КиБ","МиБ","ГиБ","ТиБ"]
        return (bytes/Math.pow(1024,i)).toLocaleString(WidgetPrefs.locale,"f",i ? 1 : 0)+" "+units[i]
    }
    function scan(url) {
        if (!url || scanJob.running || WidgetPrefs.presenting) return
        error = ""
        cancelled = false
        scanJob.exec(["python3","-I",script,"disk",String(url)])
    }
    function stop() {
        cancelled = true
        if (scanJob.running) scanJob.running = false
    }
    Connections {
        target: WidgetPrefs
        function onPresentingChanged() {
            if (WidgetPrefs.presenting) { folder.close(); page.stop(); page.disk = null; deleted.clear() }
        }
    }
    component Label: Text {
        textFormat: Text.PlainText
        font.family: page.theme.mono
        font.pixelSize: 13
        color: page.theme.ink
        verticalAlignment: Text.AlignVCenter
    }
    component Action: PageAction { theme: page.theme }
    component Hint: Label {
        Layout.fillWidth: true
        color: page.theme.muted
        wrapMode: Text.Wrap
    }
    Process {
        id: meter
        command: ["python3","-I",page.script,"monitor"]
        stdinEnabled: true
        running: page.monitoring
        onStarted: write("sample\n")
        stdout: SplitParser {
            onRead: line => {
                try { page.summary = JSON.parse(line) }
                catch(e) { page.summary = {rows:[]} }
            }
        }
    }
    Timer {
        interval: 2000
        repeat: true
        running: meter.running
        onTriggered: meter.write("sample\n")
    }
    ColumnLayout {
        id: monitorSection
        objectName: "resourceMonitor"
        Layout.fillWidth: true
        spacing: page.spacing
        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                color: page.theme.accent
                text: WidgetPrefs.label("Всего · процессов ","Total · processes ") + page.summary.rows.reduce((n,r) => n+r.count,0)
            }
            Label {
                text: WidgetPrefs.label("ЦП  ","CPU  ") + (page.summary.rows.some(r => r.cpu !== null)
                    ? page.cpu.toLocaleString(WidgetPrefs.locale,"f",1)+"%" : "…")
            }
            Label { text: "   " + (page.summary.rss ? "PSS / RSS  " : "PSS  ") + page.size(page.total) }
        }
        Repeater {
            model: page.summary.rows.length
            Rectangle {
                id: group
                required property int index
                readonly property var modelData: page.summary.rows[index] ?? {name:"", count:0, bytes:0, cpu:null}
                Layout.fillWidth: true
                implicitHeight: 31
                color: page.theme.surface
                Rectangle {
                    height: parent.height
                    width: page.total ? parent.width*group.modelData.bytes/page.total : 0
                    color: page.theme.hoverColor
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9; anchors.rightMargin: 9
                    Label {
                        Layout.fillWidth: true
                        text: page.names[group.modelData.name] + (group.modelData.count > 1 ? "  ×"+group.modelData.count : "")
                        elide: Text.ElideRight
                    }
                    Label {
                        color: page.theme.accent
                        text: group.modelData.cpu === null ? "…" : group.modelData.cpu.toLocaleString(WidgetPrefs.locale,"f",1)+"%"
                    }
                    Label {
                        Layout.preferredWidth: 130
                        horizontalAlignment: Text.AlignRight
                        text: page.size(group.modelData.bytes)
                    }
                }
            }
        }
    }
    Hint {
        text: !meter.running && page.monitoring ? WidgetPrefs.label("Нет данных о процессах", "No process data")
            : WidgetPrefs.label("Обновление раз в 2 секунды. 100% ЦП соответствует одному ядру. Полосы показывают долю памяти. PSS делит общие страницы между процессами. Если PSS недоступен, используется RSS.",
                "Every 2 seconds. 100% CPU means one core. Bars show memory share. PSS divides shared pages between processes. RSS is used if PSS is unavailable.")
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Label {
        objectName: "jump-disk"
        text: page.theme.treeView ? WidgetPrefs.label("Дерево файлов","File tree") : WidgetPrefs.label("Карта диска","Disk usage map")
        font.pixelSize: 17
        font.bold: true
        color: page.theme.accent
    }
    RowLayout {
        objectName: "jump-tree"
        Action {
            text: WidgetPrefs.label("Карта","Map")
            marked: !page.theme.treeView
            onClicked: page.theme.treeView = false
        }
        Action {
            objectName: "showTree"
            text: WidgetPrefs.label("ASCII-дерево","ASCII tree")
            marked: page.theme.treeView
            onClicked: page.theme.treeView = true
        }
        Action {
            visible: page.theme.treeView && page.expanded.length > 0
            text: WidgetPrefs.label("Свернуть всё","Collapse all")
            onClicked: page.expanded = []
        }
    }
    Hint {
        visible: page.theme.treeView && !WidgetPrefs.presenting
        text: WidgetPrefs.label("Нажми [+] для раскрытия ветви или → для перехода в папку. Полосы показывают долю родительской папки. Видны три уровня, мелкие элементы объединены.",
                                "Click [+] to expand or → to open a folder. Bars show a share of the parent folder. Up to three levels, smaller entries grouped.")
    }
    Dialogs.FolderDialog {
        id: folder
        title: WidgetPrefs.label("Выбери папку для анализа","Select a folder to analyze")
        onAccepted: page.scan(selectedFolder)
    }
    Process {
        id: scanJob
        stdout: StdioCollector {
            onStreamFinished: {
                if (page.cancelled || WidgetPrefs.presenting) return
                let data = {}
                try { data = JSON.parse(text) } catch(e) {}
                if (Array.isArray(data.entries)) page.disk = data
                else page.error = WidgetPrefs.label("Не удалось прочитать папку","Could not read directory")
            }
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        visible: !WidgetPrefs.presenting
        Action {
            objectName: "diskHome"
            text: WidgetPrefs.label("Домашняя папка","Home folder")
            enabled: !scanJob.running
            onClicked: page.scan("home")
        }
        Action {
            text: WidgetPrefs.label("Выбрать папку…","Choose folder…")
            enabled: !scanJob.running
            onClicked: folder.open()
        }
        Action {
            visible: !!page.disk?.up
            text: WidgetPrefs.label("↑ Выше","↑ Up")
            enabled: !scanJob.running
            onClicked: page.scan(page.disk.up)
        }
        Action {
            visible: !!page.disk && !scanJob.running
            text: WidgetPrefs.label("Обновить","Refresh")
            onClicked: page.scan(page.disk.url)
        }
        Action {
            visible: scanJob.running
            text: WidgetPrefs.label("Остановить","Stop")
            onClicked: page.stop()
        }
    }
    Hint {
        text: WidgetPrefs.presenting ? WidgetPrefs.label("Недоступно при демонстрации экрана.","Hidden in presentation mode.")
            : scanJob.running ? WidgetPrefs.label("Подсчитываю занятое место…", "Measuring disk usage…")
            : page.error || WidgetPrefs.label("Подсчёт по занятым блокам файлов и подпапок. Символические ссылки и вложенные точки монтирования пропускаются.",
                "Counts allocated blocks in files and subdirectories. Symbolic links and nested mount points are skipped.")
    }
    Hint {
        visible: !!page.disk
        color: page.theme.ink
        text: !page.disk ? "" : page.disk.path + "  ·  " + page.size(page.disk.bytes)
            + (page.disk.skipped ? WidgetPrefs.label("  ·  Пропущено ","  ·  Skipped ") + page.disk.skipped : "")
    }
    Item {
        id: map
        Layout.fillWidth: true
        implicitHeight: 245
        visible: page.entries.length > 0 && !page.theme.treeView
        enabled: !scanJob.running
        readonly property var cells: Treemap.layout(page.entries,width,height)
        Repeater {
            model: map.cells
            Rectangle {
                id: tile
                required property var modelData
                readonly property var entry: page.entries[modelData.index] || {}
                readonly property real tint: 0.16 + 0.07*(modelData.index%4)
                x: modelData.x; y: modelData.y
                width: Math.max(0,modelData.w-2); height: Math.max(0,modelData.h-2)
                clip: true
                color: over.hovered && entry.url ? page.theme.accent
                    : Qt.rgba(page.theme.accent.r,page.theme.accent.g,page.theme.accent.b,tint)
                border.color: entry.url ? page.theme.accent : page.theme.line
                Column {
                    visible: tile.width > 46 && tile.height >= 24
                    anchors.verticalCenter: parent.verticalCenter
                    x: 7; width: parent.width-14
                    spacing: 3
                    Label {
                        id: tileLabel
                        width: parent.width
                        elide: Text.ElideMiddle
                        color: over.hovered && tile.entry.url ? page.theme.color : page.theme.ink
                        text: tile.entry.name || WidgetPrefs.label("Остальное","Other")
                    }
                    Label {
                        visible: tile.height >= 50
                        width: parent.width
                        elide: Text.ElideRight
                        color: tileLabel.color
                        text: page.size(tile.entry.bytes || 0)
                    }
                }
                HoverHandler { id: over; cursorShape: tile.entry.url ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { onTapped: page.scan(tile.entry.url) }
            }
        }
    }
    ListView {
        id: tree
        objectName: "diskTree"
        Layout.fillWidth: true
        visible: page.theme.treeView && count > 0 && !WidgetPrefs.presenting
        implicitHeight: Math.min(366, count*32)
        enabled: !scanJob.running
        clip: true
        reuseItems: true
        model: page.theme.treeView && !WidgetPrefs.presenting ? Treemap.branches(page.entries,page.expanded) : []
        delegate: Rectangle {
            id: branch
            required property var modelData
            required property int index
            readonly property var entry: modelData.node
            width: tree.width
            height: 32
            color: branchHover.hovered && entry.url ? page.theme.hoverColor : index%2 ? page.theme.surface : page.theme.color
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4; anchors.rightMargin: 8
                spacing: 5
                Item {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Label {
                        anchors.fill: parent
                        font.family: WidgetPrefs.asciiFont
                        text: branch.modelData.lead+" "+(branch.entry.name || WidgetPrefs.label("Остальное","Other"))
                        elide: Text.ElideMiddle
                        color: branch.entry.url ? page.theme.ink : page.theme.muted
                    }
                    HoverHandler { id: branchHover; cursorShape: branch.entry.url ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler {
                        onTapped: {
                            if (!branch.entry.url) return
                            const url = branch.entry.url
                            if (!branch.entry.children?.length) page.scan(url)
                            else page.expanded = page.expanded.includes(url) ? page.expanded.filter(x => x !== url) : page.expanded.concat([url])
                        }
                    }
                }
                Label {
                    visible: page.width > 480
                    font.family: WidgetPrefs.asciiFont
                    readonly property int filled: Math.min(12,Math.max(1,Math.round(branch.modelData.share*12)))
                    text: "█".repeat(filled)+"·".repeat(12-filled)
                    color: page.theme.accent
                }
                Label {
                    Layout.preferredWidth: 115
                    text: page.size(branch.entry.bytes)
                    horizontalAlignment: Text.AlignRight
                }
                Action {
                    text: "→"
                    Accessible.name: WidgetPrefs.label("Открыть папку ","Open folder ")+branch.entry.name
                    enabled: !!branch.entry.url
                    opacity: enabled ? 1 : 0
                    topPadding: 4; bottomPadding: 4
                    onClicked: page.scan(branch.entry.url)
                }
            }
        }
    }
    Repeater {
        model: page.theme.treeView ? [] : page.entries
        Rectangle {
            id: directory
            required property var modelData
            required property int index
            Layout.fillWidth: true
            implicitHeight: 28
            enabled: !scanJob.running && !!modelData.url
            color: enabled && hover.hovered ? page.theme.hoverColor : index%2 ? page.theme.surface : page.theme.color
            Label {
                x: 8; width: Math.max(1,parent.width-155); height: parent.height
                elide: Text.ElideMiddle
                text: (directory.modelData.url ? "› " : "  ") + (directory.modelData.name || WidgetPrefs.label("Остальное","Other"))
            }
            Label {
                anchors.right: parent.right; anchors.rightMargin: 9; height: parent.height
                text: page.size(directory.modelData.bytes)
                color: page.theme.accent
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: page.scan(directory.modelData.url) }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    ColumnLayout {
        id: deleted
        objectName: "jump-deleted"
        Layout.fillWidth: true
        spacing: 8
        property var report: null
        property bool cancelled: false
        function clear() {
            cancelled = true
            report = null
            if (probe.running) probe.running = false
        }
        Process {
            id: probe
            command: ["python3", "-I", page.script, "deleted"]
            stdout: StdioCollector { id: snapshot }
            onExited: code => {
                if (deleted.cancelled || WidgetPrefs.presenting) return
                let data = null
                try { data = JSON.parse(snapshot.text) } catch (e) {}
                deleted.report = !code && Array.isArray(data?.rows) ? data : {error:true}
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: WidgetPrefs.label("Удалённые открытые файлы", "Deleted open files")
                font.pixelSize: 17
                font.bold: true
                wrapMode: Text.Wrap
                color: page.theme.accent
            }
            Action {
                visible: !!deleted.report
                text: WidgetPrefs.label("Очистить список", "Clear list")
                onClicked: deleted.clear()
            }
            Action {
                objectName: "scanDeleted"
                enabled: !WidgetPrefs.presenting
                text: probe.running ? WidgetPrefs.label("Остановить", "Stop")
                    : deleted.report ? WidgetPrefs.label("Обновить", "Refresh") : WidgetPrefs.label("Проверить", "Scan")
                onClicked: {
                    if (probe.running) { deleted.clear(); return }
                    deleted.report = null
                    deleted.cancelled = false
                    probe.running = true
                }
            }
        }
        Hint {
            text: WidgetPrefs.presenting ? WidgetPrefs.label("Файлы скрыты на время демонстрации.", "Files are hidden while sharing.")
                : WidgetPrefs.label("Программы твоего пользователя могут удерживать место после удаления файлов. Сохрани работу и закрой все программы в строке файла, чтобы освободить место. Раздел только для чтения.",
                    "Your apps may still hold disk space after deletion. Save your work and close all listed holders of a file to release it. This report is read-only.")
        }
        Hint {
            visible: !!deleted.report || probe.running
            color: deleted.report?.error ? page.theme.ink : page.theme.accent
            text: probe.running ? WidgetPrefs.label("Проверяю открытые файлы…", "Checking open files…")
                : deleted.report?.error ? WidgetPrefs.label("Не удалось прочитать /proc.", "Cannot read /proc.")
                : !deleted.report ? ""
                : (deleted.report.count ? page.size(deleted.report.bytes)
                    + WidgetPrefs.label(" занято  ·  файлов ", " held  ·  files ") + deleted.report.count
                    + (deleted.report.count > deleted.report.rows.length ? WidgetPrefs.label("  ·  показаны 64 крупнейших", "  ·  64 largest shown") : "")
                    : WidgetPrefs.label("Среди доступных файлов таких нет.", "No matching files found among accessible processes."))
                + (deleted.report.denied ? WidgetPrefs.label("  ·  нет доступа к процессам ", "  ·  processes with restricted access ") + deleted.report.denied : "")
        }
        Repeater {
            model: deleted.report?.rows || []
            Rectangle {
                id: record
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: details.implicitHeight + 16
                color: page.theme.surface
                ColumnLayout {
                    id: details
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: record.modelData.path
                            wrapMode: Text.WrapAnywhere
                        }
                        Label { color: page.theme.accent; text: page.size(record.modelData.bytes) }
                    }
                    Hint {
                        text: record.modelData.holders.map(p => p.name + "  PID " + p.pid).join("   ·   ")
                            + (record.modelData.count > record.modelData.holders.length ? "   +" + (record.modelData.count-record.modelData.holders.length) : "")
                    }
                }
            }
        }
    }
}
