pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: archive
    required property var theme
    property string file
    property string message
    property var preview: null
    readonly property bool busy: job.running
    spacing: 8

    component Caption: Text {
        Layout.fillWidth: true
        color: archive.theme.muted
        font.family: archive.theme.mono
        font.pixelSize: 13
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }
    function size(bytes) {
        const large = bytes >= 1073741824
        return (bytes/(large ? 1073741824 : 1048576)).toLocaleString(WidgetPrefs.locale,"f",1)
            + (large ? WidgetPrefs.label(" ГиБ"," GiB") : WidgetPrefs.label(" МиБ"," MiB"))
    }
    function run(action) {
        if (job.running) return
        message = ""
        job.reply = ({})
        job.action = action
        const args = ["python3","-I",Quickshell.shellPath("desktop_archive.py"),action,file]
        if (action === "restore") args.push(preview.id)
        preview = null
        job.exec(args)
    }
    function done(action, data, code) {
        if (code || data.error || !data.files) {
            const reasons = {
                trial:WidgetPrefs.label("Сначала заверши проверку оформления.", "Finish your appearance trial first."),
                location:WidgetPrefs.label("Выбери локальный файл .tar.gz", "Choose a local .tar.gz file"),
                link:WidgetPrefs.label("Путь назначения содержит символическую ссылку.", "Destination contains a symbolic link."),
                changed:WidgetPrefs.label("Архив изменился. Проверь его снова.", "Archive changed. Review it again."),
                path:WidgetPrefs.label("В архиве недопустимые пути или ссылки.", "Invalid paths or links in archive."),
                size:WidgetPrefs.label("Превышен допустимый размер архива.", "The archive exceeds the size limit."),
                format:WidgetPrefs.label("Нужен полный архив Revelation.", "Choose a full Revelation archive.")
            }
            message = reasons[data.error] || WidgetPrefs.label("Не удалось обработать архив. Проверь файл, права и место на диске.",
                "Could not process this archive. Check the file, permissions and available disk space.")
        } else if (action === "inspect") {
            preview = data
        } else if (action === "save") {
            message = WidgetPrefs.label("Архив сохранён · ", "Archive saved · ") + data.files + " · " + size(data.bytes) + "  " + data.path
        } else {
            WidgetPrefs.storage.reload()
            message = WidgetPrefs.label("Восстановлено файлов · ", "Files restored · ") + data.files
                + WidgetPrefs.label(". Войди в сеанс заново.", ". Sign in again.")
                + (data.backup ? WidgetPrefs.label(" Предыдущие файлы в ", " Previous files in ") + data.backup : "")
        }
    }
    Process {
        id: job
        property string action
        property var reply: ({})
        stdout: StdioCollector {
            onStreamFinished: { try { job.reply = JSON.parse(text) } catch (e) {} }
        }
        onExited: code => archive.done(action,reply,code)
    }
    Dialogs.FileDialog {
        id: dialog
        nameFilters: [WidgetPrefs.label("Архив рабочего стола (*.tar.gz *.tgz)", "Desktop archive (*.tar.gz *.tgz)")]
        defaultSuffix: "tar.gz"
        onAccepted: {
            archive.file = selectedFile.toString()
            archive.run(fileMode === Dialogs.FileDialog.SaveFile ? "save" : "inspect")
        }
    }
    Caption {
        text: WidgetPrefs.label("Настройки Revelation и MangoWM, раскладки, правила, палитры, обои и шрифты. Архив личный, без шифрования. Конфигурация MangoWM может содержать команды и личные данные.",
            "Revelation and MangoWM settings, layouts, rules, palettes, wallpapers and fonts. This personal archive is unencrypted. MangoWM configs may contain commands and personal data.")
    }
    Flow {
        enabled: !job.running
        Layout.fillWidth: true
        spacing: 6
        PageAction {
            objectName: "desktopExport"
            theme: archive.theme
            text: WidgetPrefs.label("Создать архив…", "Create archive…")
            onClicked: { dialog.fileMode = Dialogs.FileDialog.SaveFile; dialog.open() }
        }
        PageAction {
            objectName: "desktopImport"
            theme: archive.theme
            text: WidgetPrefs.label("Открыть архив…", "Open archive…")
            onClicked: { dialog.fileMode = Dialogs.FileDialog.OpenFile; dialog.open() }
        }
    }
    Caption {
        visible: job.running || !!archive.message
        text: job.running ? WidgetPrefs.label("Работаю с архивом… Не закрывай Control.", "Working with the archive… Keep Control open.")
            : archive.message
    }
    Caption {
        visible: !!archive.preview
        color: archive.theme.ink
        text: !archive.preview ? "" : WidgetPrefs.label("Файлов · ", "Files · ") + archive.preview.files + "  ·  "
            + archive.size(archive.preview.bytes) + WidgetPrefs.label("  ·  Будет заменено · ", "  ·  Replacing · ") + archive.preview.conflicts
            + WidgetPrefs.label("\nВосстанавливай только свои архивы. Перед заменой сохранится копия прежних файлов.",
                "\nOnly restore your own archives. Replaced files will be backed up first.")
    }
    RowLayout {
        visible: !!archive.preview
        PageAction {
            objectName: "confirmDesktopImport"
            theme: archive.theme
            text: WidgetPrefs.label("Доверяю архиву, восстановить", "Trust and restore")
            onClicked: archive.run("restore")
        }
        PageAction {
            theme: archive.theme
            text: WidgetPrefs.label("Отмена", "Cancel")
            onClicked: archive.preview = null
        }
    }
}
