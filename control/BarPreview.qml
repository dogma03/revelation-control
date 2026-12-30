pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts

ColumnLayout {
    id: editor
    objectName: "barPreview"
    required property color accent
    required property color ink
    required property color surface
    required property color line
    required property color hoverColor
    required property color backgroundColor
    required property color muted
    property string mouseLabel: "—"
    property string dragKey: ""
    property string selectedKey: ""
    signal moduleChosen(string key)
    property point pointer
    property int targetZone: -1
    property int targetIndex: -1
    readonly property int chipHeight: WidgetPrefs.barStyle === "compact" ? 22 : WidgetPrefs.barStyle === "spacious" ? 36 : 28
    readonly property var labels: ({
        mouseBattery:mouseLabel, timer:"T−05:00", privacy:WidgetPrefs.label("[МИК]", "[MIC]"), updates:"↑3", brand:"REVELATION", tags:"[1]", title:WidgetPrefs.label("Окно", "Window"), media:"♫",
        volume:"◖))", mic:WidgetPrefs.label("мик","mic"), cpu:WidgetPrefs.label("ЦП","CPU"),
        mem:WidgetPrefs.label("ОЗУ","RAM"), battery:"78%", tray:"⋯", layout:"EN", wifi:"\uf1eb",
        bluetooth:"\uf293", notifications:"\uf0f3", clock:"12:45", wallpaper:"▦", power:"⏻", cursor:"█"
    })

    FontMetrics {
        id: tokenFont
        font.family: WidgetPrefs.interfaceFont
        font.pixelSize: 12
    }
    component MouseSample: MouseBatteryLabel {
        text: editor.mouseLabel
        color: editor.ink
        font: tokenFont.font
    }
    MouseSample { id: mouseSize; visible: false }
    // Keep the default bar on one line at the normal Control window width.
    // Flow can still wrap in very narrow windows or with a wide user font.
    readonly property bool tight: width < 900
    // Zone sizing and the chips must use the same metrics, including the
    // first layout pass when opening the page or changing the font.
    readonly property var tokenWidths: {
        const widths = {}
        if (tokenFont.font.pixelSize > 0) {
            for (const key of Object.keys(labels)) {
                const caption = WidgetPrefs.barSymbol(key, labels[key])
                const size = key === "mouseBattery" ? mouseSize.implicitWidth : tokenFont.advanceWidth(caption)
                widths[key] = Math.max(22, Math.ceil(size) + (tight ? 6 : 9))
            }
        }
        return widths
    }
    function tokenWidth(key) { return tokenWidths[key] || 22 }

    function aim(point) {
        pointer = point
        targetZone = -1
        targetIndex = -1
        for (const zone of [left, middle, right, hidden]) {
            if (!zone) continue
            const local = zone.mapFromItem(editor, point)
            if (!zone.contains(local)) continue
            targetZone = zone.zoneIndex
            targetIndex = zone.insertionIndex(local)
            return
        }
    }
    function cancelDrag() {
        dragKey = ""
        targetZone = -1
        targetIndex = -1
    }

    component Zone: Rectangle {
        id: zone
        required property int zoneIndex
        objectName: "bar-zone-" + zoneIndex
        readonly property var keys: WidgetPrefs.barGroups[zoneIndex]
        readonly property int inset: zoneIndex === 3 ? 5 : 2
        readonly property real rowWidth: keys.reduce((width, key) => width + editor.tokenWidth(key), 0)
            + Math.max(0, keys.length - 1) * chips.spacing
        readonly property bool targeted: editor.targetZone === zoneIndex
        implicitHeight: title.height + Math.max(editor.chipHeight, chips.implicitHeight) + 12
        color: targeted ? editor.hoverColor : "transparent"
        radius: 0
        function insertionIndex(local) {
            const p = chips.mapFromItem(zone, local)
            for (let i = 0; i < tokens.count; i++) {
                const chip = tokens.itemAt(i)
                if (chip && (p.y < chip.y || (p.y < chip.y + chip.height && p.x < chip.x + chip.width / 2))) return i
            }
            return tokens.count
        }
        Text {
            id: title
            x: zone.zoneIndex === 2 ? parent.width - width - zone.inset : zone.zoneIndex === 1 ? (parent.width - width) / 2 : zone.inset
            y: 2
            text: WidgetPrefs.barZones[zone.zoneIndex]
            color: zone.targeted ? editor.accent : editor.muted
            font.pixelSize: 11
        }
        Flow {
            id: chips
            x: zone.zoneIndex === 2 ? parent.width - width - zone.inset
                : zone.zoneIndex === 1 ? (parent.width - width) / 2 : zone.inset
            y: title.height + 6
            width: Math.min(Math.max(1, parent.width - 2 * zone.inset), Math.max(1, zone.rowWidth))
            spacing: editor.tight ? 2 : 3
            Repeater {
                id: tokens
                model: zone.keys
                Rectangle {
                    id: chip
                    required property string modelData
                    required property int index
                    objectName: "module-" + modelData
                    width: Math.min(chips.width, editor.tokenWidth(modelData))
                    height: editor.chipHeight
                    radius: 0
                    color: mouse.containsMouse ? editor.hoverColor : editor.surface
                    border.width: editor.selectedKey === modelData ? 1 : 0
                    border.color: editor.accent
                    opacity: editor.dragKey === modelData ? 0.4 :
                        WidgetPrefs.minimalBar && zone.zoneIndex < 3 && !WidgetPrefs.conditional(modelData) && !["layout","notifications","clock","power","timer","privacy"].includes(modelData) ? 0.55 : 1
                    Text {
                        id: glyph
                        visible: chip.modelData !== "mouseBattery"
                        anchors.centerIn: parent
                        text: WidgetPrefs.barSymbol(chip.modelData,editor.labels[chip.modelData])
                        color: editor.ink
                        font.family: ["wifi", "notifications", "bluetooth", "power", "wallpaper"].includes(chip.modelData)
                            ? WidgetPrefs.defaultFont : tokenFont.font.family
                        font.pixelSize: tokenFont.font.pixelSize
                    }
                    Loader {
                        anchors.centerIn: parent
                        active: chip.modelData === "mouseBattery"
                        sourceComponent: MouseSample { objectName: "mouseBatterySample" }
                    }
                    Rectangle {
                        x: -2; width: 2; height: parent.height
                        visible: zone.targeted && editor.targetIndex === chip.index
                        color: editor.accent
                    }
                    Rectangle {
                        x: parent.width; width: 2; height: parent.height
                        visible: zone.targeted && editor.targetIndex === tokens.count && chip.index === tokens.count - 1
                        color: editor.accent
                    }
                    C.ToolTip.visible: mouse.containsMouse && !mouse.pressed && !editor.dragKey
                    C.ToolTip.delay: 350
                    C.ToolTip.text: WidgetPrefs.barNames[modelData]
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property point origin
                        onPressed: e => { origin = mapToItem(editor, e.x, e.y) }
                        onPositionChanged: e => {
                            if (!pressed) return
                            const p = mapToItem(editor, e.x, e.y)
                            if (!editor.dragKey && Math.hypot(p.x - origin.x, p.y - origin.y) < Qt.styleHints.startDragDistance) return
                            editor.dragKey = chip.modelData
                            editor.aim(p)
                        }
                        onCanceled: editor.cancelDrag()
                        onReleased: e => {
                            if (!editor.dragKey) {
                                if (containsMouse) editor.moduleChosen(chip.modelData)
                                return
                            }
                            editor.aim(mapToItem(editor, e.x, e.y))
                            const key = editor.dragKey, to = editor.targetZone, index = editor.targetIndex
                            editor.cancelDrag()
                            if (to >= 0) WidgetPrefs.placeModule(key, to, index)
                        }
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: editor.muted
        text: WidgetPrefs.label("Перетащи элемент на бар или в область «Скрыто».", "Drag a module onto the bar or into Hidden.")
    }
    Rectangle {
        id: screenPreview
        Layout.fillWidth: true
        implicitHeight: strip.implicitHeight + 40
        color: editor.surface
        border.color: editor.line
        radius: 0
        Rectangle {
            id: strip
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: WidgetPrefs.values.barEdge === "bottom" ? undefined : parent.top
            anchors.bottom: WidgetPrefs.values.barEdge === "bottom" ? parent.bottom : undefined
            anchors.margins: WidgetPrefs.barFrame === "rounded" ? 5 : 1
            implicitHeight: barRow.implicitHeight + 4
            color: "black"
            radius: WidgetPrefs.barFrame === "rounded" ? 14 : 0
            border.width: WidgetPrefs.barFrame === "flat" ? 0 : 1
            border.color: editor.accent
            Item {
                id: barRow
                anchors.fill: parent
                anchors.margins: 1
                implicitHeight: Math.max(left.implicitHeight, middle.implicitHeight, right.implicitHeight)

                // Reserve the real width of each group; keep the middle on the
                // centerline whenever both side groups fit next to it.
                readonly property real leftNeed: Math.max(50, left.rowWidth + 4)
                readonly property real midNeed: Math.max(50, middle.rowWidth + 4)
                readonly property real rightNeed: Math.max(50, right.rowWidth + 4)
                readonly property real total: leftNeed + midNeed + rightNeed
                readonly property real midWidth: total <= width ? midNeed : width * midNeed / total
                readonly property real midX: total <= width
                    ? Math.max(leftNeed, Math.min((width - midWidth) / 2, width - rightNeed - midWidth))
                    : width * leftNeed / total
                Zone {
                    id: left
                    zoneIndex: 0
                    anchors.left: parent.left
                    width: barRow.midX
                    height: parent.height
                }
                Zone {
                    id: middle
                    zoneIndex: 1
                    x: barRow.midX
                    width: barRow.midWidth
                    height: parent.height
                }
                Zone {
                    id: right
                    zoneIndex: 2
                    anchors.left: middle.right
                    anchors.right: parent.right
                    height: parent.height
                }
            }
        }
    }
    Zone {
        id: hidden
        objectName: "hiddenZone"
        zoneIndex: 3
        Layout.fillWidth: true
        border.color: targeted ? editor.accent : editor.line
        border.width: 1
    }
    Rectangle {
        parent: screenPreview
        z: 5
        visible: !!editor.dragKey
        readonly property point pos: screenPreview.mapFromItem(editor, editor.pointer)
        x: pos.x + 10; y: pos.y - height - 3
        width: caption.implicitWidth + 16; height: 24
        radius: 0; color: editor.accent
        Text { id: caption; font.family: tokenFont.font.family; anchors.centerIn: parent; text: WidgetPrefs.barNames[editor.dragKey] || ""; color: editor.backgroundColor }
    }
}
