pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    required property var theme
    property bool retain: false
    spacing: 12

    // ScrollView clips its children without changing Item.visible. Read the
    // positions along the layout chain so resizing or expanding a section
    // updates the result even if contentY hasn't changed.
    function inView(item) {
        if (!visible || !theme.visible || theme.minimized || !item.visible) return false
        const view = theme.viewport
        if (!view || view.height <= 0 || item.height <= 0) return false
        let top = 0, node = item
        while (node && node !== view.contentItem) {
            top += node.y
            node = node.parent
        }
        return !!node && top + item.height > view.contentY && top < view.contentY + view.height
    }
}
