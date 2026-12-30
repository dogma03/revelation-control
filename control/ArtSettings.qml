pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    objectName: "artSettings"
    required property var theme
    property bool exists: false
    property bool previewing: false
    property bool removing: false
    property string result: ""
    readonly property bool busy: converter.running || picker.visible || previewing
    spacing: 9

    component Action: PageAction { theme: page.theme }
    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Title: Label { font.pixelSize: 16; font.bold: true; color: page.theme.accent }

    Title {
        objectName: "jump-emblem"
        text: WidgetPrefs.label("Знак системы","System emblem")
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.width < 570 ? 1 : 2
        columnSpacing: 16
        Rectangle {
            implicitWidth: 224
            implicitHeight: 120
            color: page.theme.surface
            border.color: page.theme.line
            MachineMark {
                objectName: "emblemSample"
                anchors.centerIn: parent
                face: WidgetPrefs.asciiFont
                color: WidgetPrefs.asciiColor || page.theme.accent
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            OptionCheck {
                theme: page.theme
                objectName: "asciiLockMark"
                enabled: WidgetPrefs.asciiEnabled
                text: WidgetPrefs.label("Показывать над полем входа при блокировке","Show above the lock screen prompt")
                checked: WidgetPrefs.asciiSelected("asciiLockMark")
                onClicked: WidgetPrefs.save("asciiLockMark",checked)
            }
            Hint {
                text: WidgetPrefs.label("Узор зависит от модели компьютера, платы и процессора. Добавь «ASCII · Знак системы» в разделе «Рабочий стол». Для экрана входа обнови Revelation Greeter.",
                                        "The pattern uses the computer, board and CPU configuration. Add “ASCII · System emblem” under Desktop. Update Revelation Greeter for the login screen.")
            }
        }
    }
    Title {
        objectName: "jump-photo"
        text: WidgetPrefs.label("Фото из символов","Photo in glyphs")
    }
    Hint {
        text: WidgetPrefs.label("Заставка собирает фото из цветных символов на чёрном фоне. После включения её видно на заблокированном экране. При демонстрации экрана возвращается обычная галерея.",
                                "The screensaver builds your photo from colored characters on black. Once enabled, it is visible on the lock screen. Presentation mode restores the regular gallery.")
    }
    OptionCheck {
        theme: page.theme
        objectName: "asciiPhoto"
        text: WidgetPrefs.label("Показывать фото вместо галереи заставок","Use the photo instead of the screensaver gallery")
        enabled: WidgetPrefs.asciiEnabled && (page.exists || checked) && !converter.running && !WidgetPrefs.presenting
        checked: WidgetPrefs.asciiSelected("asciiPhoto")
        onClicked: WidgetPrefs.save("asciiPhoto",checked)
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Action {
            objectName: "choosePhoto"
            text: page.exists ? WidgetPrefs.label("Заменить фото","Replace photo") : WidgetPrefs.label("Выбрать фото","Choose photo")
            enabled: !page.busy && !WidgetPrefs.presenting
            onClicked: { page.removing = false; picker.open() }
        }
        Action {
            objectName: "previewPhoto"
            text: WidgetPrefs.label("Предпросмотр","Preview")
            enabled: !page.busy && page.exists && !WidgetPrefs.presenting
            onClicked: page.previewing = true
        }
        Action {
            objectName: "removePhoto"
            text: page.removing ? WidgetPrefs.label("Подтвердить удаление","Confirm removal") : WidgetPrefs.label("Удалить сетку","Delete grid")
            marked: page.removing
            enabled: !page.busy && page.exists
            onClicked: {
                if (page.removing) page.prepare("")
                else page.removing = true
            }
        }
        Action {
            visible: page.removing
            text: WidgetPrefs.label("Отмена","Cancel")
            onClicked: page.removing = false
        }
    }
    Hint {
        text: WidgetPrefs.label("JPEG, PNG или WebP до 48 Мп и 96 МиБ. Сохраняется только локальная сетка. Удаление сетки сохраняет исходное фото.",
                                "JPEG, PNG or WebP up to 48 MP and 96 MiB. Only a local grid is stored. Deleting the grid keeps the original photo.")
    }
    Hint {
        visible: text.length > 0
        color: page.theme.accent
        text: {
            if (converter.running) return WidgetPrefs.label("Подготовка…","Preparing…")
            if (page.result === "pillow") return WidgetPrefs.label("Установи python-pillow","Install python-pillow")
            if (page.result === "error") return WidgetPrefs.label("Не удалось обновить сетку. Проверь файл и его размер.","Could not update the grid. Check the file and size.")
            if (page.result === "removed") return WidgetPrefs.label("Сетка удалена","Grid deleted")
            if (page.result === "saved") return WidgetPrefs.asciiSelected("asciiPhoto")
                ? WidgetPrefs.label("Сетка обновлена","Grid updated") : WidgetPrefs.label("Сетка готова. Посмотри результат и включи показ фото.","Grid ready. Preview it and enable the photo.")
            return ""
        }
    }
    Dialogs.FileDialog {
        id: picker
        title: WidgetPrefs.label("Выбор фото для заставки","Choose a screensaver photo")
        nameFilters: [WidgetPrefs.label("Фотографии","Photos")+" (*.jpg *.jpeg *.png *.webp *.JPG *.JPEG *.PNG *.WEBP)"]
        onAccepted: if (!WidgetPrefs.presenting) page.prepare(String(selectedFile))
    }
    function prepare(url) {
        if (converter.running) return
        removing = false
        result = ""
        converter.url = url
        converter.running = true
    }
    Process {
        id: converter
        property string url
        command: ["python3","-I",Quickshell.shellPath("saver-photo.py"),url ? "set" : "remove"]
        stdinEnabled: true
        onStarted: if (url) write(JSON.stringify(url)+"\n")
        onExited: code => {
            if (!code) {
                page.exists = !!url
                if (!url && WidgetPrefs.asciiSelected("asciiPhoto")) WidgetPrefs.save("asciiPhoto",false)
                page.result = url ? "saved" : "removed"
                cache.reload()
            } else page.result = code === 2 ? "pillow" : "error"
            url = ""
        }
    }
    FileView {
        id: cache
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/saver-photo.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: page.exists = true
        onLoadFailed: page.exists = false
    }
    Connections {
        target: WidgetPrefs
        function onPresentingChanged() {
            if (WidgetPrefs.presenting) {
                page.previewing = false
                picker.close()
            }
        }
    }
    LazyLoader {
        active: page.previewing && !WidgetPrefs.presenting
        component: FloatingWindow {
            id: preview
            implicitWidth: 960
            implicitHeight: 540
            visible: true
            title: WidgetPrefs.label("Фото из символов · Пробел — пауза · R — сначала","Photo in glyphs · Space to pause · R to replay")
            color: "black"
            onClosed: page.previewing = false
            PhotoScene {
                id: scene
                anchors.fill: parent
                visible: !preview.minimized
                face: WidgetPrefs.asciiFont
                speed: WidgetPrefs.asciiSpeed
                focus: true
                Keys.onSpacePressed: paused = !paused
                Keys.onEscapePressed: page.previewing = false
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_R || event.text.toLowerCase() === "к") {
                        scene.paused = false
                        scene.replay()
                    }
                }
                Label {
                    visible: scene.failed
                    anchors.centerIn: parent
                    text: WidgetPrefs.label("Выбери фото заново","Choose the photo again")
                }
            }
        }
    }
}
