pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

ListView {
    id: events
    required property var theme
    implicitHeight: count ? Math.min(contentHeight,210) : 24
    clip: true
    model: []
    FileView {
        id: logFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME")+"/.local/state")+"/kiroshi/shell-stalls.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: events.model = []
        onLoaded: {
            try {
                const rows = JSON.parse(text())
                events.model = rows.filter(r => WidgetPrefs.validStall(r)
                    && r[0]<=Date.now() && r[0]>Date.now()-86400000).slice(-48).reverse()
            } catch(e) { events.model=[] }
        }
    }
    component Caption: Text {
        height: parent.height
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: events.theme.ink
        font.family: events.theme.mono
        font.pixelSize: 12
    }
    Caption {
        visible: !events.count
        width: parent.width
        height: 24
        color: events.theme.muted
        text: WidgetPrefs.label("За сутки нет записей","No entries in the past 24 hours")
    }
    delegate: Rectangle {
        id: row
        required property var modelData
        required property int index
        width: ListView.view.width
        height: 36
        color: index%2 ? events.theme.color : events.theme.surface
        Caption {
            x: 6; width: parent.width*0.15-6
            text: Qt.formatTime(new Date(row.modelData[0]),"hh:mm:ss")
        }
        Caption {
            x: parent.width*0.15; width: parent.width*0.15
            text: "+" + row.modelData[1] + WidgetPrefs.label(" мс"," ms")
            color: events.theme.accent
        }
        Caption {
            x: parent.width*0.30; width: parent.width*0.14
            text: WidgetPrefs.label("ЦП ","CPU ")+row.modelData[2]+"%"
        }
        Caption {
            x: parent.width*0.44; width: parent.width*0.14
            text: WidgetPrefs.label("ОЗУ ","RAM ")+row.modelData[3]+"%"
        }
        Caption {
            x: parent.width*0.58; width: parent.width*0.42-6
            color: events.theme.muted
            text: row.modelData.length < 6 ? WidgetPrefs.label("Нет совпадения","No match")
                : WidgetPrefs.stallNames[row.modelData[4]] + " · " + row.modelData[5] + WidgetPrefs.label(" мс назад"," ms earlier")
        }
    }
}
