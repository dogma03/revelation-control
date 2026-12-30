pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page
    objectName: "memoryGrowth"
    required property var theme
    readonly property var report: WidgetPrefs.memoryTracking ? source.data?.stats : null
    spacing: 10
    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    function format(value) { return value.toLocaleString(WidgetPrefs.locale,"f",0)+WidgetPrefs.label(" МиБ"," MiB") }
    ShellQuery {
        id: source
        active: page.theme.visible && !page.theme.minimized && WidgetPrefs.memoryTracking && !WidgetPrefs.presenting
        method: "memoryGrowth"
        interval: 30000
    }
    Timer { id: refresh; interval: 900; onTriggered: source.send() }
    RowLayout {
        PageAction {
            theme: page.theme
            objectName: "growthToggle"
            marked: WidgetPrefs.values.memoryTracking === true
            text: marked ? WidgetPrefs.label("Наблюдение включено","Monitoring on") : WidgetPrefs.label("Начать наблюдение","Start monitoring")
            onClicked: { WidgetPrefs.save("memoryTracking",!marked); if (WidgetPrefs.memoryTracking) refresh.restart() }
        }
        Item { Layout.fillWidth: true }
        Label {
            visible: !!page.report
            text: WidgetPrefs.label("Процессов · ","Processes · ")+(page.report?.count || 0)
        }
    }
    Hint {
        text: WidgetPrefs.label("Проверяем память RSS твоих процессов каждые 5 минут. Наблюдение продолжается, когда Control закрыт. История хранится в памяти и очищается при блокировке, демонстрации экрана, максимальной экономии или отключении.",
                                "Sample your processes’ RSS every 5 minutes, even with Control closed. In-memory history clears on lock, screen sharing, maximum saving or disabling the monitor.")
    }
    Hint {
        text: WidgetPrefs.label("Метка ▲ означает рост минимум на 128 МиБ и 10% за два часа с подъёмом хотя бы в пяти из шести интервалов. Это повод проверить приложение. Похожий рост возможен при заполнении кэша.",
                                "▲ marks growth of at least 128 MiB and 10% over two hours, rising in at least five of six intervals. Check these apps. Cache growth can look similar.")
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        visible: WidgetPrefs.values.memoryTracking === true
        color: page.theme.accent
        text: WidgetPrefs.maximumSaving ? WidgetPrefs.label("Наблюдение приостановлено на время максимальной экономии.","Monitoring is paused during maximum saving.")
              : source.offline ? WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
              : !page.report ? WidgetPrefs.label("Ожидаю данные оболочки…","Waiting for Shell…")
              : page.report.samples < 25 ? WidgetPrefs.label("Сбор данных · ","Collecting data · ")+page.report.samples+" / 25"
              : WidgetPrefs.label("Устойчивый рост · ","Sustained growth · ")+page.report.flagged
    }
    Rectangle {
        visible: !!page.report && page.report.samples < 25
        Layout.fillWidth: true
        implicitHeight: 3
        color: page.theme.line
        Rectangle { width: parent.width*(page.report?.samples || 0)/25; height: parent.height; color: page.theme.accent }
    }
    Hint {
        visible: !!page.report
        text: page.report?.rows.length ? WidgetPrefs.label("Наибольший прирост за время наблюдения","Largest increases during observation")
                                      : WidgetPrefs.label("Пока нет измеримого роста.","No measurable growth yet.")
    }
    Repeater {
        model: page.report?.rows || []
        Rectangle {
            id: card
            required property var modelData
            readonly property var values: modelData.points
            Layout.fillWidth: true
            implicitHeight: 62
            color: page.theme.surface
            border.color: modelData.flag ? page.theme.accent : page.theme.line
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        font.bold: true
                        elide: Text.ElideMiddle
                        text: (card.modelData.flag ? "▲ " : "") + card.modelData.name+" · PID "+card.modelData.pid
                    }
                    Label {
                        Layout.fillWidth: true
                        color: page.theme.muted
                        elide: Text.ElideRight
                        text: page.format(card.values[0])+" → "+page.format(card.values[card.values.length-1])
                              +"  ·  "+(card.values.length-1)*5+WidgetPrefs.label(" мин"," min")
                    }
                }
                Row {
                    spacing: 2
                    visible: page.width > 500
                    readonly property real peak: Math.max(1,...card.values)
                    Repeater {
                        model: card.values
                        Rectangle {
                            required property real modelData
                            width: 4
                            anchors.bottom: parent.bottom
                            height: Math.max(2,36*modelData/parent.peak)
                            color: page.theme.accent
                        }
                    }
                }
                Label {
                    Layout.preferredWidth: 116
                    horizontalAlignment: Text.AlignRight
                    color: page.theme.accent
                    font.bold: true
                    text: "+"+page.format(card.modelData.delta)
                }
            }
        }
    }
}
