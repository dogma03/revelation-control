pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C

ColumnLayout {
    id: page
    objectName: "orphanManager"
    required property var theme
    property var rows: []
    property var selected: []
    property bool review: false
    property bool opened: false
    readonly property var pending: rows.filter(row => selected.includes(row.name))
    readonly property var shown: review ? pending : rows.filter(row => row.name.toLowerCase().includes(filter.text.trim().toLowerCase()))
    spacing: 9
    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Action: PageAction { theme: page.theme }
    function size(bytes) { return (bytes/1048576).toLocaleString(WidgetPrefs.locale,"f",1)+WidgetPrefs.label(" МиБ"," MiB") }
    function reload() {
        opened = false
        review = false
        selected = []
        rows = []
        job.run({action:"orphans"})
    }
    MaintenanceJob {
        id: job
        onCompleted: result => {
            if (result.opened) {
                page.opened = true
                page.selected = []
                page.review = false
                page.rows = []
            } else page.rows = result.rows
        }
    }
    Component.onCompleted: reload()
    RowLayout {
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.bold: true; color: page.theme.accent
            text: page.review ? WidgetPrefs.label("Проверь список удаления","Review removal list")
                : WidgetPrefs.label("Осиротевшие пакеты · ","Orphaned packages · ")+page.rows.length
        }
        Action {
            objectName: "refreshOrphans"
            text: WidgetPrefs.label("Обновить","Refresh")
            enabled: !job.running
            onClicked: page.reload()
        }
    }
    Hint {
        text: WidgetPrefs.label("Зависимости из pacman -Qdt. Некоторые из этих программ всё ещё могут быть нужны тебе. Изначально ничего не выбрано.",
                                "Dependencies listed by pacman -Qdt. You may still use some of these programs. Nothing is preselected.")
    }
    Hint {
        visible: page.review
        color: page.theme.accent
        text: WidgetPrefs.label("В терминале откроется sudo pacman -R для выбранных пакетов. Проверь список и ответь на вопрос pacman. Для отмены ответь «нет».",
                                "The terminal will run sudo pacman -R for your selection. Check the list and answer pacman’s confirmation prompt. Answer no to cancel.")
    }
    Hint {
        visible: !!job.error || job.running || page.opened || !page.rows.length
        text: job.running ? WidgetPrefs.label("Проверяю пакеты…","Checking packages…")
              : job.error === "changed" ? WidgetPrefs.label("Пакеты изменились. Обнови список.","Packages changed. Refresh the list.")
              : job.error === "terminal" ? WidgetPrefs.label("Нужны kitty, sudo и pacman.","Requires kitty, sudo and pacman.")
              : job.error ? WidgetPrefs.label("Не удалось получить список. Проверь pacman.","Failed to check packages. Check pacman.")
              : page.opened ? WidgetPrefs.label("После завершения в терминале нажми «Обновить».","When finished in the terminal, click Refresh.")
              : WidgetPrefs.label("Осиротевших пакетов нет.","No orphaned packages.")
    }
    C.TextField {
        id: filter
        visible: !page.review && page.rows.length > 0
        Layout.fillWidth: true
        font.family: page.theme.mono
        font.pixelSize: 13
        padding: 8
        color: page.theme.ink
        placeholderTextColor: page.theme.muted
        placeholderText: WidgetPrefs.label("Фильтр по названию","Filter by package name")
        background: Rectangle { color: page.theme.surface; border.color: filter.activeFocus ? page.theme.accent : page.theme.line }
    }
    RowLayout {
        visible: page.rows.length > 0
        enabled: !job.running
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Выбрано ","Selected ")+page.pending.length+" / "+page.rows.length+"  ·  "
                +page.size(page.pending.reduce((total,row) => total+row.size,0))
        }
        Action {
            text: page.review ? WidgetPrefs.label("Назад","Back") : WidgetPrefs.label("Снять выбор","Clear")
            enabled: page.pending.length > 0
            onClicked: { if (page.review) page.review = false; else page.selected = [] }
        }
        Action {
            objectName: "reviewOrphans"
            text: page.review ? WidgetPrefs.label("Продолжить в терминале","Continue in terminal") : WidgetPrefs.label("Проверить выбор","Review selection")
            enabled: page.pending.length > 0 && page.pending.length <= 1024 && !job.error
            onClicked: {
                if (!page.review) page.review = true
                else job.run({action:"remove",items:page.pending})
            }
        }
    }
    ListView {
        Layout.fillWidth: true
        implicitHeight: Math.min(360,38*count)
        clip: true
        model: page.shown
        reuseItems: true
        C.ScrollBar.vertical: C.ScrollBar { }
        delegate: Rectangle {
            id: entry
            required property var modelData
            required property int index
            width: ListView.view.width
            height: 38
            color: index%2 ? page.theme.surface : page.theme.color
            RowLayout {
                anchors.fill: parent
                anchors.rightMargin: 13
                OptionCheck {
                    objectName: "pkg-"+entry.modelData.name
                    theme: page.theme
                    text: entry.modelData.name
                    checked: page.selected.includes(entry.modelData.name)
                    enabled: !page.review && !job.running
                    onClicked: {
                        const name = entry.modelData.name
                        page.selected = checked ? page.selected.concat([name]) : page.selected.filter(n => n !== name)
                    }
                }
                Label { text: entry.modelData.version; color: page.theme.muted; Layout.maximumWidth: page.width*0.30; elide: Text.ElideMiddle }
                Label { text: page.size(entry.modelData.size); color: page.theme.accent; Layout.preferredWidth: 112; horizontalAlignment: Text.AlignRight }
            }
        }
    }
}
