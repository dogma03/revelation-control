pragma ComponentBehavior: Bound
import QtQuick

PageAction {
    id: clear
    required property string journal
    property bool armed: false
    enabled: !theme.toolBusy
    text: armed ? WidgetPrefs.label("Подтвердить", "Confirm") : WidgetPrefs.label("Очистить","Clear")
    onClicked: {
        if (armed) theme.sendTool("clear:" + journal, false)
        armed = !armed
    }
    Timer { running: clear.armed; interval: 4000; onTriggered: clear.armed = false }
}
