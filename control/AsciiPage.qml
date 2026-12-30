pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "." as Revelation

SettingsPage {
    id: page
    readonly property var modules: theme.modules
    function supported(option) {
        switch (option) {
        case "asciiVolume": case "asciiBrightness": case "asciiBoot": return modules.has("osd")
        case "asciiNotifications": return modules.has("notifications")
        case "asciiLauncher": return modules.has("launcher")
        case "asciiPower": return modules.has("panels")
        case "asciiArtwork": case "asciiWebCovers": return modules.has("bar") || modules.has("widgets")
        case "asciiLowBattery": return modules.has("bar")
        default: return true
        }
    }

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }
    component AsciiField: PageField { theme: page.theme }

    retain: artSettings.busy
    SettingCheck {
        objectName: "asciiEnabled"
        text: WidgetPrefs.label("Включить ASCII в оболочке", "Enable ASCII in the shell")
        checked: WidgetPrefs.asciiEnabled
        onClicked: WidgetPrefs.save("asciiEnabled", checked)
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: page.theme.muted
        text: WidgetPrefs.label(
            "Общий выключатель сохраняет расположение виджетов и настройки эффектов. Выбор анимации панелей находится в разделе «Оформление». Обои и блокировка настраиваются отдельно.",
            "Switching off preserves your layout and effects. Choose panel animations under Appearance. Wallpaper and lock screen settings are independent.")
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.theme.width < 730 ? 1 : 2
        columnSpacing: 14
        rowSpacing: 2
        enabled: WidgetPrefs.asciiEnabled
        Repeater {
            model: [
                ["asciiShell", WidgetPrefs.label("Терминальный стиль оболочки", "Terminal shell style")],
                ["asciiVolume", WidgetPrefs.label("Индикатор громкости", "Volume indicator")],
                ["asciiBrightness", WidgetPrefs.label("Индикатор яркости", "Brightness indicator")],
                ["asciiNotifications", WidgetPrefs.label("Уведомления с расшифровкой", "Decoding notifications")],
                ["asciiLauncher", WidgetPrefs.label("Терминальный лаунчер", "Terminal launcher")],
                ["asciiPower", WidgetPrefs.label("Меню питания с анимацией", "Animated power menu")],
                ["asciiArtwork", WidgetPrefs.label("Обложки в плеере", "Cover art in player")],
                ["asciiWebCovers", WidgetPrefs.label("Загружать обложки по HTTPS", "Download covers over HTTPS")],
                ["asciiBoot", WidgetPrefs.label("Заставка при запуске", "Startup animation")],
                ["asciiLowBattery", WidgetPrefs.label("Помехи в баре при заряде ≤ 20%", "Bar glitch at ≤ 20% battery")]
            ]
            SettingCheck {
                required property var modelData
                visible: page.supported(modelData[0])
                objectName: modelData[0]
                text: modelData[1]
                checked: WidgetPrefs.asciiSelected(modelData[0])
                onClicked: WidgetPrefs.save(modelData[0], checked)
            }
        }
    }
    Section {
        visible: page.modules.hasWallpaperEffects || page.modules.has("lock")
        objectName: "jump-interaction"
        text: WidgetPrefs.label("Обои и заставка","Wallpaper and screensaver")
    }
    SettingCheck {
        objectName: "asciiMusic"
        visible: page.modules.hasWallpaperEffects
        text: WidgetPrefs.label("Изменять яркость и плотность символов в такт музыке", "Pulse glyph brightness and density with music")
        enabled: WidgetPrefs.asciiEnabled
        checked: WidgetPrefs.asciiSelected("asciiMusic")
        onClicked: WidgetPrefs.save("asciiMusic",checked)
    }
    SettingCheck {
        objectName: "asciiClock"
        visible: page.modules.hasWallpaperEffects
        text: WidgetPrefs.label("Часы из символов в центре обоев", "Clock formed by wallpaper glyphs")
        enabled: WidgetPrefs.asciiEnabled
        checked: WidgetPrefs.asciiSelected("asciiClock")
        onClicked: WidgetPrefs.save("asciiClock",checked)
    }
    Action {
        visible: page.modules.hasWallpaperEffects && !WidgetPrefs.asciiWallpaper
        text: WidgetPrefs.label("Перейти к настройкам ASCII-обоев", "Open ASCII wallpaper settings")
        onClicked: page.theme.goTo("wallpaper")
    }
    SettingCheck {
        objectName: "asciiRepel"
        visible: page.modules.hasWallpaperEffects
        text: WidgetPrefs.label("Раздвигать символы вокруг курсора", "Displace glyphs around the pointer")
        enabled: WidgetPrefs.asciiEnabled
        checked: WidgetPrefs.asciiSelected("asciiRepel")
        onClicked: WidgetPrefs.save("asciiRepel",checked)
    }
    SettingCheck {
        objectName: "asciiTransition"
        visible: page.modules.has("lock")
        text: WidgetPrefs.label("Переход от обоев к заставке", "Transition from wallpaper to screensaver")
        enabled: WidgetPrefs.asciiEnabled
        checked: WidgetPrefs.asciiSelected("asciiTransition")
        onClicked: WidgetPrefs.save("asciiTransition",checked)
    }
    Hint {
        visible: page.modules.hasWallpaperEffects
        text: WidgetPrefs.label(
            "Для музыки, часов и реакции на курсор включи ASCII-обои в «Оформлении». Звук анализирует CAVA. В минимализме, при энергосбережении и трансляции эти эффекты на паузе. Переход работает с любыми обоями.",
            "Music, clock and pointer effects require ASCII wallpaper under Appearance. CAVA analyzes audio. The effects pause in minimal mode, power saving or screen sharing. The transition works with any wallpaper.")
    }
    Revelation.ArtSettings { id: artSettings; theme: page.theme; Layout.fillWidth: true }
    Section { visible: page.modules.has("osd"); text: WidgetPrefs.label("Запуск оболочки","Shell startup") }
    SettingCheck {
        objectName: "systemScan"
        visible: page.modules.has("osd")
        enabled: WidgetPrefs.ascii("asciiBoot")
        checked: WidgetPrefs.values.systemScan === true
        text: WidgetPrefs.label("Расширенный скан системы на заставке при входе", "Extended system scan on the startup screen")
        onClicked: WidgetPrefs.save("systemScan",checked)
    }
    Flow {
        Layout.fillWidth: true
        visible: page.modules.has("osd")
        spacing: 6
        Action {
            text: WidgetPrefs.label("Показать заставку", "Preview startup")
            enabled: WidgetPrefs.ascii("asciiBoot") && !bootPreview.running
            onClicked: bootPreview.running = true
            Process {
                id: bootPreview
                command: ["qs", "-c", "kiroshi", "ipc", "call", "kiroshiAscii", "previewBoot"]
                onExited: code => asciiMessage.text = code === 0 ? "" : WidgetPrefs.label("Запусти обновлённую оболочку Revelation.", "Start the updated Revelation shell.")
            }
        }
        Action {
            text: {
                switch (brightnessKeys.mode) {
                case "remove": return WidgetPrefs.label("Убрать клавиши яркости Revelation", "Remove Revelation brightness keys")
                case "bound": return WidgetPrefs.label("Яркость уже настроена", "Brightness keys already assigned")
                case "tool": return WidgetPrefs.label("Нужен brightnessctl", "Install brightnessctl")
                default: return WidgetPrefs.label("Добавить клавиши яркости", "Add brightness keys")
                }
            }
            visible: !["missing","error"].includes(brightnessKeys.mode)
            enabled: !brightnessKeys.running && ["add","remove"].includes(brightnessKeys.mode)
            onClicked: brightnessKeys.exec(["python3", Quickshell.shellPath("brightness-keys.py"), brightnessKeys.mode])
            Process {
                id: brightnessKeys
                property string mode: "status"
                command: ["python3", Quickshell.shellPath("brightness-keys.py"), "status"]
                running: page.modules.has("osd")
                stdout: StdioCollector {
                    onStreamFinished: {
                        const result = JSON.parse(text || "{}")
                        brightnessKeys.mode = result.mode || "error"
                        if (result.changed) asciiMessage.text = WidgetPrefs.label("Клавиши изменены. Перезагрузи конфигурацию MangoWM. ", "Keys updated. Reload your MangoWM configuration. ") + result.path
                        if (result.mode === "error") asciiMessage.text = WidgetPrefs.label("Не удалось прочитать или обновить конфигурацию MangoWM.", "Could not read or update the MangoWM configuration.")
                    }
                }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        visible: !!text
        id: asciiMessage
        wrapMode: Text.Wrap
        color: page.theme.muted
    }
    Section { text: WidgetPrefs.label("Редактор эффектов", "Effect editor") }
    SettingCheck {
        objectName: "asciiCustom"
        enabled: WidgetPrefs.asciiEnabled
        text: WidgetPrefs.label("Использовать мои параметры", "Use my settings")
        checked: WidgetPrefs.values.asciiCustom !== false
        onClicked: WidgetPrefs.save("asciiCustom", checked)
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 158
        visible: WidgetPrefs.asciiEnabled
        color: WidgetPrefs.asciiShell ? page.theme.colors.wal.blend(page.theme.color, page.theme.colors.rawAccent, 0.055) : page.theme.surface
        border.color: page.theme.line
        Revelation.AsciiCanvas {
            anchors.centerIn: parent
            width: Math.min(420,parent.width-24)
            height: parent.height-22
            kind: WidgetPrefs.asciiWidgets[Math.max(0,example.currentIndex)][0]
            demo: true
            objectName: "asciiPreview"
            moving: page.inView(parent)
            foreground: page.theme.colors.foreground
            accent: page.theme.colors.rawAccent
            ink: WidgetPrefs.asciiCustom && /^#[a-f0-9]{6}$/i.test(tint.text) ? tint.text : accent
            symbols: WidgetPrefs.asciiCustom && WidgetPrefs.validSymbols(glyphInput.text)
                ? glyphInput.text : WidgetPrefs.asciiSymbols
            uptime: 25920
            weatherCode: 95
        }
    }
    ColumnLayout {
        enabled: WidgetPrefs.asciiCustom
        Layout.fillWidth: true
        spacing: 8
        RowLayout {
            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Пример", "Example") }
            Choice {
                id: example
                implicitWidth: 242
                currentIndex: 2
                model: WidgetPrefs.asciiWidgets.slice(0,5).map(item => item[1])
            }
        }
        RowLayout {
            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Плотность", "Density") }
            Choice {
                objectName: "asciiDensity"
                model: ["75%", "100%", "125%"]
                currentIndex: [0.75,1,1.25].indexOf(WidgetPrefs.asciiDensity)
                onActivated: i => WidgetPrefs.save("asciiDensity",[0.75,1,1.25][i])
            }
        }
        RowLayout {
            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Скорость", "Speed") }
            Choice {
                objectName: "asciiSpeed"
                model: ["0.5×", "1×", "1.5×", "2×"]
                currentIndex: [0.5,1,1.5,2].indexOf(WidgetPrefs.asciiSpeed)
                onActivated: i => WidgetPrefs.save("asciiSpeed",[0.5,1,1.5,2][i])
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [WidgetPrefs.defaultSymbols, ".:-=+*#%@", "░▒▓█", "⠂⠆⠖⠶⣶⣿", "01X#"]
                Action {
                    required property string modelData
                    text: modelData
                    marked: WidgetPrefs.asciiSymbols === modelData
                    onClicked: WidgetPrefs.save("asciiSymbols",modelData)
                }
            }
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: page.theme.muted
            text: WidgetPrefs.label("От 3 до 24 символов от светлых штрихов к сплошной заливке. Оставь цвет пустым для системной палитры.", "Use 3–24 glyphs, from sparse strokes to solid fill. Leave color empty for the system palette.")
        }
        RowLayout {
            AsciiField {
                id: glyphInput
                objectName: "asciiSymbols"
                Layout.fillWidth: true
                maximumLength: 24
                text: WidgetPrefs.asciiSymbols
                Accessible.name: WidgetPrefs.label("Символы", "Characters")
                onAccepted: if (applyStyle.enabled) applyStyle.clicked()
            }
            AsciiField {
                id: tint
                objectName: "asciiColor"
                Layout.preferredWidth: 114
                maximumLength: 7
                text: WidgetPrefs.asciiColor
                placeholderText: "#RRGGBB"
                Accessible.name: WidgetPrefs.label("Цвет ASCII", "ASCII color")
                onAccepted: if (applyStyle.enabled) applyStyle.clicked()
            }
            Action {
                id: applyStyle
                text: WidgetPrefs.label("Применить", "Apply")
                enabled: WidgetPrefs.validSymbols(glyphInput.text) && (!tint.text || /^#[a-f0-9]{6}$/i.test(tint.text))
                onClicked: WidgetPrefs.saveValues({asciiSymbols:glyphInput.text,asciiColor:tint.text})
            }
        }
        Label {
            visible: !applyStyle.enabled
            Layout.fillWidth: true
            color: page.theme.accent
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Проверь символы без пробелов и формат цвета #RRGGBB.", "Check the glyphs (no spaces) and the #RRGGBB color.")
        }
        Action {
            text: WidgetPrefs.label("Сбросить параметры эффектов", "Reset effect settings")
            onClicked: WidgetPrefs.saveValues({asciiColor:"",asciiSymbols:WidgetPrefs.defaultSymbols,asciiSpeed:1,asciiDensity:1})
        }
    }
}
