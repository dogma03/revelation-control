pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C

C.CheckBox {
    required property var theme
    id: check
    Layout.fillWidth: true
    padding: 6
    spacing: 8
    opacity: enabled ? 1 : 0.52
    indicator: Rectangle {
        implicitWidth: 16
        implicitHeight: 16
        x: check.leftPadding
        anchors.verticalCenter: parent.verticalCenter
        color: check.checked ? check.theme.accent : check.theme.surface
        border.color: check.visualFocus ? check.theme.ink : check.hovered || check.checked ? check.theme.accent : check.theme.line
        PageLabel {
            theme: check.theme
            anchors.centerIn: parent
            visible: check.checked
            text: "✓"
            color: check.theme.color
        }
    }
    contentItem: PageLabel {
        theme: check.theme
        leftPadding: check.indicator.width + check.spacing
        text: check.text
        wrapMode: Text.Wrap
    }
}
