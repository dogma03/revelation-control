pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Quickshell

ColumnLayout {
    id: page
    objectName: "jump-openrgb"
    required property var theme
    property bool inViewport: true
    readonly property var outputs: Quickshell.screens.map(s => s.name).filter(name => !!name)
    readonly property var choices: {
        const names = outputs.slice()
        if (WidgetPrefs.lightOutput && !names.includes(WidgetPrefs.lightOutput)) names.push(WidgetPrefs.lightOutput)
        return [""].concat(names)
    }
    readonly property bool active: WidgetPrefs.keyboardLight
    readonly property bool privateMode: WidgetPrefs.presenting || WidgetPrefs.ultraSaving
    readonly property var status: active && !privateMode && !probe.offline ? probe.data : null
    readonly property string hex: status?.state === "sync" && /^#[a-f0-9]{6}$/i.test(status.color) ? status.color : ""
    spacing: 8

    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Choice: PageChoice {
        required property int savedIndex
        theme: page.theme
        Layout.fillWidth: true
        Layout.minimumWidth: 95
        // Re-evaluate after a translated model or the monitor list is replaced.
        currentIndex: model?.length ? savedIndex : -1
    }

    readonly property bool palette: WidgetPrefs.lightStyle === "palette"
    readonly property bool connected: status?.state === "sync"
    readonly property bool directLamp: status?.lamp === "active"
    // Keep the delegates alive when only the sampled colour changes.
    readonly property string inventory: JSON.stringify(status?.keyboards || [])
    readonly property var devices: JSON.parse(inventory)
    readonly property var paletteColors: page.theme.lightColors
    property var pending: null
    property bool expanded: false
    function tune(key, number, commit) {
        const next = Object.assign({},WidgetPrefs.lightCalibration,{[key]:number})
        if (commit) {
            previewDelay.stop()
            pending = null
            WidgetPrefs.save("lightCalibration",next)
            reread.restart()
        } else if (connected) {
            pending = next
            if (!previewDelay.running) previewDelay.start()
        }
    }
    // Limit IPC while dragging. A temporary preview expires in the shell even
    // if Control is closed with a slider held. Only release updates the file.
    Timer {
        id: previewDelay
        interval: 115
        onTriggered: {
            if (!page.pending || !page.connected) return
            if (probe.busy) { restart(); return }
            probe.send("preview-"+JSON.stringify(page.pending))
            reread.restart()
        }
    }
    Timer {
        id: reread
        interval: 180
        onTriggered: if (probe.active && !probe.busy) probe.send()
    }
    ShellQuery {
        id: probe
        active: page.inViewport && page.visible && page.theme.visible && !page.theme.minimized && page.active && !page.privateMode
        method: "keyboardLight"
        argument: "status"
        // A deep link may pass this section during the first layout pass.
        initialDelay: 120
        interval: 2200
    }
    component Range: RowLayout {
        id: row
        required property string title
        required property string setting
        required property int upper
        property int lower: 0
        property color tint: page.theme.accent
        Layout.fillWidth: true
        Label {
            Layout.preferredWidth: Math.min(188,page.width*0.35)
            wrapMode: Text.Wrap
            text: row.title
        }
        C.Slider {
            id: slider
            objectName: row.setting === "brightness" ? "keyboardLightBrightness" : "keyboardTune-"+row.setting
            Accessible.name: row.title
            Layout.fillWidth: true
            from: row.lower; to: row.upper; stepSize: 5
            snapMode: C.Slider.SnapAlways
            value: row.setting === "brightness" ? WidgetPrefs.lightBrightness : WidgetPrefs.lightCalibration[row.setting]
            property bool edited: false
            function updateValue() {
                if (!edited) return
                if (row.setting !== "brightness") page.tune(row.setting, Math.round(value), !pressed)
                else if (!pressed) WidgetPrefs.save("lightBrightness",Math.round(value))
                if (!pressed) edited = false
            }
            onMoved: { edited = true; updateValue() }
            onPressedChanged: if (!pressed) updateValue()
            padding: 2
            implicitHeight: 26
            background: Rectangle {
                x: slider.leftPadding
                y: Math.round((slider.height-height)/2)
                width: slider.availableWidth; height: 4
                color: page.theme.line
                Rectangle { width: parent.width*slider.visualPosition; height: parent.height; color: row.tint }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition*(slider.availableWidth-width)
                y: Math.round((slider.height-height)/2)
                width: 12; height: 18
                color: slider.pressed || slider.visualFocus ? page.theme.ink : row.tint
            }
        }
        Label {
            Layout.preferredWidth: 52
            horizontalAlignment: Text.AlignRight
            color: page.theme.accent
            text: Math.round(slider.value)+"%"
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            font.bold: true
            font.pixelSize: 16
            color: page.theme.accent
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Подсветка клавиатуры","Keyboard lighting")
        }
        OptionCheck {
            objectName: "keyboardLightToggle"
            theme: page.theme
            Layout.fillWidth: false
            checked: page.active
            text: WidgetPrefs.label("Включить","Enable")
            onClicked: WidgetPrefs.save("keyboardLight",checked)
        }
    }
    Hint {
        text: WidgetPrefs.lightStyle === "wallpaper"
            ? WidgetPrefs.label("Цвет берётся из файла обоев. Экран не считывается, поэтому игра и открытые окна не меняют подсветку.",
                                "The color comes from the wallpaper file. Games and open windows have no effect. No screen capture.")
            : page.palette
            ? WidgetPrefs.label("Статический цвет из текущей палитры. Экран не считывается. Первый образец повторяет акцент оболочки.",
                                "A fixed color from the current palette with no screen capture. The first swatch follows the shell accent.")
            : WidgetPrefs.label("Кадры обрабатываются в памяти. При блокировке и трансляции подсветка ставится на паузу.",
                                "Frames are processed in memory. Lighting pauses on lock or when sharing the screen.")
    }
    OptionCheck {
        objectName: "keyboardLightAll"
        theme: page.theme
        checked: WidgetPrefs.lightAllKeyboards
        text: WidgetPrefs.label("Синхронизировать все подключённые клавиатуры","Sync all connected keyboards")
        onClicked: {
            WidgetPrefs.save("lightAllKeyboards", checked)
            if (page.active) reread.restart()
        }
    }
    Hint {
        visible: !WidgetPrefs.lightAllKeyboards
        text: WidgetPrefs.label("Только встроенная клавиатура ASUS TUF.","Built-in ASUS TUF keyboard only.")
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.width < 495 ? 1 : 2
        columnSpacing: 22
        rowSpacing: 6
        Label { text: WidgetPrefs.label("Источник цвета","Color source") }
        Choice {
            objectName: "keyboardLightStyle"
            Accessible.name: WidgetPrefs.label("Источник цвета","Color source")
            model: [WidgetPrefs.label("Основной оттенок экрана","Dominant screen hue"),WidgetPrefs.label("Средний цвет","Average color"),
                    WidgetPrefs.label("Палитра системы","System palette"),
                    WidgetPrefs.label("Основной оттенок обоев","Dominant wallpaper hue")]
            savedIndex: WidgetPrefs.lightStyles.indexOf(WidgetPrefs.lightStyle)
            onActivated: index => {
                WidgetPrefs.save("lightStyle",WidgetPrefs.lightStyles[index])
                if (page.active) reread.restart()
            }
        }
        Label { visible: WidgetPrefs.lightFromScreen; text: WidgetPrefs.label("Монитор","Display") }
        Choice {
            visible: WidgetPrefs.lightFromScreen
            objectName: "keyboardLightScreen"
            Accessible.name: WidgetPrefs.label("Монитор для подсветки","Display for keyboard lighting")
            model: page.choices.map(name => name ? name+(page.outputs.includes(name) ? "" : WidgetPrefs.label(" · отключён"," · disconnected"))
                                                 : WidgetPrefs.label("За активным окном","Follow focused window"))
            savedIndex: Math.max(0,page.choices.indexOf(WidgetPrefs.lightOutput))
            onActivated: index => WidgetPrefs.save("lightOutput",page.choices[index])
        }
        Label { visible: page.palette; text: WidgetPrefs.label("Цвет палитры","Palette color") }
        RowLayout {
            visible: page.palette
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: page.paletteColors
                C.Button {
                    id: swatch
                    required property int index
                    required property string modelData
                    objectName: "keyboardSlot-"+index
                    Accessible.name: index ? modelData : WidgetPrefs.label("Акцент оболочки","Shell accent")
                    Layout.preferredHeight: 30
                    Layout.fillWidth: true
                    Layout.minimumWidth: 20
                    background: Rectangle {
                        color: page.theme.color
                        border.color: WidgetPrefs.lightSlot === swatch.index ? page.theme.ink :
                            swatch.hovered || swatch.visualFocus ? page.theme.accent : page.theme.line
                        Rectangle { anchors.fill: parent; anchors.margins: 4; color: swatch.modelData }
                    }
                    onClicked: WidgetPrefs.save("lightSlot",index)
                }
            }
        }
        Label { text: WidgetPrefs.label("Скорость перехода","Transition speed") }
        Choice {
            objectName: "keyboardLightTempo"
            Accessible.name: WidgetPrefs.label("Скорость перехода","Transition speed")
            model: [WidgetPrefs.label("Плавно","Soft"),WidgetPrefs.label("Обычно","Normal"),WidgetPrefs.label("Быстро","Fast")]
            savedIndex: ["soft","normal","fast"].indexOf(WidgetPrefs.lightTempo)
            onActivated: index => WidgetPrefs.save("lightTempo",["soft","normal","fast"][index])
        }
    }
    Range { title: WidgetPrefs.label("Яркость эффекта","Effect brightness"); setting: "brightness"; lower: 10; upper: 100 }
    OptionCheck {
        objectName: "keyboardLightBrighten"
        theme: page.theme
        visible: !page.palette
        checked: WidgetPrefs.lightBrighten
        text: WidgetPrefs.label("Выбирать более светлые оттенки","Prefer lighter shades")
        onClicked: WidgetPrefs.save("lightBrighten",checked)
    }
    component SignalRow: RowLayout {
        id: signalRow
        required property string title
        required property string key
        required property string previewAction
        Layout.fillWidth: true
        OptionCheck {
            objectName: signalRow.key
            theme: page.theme
            checked: WidgetPrefs.values[signalRow.key] === true
            text: signalRow.title
            onClicked: WidgetPrefs.save(signalRow.key,checked)
        }
        PageAction {
            objectName: signalRow.previewAction
            theme: page.theme
            text: WidgetPrefs.label("Проверить","Test")
            enabled: page.connected && !probe.busy && WidgetPrefs.values[signalRow.key] === true
            onClicked: probe.send(signalRow.previewAction)
        }
    }
    SignalRow {
        title: WidgetPrefs.label("Два световых импульса при уведомлении","Pulse twice for notifications")
        key: "lightNotifications"; previewAction: "test-notice"
    }
    SignalRow {
        title: WidgetPrefs.label("Смена раскладки · RU фиолетовый, US голубой","Layout change · purple for RU, cyan for US")
        key: "lightLayout"; previewAction: "test-layout"
    }
    OptionCheck {
        objectName: "keyboardLightOpenRGB"
        theme: page.theme
        visible: !!page.status?.lamp || WidgetPrefs.lightUseOpenRGB
        checked: WidgetPrefs.lightUseOpenRGB
        text: WidgetPrefs.label("Использовать OpenRGB для встроенной ASUS TUF","Use OpenRGB for the built-in ASUS TUF")
        onClicked: {
            WidgetPrefs.save("lightUseOpenRGB",checked)
            reread.restart()
        }
    }
    Hint {
        visible: page.status?.lamp === "access" || page.status?.lamp === "unavailable"
        text: page.status?.lamp === "access"
            ? WidgetPrefs.label("Нет доступа к ASUS LampArray. Выполни ./install-access.sh в revelation-lighting и нажми кнопку повтора ниже.",
                                "No access to ASUS LampArray. Run ./install-access.sh in revelation-lighting and retry below.")
            : WidgetPrefs.label("ASUS LampArray не ответил. Используется OpenRGB.",
                                "ASUS LampArray did not respond. Using OpenRGB.")
    }
    OptionCheck {
        objectName: "keyboardLightServer"
        visible: WidgetPrefs.lightAllKeyboards || !page.directLamp
        theme: page.theme
        checked: WidgetPrefs.lightServer
        text: WidgetPrefs.label("Запускать локальный сервер OpenRGB при необходимости","Start a local OpenRGB server when needed")
        onClicked: WidgetPrefs.save("lightServer",checked)
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Math.max(48,info.implicitHeight+16)
        color: page.theme.surface
        border.color: page.theme.line
        RowLayout {
            id: info
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 10
            Rectangle {
                width: 30; height: 30
                visible: !!page.hex
                color: page.hex || page.theme.color
                border.color: page.theme.line
            }
            Label {
                objectName: "keyboardLightStatus"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: page.message()
            }
            PageAction {
                objectName: "retryKeyboardLight"
                visible: page.active && !page.privateMode && !["private","power"].includes(page.status?.state)
                enabled: !probe.busy && !probe.offline
                theme: page.theme
                text: page.connected ? WidgetPrefs.label("Применить снова","Reapply") : WidgetPrefs.label("Повторить","Retry")
                onClicked: probe.send("retry")
            }
        }
    }
    ColumnLayout {
        objectName: "keyboardLightDevices"
        Layout.fillWidth: true
        visible: WidgetPrefs.lightAllKeyboards && page.devices.length > 0
        spacing: 4
        Repeater {
            model: page.devices
            delegate: RowLayout {
                id: row
                required property var modelData
                Layout.fillWidth: true
                spacing: 9
                Rectangle {
                    implicitWidth: 7
                    implicitHeight: 7
                    radius: 4
                    color: row.modelData.state === "active" ? page.theme.accent : page.theme.muted
                }
                Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 40
                    wrapMode: Text.Wrap
                    text: row.modelData.via === "lamp" ? row.modelData.name.replace(/ · LampArray$/, "") : row.modelData.name
                }
                Label {
                    color: row.modelData.state === "active" ? page.theme.accent : page.theme.muted
                    Layout.maximumWidth: Math.max(96, page.width * .46)
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignRight
                    text: page.deviceState(row.modelData)
                }
            }
        }
    }
    Hint {
        objectName: "keyboardLightSupport"
        text: page.supportMessage()
        visible: !!text
    }
    RowLayout {
        Layout.fillWidth: true
        PageAction {
            objectName: "showCalibration"
            theme: page.theme
            text: (page.expanded ? "− " : "+ ")+WidgetPrefs.label("Калибровка цвета","Color calibration")
            onClicked: page.expanded = !page.expanded
        }
        Item { Layout.fillWidth: true }
        PageAction {
            objectName: "resetCalibration"
            visible: page.expanded
            theme: page.theme
            text: WidgetPrefs.label("Сбросить","Reset")
            onClicked: {
                WidgetPrefs.save("lightCalibration",WidgetPrefs.tuning(null))
                reread.restart()
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: page.expanded
        spacing: 4
        Hint {
            text: WidgetPrefs.label("Перемещай ползунки для предпросмотра на клавиатуре. Минимум ограничен яркостью эффекта.",
                                    "Drag to preview on the keyboard. The minimum is capped by effect brightness.")
        }
        Range { title: WidgetPrefs.label("Насыщенность","Saturation"); setting: "saturation"; upper: 200 }
        Range { title: WidgetPrefs.label("Мин. яркость","Minimum brightness"); setting: "minimum"; upper: 100 }
        Range { title: WidgetPrefs.label("Красный","Red"); setting: "red"; upper: 150; tint: "#ff696d" }
        Range { title: WidgetPrefs.label("Зелёный","Green"); setting: "green"; upper: 150; tint: "#66d9a0" }
        Range { title: WidgetPrefs.label("Синий","Blue"); setting: "blue"; upper: 150; tint: "#68a8ff" }
    }
    function deviceState(device) {
        switch (device.state) {
        case "active":
            return ({usb:"USB", lamp:"LampArray", linux:"Linux RGB", openrgb:"OpenRGB"})[device.via] || "RGB"
        case "access": return WidgetPrefs.label("Нет доступа","Access denied")
        case "busy": return WidgetPrefs.label("Занята","Busy")
        case "missing": return WidgetPrefs.label("Отключена","Disconnected")
        case "unsupported": return WidgetPrefs.label("Нет поддержки","Unsupported")
        case "error": return WidgetPrefs.label("Ошибка подключения","Connection failed")
        default: return WidgetPrefs.label("Подключение…","Connecting…")
        }
    }
    function supportMessage() {
        if (!WidgetPrefs.lightAllKeyboards || privateMode) return ""
        if (devices.some(d => d.state === "access"))
            return WidgetPrefs.label("Проверь правила udev для этой модели и переподключи клавиатуру.",
                                     "Check the udev rules for this model and reconnect the keyboard.")
        if (status?.skipped)
            return WidgetPrefs.label("Некоторые клавиатуры OpenRGB не поддерживают смену цвета без сохранения.",
                                     "Some OpenRGB keyboards have no compatible temporary color mode.")
        if (connected && status?.sdk === "install")
            return WidgetPrefs.label("Для остальных клавиатур установи пакет openrgb и нажми «Применить снова».",
                                     "Install openrgb and click Reapply for the other keyboards.")
        if (connected && ["server","gui"].includes(status?.sdk))
            return WidgetPrefs.label("Для остальных клавиатур запусти сервер SDK в OpenRGB.",
                                     "Start the OpenRGB SDK server for the other keyboards.")
        if (connected && status?.sdk === "keyboard")
            return WidgetPrefs.label("OpenRGB не нашёл других совместимых клавиатур.",
                                     "OpenRGB found no other compatible keyboards.")
        if (connected && status?.sdk === "protocol")
            return WidgetPrefs.label("Не удалось прочитать список устройств OpenRGB.",
                                     "Could not read the OpenRGB device list.")
        return ""
    }
    function message() {
        if (!active) return WidgetPrefs.label("Выключено · захват экрана не выполняется","Off · no screen capture")
        if (WidgetPrefs.maximumSaving) return WidgetPrefs.label("Пауза · максимальная экономия","Paused · maximum saving")
        if (WidgetPrefs.ultraSaving) return WidgetPrefs.label("Пауза · сильное энергосбережение","Paused · ultra power saving")
        if (WidgetPrefs.presenting || status?.state === "private") return WidgetPrefs.label("Пауза · приватность","Paused · privacy")
        if (probe.offline) return WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
        switch (status?.state) {
        case "sync": {
            const source = status.output === "wallpaper" ? WidgetPrefs.label("Обои","Wallpaper")
                         : status.output === "palette" ? WidgetPrefs.label("Палитра","Palette") : status.output
            const label = WidgetPrefs.lightAllKeyboards && devices.length
                ? WidgetPrefs.label("Подключено ","Connected ")+devices.filter(d => d.state === "active").length
                : status.device
            return label+"  ·  "+source+"  "+hex.toUpperCase()
                +(WidgetPrefs.savingPower ? WidgetPrefs.label("  ·  экономия","  ·  power saving") : "")
        }
        case "gui": case "server":
            return WidgetPrefs.label("В OpenRGB открой «SDK Server» и запусти сервер на 127.0.0.1:6742.",
                                     "In OpenRGB, open SDK Server and start the server at 127.0.0.1:6742.")
        case "install": return WidgetPrefs.label("Установи пакет openrgb и нажми «Повторить».","Install openrgb and click Retry.")
        case "grim": return WidgetPrefs.label("Для чтения экрана установи пакет grim.","Install grim to sample the screen.")
        case "mode": return WidgetPrefs.label("Нет совместимого режима подсветки в OpenRGB.","No compatible lighting mode in OpenRGB.")
        case "keyboard":
            if (WidgetPrefs.lightAllKeyboards)
                return WidgetPrefs.label("Подключи совместимую RGB-клавиатуру. Если её нет в списке, обнови устройства в OpenRGB.",
                                         "Connect a compatible RGB keyboard. If it is missing, rescan devices in OpenRGB.")
            return WidgetPrefs.label("OpenRGB не видит клавиатуру ASUS TUF. Проверь список устройств в OpenRGB.",
                                     "ASUS TUF keyboard not found. Check the OpenRGB device list.")
        case "display": return WidgetPrefs.label("Пауза · выбранный монитор отключён","Paused · selected display disconnected")
        case "wallpaper": return WidgetPrefs.label("Не удалось прочитать обои. Выбери их заново в разделе «Оформление».",
                                                   "Cannot read the wallpaper. Select it again under Appearance.")
        case "pillow": return WidgetPrefs.label("Для чтения обоев установи пакет python-pillow.","Install python-pillow to read wallpaper images.")
        case "capture": return WidgetPrefs.label("Не удалось получить кадр. Проверь выбранный монитор и grim.",
                                                  "Could not capture a frame. Check the selected display and grim.")
        case "protocol": return WidgetPrefs.label("Не удалось прочитать данные OpenRGB SDK.","Could not read OpenRGB SDK data.")
        case "lamp": return WidgetPrefs.label("Не удалось передать цвет в ASUS LampArray. Повтори попытку.","Could not set ASUS LampArray color. Try again.")
        case "error": return WidgetPrefs.label("Не удалось запустить подсветку.","Could not start keyboard lighting.")
        case "detecting": return WidgetPrefs.label("Обновляю список устройств…","Refreshing devices…")
        default: return WidgetPrefs.label("Подключаюсь к клавиатуре…","Connecting to keyboard…")
        }
    }
}
