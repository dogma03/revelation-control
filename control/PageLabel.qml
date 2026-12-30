pragma ComponentBehavior: Bound
import QtQuick

Text {
    required property var theme
    font.family: theme.mono
    font.pixelSize: 13
    color: theme.ink
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
}
