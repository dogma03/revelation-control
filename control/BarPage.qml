pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "." as Revelation

SettingsPage {
    id: page

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }

    property string selectedKey: "clock"
    readonly property var moduleKeys: Object.keys(WidgetPrefs.barNames)
    readonly property var actions: [
            ["",WidgetPrefs.label("По умолчанию","Default")],
            ["off",WidgetPrefs.label("Без действия","No action")],
            ["launcher",WidgetPrefs.label("Лаунчер","Launcher")],
            ["calendar",WidgetPrefs.label("Календарь","Calendar")],
            ["notifications",WidgetPrefs.label("Уведомления","Notifications")],
            ["dnd",WidgetPrefs.label("Не беспокоить","Do not disturb")],
            ["audio",WidgetPrefs.label("Микшер","Mixer")],
            ["up",WidgetPrefs.label("Громче","Volume up")],
            ["down",WidgetPrefs.label("Тише","Volume down")],
            ["mute",WidgetPrefs.label("Выключить / включить звук","Toggle mute")],
            ["mic",WidgetPrefs.label("Микрофон вкл. / выкл.","Toggle microphone")],
            ["play",WidgetPrefs.label("Воспроизведение / пауза","Play / pause")],
            ["previous",WidgetPrefs.label("Предыдущий трек","Previous track")],
            ["next",WidgetPrefs.label("Следующий трек","Next track")],
            ["media",WidgetPrefs.label("Плеер","Media player")],
            ["wifi",WidgetPrefs.label("Панель Wi-Fi","Wi-Fi panel")],
            ["bluetooth",WidgetPrefs.label("Панель Bluetooth","Bluetooth panel")],
            ["layout",WidgetPrefs.label("Смена раскладки","Next keyboard layout")],
            ["system",WidgetPrefs.label("Процессы","Processes")],
            ["battery",WidgetPrefs.label("Батарея","Battery")],
            ["capture",WidgetPrefs.label("Доступ к устройствам","Device access")],
            ["timer",WidgetPrefs.label("Таймеры","Timers")],
            ["wallpaper",WidgetPrefs.label("Обои","Wallpapers")],
            ["random",WidgetPrefs.label("Случайные обои","Random wallpaper")],
            ["minimal",WidgetPrefs.label("Переключить минимализм","Toggle minimalism")],
            ["power",WidgetPrefs.label("Меню питания","Power menu")],
            ["control",WidgetPrefs.label("Открыть Control","Open Control")]
    ]
    retain: listEditor.checked
    spacing: 5
    Revelation.BarPreview {
        mouseLabel: mouseProbe.label
        selectedKey: page.selectedKey
        onModuleChosen: key => page.selectedKey = key
        Layout.fillWidth: true
        accent: page.theme.accent
        ink: page.theme.ink
        muted: page.theme.muted
        surface: page.theme.surface
        line: page.theme.line
        hoverColor: page.theme.hoverColor
        backgroundColor: page.theme.color
    }
    Section { objectName: "jump-mousebattery"; text: WidgetPrefs.label("Заряд мыши · VXE R1 SE+","Mouse battery · VXE R1 SE+") }
    Revelation.MouseCharge { id: mouseProbe }
    RowLayout {
        SettingCheck {
            objectName: "mouseBatteryToggle"
            Layout.fillWidth: true
            text: WidgetPrefs.label("Показывать заряд мыши в баре","Show mouse battery in the bar")
            checked: WidgetPrefs.moduleAssigned("mouseBattery")
            onClicked: {
                const zone = checked ? 2 : 3
                const group = WidgetPrefs.barGroups[zone]
                const battery = group.indexOf("battery")
                WidgetPrefs.placeModule("mouseBattery",zone,battery >= 0 ? battery+1 : group.length)
            }
        }
        Action {
            objectName: "mouseBatteryProbe"
            text: WidgetPrefs.label("Проверить","Check")
            enabled: !mouseProbe.busy
            onClicked: mouseProbe.read()
        }
    }
    Hint {
        text: mouseProbe.busy ? WidgetPrefs.label("Запрос заряда…","Querying battery…") : mouseProbe.message
    }
    Section { objectName: "jump-mouse"; text: WidgetPrefs.label("Действия мыши","Mouse actions") }
    Hint { text: WidgetPrefs.label("Нажми на элемент в макете бара или выбери его в списке. Перетаскивание по-прежнему меняет положение.",
                                   "Click a module in the preview or choose it below. Drag to change its position.") }
    RowLayout {
        Choice {
            objectName: "mouseModule"
            Layout.fillWidth: true
            model: page.moduleKeys.map(key => WidgetPrefs.barNames[key])
            currentIndex: page.moduleKeys.indexOf(page.selectedKey)
            onActivated: i => page.selectedKey = page.moduleKeys[i]
        }
        Action {
            objectName: "mouseReset"
            text: WidgetPrefs.label("Сбросить действия","Reset actions")
            enabled: !!WidgetPrefs.barMouse[page.selectedKey]
            onClicked: WidgetPrefs.assignMouse(page.selectedKey,"","")
        }
    }
    Repeater {
        model: WidgetPrefs.pointerInputs
        RowLayout {
            id: mapping
            required property string modelData
            required property int index
            Label {
                Layout.fillWidth: true
                text: [WidgetPrefs.label("Левая кнопка","Left click"),WidgetPrefs.label("Правая кнопка","Right click"),
                       WidgetPrefs.label("Средняя кнопка","Middle click"),WidgetPrefs.label("Прокрутка вверх","Scroll up"),
                       WidgetPrefs.label("Прокрутка вниз","Scroll down")][mapping.index]
            }
            Choice {
                objectName: "mouse-" + mapping.modelData
                Layout.preferredWidth: Math.min(305,page.theme.width*0.5)
                model: page.actions.map(pair => pair[1])
                currentIndex: page.actions.findIndex(pair => pair[0] ===
                    (WidgetPrefs.barMouse[page.selectedKey]?.[mapping.modelData] || ""))
                onActivated: i => WidgetPrefs.assignMouse(page.selectedKey,mapping.modelData,page.actions[i][0])
            }
        }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    SettingCheck {
        text: WidgetPrefs.label("Показывать бар при наведении на край экрана", "Reveal the bar at the screen edge")
        checked: WidgetPrefs.autoHideBar
        onClicked: WidgetPrefs.save("autoHideBar", checked)
    }
    RowLayout {
        Label { text: WidgetPrefs.label("Положение", "Position"); Layout.fillWidth: true }
        Choice {
            model: [WidgetPrefs.label("Сверху", "Top"), WidgetPrefs.label("Снизу", "Bottom")]
            currentIndex: WidgetPrefs.values.barEdge === "bottom" ? 1 : 0
            onActivated: i => WidgetPrefs.save("barEdge", i ? "bottom" : "top")
        }
    }
    RowLayout {
        Label { text: WidgetPrefs.label("Размер", "Size"); Layout.fillWidth: true }
        Choice {
            model: [WidgetPrefs.label("Компактный", "Compact"), WidgetPrefs.label("Обычный", "Standard"), WidgetPrefs.label("Просторный", "Spacious")]
            currentIndex: ["compact", "classic", "spacious"].indexOf(WidgetPrefs.barStyle)
            onActivated: i => WidgetPrefs.save("barStyle", ["compact", "classic", "spacious"][i])
        }
    }
    RowLayout {
        Label { text: WidgetPrefs.label("Форма", "Shape"); Layout.fillWidth: true }
        Choice {
            model: [WidgetPrefs.label("Полоса", "Strip"), WidgetPrefs.label("С рамкой", "Outlined"), WidgetPrefs.label("Скруглённая", "Rounded")]
            currentIndex: ["flat", "outline", "rounded"].indexOf(WidgetPrefs.barFrame)
            onActivated: i => WidgetPrefs.save("barFrame", ["flat", "outline", "rounded"][i])
        }
    }
    Label {
        visible: WidgetPrefs.minimalBar
        text: WidgetPrefs.label("Минимализм скрывает дополнительные элементы.", "Minimal mode hides additional modules.")
        color: page.theme.muted
    }
    Section { text: WidgetPrefs.label("Показывать по необходимости", "Show only when needed") }
    Repeater {
        model: [["battery", WidgetPrefs.label("Батарея · при разряде до 20%", "Battery · at or below 20% while discharging")],
                ["mic", WidgetPrefs.label("Микрофон · во время записи", "Microphone · while recording")],
                ["updates", WidgetPrefs.label("Обновления · когда есть пакеты", "Updates · when packages are available")]]
        SettingCheck {
            required property var modelData
            text: modelData[1]
            checked: WidgetPrefs.conditional(modelData[0])
            onClicked: WidgetPrefs.setConditional(modelData[0], checked)
        }
    }
    Action {
        id: listEditor
        checkable: true
        text: checked ? WidgetPrefs.label("Свернуть список", "Collapse list") : WidgetPrefs.label("Настроить списком", "Edit as list")
    }
    Repeater {
        model: page.theme.page === 5 && listEditor.checked ? 4 : 0
        ColumnLayout {
            id: group
            required property int index
            Layout.fillWidth: true
            Section { text: WidgetPrefs.barZones[group.index] }
            Repeater {
                model: WidgetPrefs.barGroups[group.index]
                RowLayout {
                    id: moduleRow
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    Label { text: WidgetPrefs.barNames[moduleRow.modelData]; Layout.fillWidth: true }
                    Choice {
                        Accessible.name: WidgetPrefs.barNames[moduleRow.modelData]
                        model: WidgetPrefs.barZones
                        currentIndex: group.index
                        onActivated: i => WidgetPrefs.moveModule(moduleRow.modelData, i, 0)
                    }
                    Action {
                        text: "↑"
                        Accessible.name: WidgetPrefs.label("Сдвинуть влево", "Move left")
                        enabled: moduleRow.index > 0 && group.index < 3
                        onClicked: WidgetPrefs.moveModule(moduleRow.modelData, group.index, -1)
                    }
                    Action {
                        text: "↓"
                        Accessible.name: WidgetPrefs.label("Сдвинуть вправо", "Move right")
                        enabled: moduleRow.index + 1 < WidgetPrefs.barGroups[group.index].length && group.index < 3
                        onClicked: WidgetPrefs.moveModule(moduleRow.modelData, group.index, 1)
                    }
                }
            }
        }
    }
    Action {
        text: WidgetPrefs.label("Вернуть исходное расположение", "Restore default layout")
        onClicked: WidgetPrefs.save("barGroups", WidgetPrefs.barDefaults)
    }
}
