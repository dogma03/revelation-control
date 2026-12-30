pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "wakeups"
    required property var theme
    property var report: null
    property var previousIdle: null
    property int seconds: 15
    property bool collecting: false
    readonly property var rows: report?.rows || []
    readonly property bool allowed: visible && theme.visible && !theme.minimized && !WidgetPrefs.presenting
    spacing: 9

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component NumberCell: Label {
        Layout.preferredWidth: 106
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
    }
    function number(value, places = 1) { return value.toLocaleString(WidgetPrefs.locale,"f",places) }
    function cancel() {
        collecting = false
        if (job.running) job.running = false
    }
    onAllowedChanged: if (!allowed && collecting) cancel()
    Timer {
        running: page.collecting
        interval: (page.seconds + 4) * 1000
        onTriggered: {
            page.cancel()
            page.report = {ok:false}
        }
    }
    Process {
        id: job
        stdout: StdioCollector {
            onStreamFinished: {
                if (!page.collecting || !page.allowed) return
                try {
                    const result = JSON.parse(text)
                    if (result?.ok && page.report?.ok) page.previousIdle = page.report.idle || null
                    page.report = result || {ok:false}
                } catch(e) { page.report = {ok:false} }
            }
        }
        onExited: code => {
            if (page.collecting && code !== 0) page.report = {ok:false}
            page.collecting = false
        }
    }

    Label {
        font.bold: true
        font.pixelSize: 16
        color: page.theme.accent
        text: WidgetPrefs.label("Что мешает процессору перейти в простой", "What keeps the CPU busy")
    }
    Hint {
        text: WidgetPrefs.label("Оставь ноутбук в покое на время замера. Затем закрой одну из программ вверху списка и повтори замер, чтобы сравнить долю простоя ЦП.",
            "Leave the laptop idle during the test. Then close one of the top apps and repeat to compare the CPU idle percentage.")
    }
    RowLayout {
        Layout.fillWidth: true
        Repeater {
            model: [5, 15, 30]
            Action {
                required property int modelData
                objectName: "wakeSeconds" + modelData
                text: modelData + WidgetPrefs.label(" с"," s")
                marked: modelData === page.seconds
                enabled: !job.running
                onClicked: page.seconds = modelData
            }
        }
        Item { Layout.fillWidth: true }
        Action {
            objectName: "measureWakeups"
            enabled: page.allowed && (page.collecting || !job.running)
            marked: !page.collecting
            text: page.collecting ? WidgetPrefs.label("Отменить","Cancel")
                : page.report ? WidgetPrefs.label("Повторить замер","Measure again") : WidgetPrefs.label("Начать замер","Start test")
            onClicked: {
                if (page.collecting) { page.cancel(); return }
                page.collecting = true
                job.exec(["python3","-I",Quickshell.shellPath("wakeups.py"),String(page.seconds)])
            }
        }
    }
    Hint {
        visible: page.collecting || !page.report?.ok
        text: page.collecting ? WidgetPrefs.label("Идёт замер  ·  ","Measuring  ·  ") + page.seconds + WidgetPrefs.label(" с"," s")
            : page.report ? WidgetPrefs.label("Не удалось сравнить процессы. Проверь доступ к /proc.","Cannot compare processes. Check access to /proc.")
            : WidgetPrefs.label("Два снимка процессов твоего пользователя. Результаты остаются в памяти до закрытия вкладки.",
                "Two snapshots of your processes. Results stay in memory until you leave this tab.")
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        visible: !!page.report?.idle
        color: page.theme.accent
        font.bold: true
        text: !page.report?.idle ? "" : WidgetPrefs.label("Простой ЦП  ","CPU idle  ") + page.number(page.report.idle.percent) + "%"
            + (page.previousIdle ? WidgetPrefs.label(" (было "," (was ") + page.number(page.previousIdle.percent) + "%)" : "") + "    ·    "
            + WidgetPrefs.label("Входов в простой за секунду  ","Idle entries per second  ") + page.number(page.report.idle.rate)
    }
    Hint {
        visible: !!page.report?.ok
        text: !page.report?.ok ? "" : page.number(page.report.seconds || page.seconds) + WidgetPrefs.label(" с"," s") + "    ·    "
            + WidgetPrefs.label("Программ  ","Apps  ") + page.report.apps + "    ·    "
            + (page.report.direct ? WidgetPrefs.label("Пробуждений потоков в секунду  ","Thread wakeups per second  ")
                                  : WidgetPrefs.label("Добровольных переключений в секунду  ","Voluntary switches per second  "))
            + page.number(page.report.rate)
    }
    Hint {
        visible: !!page.report?.ok && !page.report?.idle
        text: WidgetPrefs.label("Данные о простое ЦП недоступны. Ниже указана активность программ.",
            "CPU idle statistics are unavailable. Application activity is shown below.")
    }
    Hint {
        visible: !!page.report?.ok
        text: (page.report?.direct ? WidgetPrefs.label("Ядро передало счётчики пробуждений потоков. ","The kernel provided thread wakeup counters. ")
                : WidgetPrefs.label("Счётчики пробуждений недоступны. Оценка по добровольным переключениям потоков. ",
                                    "Wakeup counters are unavailable. Estimated using voluntary thread switches. "))
            + WidgetPrefs.label("Частые события могут мешать простою. По ним нельзя определить расход в ваттах. 100% ЦП соответствует одному ядру.",
                                "Frequent events can interrupt idle time. These counts cannot measure watts. 100% CPU equals one core.")
    }
    Hint {
        visible: !!page.report?.ok && !page.rows.length
        text: WidgetPrefs.label("За время замера событий не было.","No events during this sample.")
    }
    RowLayout {
        visible: page.rows.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10; Layout.rightMargin: 10
        Label { Layout.fillWidth: true; text: WidgetPrefs.label("Программа","Application") }
        NumberCell { text: page.report?.direct ? WidgetPrefs.label("Пробужд./с","Wakeups/s") : WidgetPrefs.label("Перекл./с","Switches/s") }
        NumberCell { text: WidgetPrefs.label("ЦП","CPU") }
    }
    Repeater {
        model: page.rows
        Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 36
            color: page.theme.surface
            Rectangle {
                color: page.theme.hoverColor
                height: parent.height
                width: parent.width * row.modelData.count / (page.rows[0]?.count || 1)
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                Label {
                    Layout.fillWidth: true
                    text: row.modelData.name + (row.modelData.processes > 1 ? " × " + row.modelData.processes : "")
                    elide: Text.ElideMiddle
                }
                NumberCell { color: page.theme.accent; text: page.number(row.modelData.rate,2) }
                NumberCell { text: page.number(row.modelData.cpu,2) + "%" }
            }
        }
    }
}
