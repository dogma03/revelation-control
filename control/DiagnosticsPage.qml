pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "." as Revelation

SettingsPage {
    id: page
    required property var diagnostics

    component Label: PageLabel { theme: page.theme }
    component Action: PageAction { theme: page.theme }
    component SettingCheck: OptionCheck { theme: page.theme }
    component Choice: PageChoice { theme: page.theme; compact: true }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Section: Label { font.pixelSize: 17; font.bold: true; color: page.theme.accent }

    spacing: 10
    Section { objectName: "jump-stalls"; text: WidgetPrefs.label("Задержки оболочки","Shell stalls") }
    Flow {
        Layout.fillWidth: true
        spacing: 8
        SettingCheck {
            objectName: "stallLogging"
            text: WidgetPrefs.label("Записывать задержки", "Log stalls")
            checked: WidgetPrefs.stallLogging
            onClicked: WidgetPrefs.save("stallLogging",checked)
        }
        Choice {
            Accessible.name: WidgetPrefs.label("Порог задержки","Delay threshold")
            model: [40,80,160].map(n => WidgetPrefs.label("от ","from ")+n+WidgetPrefs.label(" мс"," ms"))
            currentIndex: [40,80,160].indexOf(WidgetPrefs.stallThreshold)
            onActivated: i => WidgetPrefs.save("stallThreshold",[40,80,160][i])
        }
        ClearLog { theme: page.theme; journal: "stalls" }
    }
    Hint {
        text: WidgetPrefs.label("Журнал показывает задержку интерфейса, нагрузку и ближайшее действие. Совпадение по времени не доказывает причину. До 48 записей за сутки. В простое, при блокировке, демонстрации и экономии запись приостановлена.",
            "UI delay, CPU and RAM usage and the nearest action. Timing alone cannot prove the cause. Up to 48 entries per day. Pauses when idle, locked, presenting or saving power.")
    }
    Hint { visible: !!text; color: page.theme.accent; text: page.theme.toolMessage }
    Loader {
        active: page.theme.page === 4
        visible: active
        Layout.fillWidth: true
        sourceComponent: Revelation.StallList { theme: page.theme }
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.line }
    Section { text: WidgetPrefs.label("Проверка компонентов","Component checks") }
    RowLayout {
        Action {
            text: page.diagnostics.running ? WidgetPrefs.label("Проверяется…", "Checking…") : WidgetPrefs.label("Проверить", "Check")
            enabled: !page.diagnostics.running
            marked: true
            onClicked: { page.theme.diagnosticReport = ""; page.diagnostics.running = true }
        }
        Action {
            text: WidgetPrefs.label("Скопировать отчёт", "Copy report")
            enabled: !!page.theme.diagnosticReport && !page.diagnostics.running
            onClicked: Quickshell.clipboardText = page.theme.diagnosticReport
        }
    }
    Label {
        Layout.fillWidth: true
        text: page.theme.diagnosticReport
        wrapMode: Text.WrapAnywhere
        font.family: page.theme.mono
    }
}
