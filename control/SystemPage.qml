pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: system
    required property var theme
    readonly property string topic: theme.systemTopic
    readonly property var tabs: [
        ["shortcuts",WidgetPrefs.label("Клавиши","Shortcuts"),"SessionEditor.qml"],
        ["autostart",WidgetPrefs.label("Автозагрузка","Autostart"),"SessionEditor.qml"],
        ["boot",WidgetPrefs.label("Загрузка","Boot"),"BootReport.qml"],
        ["background",WidgetPrefs.label("В фоне","Background"),"BackgroundApps.qml"],
        ["wakeups",WidgetPrefs.label("Пробуждения","Wakeups"),"Wakeups.qml"],
        ["temperatures",WidgetPrefs.label("Температуры","Temperatures"),"Temperatures.qml"],
        ["compare",WidgetPrefs.label("Расход","Power test"),"PowerTest.qml"],
        ["growth",WidgetPrefs.label("Рост памяти","Memory growth"),"MemoryGrowth.qml"],
        ["orphans",WidgetPrefs.label("Пакеты","Packages"),"Orphans.qml"],
        ["smart","SMART","DiskHealth.qml"]
    ]
    objectName: "jump-" + topic
    spacing: 12
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 660 ? 5 : 2
        columnSpacing: 4
        rowSpacing: 4
        Repeater {
            model: system.tabs
            PageAction {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                theme: system.theme
                objectName: "tab-" + modelData[0]
                text: modelData[1]
                marked: system.topic === modelData[0]
                leftPadding: 8; rightPadding: 8
                onClicked: system.theme.goTo(modelData[0])
            }
        }
    }
    PageLabel {
        theme: system.theme
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.muted
        visible: !contents.active
        text: WidgetPrefs.label("Личные данные скрыты на время демонстрации экрана.","Personal data is hidden while presenting.")
    }
    Loader {
        id: contents
        active: !WidgetPrefs.presenting || ["temperatures","compare"].includes(system.topic)
        visible: active
        Layout.fillWidth: true
        readonly property string file: system.tabs.find(entry => entry[0] === system.topic)?.[2] || ""
        function openPage() {
            if (file && system.theme && active) setSource(file,{theme:system.theme})
        }
        onFileChanged: if (ready) openPage()
        property bool ready: false
        onActiveChanged: if (ready && active) openPage()
        Component.onCompleted: { ready = true; openPage() }
    }
}
