pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C

C.ComboBox {
    id: box
    required property var theme
    property bool compact: false
    implicitWidth: compact ? 160 : 170
    implicitHeight: compact ? 32 : 34
    font.family: theme.mono
    font.pixelSize: 13
    palette.button: theme.surface
    palette.window: theme.surface
    palette.base: theme.surface
    palette.text: theme.ink
    palette.windowText: theme.ink
    palette.buttonText: theme.ink
    palette.highlight: theme.accent
    palette.highlightedText: theme.color
    leftPadding: 10
    rightPadding: compact ? 24 : 26
    opacity: enabled || compact ? 1 : 0.55
    contentItem: PageLabel { theme: box.theme; text: box.displayText; elide: Text.ElideRight }
    indicator: PageLabel { theme: box.theme; x: box.width-width-11; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: theme.accent }
    background: Rectangle { color: box.theme.surface; border.color: box.activeFocus || box.hovered ? box.theme.accent : box.theme.line }
}
