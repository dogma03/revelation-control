pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page
    objectName: "diskHealth"
    required property var theme
    property var disks: []
    property bool installed: true
    property var result: null
    readonly property var drive: disks[choice.currentIndex]
    spacing: 10
    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Action: PageAction { theme: page.theme }
    function list() {
        result = null
        disks = []
        job.run({action:"disks"})
    }
    function metric(key) {
        const n = result?.[key]
        if (typeof n !== "number") return "—"
        if (key === "written") return (n/1e12).toLocaleString(WidgetPrefs.locale,"f",3)+WidgetPrefs.label(" ТБ"," TB")
        if (key === "temperature") return n+" °C"
        if (["spare","used"].includes(key)) return n+"%"
        if (key === "warning") return "0x"+n.toString(16).padStart(2,"0")
        return n.toLocaleString(WidgetPrefs.locale,"f",0)
    }
    MaintenanceJob {
        id: job
        onCompleted: data => {
            if (data.report) page.result = data.report
            else { page.disks = data.rows; page.installed = data.installed }
        }
    }
    Component.onCompleted: list()
    RowLayout {
        PageChoice {
            id: choice
            theme: page.theme
            Layout.fillWidth: true
            enabled: !job.running && !!page.disks.length
            model: page.disks.map(d => d.id+"  ·  "+d.model+"  ·  "+Math.round(d.size/1e9)+WidgetPrefs.label(" ГБ"," GB"))
            onCurrentIndexChanged: page.result = null
        }
        Action { text: WidgetPrefs.label("Обновить диски","Refresh disks"); enabled: !job.running; onClicked: page.list() }
    }
    Hint {
        text: WidgetPrefs.label("Проверка локальных SSD по запросу. Для чтения SMART система попросит авторизацию через polkit. Серийный номер и исходный журнал не сохраняются.",
                                "Check local SSDs on demand. Reading SMART requires polkit authorization. Serial numbers and raw logs are not stored.")
    }
    Action {
        objectName: "readSmart"
        enabled: !!page.drive && !job.running && page.installed
        text: WidgetPrefs.label("Прочитать SMART","Read SMART")
        onClicked: { page.result = null; job.run({action:"smart",device:page.drive.id}) }
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.bold: true
        color: page.theme.accent
        text: job.running ? WidgetPrefs.label("Читаю данные…","Reading…")
            : !page.installed || job.error === "smartctl" ? WidgetPrefs.label("Установи smartmontools и обнови список дисков.","Install smartmontools and refresh disks.")
            : job.error === "polkit" ? WidgetPrefs.label("Проверка отменена или нет доступа через polkit.","Cancelled or polkit access denied.")
            : job.error === "changed" ? WidgetPrefs.label("Диск отключён. Обнови список.","Drive disconnected. Refresh the list.")
            : job.error ? WidgetPrefs.label("Диск не предоставил доступные данные SMART.","No readable SMART data for this disk.")
            : !page.disks.length ? WidgetPrefs.label("Локальные SSD не обнаружены.","No local SSDs detected.")
            : !page.result ? ""
            : page.result.passed === false || page.result.warning > 0 ? WidgetPrefs.label("SMART сообщает о проблеме","SMART reports a problem")
            : page.result.passed === true ? WidgetPrefs.label("Проверка SMART пройдена","SMART health check passed")
            : WidgetPrefs.label("Общая оценка SMART недоступна","Overall SMART health unavailable")
    }
    Repeater {
        model: !page.result ? [] : [
            ["used",WidgetPrefs.label("Использовано ресурса","Endurance used")],
            ["written",WidgetPrefs.label("Записано хостом","Host writes")],
            ["hours",WidgetPrefs.label("Часов работы","Power-on hours")],
            ["temperature",WidgetPrefs.label("Температура","Temperature")],
            ["spare",WidgetPrefs.label("Доступный резерв","Available spare")],
            ["cycles",WidgetPrefs.label("Включений","Power cycles")],
            ["unsafe",WidgetPrefs.label("Аварийных отключений","Unsafe shutdowns")],
            ["errors",WidgetPrefs.label("Ошибок носителя","Media errors")],
            ["log",WidgetPrefs.label("Записей в журнале ошибок","Error log entries")],
            ["warning",WidgetPrefs.label("Флаги предупреждений NVMe","NVMe warning flags")],
            ["reallocated",WidgetPrefs.label("Переназначенных секторов","Reallocated sectors")],
            ["pending",WidgetPrefs.label("Нестабильных секторов","Pending sectors")],
            ["uncorrectable",WidgetPrefs.label("Неисправимых секторов","Uncorrectable sectors")]
        ]
        Rectangle {
            id: row
            required property var modelData
            required property int index
            Layout.fillWidth: true
            implicitHeight: 30
            visible: index < 4 || typeof page.result?.[modelData[0]] === "number"
            color: index%2 ? page.theme.color : page.theme.surface
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 9; anchors.rightMargin: 9
                Label { Layout.fillWidth: true; text: row.modelData[1]; elide: Text.ElideRight }
                Label { color: page.theme.accent; text: page.metric(row.modelData[0]); font.bold: true }
            }
        }
    }
    Hint {
        visible: !!page.result
        text: WidgetPrefs.label("Черта означает, что диск не сообщил значение в поддерживаемом формате. Процент ресурса оценивает контроллер SSD.",
                                "A dash indicates an unavailable value. Endurance is the SSD controller’s estimate.")
    }
}
