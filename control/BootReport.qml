pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "bootReport"
    required property var theme
    property bool user: false
    property bool critical: true
    property bool applications: false
    onUserChanged: { applications = false; critical = !!info.chain?.length }
    property var report: ({})
    readonly property var info: report[user ? "user" : "system"] || {}
    readonly property var rows: (applications ? info.apps : critical ? info.chain : info.slow) || []
    readonly property real peak: Math.max(1,...rows.map(r => r.ms || 0))
    spacing: 9
    function format(ms) {
        if (typeof ms !== "number") return "—"
        return ms >= 1000 ? (ms/1000).toLocaleString(WidgetPrefs.locale,"f",2)+WidgetPrefs.label(" с"," s")
                           : ms.toLocaleString(WidgetPrefs.locale,"f",ms < 1 ? 2 : 0)+WidgetPrefs.label(" мс"," ms")
    }
    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    Process {
        id: job
        command: ["python3","-I",Quickshell.shellPath("boot.py")]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.report = JSON.parse(text) }
                catch(e) { page.report = ({}) }
                if (!page.info.chain?.length) page.critical = false
            }
        }
    }
    RowLayout {
        Action { text: WidgetPrefs.label("Система","System"); marked: !page.user; onClicked: page.user = false }
        Action { text: WidgetPrefs.label("Сеанс","Session"); marked: page.user; onClicked: page.user = true }
        Item { Layout.fillWidth: true }
        Action {
            objectName: "bootReload"
            text: WidgetPrefs.label("Обновить","Refresh")
            enabled: !job.running
            onClicked: job.running = true
        }
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: page.theme.accent
        font.bold: true
        font.pixelSize: 16
        text: job.running ? WidgetPrefs.label("Читаю данные systemd…","Reading systemd timings…")
              : page.info.ok ? WidgetPrefs.label("Последняя загрузка  ·  ","Latest boot  ·  ") + page.format(page.info.time?.total)
              : WidgetPrefs.label("Данные загрузки недоступны","Boot timings unavailable")
    }
    Hint {
        visible: !page.info.ok && !job.running
        text: WidgetPrefs.label("Запусти проверку после загрузки системы. Нужны systemd-analyze и доступ к выбранному менеджеру systemd.",
                                "Check after startup. This needs systemd-analyze and access to the selected systemd manager.")
    }
    Flow {
        Layout.fillWidth: true
        spacing: 12
        visible: !!page.info.ok
        Repeater {
            model: [["firmware",WidgetPrefs.label("Прошивка","Firmware")],["loader",WidgetPrefs.label("Загрузчик","Loader")],
                    ["kernel",WidgetPrefs.label("Ядро","Kernel")],["initrd","initrd"],["userspace",WidgetPrefs.label("Службы","Userspace")]]
            Label {
                required property var modelData
                readonly property var ms: page.info.time?.[modelData[0]]
                visible: typeof ms === "number"
                text: modelData[1]+"  "+page.format(ms)
            }
        }
    }
    Flow {
        Layout.fillWidth: true
        visible: !!page.info.ok
        spacing: 5
        Action { text: WidgetPrefs.label("Критическая цепочка","Critical chain"); marked: page.critical; onClicked: { page.applications = false; page.critical = true } }
        Action { text: WidgetPrefs.label("Дольше всего","Longest jobs"); marked: !page.critical && !page.applications; onClicked: { page.applications = false; page.critical = false } }
        Action {
            objectName: "bootApps"
            visible: page.user
            text: WidgetPrefs.label("Приложения","Applications")
            marked: page.applications
            onClicked: { page.critical = false; page.applications = true }
        }
    }
    Hint {
        visible: !!page.info.ok
        text: page.applications ? WidgetPrefs.label("Здесь показано время запуска приложений, измеренное systemd. Для программ, запущенных напрямую через MangoWM, этих данных нет.",
                                                    "Shows app startup times measured by systemd. It does not time programs launched directly by MangoWM.")
              : !page.rows.length ? WidgetPrefs.label("Для этого списка нет данных.","No entries in this view.")
              : page.critical ? WidgetPrefs.label("Путь до готовности системы. @ показывает момент запуска, + показывает длительность.",
                                                   "Dependencies on the startup path. @ shows when a unit started, + shows how long it took.")
              : WidgetPrefs.label("Двадцать самых долгих операций. Службы могут запускаться параллельно. Сверь их с критической цепочкой.",
                                  "The 20 longest jobs. Units can start in parallel. Check them against the critical chain.")
    }
    Hint {
        visible: page.applications && !page.rows.length
        text: WidgetPrefs.label("У systemd нет замеров для приложений этого сеанса.","No application timings for this session.")
    }
    Action {
        visible: page.applications
        text: WidgetPrefs.label("Перейти к автозагрузке","Open autostart")
        onClicked: page.theme.goTo("autostart")
    }
    Repeater {
        model: page.rows
        Rectangle {
            id: unitRow
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 32
            color: page.theme.surface
            Rectangle {
                height: parent.height
                width: parent.width*(unitRow.modelData.ms || 0)/page.peak
                color: page.theme.hoverColor
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 9; anchors.rightMargin: 9
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    text: unitRow.modelData.unit
                }
                Label {
                    color: page.theme.muted
                    visible: page.critical && typeof unitRow.modelData.at === "number"
                    text: "@ " + page.format(unitRow.modelData.at)
                }
                Label {
                    Layout.preferredWidth: 110
                    horizontalAlignment: Text.AlignRight
                    color: page.theme.accent
                    text: (page.critical && unitRow.modelData.ms ? "+ " : "") + page.format(unitRow.modelData.ms)
                }
            }
        }
    }
}
