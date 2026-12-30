pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell
import "." as Revelation

SettingsPage {
    id: page
    required property var guard
    required property var backupJob

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }

    Dialogs.FileDialog {
        id: backupDialog
        nameFilters: [WidgetPrefs.label("Копии Revelation (*.json)", "Revelation backups (*.json)"), WidgetPrefs.label("Все файлы (*)", "All files (*)")]
        defaultSuffix: "json"
        onAccepted: {
            page.theme.backupSections = ({})
            page.theme.backupUrl = selectedFile.toString()
            page.theme.runBackup(fileMode === Dialogs.FileDialog.SaveFile ? "save" : "inspect", page.theme.backupUrl)
        }
    }
    retain: backupDialog.visible || fullBackup.busy || !!fullBackup.file || !!fullBackup.message
    SettingCheck {
        objectName: "jump-safety"
        enabled: page.theme.modules.has("bar") && !page.guard.busy && !page.guard.pending
        text: WidgetPrefs.label("Безопасное применение оформления · 15 секунд", "Safe appearance changes · 15 seconds")
        checked: WidgetPrefs.values.safeSettings === true
        onClicked: WidgetPrefs.save("safeSettings",checked)
    }
    Hint {
        text: WidgetPrefs.label("Проверяй изменения бара, виджетов и оформления в Control. Без подтверждения за 15 секунд вернётся прежний вид, даже если закрыть Control. Нужна запущенная оболочка. При зависании возможен её перезапуск.",
            "Preview bar, widget and appearance changes in Control. They revert after 15 seconds unless confirmed, even if you close Control. The shell must be running and may restart if unresponsive.")
    }
    Action {
        text: WidgetPrefs.label("Управление модулями", "Manage modules")
        marked: true
        onClicked: page.theme.goTo("modules")
    }
    Section { objectName: "jump-archive"; text: WidgetPrefs.label("Архив рабочего стола", "Desktop archive") }
    Revelation.DesktopArchive {
        id: fullBackup
        Layout.fillWidth: true
        theme: page.theme
        enabled: !page.guard.pending && !page.guard.busy && !page.backupJob.running && !WidgetPrefs.presenting
    }
    Section { objectName: "jump-backup"; text: WidgetPrefs.label("Резервная копия", "Backup") }
    RowLayout {
        enabled: !page.backupJob.running && !fullBackup.busy && !page.guard.pending && !page.guard.busy
        Action {
            text: WidgetPrefs.label("Сохранить настройки…", "Save settings…")
            onClicked: { backupDialog.fileMode = Dialogs.FileDialog.SaveFile; backupDialog.open() }
        }
        Action {
            text: WidgetPrefs.label("Восстановить из файла…", "Restore from file…")
            onClicked: { backupDialog.fileMode = Dialogs.FileDialog.OpenFile; backupDialog.open() }
        }
    }
    Repeater {
        model: Object.keys(page.theme.backupSections)
        SettingCheck {
            required property string modelData
            checked: page.theme.chosenSections.includes(modelData)
            text: page.theme.sectionNames[modelData]
                + (page.theme.backupSections[modelData] ? " · " + page.theme.backupSections[modelData] : WidgetPrefs.label(" · по умолчанию", " · default"))
            onClicked: page.theme.chosenSections = checked ? page.theme.chosenSections.concat([modelData])
                                                   : page.theme.chosenSections.filter(k => k !== modelData)
        }
    }
    Action {
        text: WidgetPrefs.label("Восстановить выбранное", "Restore selected")
        visible: Object.keys(page.theme.backupSections).length > 0
        enabled: !page.backupJob.running && !fullBackup.busy && !page.guard.pending && !page.guard.busy && page.theme.chosenSections.length > 0
        onClicked: page.theme.runBackup("restore", page.theme.backupUrl)
    }
    Label { Layout.fillWidth: true; wrapMode: Text.Wrap; visible: !!text; text: page.theme.backupMessage }
}
