pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "." as Revelation

SettingsPage {
    id: page

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component AsciiField: PageField { theme: page.theme }

    retain: widgetList.checked || city.text !== WidgetPrefs.weatherCity
    RowLayout {
        visible: !WidgetPrefs.asciiEnabled
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: page.theme.muted
            text: WidgetPrefs.label("ASCII выключен. Можно заранее расставить виджеты.", "ASCII is off. You can still arrange its widgets.")
        }
        Action {
            text: WidgetPrefs.label("Включить ASCII", "Enable ASCII")
            onClicked: WidgetPrefs.save("asciiEnabled",true)
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Label { text: WidgetPrefs.label("Раскладка виджетов", "Widget layout") }
            Choice {
                id: widgetOutput
                objectName: "widgetOutput"
                Layout.fillWidth: true
                Accessible.name: WidgetPrefs.label("Монитор для редактирования", "Screen to edit")
                readonly property var connected: Quickshell.screens.map(s => s.name).filter(Boolean)
                readonly property var names: [""].concat(connected,
                    Object.keys(WidgetPrefs.monitorWidgets).filter(name => !connected.includes(name)))
                model: names.map(name => !name ? WidgetPrefs.label("Общая", "Shared") : name +
                    (!connected.includes(name) ? WidgetPrefs.label(" · отключён", " · disconnected")
                        : WidgetPrefs.hasLayout(name) ? WidgetPrefs.label(" · своя", " · custom")
                        : WidgetPrefs.label(" · общая", " · shared")))
                currentIndex: Math.max(0,names.indexOf(WidgetPrefs.editorOutput))
                onNamesChanged: if (!names.includes(WidgetPrefs.editorOutput)) WidgetPrefs.editorOutput = ""
                onActivated: i => { WidgetPrefs.editorOutput = names[i] }
            }
        }
        Hint {
            text: WidgetPrefs.editorOutput
                ? WidgetPrefs.label("Изменения затронут только выбранный монитор.", "Edits affect this screen only.")
                : WidgetPrefs.label("Общая раскладка используется на всех мониторах без собственной настройки.",
                    "Screens without a custom layout use the shared layout.")
        }
        SettingCheck {
            objectName: "pauseCovered"
            checked: WidgetPrefs.values.pauseCovered === true
            text: WidgetPrefs.label("Приостанавливать виджеты под окнами MangoWM", "Pause widgets on screens covered by MangoWM windows")
            onClicked: WidgetPrefs.save("pauseCovered",checked)
        }
    }
    Revelation.WidgetPreview {
        objectName: "jump-lifetime"
        Layout.fillWidth: true
        theme: page.theme
        viewport: page.theme.viewport
    }
    RowLayout {
        Action {
            id: widgetList
            objectName: "widgetList"
            checkable: true
            text: checked ? WidgetPrefs.label("Свернуть список", "Collapse list") : WidgetPrefs.label("Настроить списком", "Edit as list")
        }
        Action {
            enabled: !WidgetPrefs.editorOutput || WidgetPrefs.hasLayout(WidgetPrefs.editorOutput)
            text: WidgetPrefs.editorOutput ? WidgetPrefs.label("Использовать общую", "Use shared layout")
                : WidgetPrefs.label("Вернуть исходное расположение", "Restore default layout")
            onClicked: WidgetPrefs.resetWidgets()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        SettingCheck {
            objectName: "edgeWave"
            checked: WidgetPrefs.values.edgeWave === true
            enabled: WidgetPrefs.asciiEnabled
            text: WidgetPrefs.label("ASCII-эквалайзер вдоль нижнего края экрана", "Full-width ASCII equalizer at the bottom")
            onClicked: WidgetPrefs.save("edgeWave", checked)
        }
        Hint {
            visible: WidgetPrefs.values.edgeWave === true
            text: WidgetPrefs.label("Появляется при воспроизведении звука. В минимализме и энергосбережении отключён.",
                "Visible during audio playback. Disabled in minimal and power-saving modes.")
        }
        RowLayout {
            Layout.fillWidth: true
            visible: widgetList.checked || WidgetPrefs.values.lifetime > 0
                || Object.values(WidgetPrefs.monitorWidgets).some(layout => layout?.lifetime > 0)
            Hint {
                text: WidgetPrefs.label("«Жизнь системы» ведёт учёт с первого показа, даже под окнами. Полоса показывает долю времени работы с учётом сна. Убери виджет со всех экранов, чтобы остановить запись.",
                    "System lifetime tracks boots and uptime from first display, even under windows. The bar includes time asleep. Remove the widget from all displays to stop recording.")
            }
            Revelation.ClearLog { objectName: "clearLifetime"; theme: page.theme; journal: "lifetime" }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: WidgetPrefs.values.activity > 0
            SettingCheck {
                checked: WidgetPrefs.activityTracking
                text: WidgetPrefs.label("Учитывать время в приложениях за сегодня", "Track app activity today")
                onClicked: WidgetPrefs.save("activityTracking", checked)
            }
            Action { text: WidgetPrefs.label("Подробнее","Details"); onClicked: page.theme.page = 7 }
        }
        RowLayout {
            visible: WidgetPrefs.values.processes > 0
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: WidgetPrefs.label("Пять процессов с наибольшей нагрузкой","Rank the top five processes by")
            }
            Choice {
                objectName: "processSort"
                Accessible.name: WidgetPrefs.label("Сортировать процессы","Sort processes")
                model: [WidgetPrefs.label("ЦП","CPU"),WidgetPrefs.label("Память","Memory")]
                currentIndex: WidgetPrefs.processSort === "mem" ? 1 : 0
                onActivated: index => WidgetPrefs.save("processSort",index ? "mem" : "cpu")
            }
        }
        RowLayout {
            visible: WidgetPrefs.values.latency > 0
            Layout.fillWidth: true
            SettingCheck {
                objectName: "pingEnabled"
                checked: WidgetPrefs.pingEnabled
                text: WidgetPrefs.label("Пинг выбранного адреса каждые 5 с", "Ping the selected address every 5 s")
                onClicked: WidgetPrefs.save("pingEnabled", checked)
            }
            Choice {
                Accessible.name: WidgetPrefs.label("Адрес для пинга","Ping address")
                model: ["1.1.1.1","8.8.8.8","9.9.9.9"]
                currentIndex: model.indexOf(WidgetPrefs.pingHost)
                onActivated: index => WidgetPrefs.save("pingHost",model[index])
            }
        }
        Hint {
            visible: WidgetPrefs.values.latency > 0
            text: WidgetPrefs.label("Потери за последние 30 запросов ICMP. В экономном режиме интервал 30 с. Скрытый виджет не отправляет запросы.",
                "Loss over the last 30 ICMP requests. Power saving uses a 30 s interval. Hidden widgets send no requests.")
        }
    }
    ColumnLayout {
        visible: (WidgetPrefs.values.artWeather > 0 || !!WidgetPrefs.weatherCity)
        Layout.fillWidth: true
        spacing: 6
        RowLayout {
            Label { text: WidgetPrefs.label("Погода", "Weather") }
            AsciiField {
                id: city
                objectName: "weatherCity"
                Layout.fillWidth: true
                maximumLength: 80
                text: WidgetPrefs.weatherCity
                placeholderText: WidgetPrefs.label("Город для погоды", "Weather city")
                Accessible.name: placeholderText
                onAccepted: if (saveCity.enabled) saveCity.clicked()
            }
            Action {
                id: saveCity
                objectName: "saveWeatherCity"
                text: WidgetPrefs.label("Сохранить город", "Save city")
                enabled: city.text.trim() !== WidgetPrefs.weatherCity && city.text.trim().length !== 1
                onClicked: WidgetPrefs.save("weatherCity",city.text.trim())
            }
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: page.theme.muted
            text: WidgetPrefs.label("Когда виджет виден, он передаёт указанный город в Open-Meteo. Чтобы остановить запросы, скрой виджет или очисти город и сохрани.", "The visible widget sends your chosen city to Open-Meteo. Hide it or clear and save the city to stop requests.")
        }
    }
    Repeater {
        model: widgetList.checked ? WidgetPrefs.catalog : []
        RowLayout {
            id: setting
            required property var modelData
            Layout.fillWidth: true
            Label { Layout.fillWidth: true; text: setting.modelData[1]; elide: Text.ElideRight }
            Choice {
                objectName: setting.modelData[0]
                Accessible.name: setting.modelData[1]
                implicitWidth: 192
                model: WidgetPrefs.positions
                currentIndex: model.length ? WidgetPrefs.position(setting.modelData) : -1
                onActivated: i => WidgetPrefs.placeWidget(setting.modelData[0], i, WidgetPrefs.widgetZones[i].length)
            }
        }
    }
}
