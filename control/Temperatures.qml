pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page
    objectName: "temperatures"
    required property var theme
    readonly property var devices: source.data?.devices || []
    spacing: 10
    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    ShellQuery {
        id: source
        active: page.theme.visible && !page.theme.minimized
        method: "temperatures"
        interval: 8000
    }
    Connections {
        target: WidgetPrefs
        function onThermalMonitoringChanged() { refresh.restart() }
    }
    Timer { id: refresh; interval: 450; onTriggered: source.send() }
    RowLayout {
        Action {
            objectName: "thermalMonitoring"
            text: marked ? WidgetPrefs.label("История включена","History on") : WidgetPrefs.label("Включить историю","Enable history")
            marked: WidgetPrefs.thermalMonitoring
            onClicked: WidgetPrefs.save("thermalMonitoring",!WidgetPrefs.thermalMonitoring)
        }
        Action {
            objectName: "thermalAlerts"
            enabled: WidgetPrefs.thermalMonitoring
            marked: WidgetPrefs.thermalAlerts
            text: marked ? WidgetPrefs.label("Оповещения вкл.","Alerts on") : WidgetPrefs.label("Оповещения выкл.","Alerts off")
            onClicked: WidgetPrefs.save("thermalAlerts",!WidgetPrefs.thermalAlerts)
        }
        Item { Layout.fillWidth: true }
        Action { text: WidgetPrefs.label("Обновить","Refresh"); enabled: !source.busy; onClicked: source.send() }
    }
    Hint {
        text: WidgetPrefs.thermalMonitoring
            ? WidgetPrefs.label("График за последние 30 минут хранится в памяти до выключения истории. Интервал замеров 15 с, при экономии энергии 60 с.",
                                "Up to 30 minutes in memory until history is turned off. Readings every 15 s, or every 60 s in power saving modes.")
            : WidgetPrefs.label("Пока страница открыта, видны текущие значения. Для графиков и предупреждений включи историю.",
                                "Live readings while this page is open. Enable history for graphs and alerts.")
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 14
        Repeater {
            model: ["ssd","gpu"]
            Rectangle {
                id: setting
                required property string modelData
                readonly property int limit: WidgetPrefs.heatLimit(modelData)
                Layout.fillWidth: true
                implicitHeight: 48
                color: page.theme.surface
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 7
                    Label { Layout.fillWidth: true; text: WidgetPrefs.label("Порог ","Limit ")+setting.modelData.toUpperCase() }
                    Action {
                        objectName: setting.modelData+"Lower"
                        text: "−"; enabled: setting.limit > 40
                        onClicked: WidgetPrefs.save(setting.modelData+"Limit",setting.limit-1)
                    }
                    Label {
                        Layout.preferredWidth: 65
                        horizontalAlignment: Text.AlignHCenter
                        text: setting.limit+" °C"
                        color: page.theme.accent
                        font.bold: true
                    }
                    Action {
                        objectName: setting.modelData+"Higher"
                        text: "+"; enabled: setting.limit < 110
                        onClicked: WidgetPrefs.save(setting.modelData+"Limit",setting.limit+1)
                    }
                }
            }
        }
    }
    Hint {
        visible: WidgetPrefs.thermalAlerts
        text: WidgetPrefs.label("Повторное предупреждение возможно после остывания на 5 °C ниже порога и не чаще раза в 10 минут.",
                                "Alerts repeat only after cooling 5 °C below the limit and at most once every 10 minutes.")
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        visible: page.devices.length === 0
        color: page.theme.accent
        text: source.offline || source.data?.connected === false
            ? WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
            : !source.data || source.data.pending ? WidgetPrefs.label("Читаю датчики…","Reading sensors…")
            : WidgetPrefs.label("Нет доступных датчиков SSD или GPU.","No available SSD or GPU sensors.")
    }
    Repeater {
        model: page.devices
        Rectangle {
            id: card
            required property var modelData
            readonly property var points: modelData.points
            readonly property bool graph: WidgetPrefs.thermalMonitoring && points.length > 0
            readonly property int limit: WidgetPrefs.heatLimit(modelData.kind)
            readonly property int peak: Math.max(modelData.c,...points.map(p => p[1]))
            Layout.fillWidth: true
            implicitHeight: details.implicitHeight+22
            color: page.theme.surface
            border.color: modelData.c >= limit ? page.theme.accent : page.theme.line
            ColumnLayout {
                id: details
                anchors.fill: parent
                anchors.margins: 11
                spacing: 4
                RowLayout {
                    Label {
                        text: card.modelData.kind.toUpperCase()
                        color: page.theme.accent
                        font.bold: true
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        text: card.modelData.label
                        color: page.theme.muted
                    }
                    Label {
                        text: (card.modelData.c >= card.limit ? "▲  " : "") + card.modelData.c+" °C"
                        font.bold: true
                        font.pixelSize: 20
                        color: card.modelData.c >= card.limit ? page.theme.accent : page.theme.ink
                    }
                }
                Canvas {
                    id: plot
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    visible: card.graph
                    readonly property color stroke: page.theme.accent
                    readonly property color grid: page.theme.line
                    readonly property int limit: card.limit
                    readonly property var points: card.points
                    onPointsChanged: requestPaint()
                    onLimitChanged: requestPaint()
                    onGridChanged: requestPaint()
                    onStrokeChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.clearRect(0,0,width,height)
                        if (!points.length) return
                        const low = Math.min(limit,...points.map(p => p[1]))-4
                        const high = Math.max(limit,card.peak)+4
                        const start = points[0][0]
                        const duration = Math.max(60000,points[points.length-1][0]-start)
                        const y = c => 3+(height-6)*(high-c)/(high-low)
                        const x = t => 3+(width-6)*(t-start)/duration
                        ctx.lineWidth = 1
                        ctx.strokeStyle = grid
                        ctx.beginPath()
                        for (let i=0;i<width;i+=9) {
                            ctx.moveTo(i,y(limit)); ctx.lineTo(i+5,y(limit))
                        }
                        ctx.stroke()
                        ctx.strokeStyle = stroke
                        ctx.lineWidth = 2
                        ctx.beginPath()
                        points.forEach((p,i) => {
                            if (!i || p[0]-points[i-1][0] > 90000) ctx.moveTo(x(p[0]),y(p[1]))
                            else ctx.lineTo(x(p[0]),y(p[1]))
                        })
                        ctx.stroke()
                        const last = points[points.length-1]
                        ctx.fillStyle = stroke
                        ctx.fillRect(x(last[0])-2,y(last[1])-2,4,4)
                    }
                }
                RowLayout {
                    visible: card.graph
                    Label {
                        Layout.fillWidth: true
                        color: page.theme.muted
                        text: card.points.length > 1
                            ? Qt.formatTime(new Date(card.points[0][0]),"HH:mm:ss")+" – "+Qt.formatTime(new Date(card.points[card.points.length-1][0]),"HH:mm:ss")
                            : WidgetPrefs.label("Первая точка","First reading")
                    }
                    Label {
                        text: WidgetPrefs.label("Пик  ","Peak  ")+card.peak+" °C"
                        color: page.theme.muted
                    }
                }
            }
        }
    }
    Hint {
        text: WidgetPrefs.label("Показаны доступные датчики Linux hwmon. Спящие устройства и накопители без датчика пропускаются.",
                                "Uses Linux hwmon. Sleeping devices and drives without a sensor are skipped.")
    }
}
