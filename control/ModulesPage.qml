pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Quickshell

SettingsPage {
    id: page
    objectName: "jump-modules"
    readonly property var store: theme.modules
    readonly property bool canWrite: store.ready && !store.busy && !theme.guarding
    property string confirm: ""
    property bool details: false
    retain: store.busy
    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; color: page.theme.muted; wrapMode: Text.Wrap }
    component Action: PageAction { theme: page.theme }
    Timer { id: disarm; interval: 8000; onTriggered: page.confirm = "" }
    function request(action) {
        if (confirm !== action && (action === "rollback" || store.legacy || store.removed.length)) {
            confirm = action
            disarm.restart()
            return
        }
        confirm = ""
        if (action === "apply") store.apply()
        else store.invoke(action)
    }
    Connections {
        target: page.store
        function onChosenChanged() { page.confirm = "" }
    }
    Dialogs.FolderDialog {
        id: sourceDialog
        title: WidgetPrefs.label("Каталог с репозиториями Revelation","Folder containing Revelation repositories")
        onAccepted: {
            const path = decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//,""))
            page.store.invoke("source",[path])
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: page.store.ready && (!page.store.state?.source || page.details)
        Hint {
            wrapMode: Text.WrapAnywhere
            text: page.store.state?.source || WidgetPrefs.label("Выбери общую папку с репозиториями модулей.",
                                                                 "Choose the parent folder containing module repositories.")
        }
        Action {
            text: WidgetPrefs.label("Выбрать папку","Choose folder")
            enabled: page.canWrite
            onClicked: sourceDialog.open()
        }
    }
    Hint {
        visible: page.store.ready
        text: page.store.legacy
            ? WidgetPrefs.label("Обнаружен цельный профиль. Оставь все модули или выбери нужные. При переносе исходный профиль сохранится для отката.",
                                "A full profile was found. Keep everything or select modules. Migration keeps the original profile for rollback.")
            : page.store.installed.length
            ? WidgetPrefs.label("Установлено модулей вместе с зависимостями · ","Installed modules including dependencies · ")+page.store.installed.length
            : WidgetPrefs.label("Установлен только Control. Выбери, что добавить на рабочий стол.",
                                "Only Control is installed. Choose what to add to your desktop.")
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Action {
            objectName: "applyModules"
            marked: enabled
            enabled: page.canWrite && (page.store.legacy ? !!page.store.chosen.length : page.store.dirty)
            text: page.confirm === "apply" ? WidgetPrefs.label("Подтвердить", "Confirm")
                : page.store.legacy ? WidgetPrefs.label("Перенести профиль","Migrate profile")
                : page.store.installed.length ? WidgetPrefs.label("Применить","Apply")
                : WidgetPrefs.label("Установить","Install")
            onClicked: page.request("apply")
        }
        Action {
            objectName: "startModules"
            visible: page.store.legacy || page.store.installed.length > 0
            enabled: page.canWrite && !page.store.dirty
            text: WidgetPrefs.label("Запустить","Start")
            onClicked: page.store.invoke("start")
        }
        Action {
            objectName: "stopModules"
            visible: page.store.legacy || page.store.installed.length > 0 || page.store.state?.rollback === true
            enabled: page.canWrite
            text: WidgetPrefs.label("Остановить","Stop")
            onClicked: page.store.invoke("stop")
        }
        Action {
            objectName: "updateModules"
            visible: page.store.installed.length > 0
            enabled: page.canWrite && !page.store.dirty
            text: WidgetPrefs.label("Обновить","Update")
            onClicked: page.store.invoke("update")
        }
        Action {
            objectName: "rollbackModules"
            visible: page.store.state?.rollback === true
            enabled: page.canWrite && !page.store.dirty
            text: page.confirm === "rollback" ? WidgetPrefs.label("Подтвердить откат","Confirm rollback") : WidgetPrefs.label("Откатить","Roll back")
            onClicked: page.request("rollback")
        }
        Action {
            objectName: "resetModules"
            enabled: !page.store.busy
            text: page.store.dirty ? WidgetPrefs.label("Сбросить выбор","Reset selection") : WidgetPrefs.label("Перечитать","Refresh list")
            onClicked: page.store.invoke("status")
        }
    }
    Hint {
        objectName: "moduleMessage"
        visible: !!text
        color: page.store.failure ? "#ff8d80" : page.theme.accent
        wrapMode: Text.WrapAnywhere
        text: page.store.failure || (page.store.busy
            ? page.store.operation === "status" ? WidgetPrefs.label("Читаю каталог…","Reading catalog…")
              : WidgetPrefs.label("Выполняю операцию…","Working…")
            : page.store.message)
    }
    Hint {
        visible: !!text && !page.store.busy
        color: page.theme.accent
        text: {
            const store = page.store
            const deps = store.resolved.filter(k => !store.chosen.includes(k))
            const rows = []
            if (deps.length) rows.push(WidgetPrefs.label("Зависимости · ","Dependencies · ")+store.names(deps))
            if (!store.resolved.includes("panels") && ["bar","notifications","wallpapers"].some(k => store.resolved.includes(k)))
                rows.push(WidgetPrefs.label("Для меню добавь модуль «Выпадающие панели».",
                                            "Add Panels for drop-down menus."))
            if (store.removed.length) rows.push(WidgetPrefs.label("Будут убраны · ","Will be removed · ")+store.names(store.removed))
            return rows.join("\n")
        }
    }
    RowLayout {
        visible: page.store.ready
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            color: page.theme.accent
            text: WidgetPrefs.label("Выбрано · ","Selected · ")+page.store.chosen.length
        }
        Action {
            objectName: "selectAllModules"
            enabled: !page.store.busy
            text: WidgetPrefs.label("Все","All")
            onClicked: page.store.chosen = page.store.cards.map(row => row.id)
        }
        Action {
            objectName: "clearModules"
            enabled: !page.store.busy
            text: WidgetPrefs.label("Снять выбор","Clear")
            onClicked: page.store.chosen = []
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.width >= 704 ? 2 : 1
        columnSpacing: 10
        rowSpacing: 8
        Repeater {
            model: page.store.cards
            delegate: Rectangle {
                id: card
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                Layout.minimumHeight: body.implicitHeight + 22
                color: hover.hovered ? page.theme.hoverColor : page.theme.surface
                border.color: page.store.highlight === modelData.id || pick.checked ? page.theme.accent : page.theme.line
                HoverHandler { id: hover; enabled: pick.enabled; cursorShape: Qt.PointingHandCursor }
                // The checkbox handles its own pointer and keyboard events.
                MouseArea {
                    anchors.fill: parent
                    enabled: pick.enabled
                    onClicked: pick.click()
                }
                ColumnLayout {
                    id: body
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 4
                    OptionCheck {
                        id: pick
                        objectName: "module-" + card.modelData.id
                        theme: page.theme
                        text: WidgetPrefs.label(card.modelData.title[0],card.modelData.title[1])
                        checked: page.store.chosen.includes(card.modelData.id)
                        enabled: !page.store.busy
                        onClicked: page.store.select(card.modelData.id, checked)
                    }
                    Hint {
                        Layout.leftMargin: 6
                        text: WidgetPrefs.label(card.modelData.summary[0],card.modelData.summary[1])
                    }
                    Label {
                        Layout.leftMargin: 6
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: card.modelData.installed ? page.theme.accent : page.theme.muted
                        text: card.modelData.installed
                            ? WidgetPrefs.label("Установлен · ","Installed · ")+card.modelData.current.slice(0,8)
                            : "revelation-"+card.modelData.id
                    }
                }
            }
        }
    }
    Action {
        visible: page.store.dirty
        text: WidgetPrefs.label("К сводке и применению ↑","Review selection ↑")
        onClicked: page.theme.goTo("modules")
    }
    Action {
        visible: page.store.ready
        text: (page.details ? "− " : "+ ")+WidgetPrefs.label("Источник и системные пакеты","Source and system packages")
        onClicked: page.details = !page.details
    }
    Hint {
        visible: page.details
        wrapMode: Text.WrapAnywhere
        text: WidgetPrefs.label("Для выбранных функций могут понадобиться пакеты Arch Linux. Control не запускает sudo.",
                                        "Selected features may need Arch Linux packages. Control never invokes sudo.")
            + "\n" + Array.from(new Set(page.store.catalog.filter(row => page.store.resolved.includes(row.id))
                .reduce((a,row) => a.concat(row.packages),[]))).sort().join("  ")
    }
}
