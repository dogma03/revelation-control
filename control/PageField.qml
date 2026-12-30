pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C

C.TextField {
    required property var theme
    font.family: WidgetPrefs.asciiFont
    font.pixelSize: 13
    color: theme.ink
    padding: 8
    selectByMouse: true
    placeholderTextColor: theme.muted
    selectionColor: theme.accent
    selectedTextColor: theme.color
    background: Rectangle { color: theme.surface; border.color: parent.activeFocus ? theme.accent : theme.line }
}
