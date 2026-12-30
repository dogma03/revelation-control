pragma ComponentBehavior: Bound
import QtQuick

// Render the same card, transforms and glyph sweep as the live shell.
// No network querying or opening real panels from the preview.
Rectangle {
    id: preview
    required property var theme
    readonly property bool barAtBottom: WidgetPrefs.values.barEdge === "bottom"
    implicitWidth: 278
    implicitHeight: 148
    color: theme.color
    border.color: theme.line
    clip: true

    function replay() { if (visible) sample.replay() }
    Connections {
        target: WidgetPrefs
        function onPanelEffectChanged() { Qt.callLater(preview.replay) }
        function onPanelSpeedChanged() { Qt.callLater(preview.replay) }
        function onPanelShadeChanged() { Qt.callLater(preview.replay) }
    }
    component Caption: Text {
        textFormat: Text.PlainText
        font.family: preview.theme.mono
        font.pixelSize: 11
        color: preview.theme.ink
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    Rectangle {
        id: bar
        x: 1
        y: preview.barAtBottom ? parent.height-height-1 : 1
        width: parent.width-2
        height: 22
        color: "black"
        Caption {
            x: 9
            anchors.verticalCenter: parent.verticalCenter
            text: "[1]  [2]"
            color: "#d4d4d4"
        }
        Caption {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: "▂▄▆█   12:45"
            color: "#d4d4d4"
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: preview.barAtBottom ? 1 : bar.height+1
        anchors.bottomMargin: preview.barAtBottom ? bar.height+1 : 1
        anchors.leftMargin: 1
        anchors.rightMargin: 1
        visible: WidgetPrefs.panelShade > 0
        color: "black"
        opacity: sample.progress * WidgetPrefs.panelShade
    }
    PanelEntrance {
        id: sample
        objectName: "panelSample"
        requested: preview.visible
        effectInk: preview.theme.accent
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: preview.barAtBottom ? parent.height-height-bar.height-11 : bar.height+11
        width: Math.min(222, parent.width-20)
        height: 102
        color: preview.theme.surface
        border.color: preview.theme.line

        Caption {
            x: 12; y: 8
            text: WidgetPrefs.label("СЕТИ WI-FI", "WI-FI NETWORKS")
            color: preview.theme.accent
            font.bold: true
            font.letterSpacing: 1
        }
        Rectangle {
            x: 12; y: 31
            width: parent.width - 24; height: 1
            color: preview.theme.line
        }
        Repeater {
            model: ["Revelation", WidgetPrefs.label("Гостевая", "Guest")]
            Item {
                id: network
                required property string modelData
                required property int index
                x: 12; y: 39 + index*28
                width: parent.width - 24; height: 22
                Caption {
                    anchors.verticalCenter: parent.verticalCenter
                    text: network.index ? "▂▄▆" : "▂▄▆█"
                    color: network.index ? preview.theme.muted : preview.theme.accent
                }
                Caption {
                    x: 40
                    width: parent.width - 80
                    anchors.verticalCenter: parent.verticalCenter
                    text: network.modelData
                }
                Caption {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: network.index ? "63%" : "94%"
                    color: preview.theme.muted
                }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: WidgetPrefs.panelEffect !== "none"
        cursorShape: Qt.PointingHandCursor
        onClicked: preview.replay()
    }
}
