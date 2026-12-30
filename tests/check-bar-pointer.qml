import QtQuick
import QtQuick.Layouts
import QtTest
import "../profile" as Shell

Item {
    id: testRoot
    width: 320
    height: 32
    property int normalClicks: 0
    property int toggles: 0
    GridLayout {
        id: modules
        anchors.fill: parent
        columnSpacing: 0
        Item {
            Layout.column: 1; Layout.row: 0
            Layout.preferredWidth: 100
            Layout.fillHeight: true
            TapHandler { onTapped: ++testRoot.normalClicks }
        }
        Shell.VolumeInput {
            Layout.column: 4; Layout.row: 0
            Layout.preferredWidth: 120
            Layout.fillHeight: true
            onOpenMenu: ++testRoot.normalClicks
            onAction: ++testRoot.toggles
        }
        Item { Layout.column: 9; Layout.row: 0; Layout.fillWidth: true }
    }
    Shell.BarPointer {
        id: layer
        anchors.fill: parent
        row: modules
        positions: ({clock:1, volume:4})
        bindings: ({clock:{left:"audio",right:"power",middle:"off",up:"next"}, volume:{down:"previous"}})
    }
    SignalSpy { id: actions; target: layer; signalName: "requested" }
    TestCase {
        name: "BarPointer"
        when: windowShown
        function test_selective_overrides() {
            compare(layer.keyAt(30),"clock")
            compare(layer.keyAt(140),"volume")
            mouseClick(layer,30,12,Qt.LeftButton)
            mouseClick(layer,30,12,Qt.RightButton)
            mouseClick(layer,30,12,Qt.MiddleButton)
            compare(testRoot.normalClicks,0)
            mouseWheel(layer,30,12,0,60)
            mouseWheel(layer,30,12,0,60)
            mouseWheel(layer,140,12,0,-120)
            compare(actions.signalArguments.map(a=>a[0]).join(","),"audio,power,off,next,previous")
            mouseClick(layer,140,12,Qt.LeftButton)
            mouseClick(layer,140,12,Qt.RightButton)
            mouseWheel(layer,140,12,0,120)
            compare(testRoot.normalClicks,1)
            compare(testRoot.toggles,2)
            layer.bindings = {volume:{left:"off"}}
            mouseClick(layer,140,12,Qt.LeftButton)
            compare(testRoot.normalClicks,1)
            mouseClick(layer,30,12,Qt.LeftButton)
            compare(testRoot.normalClicks,2)
        }
    }
}
