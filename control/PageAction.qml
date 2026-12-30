pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C

C.Button {
    id: button
    required property var theme
    property bool marked: checkable && checked
    leftPadding: 14; rightPadding: 14; topPadding: 8; bottomPadding: 8
    opacity: enabled ? 1 : 0.52
    contentItem: Text {
        font.family: button.theme.mono
        font.pixelSize: 13
        textFormat: Text.PlainText
        text: button.text
        elide: Text.ElideRight
        color: button.marked ? button.theme.color : button.theme.ink
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        font.bold: button.marked
    }
    background: Rectangle {
        color: button.marked ? button.theme.accent : button.hovered ? button.theme.hoverColor : button.theme.surface
        border.color: button.visualFocus ? button.theme.ink : button.marked ? button.theme.accent : button.theme.line
    }
}
