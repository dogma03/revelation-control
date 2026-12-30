import QtQuick

// Keep one footprint for the ASCII and plain versions in the bar and editor.
Item {
    id: badge
    objectName: "mouseBatteryLabel"
    required property string text
    required property color color
    property alias font: value.font
    implicitWidth: mark.width + 3 + value.implicitWidth
    implicitHeight: Math.max(mark.height, value.implicitHeight)
    Accessible.role: Accessible.Button
    Accessible.name: WidgetPrefs.label("Заряд мыши", "Mouse battery") + " VXE R1 SE+ " + text

    Item {
        id: mark
        anchors.verticalCenter: parent.verticalCenter
        width: 10
        height: 13
        Text {
            objectName: "mouseAscii"
            anchors.centerIn: parent
            visible: WidgetPrefs.asciiShell
            text: "╭┬╮\n├┴┤\n╰─╯"
            textFormat: Text.PlainText
            font.family: WidgetPrefs.asciiFont
            font.pixelSize: 7
            font.kerning: false
            font.preferShaping: false
            lineHeightMode: Text.FixedHeight
            lineHeight: 6
            color: badge.color
            Accessible.ignored: true
        }
        Rectangle {
            objectName: "mouseOutline"
            anchors.fill: parent
            visible: !WidgetPrefs.asciiShell
            radius: 5
            color: "transparent"
            border.color: badge.color
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                width: 2
                height: 3
                radius: 1
                color: badge.color
            }
        }
    }
    Text {
        id: value
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        font.family: WidgetPrefs.interfaceFont
        font.pixelSize: 12
        color: badge.color
        text: badge.text
    }
}
