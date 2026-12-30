pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import QtQuick.Dialogs as Dialogs
import Quickshell
import Quickshell.Io
import "." as Revelation

SettingsPage {
    id: page

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }
    component AsciiField: PageField { theme: page.theme }

    retain: !!paletteInput.text || !!paletteMessage.text || paletteWriter.running || fontPicker.checked || !!fontSearch.text
    RowLayout {
        Label { Layout.fillWidth: true; text: WidgetPrefs.label("Режим оболочки", "Shell mode") }
        Choice {
            Accessible.name: WidgetPrefs.label("Режим оболочки", "Shell mode")
            model: [WidgetPrefs.label("Обычный", "Full"), WidgetPrefs.label("Минимализм", "Minimal")]
            currentIndex: WidgetPrefs.minimalBar ? 1 : 0
            onActivated: index => WidgetPrefs.save("minimalBar", index === 1)
        }
    }
    SettingCheck {
        objectName: "adaptivePalette"
        text: WidgetPrefs.label("Тёплая палитра вечером", "Warm palette in the evening")
        checked: WidgetPrefs.adaptivePalette
        onClicked: WidgetPrefs.save("adaptivePalette",checked)
    }
    Hint {
        visible: WidgetPrefs.adaptivePalette
        text: WidgetPrefs.label("Плавный переход с 18 до 22 часов и возврат с 6 до 9 утра по местному времени.",
            "Colors warm up from 18:00 to 22:00 and return to normal from 06:00 to 09:00 local time.")
    }
    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.hasMotion
        sourceComponent: ColumnLayout {
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: WidgetPrefs.label("Затемнение за панелью","Dim behind panels") }
                Choice {
                    objectName: "panelShade"
                    Accessible.name: WidgetPrefs.label("Затемнение за панелью","Dim behind panels")
                    model: [WidgetPrefs.label("Нет","Off"), "12%", "22%", "35%"]
                    currentIndex: [0,0.12,0.22,0.35].indexOf(WidgetPrefs.panelShade)
                    onActivated: index => WidgetPrefs.save("panelShade",[0,0.12,0.22,0.35][index])
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Section { objectName: "jump-motion"; text: WidgetPrefs.label("Анимация панелей", "Panel animations"); Layout.fillWidth: true }
                SettingCheck {
                    objectName: "panelAnimations"
                    Layout.fillWidth: false
                    checked: WidgetPrefs.panelAnimations
                    text: checked ? WidgetPrefs.label("Включена", "Enabled") : WidgetPrefs.label("Выключена", "Disabled")
                    Accessible.name: WidgetPrefs.label("Анимация панелей", "Panel animations")
                    onClicked: WidgetPrefs.save("panelAnimations",checked)
                }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: page.theme.width < 650 ? 1 : 2
                columnSpacing: 20
                rowSpacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 350
                    spacing: 9
                    enabled: WidgetPrefs.panelAnimations
                    opacity: enabled ? 1 : 0.52
                    RowLayout {
                        Label { text: WidgetPrefs.label("Эффект", "Effect"); Layout.fillWidth: true }
                        Choice {
                            objectName: "panelStyle"
                            Accessible.name: WidgetPrefs.label("Эффект панели", "Panel effect")
                            implicitWidth: 202
                            model: [WidgetPrefs.label("Сборка ASCII", "ASCII reveal"),
                                    WidgetPrefs.label("От края бара", "From the bar"),
                                    WidgetPrefs.label("Справа", "From the right"),
                                    WidgetPrefs.label("Проявление", "Fade"),
                                    WidgetPrefs.label("Масштаб", "Zoom"),
                                    WidgetPrefs.label("Разворачивание", "Unfold")]
                            // ComboBox resets to zero when the label model is translated.
                            currentIndex: model.length ? WidgetPrefs.panelStyles.indexOf(WidgetPrefs.panelStyle) : -1
                            onActivated: i => WidgetPrefs.save("panelStyle",WidgetPrefs.panelStyles[i])
                        }
                    }
                    RowLayout {
                        Label { text: WidgetPrefs.label("Скорость", "Speed"); Layout.fillWidth: true }
                        Label {
                            color: page.theme.muted
                            visible: WidgetPrefs.panelEffect !== "none"
                            text: WidgetPrefs.panelDuration(WidgetPrefs.panelEffect, panelSpeed.value) + WidgetPrefs.label(" мс", " ms")
                        }
                        Label {
                            Layout.preferredWidth: 55
                            horizontalAlignment: Text.AlignRight
                            text: panelSpeed.value.toLocaleString(WidgetPrefs.locale, "f",
                                Number.isInteger(panelSpeed.value) ? 0 : Number.isInteger(panelSpeed.value*2) ? 1 : 2) + "×"
                            color: page.theme.accent
                            font.bold: true
                        }
                    }
                    C.Slider {
                        id: panelSpeed
                        objectName: "panelSpeed"
                        Accessible.name: WidgetPrefs.label("Скорость анимации панелей", "Panel animation speed")
                        Layout.fillWidth: true
                        from: 0.5
                        to: 3
                        stepSize: 0.25
                        snapMode: C.Slider.SnapAlways
                        value: WidgetPrefs.panelSpeed
                        // Save once on release, including when using arrow keys.
                        property bool edited: false
                        function commit() {
                            if (!edited || pressed) return
                            edited = false
                            if (value !== WidgetPrefs.panelSpeed)
                                WidgetPrefs.save("panelSpeed", value)
                        }
                        onMoved: { edited = true; commit() }
                        onPressedChanged: if (!pressed) commit()
                        padding: 2
                        implicitHeight: 24
                        background: Rectangle {
                            x: panelSpeed.leftPadding
                            y: Math.round((panelSpeed.height-height)/2)
                            height: 4; width: panelSpeed.availableWidth
                            color: page.theme.line
                            Rectangle { width: parent.width*panelSpeed.visualPosition; height: parent.height; color: page.theme.accent }
                        }
                        handle: Rectangle {
                            x: panelSpeed.leftPadding + panelSpeed.visualPosition * (panelSpeed.availableWidth-width)
                            y: Math.round((panelSpeed.height-height)/2)
                            width: 12; height: 18
                            color: panelSpeed.pressed ? page.theme.ink : page.theme.accent
                            border.color: panelSpeed.visualFocus ? page.theme.ink : page.theme.accent
                        }
                    }
                    RowLayout {
                        Action {
                            objectName: "replayPanel"
                            text: WidgetPrefs.label("Повторить", "Replay")
                            enabled: WidgetPrefs.panelEffect !== "none"
                            onClicked: panelPreview.replay()
                        }
                        Action {
                            objectName: "resetPanelSpeed"
                            text: WidgetPrefs.label("Скорость 1×", "Speed 1×")
                            enabled: WidgetPrefs.panelSpeed !== 1
                            onClicked: WidgetPrefs.save("panelSpeed",1)
                        }
                    }
                }
                Revelation.PanelPreview {
                    id: panelPreview
                    Layout.fillWidth: true
                    Layout.preferredWidth: 306
                    theme: page.theme
                }
            }
            Label {
                Layout.fillWidth: true
                color: page.theme.muted
                wrapMode: Text.Wrap
                text: !WidgetPrefs.panelAnimations
                    ? WidgetPrefs.label("Панели открываются и закрываются сразу. Эффект и скорость сохранены.", "Panels open and close instantly. Your effect and speed are saved.")
                    : WidgetPrefs.savingPower
                    ? WidgetPrefs.label("Энергосбережение временно отключило анимацию панелей.", "Power saving temporarily disables panel animations.")
                    : WidgetPrefs.panelStyle === "ascii" && !WidgetPrefs.asciiEnabled
                    ? WidgetPrefs.label("ASCII выключен. Пока панели выезжают от края бара.", "ASCII is off. Panels slide from the bar for now.")
                    : WidgetPrefs.label("Применяется к меню бара и лаунчеру. Нажми на пример, чтобы повторить.", "Applies to bar menus and the launcher. Click the preview to replay.")
            }
        }
    }
    Rectangle { visible: lighting.visible; Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Revelation.KeyboardLighting {
        id: lighting
        visible: page.theme.modules.has("lighting")
        theme: page.theme
        Layout.fillWidth: true
        inViewport: page.inView(lighting)
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    RowLayout {
        Layout.fillWidth: true
        Label { objectName: "jump-font"; text: WidgetPrefs.label("Шрифт интерфейса", "Interface font") }
        Action {
            id: fontPicker
            objectName: "fontPicker"
            Layout.fillWidth: true
            Layout.minimumWidth: 100
            checkable: true
            text: WidgetPrefs.interfaceFont + (checked ? "  ▴" : "  ▾")
            onCheckedChanged: {
                fontSearch.clear()
                if (checked) fontSearch.forceActiveFocus()
            }
        }
        Action {
            text: WidgetPrefs.label("По умолчанию", "Default")
            onClicked: {
                WidgetPrefs.save("interfaceFont", "")
                fontPicker.checked = false
            }
        }
    }
    ColumnLayout {
        visible: fontPicker.checked
        Layout.fillWidth: true
        C.TextField {
            id: fontSearch
            objectName: "fontSearch"
            Layout.fillWidth: true
            placeholderText: WidgetPrefs.label("Поиск по названию шрифта", "Search fonts by name")
            font.family: WidgetPrefs.defaultFont
            color: page.theme.ink
            placeholderTextColor: page.theme.muted
            selectionColor: page.theme.accent
            selectedTextColor: page.theme.color
            background: Rectangle { color: page.theme.surface; border.color: page.theme.accent }
            Keys.onEscapePressed: fontPicker.checked = false
            onTextChanged: fonts.positionViewAtBeginning()
        }
        ListView {
            id: fonts
            objectName: "fontList"
            Layout.fillWidth: true
            Layout.preferredHeight: 196
            clip: true
            readonly property var families: visible && fontPicker.checked ? Qt.fontFamilies() : []
            model: {
                const query = fontSearch.text.trim().toLowerCase()
                return query ? families.filter(name => name.toLowerCase().includes(query)) : families
            }
            C.ScrollBar.vertical: C.ScrollBar {}
            Label {
                anchors.centerIn: parent
                visible: !fonts.count
                text: WidgetPrefs.label("Шрифты не найдены", "No matching fonts")
            }
            delegate: C.ItemDelegate {
                id: fontRow
                required property string modelData
                width: fonts.width - 14
                height: 39
                highlighted: WidgetPrefs.interfaceFont === modelData
                background: Rectangle {
                    color: fontRow.hovered || fontRow.visualFocus ? page.theme.hoverColor : page.theme.surface
                    border.color: fontRow.highlighted ? page.theme.accent : page.theme.line
                }
                contentItem: RowLayout {
                    Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        elide: Text.ElideRight
                        text: fontRow.modelData
                        font.family: WidgetPrefs.defaultFont
                        color: fontRow.highlighted ? page.theme.accent : page.theme.ink
                    }
                    Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        elide: Text.ElideRight
                        text: "Revelation · Aa 012345"
                        font.family: fontRow.modelData
                        font.pixelSize: 16
                    }
                }
                onClicked: {
                    WidgetPrefs.save("interfaceFont", modelData)
                    fontPicker.checked = false
                }
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        visible: active
        active: page.theme.modules.has("tools")
        sourceComponent: ColumnLayout {
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                Section { objectName: "jump-borders"; text: WidgetPrefs.label("Рамки окон MangoWM", "MangoWM window borders"); Layout.fillWidth: true }
                SettingCheck {
                    objectName: "customBorders"
                    Layout.fillWidth: false
                    text: WidgetPrefs.label("Настроить","Customize")
                    checked: WidgetPrefs.customBorders
                    onClicked: WidgetPrefs.save("customBorders",checked)
                }
            }
            Loader {
                Layout.fillWidth: true
                active: page.theme.page === 1 && WidgetPrefs.customBorders
                visible: active
                sourceComponent: ColumnLayout {
                    id: designer
                    readonly property color focusInk: WidgetPrefs.borderColor("borderActive") || page.theme.colors.rawAccent
                    readonly property color inactiveInk: WidgetPrefs.borderColor("borderInactive")
                        || page.theme.colors.wal.blend(page.theme.color,page.theme.colors.rawAccent,0.42)
                    spacing: 10
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 114
                        color: page.theme.surface
                        Row {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 20
                            Repeater {
                                model: 2
                                Rectangle {
                                    id: framePreview
                                    required property int index
                                    readonly property color edge: index ? designer.inactiveInk : designer.focusInk
                                    width: (parent.width-20)/2
                                    height: parent.height
                                    color: page.theme.color
                                    border.width: WidgetPrefs.borderWidth
                                    border.color: Qt.rgba(edge.r,edge.g,edge.b,WidgetPrefs.borderOpacity)
                                    Label {
                                        anchors.centerIn: parent
                                        width: parent.width-40
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                        color: framePreview.index ? page.theme.muted : page.theme.ink
                                        text: framePreview.index ? WidgetPrefs.label("Вне фокуса","Inactive") : WidgetPrefs.label("Активное окно","Focused")
                                    }
                                    Repeater {
                                        model: !framePreview.index && WidgetPrefs.borderWidth ? 4 : 0
                                        Revelation.FrameMark {
                                            required property int index
                                            rotation: index*90
                                            x: index === 1 || index === 2 ? parent.width-width : 0
                                            y: index >= 2 ? parent.height-height : 0
                                            style: WidgetPrefs.borderCorners
                                            ink: page.theme.colors.wal.blend(framePreview.edge,page.theme.ink,0.36)
                                            opacity: WidgetPrefs.borderOpacity
                                            stroke: Math.max(2,Math.min(5,WidgetPrefs.borderWidth+1))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: page.theme.width < 680 ? 2 : 4
                        rowSpacing: 8
                        columnSpacing: 12
                        Label { text: WidgetPrefs.label("Толщина","Width") }
                        Choice {
                            Layout.fillWidth: true
                            Accessible.name: WidgetPrefs.label("Толщина рамки","Border width")
                            model: Array.from({length:13},(_,i) => i + WidgetPrefs.label(" пкс"," px"))
                            currentIndex: WidgetPrefs.borderWidth
                            onActivated: index => WidgetPrefs.save("borderWidth", index)
                        }
                        Label { text: WidgetPrefs.label("Непрозрачность","Opacity") }
                        Choice {
                            Layout.fillWidth: true
                            Accessible.name: WidgetPrefs.label("Непрозрачность рамки","Border opacity")
                            model: ["25%","50%","75%","100%"]
                            currentIndex: WidgetPrefs.borderOpacity*4-1
                            onActivated: index => WidgetPrefs.save("borderOpacity", (index+1)/4)
                        }
                        Label { text: WidgetPrefs.label("Уголки","Corners") }
                        Choice {
                            Layout.fillWidth: true
                            Accessible.name: WidgetPrefs.label("Уголки рамки","Frame corners")
                            model: [WidgetPrefs.label("Нет","None"), WidgetPrefs.label("Скобки","Brackets"), WidgetPrefs.label("Кресты","Crosses")]
                            currentIndex: ["","square","cross"].indexOf(WidgetPrefs.borderCorners)
                            onActivated: index => WidgetPrefs.save("borderCorners", ["","square","cross"][index])
                        }
                    }
                    Repeater {
                        model: ["borderActive","borderInactive"]
                        RowLayout {
                            id: borderLine
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            Label {
                                Layout.fillWidth: true
                                text: borderLine.index ? WidgetPrefs.label("Вне фокуса","Inactive") : WidgetPrefs.label("В фокусе","Focused")
                            }
                            Rectangle {
                                implicitWidth: 38; implicitHeight: 28
                                color: borderLine.index ? designer.inactiveInk : designer.focusInk
                                border.color: page.theme.ink
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { colorPicker.selectedColor = parent.color; colorPicker.open() } }
                                Dialogs.ColorDialog {
                                    id: colorPicker
                                    title: WidgetPrefs.label("Цвет рамки","Border color")
                                    onAccepted: WidgetPrefs.save(borderLine.modelData,selectedColor.toString())
                                }
                            }
                            AsciiField {
                                id: hex
                                Layout.preferredWidth: 104
                                maximumLength: 7
                                placeholderText: "#RRGGBB"
                                Accessible.name: borderLine.index ? WidgetPrefs.label("Цвет вне фокуса","Inactive color") : WidgetPrefs.label("Цвет в фокусе","Active color")
                                text: WidgetPrefs.borderColor(borderLine.modelData)
                                color: acceptableInput ? page.theme.ink : "#ff8877"
                                validator: RegularExpressionValidator { regularExpression: /^(#[A-Fa-f0-9]{6})?$/ }
                                onEditingFinished: if (acceptableInput) WidgetPrefs.save(borderLine.modelData,text)
                            }
                            Action {
                                text: WidgetPrefs.label("Палитра","Palette")
                                onClicked: {
                                    WidgetPrefs.save(borderLine.modelData,"")
                                    hex.text = Qt.binding(() => WidgetPrefs.borderColor(borderLine.modelData))
                                }
                            }
                        }
                    }
                    Hint {
                        text: WidgetPrefs.label("Пустое поле берёт цвет из палитры. Уголки видны у активного окна и скрываются в минимализме и энергосбережении.",
                            "Empty fields follow the palette. Corners appear on the focused window outside minimal and power-saving modes.")
                    }
                }
            }
        }
    }
    ColumnLayout {
        visible: page.theme.modules.has("wallpapers")
        Layout.fillWidth: true
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Section { objectName: "jump-wallpaper"; text: WidgetPrefs.label("Обои", "Wallpaper"); Layout.fillWidth: true }
            SettingCheck {
                objectName: "asciiWallpaper"
                text: "ASCII"
                Layout.fillWidth: false
                Accessible.name: WidgetPrefs.label("Обои ASCII", "ASCII wallpaper")
                checked: WidgetPrefs.asciiWallpaper
                onClicked: WidgetPrefs.save("asciiWallpaper", checked)
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: page.theme.width < 620 ? 1 : 2
            columnSpacing: 20
            rowSpacing: 10
            visible: WidgetPrefs.asciiWallpaper
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: WidgetPrefs.label("Стиль", "Style"); Layout.fillWidth: true }
                    Choice {
                        id: wallpaperStylePicker
                        objectName: "asciiWallpaperStyle"
                        hoverEnabled: true
                        Accessible.name: WidgetPrefs.label("Стиль ASCII", "ASCII style")
                        model: WidgetPrefs.wallpaperStyleNames
                        currentIndex: model.length ? WidgetPrefs.wallpaperStyles.indexOf(WidgetPrefs.asciiWallpaperStyle) : -1
                        onActivated: i => WidgetPrefs.save("asciiWallpaperStyle", WidgetPrefs.wallpaperStyles[i])
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: WidgetPrefs.label("Размер знаков", "Glyph size"); Layout.fillWidth: true }
                    Choice {
                        objectName: "asciiWallpaperSize"
                        Accessible.name: WidgetPrefs.label("Размер знаков", "Glyph size")
                        model: WidgetPrefs.wallpaperSizeNames
                        currentIndex: model.length ? WidgetPrefs.wallpaperSizes.indexOf(WidgetPrefs.asciiWallpaperSize) : -1
                        onActivated: i => WidgetPrefs.save("asciiWallpaperSize", WidgetPrefs.wallpaperSizes[i])
                    }
                }
            }
            Loader {
                id: previewSlot
                active: page.theme.modules.has("wallpapers") && page.theme.page === 1 && WidgetPrefs.asciiWallpaper
                Layout.alignment: Qt.AlignHCenter
                sourceComponent: Revelation.WallpaperPreview {
                    id: wallPreview
                    visible: page.inView(previewSlot)
                    objectName: "asciiWallpaperPreview"
                    highlightedStyle: wallpaperStylePicker.popup.visible ? wallpaperStylePicker.highlightedIndex : -1
                    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME")
                        || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/"
                    script: page.theme.modules.profile+"scripts/wallpaper-render.sh"
                    color: page.theme.surface
                    border.color: page.theme.line
                    textColor: page.theme.muted
                    imagePath: ""
                    effect: "none"
                    strength: 0
                    FileView {
                        path: wallPreview.stateDir + "wallpaper"
                        printErrors: false
                        watchChanges: true
                        onFileChanged: reload()
                        onLoaded: wallPreview.imagePath = text().trim()
                    }
                    FileView {
                        path: wallPreview.stateDir + "wallpaper-filter"
                        printErrors: false
                        watchChanges: true
                        onFileChanged: reload()
                        onLoaded: {
                            const fields = text().trim().split(/\s+/)
                            if (fields.length < 2) return
                            wallPreview.effect = fields[0]
                            wallPreview.strength = Number(fields[1])
                        }
                    }
                }
            }
        }
        SettingCheck {
            text: WidgetPrefs.label("Менять обои случайным образом каждые 10 минут", "Change to a random wallpaper every 10 minutes")
            checked: WidgetPrefs.values.rotateWallpaper === true
            onClicked: WidgetPrefs.save("rotateWallpaper", checked)
        }
        Hint {
            visible: WidgetPrefs.maximumSaving && WidgetPrefs.values.rotateWallpaper === true
            text: WidgetPrefs.label("Смена обоев приостановлена на время максимальной экономии.",
                                    "Wallpaper rotation is paused during maximum saving.")
        }
        Section { objectName: "jump-palettes"; text: WidgetPrefs.label("Кастомные палитры", "Custom palettes") }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Вставь название первой строкой, затем color0–color15 с HEX. Значения RGB после HEX необязательны.", "Paste the name on the first line, then color0–color15 in HEX. RGB values are optional.")
        }
        C.TextArea {
            font.family: page.theme.mono
            selectionColor: page.theme.accent
            selectedTextColor: page.theme.color
            id: paletteInput
            objectName: "paletteInput"
            Layout.fillWidth: true
            placeholderText: WidgetPrefs.label("Название палитры\ncolor0   #381b66   56,27,102\n…", "Palette name\ncolor0   #381b66   56,27,102\n…")
            color: page.theme.ink
            placeholderTextColor: page.theme.muted
            selectByMouse: true
            background: Rectangle { color: page.theme.surface; border.color: paletteInput.activeFocus ? page.theme.accent : page.theme.line }
        }
        Action {
            text: WidgetPrefs.label("Добавить палитру", "Add palette")
            enabled: page.theme.modules.has("wallpapers") && !!paletteInput.text.trim() && !paletteWriter.running
            onClicked: {
                paletteMessage.text = ""
                paletteWriter.exec(["python3", page.theme.modules.profile+"scripts/custom-palettes.py", "add", paletteInput.text])
            }
        }
        Label {
            id: paletteMessage
            Connections {
                target: WidgetPrefs
                function onLanguageChanged() { paletteMessage.text = "" }
            }
            Layout.fillWidth: true
            visible: !!text
            wrapMode: Text.Wrap
        }
        Process {
            id: paletteWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            stderr: SplitParser { onRead: line => paletteMessage.text = line }
            onExited: code => {
                if (code === 0) {
                    paletteInput.clear()
                    paletteMessage.text = WidgetPrefs.label("Палитра добавлена в меню обоев → Кастомные", "Palette added to Wallpapers → Custom")
                } else if (!paletteMessage.text) paletteMessage.text = WidgetPrefs.label("Не удалось сохранить палитру", "Could not save palette")
            }
        }
    }
    Label { text: WidgetPrefs.label("Акцент оболочки", "Shell accent"); color: page.theme.muted }
    GridLayout {
        columns: page.theme.width < 520 ? 2 : 3
        Repeater {
            model: [[WidgetPrefs.label("Из обоев", "From wallpaper"),""],[WidgetPrefs.label("Бирюза", "Turquoise"),"#69c9b5"],[WidgetPrefs.label("Латунь", "Brass"),"#c69b62"],[WidgetPrefs.label("Сталь", "Steel"),"#879cb6"],[WidgetPrefs.label("Аметист", "Amethyst"),"#ac87bd"]]
            Action {
                required property var modelData
                text: modelData[0]
                marked: WidgetPrefs.accent === modelData[1]
                leftPadding: 30
                Rectangle {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 9; height: 9; radius: 0
                    color: parent.modelData[1] || page.theme.colors.paletteAccent
                    border.color: page.theme.line
                }
                onClicked: WidgetPrefs.save("accent",modelData[1])
            }
        }
    }
    RowLayout {
        Label { text: WidgetPrefs.label("Непрозрачность фона", "Background opacity"); Layout.fillWidth: true }
        Choice {
            model: ["60%","80%","100%"]
            currentIndex: [0.6,0.8,1].indexOf(WidgetPrefs.opacity)
            onActivated: i => WidgetPrefs.save("opacity",[0.6,0.8,1][i])
        }
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 92; radius: 0
        color: Qt.rgba(page.theme.surface.r,page.theme.surface.g,page.theme.surface.b,WidgetPrefs.opacity)
        Column {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 16 }
            spacing: 5
            Label { text: WidgetPrefs.label("Пример виджета", "Widget preview"); font.pixelSize: 12; color: page.theme.muted }
            Label { text: "CPU   ▁▂▅▃▇▆▄▂▁▃▆▃"; font.family: page.theme.mono; font.pixelSize: 19; color: page.theme.accent }
        }
    }
}
