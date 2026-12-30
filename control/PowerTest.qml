pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page
    objectName: "powerTest"
    required property var theme
    property int seconds: 180
    readonly property var state: source.data || {}
    readonly property bool measuring: !!state.running
    readonly property var a: state.a
    readonly property var b: state.b
    readonly property bool complete: !!a && !!b && !measuring
    spacing: 10
    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    ShellQuery {
        id: source
        active: page.theme.visible && !page.theme.minimized
        method: "comparison"
        argument: "status"
        interval: page.measuring ? 2000 : 8000
    }
    function watts(value) { return value.toLocaleString(WidgetPrefs.locale,"f",2)+WidgetPrefs.label(" Вт"," W") }
    function mode(key) {
        return WidgetPrefs.powerModes.includes(key) ? WidgetPrefs.powerNames[key] : key
    }
    function diff(a,b) {
        const labels = {
            mode:WidgetPrefs.label("питание","power"), minimal:WidgetPrefs.label("минимализм","minimal mode"),
            widgets:WidgetPrefs.label("виджеты","widgets"), pause:WidgetPrefs.label("пауза виджетов","widget pause"),
            panels:WidgetPrefs.label("панели","panels"),speed:WidgetPrefs.label("скорость анимаций","animation speed"),
            lighting:WidgetPrefs.label("подсветка клавиатуры","keyboard lighting"),
            effects:WidgetPrefs.label("эффекты ASCII","ASCII effects"),motion:WidgetPrefs.label("анимация ASCII","ASCII animation"),
            shade:WidgetPrefs.label("затемнение","panel shade"),rotate:WidgetPrefs.label("ротация обоев","wallpaper rotation"),
            ascii:"ASCII",wave:WidgetPrefs.label("волна","wave"),wallpaper:WidgetPrefs.label("обои ASCII","ASCII wallpaper"),
            bar:WidgetPrefs.label("модули бара","bar modules"),hide:WidgetPrefs.label("скрытие бара","bar auto-hide"),
            heat:WidgetPrefs.label("история температур","temperature history"),tracking:WidgetPrefs.label("учёт окон","window tracking")
        }
        const changed = Object.keys(labels).filter(key => JSON.stringify(a[key]) !== JSON.stringify(b[key]))
        if (!changed.length) return WidgetPrefs.label("Отслеживаемые настройки одинаковые.","Tracked settings are identical.")
        const result = [WidgetPrefs.label("Изменения  ·  ","Changes  ·  ")+changed.map(key => labels[key]).join(", ")]
        if (changed.includes("widgets")) {
            const names = (before, after) => after.filter(id => !before.includes(id))
                .map(id => WidgetPrefs.widgetByKey.get(id)?.[1] || id).join(", ")
            const added = names(a.widgets,b.widgets), removed = names(b.widgets,a.widgets)
            if (added) result.push("+ "+added)
            if (removed) result.push("− "+removed)
        }
        return result.join("\n")
    }
    function problem(key) {
        return ({
            locked:WidgetPrefs.label("Экран заблокирован.","Screen locked."),
            gap:WidgetPrefs.label("Пауза в показаниях или изменилось системное время.","Readings interrupted or clock changed."),
            battery:WidgetPrefs.label("Нужны питание от батареи и показания мощности.","Battery discharge with power readings is required."),
            disconnected:WidgetPrefs.label("Сборщик данных недоступен.","Telemetry unavailable."),
            changed:WidgetPrefs.label("Настройки изменились во время замера.","Settings changed during the test.")
        })[key] || ""
    }

    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: page.theme.accent
        font.pixelSize: 17
        font.bold: true
        text: source.offline ? WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
            : !source.data ? WidgetPrefs.label("Читаю данные батареи…","Reading battery…")
            : page.state.available ? WidgetPrefs.label("Сейчас  ·  ","Now  ·  ")+page.watts(page.state.watts)
            : WidgetPrefs.label("Нет показаний разряда батареи","No battery discharge reading")
    }
    Hint {
        text: WidgetPrefs.label("Отключи зарядку и запусти A. Затем измени одну настройку, дождись стабильной нагрузки и запусти B. Сохраняй одинаковую яркость и нагрузку в обоих замерах.",
                                "Unplug and start A. Change one setting, let the load settle, then start B. Keep brightness and workload the same for both runs.")
    }
    RowLayout {
        visible: !page.measuring
        Label { text: WidgetPrefs.label("Длительность A","Duration of A") }
        Repeater {
            model: [60,180,300]
            Action {
                required property int modelData
                text: (modelData/60)+WidgetPrefs.label(" мин"," min")
                marked: page.seconds === modelData
                onClicked: page.seconds = modelData
            }
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        enabled: !!source.data && !source.busy
        Action {
            objectName: "startA"
            visible: !page.measuring
            text: page.a ? WidgetPrefs.label("Заново A","Restart A") : WidgetPrefs.label("Начать A","Start A")
            marked: !page.a
            onClicked: source.send("startA"+page.seconds)
        }
        Action {
            objectName: "startB"
            visible: !page.measuring
            text: (page.b ? WidgetPrefs.label("Повторить B","Repeat B") : WidgetPrefs.label("Начать B","Start B"))
                  +(page.a ? "  ·  "+page.a.seconds/60+WidgetPrefs.label(" мин"," min") : "")
            enabled: !!page.a
            marked: !!page.a && !page.b
            onClicked: source.send("startB")
        }
        Action {
            visible: page.measuring
            text: WidgetPrefs.label("Остановить","Stop")
            onClicked: source.send("cancel")
        }
        Action {
            visible: !page.measuring && (!!page.a || !!page.state.error)
            text: WidgetPrefs.label("Сбросить","Reset")
            onClicked: source.send("clear")
        }
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        visible: !!page.state.error
        text: WidgetPrefs.label("Замер остановлен. ","Test stopped. ")+page.problem(page.state.error)
        color: page.theme.accent
    }
    Rectangle {
        Layout.fillWidth: true
        visible: page.measuring
        implicitHeight: 36
        color: page.theme.surface
        Rectangle {
            height: parent.height
            width: page.measuring ? parent.width*page.state.elapsed/page.state.seconds : 0
            color: page.theme.hoverColor
        }
        Label {
            anchors.centerIn: parent
            text: page.measuring ? page.state.running+"  ·  "+Math.floor(page.state.elapsed)+" / "+page.state.seconds+WidgetPrefs.label(" с"," s") : ""
        }
    }
    RowLayout {
        spacing: 10
        Repeater {
            model: ["A","B"]
            Rectangle {
                id: card
                required property string modelData
                readonly property var result: modelData === "A" ? page.a : page.b
                Layout.fillWidth: true
                implicitHeight: 126
                color: page.theme.surface
                border.color: page.state.running === modelData ? page.theme.accent : page.theme.line
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    Label {
                        font.pixelSize: 20
                        font.bold: true
                        text: card.modelData+"  ·  "+(card.result ? page.watts(card.result.watts) : "—")
                    }
                    Label {
                        text: card.result ? page.mode(card.result.settings.mode)
                            : card.modelData === "A" ? WidgetPrefs.label("Исходные настройки","Initial settings")
                            : WidgetPrefs.label("После изменения","After change")
                        color: page.theme.accent
                    }
                    Label {
                        visible: !!card.result
                        text: card.result ? WidgetPrefs.label("Виджеты  ","Widgets  ")+card.result.settings.widgets.length
                            +"  ·  ASCII "+(card.result.settings.ascii ? WidgetPrefs.label("вкл.","on") : WidgetPrefs.label("выкл.","off")) : ""
                    }
                    Label {
                        visible: !!card.result
                        color: page.theme.muted
                        text: card.result ? card.result.seconds+WidgetPrefs.label(" с  ·  замеров  "," s  ·  samples  ")+card.result.count : ""
                    }
                }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        visible: page.complete
        font.bold: true
        font.pixelSize: 17
        color: page.theme.accent
        text: {
            if (!page.complete) return ""
            const delta = page.b.watts-page.a.watts
            if (Math.abs(delta) < 0.005) return WidgetPrefs.label("Одинаковый расход","Same consumption")
            const percent = Math.abs(100*delta/page.a.watts).toLocaleString(WidgetPrefs.locale,"f",1)
            return (delta < 0 ? WidgetPrefs.label("B экономит ","B uses less by ") : WidgetPrefs.label("B расходует больше на ","B uses more by "))
                +page.watts(Math.abs(delta))+"  ·  "+percent+"%"
        }
    }
    Hint { visible: page.complete; text: page.complete ? page.diff(page.a.settings,page.b.settings) : "" }
    Hint {
        text: WidgetPrefs.label("Показана средняя мощность ноутбука по данным батареи. На неё влияют все приложения. Можно закрыть Control. Блокировка прервёт замер, перезапуск оболочки очистит результаты.",
                                "Average laptop power from battery readings. All apps affect it. You can close Control. Locking interrupts a test and restarting Shell clears results.")
    }
}
