pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "PanelCatalog.js" as Catalog

ColumnLayout {
    id: editor
    required property var theme
    objectName: "jump-panels"
    spacing: 8

    property string panelKey: "power"
    readonly property var definition: Catalog.panels[panelKey]
    readonly property var config: Catalog.layout(panelKey,WidgetPrefs.values.panelContents?.[panelKey])
    readonly property int stride: config.compact ? 38 : 45
    property int dragging: -1
    property int target: -1
    property real shift: 0
    onPanelKeyChanged: cancelDrag()

    function cancelDrag() {
        dragging = -1
        target = -1
        shift = 0
    }
    function store(next) {
        const panels = Object.assign({},WidgetPrefs.values.panelContents)
        if (next) panels[panelKey] = Catalog.layout(panelKey,next)
        else delete panels[panelKey]
        WidgetPrefs.save("panelContents",panels)
    }
    function move(key,to) {
        const next = Catalog.move(config,key,to)
        if (next !== config) store(next)
    }
    function toggle(key) {
        if (definition.slice(1).find(row => row[0] === key)?.[3]) return
        const hidden = config.hidden.filter(id => id !== key)
        if (Catalog.shown(config,key)) hidden.push(key)
        store(Object.assign({},config,{hidden}))
    }

    component Label: PageLabel { theme: editor.theme }
    component Action: PageAction {
        theme: editor.theme
        leftPadding: 10
        rightPadding: 10
        topPadding: 5
        bottomPadding: 5
    }

    Flow {
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: Object.keys(Catalog.panels)
            Action {
                required property string modelData
                objectName: "editPanel-" + modelData
                text: WidgetPrefs.label(...Catalog.panels[modelData][0])
                marked: editor.panelKey === modelData
                onClicked: editor.panelKey = modelData
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            font.bold: true
            elide: Text.ElideRight
            color: editor.theme.accent
            text: WidgetPrefs.label(...editor.definition[0]) + "  /  "
                + (editor.config.order.length-editor.config.hidden.length) + " · " + editor.config.order.length
        }
        OptionCheck {
            theme: editor.theme
            visible: editor.panelKey !== "actions"
            Layout.fillWidth: false
            text: WidgetPrefs.label("Компактно","Compact")
            checked: editor.config.compact
            onClicked: editor.store(Object.assign({},editor.config,{compact:checked}))
        }
        Action {
            objectName: "resetPanel"
            text: WidgetPrefs.label("Сбросить панель","Reset panel")
            onClicked: editor.store(null)
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: editor.stride * editor.config.order.length + 12
        color: editor.theme.surface
        border.color: editor.theme.line
        Item {
            id: canvas
            anchors.fill: parent
            anchors.margins: 6
            Repeater {
                model: editor.config.order.length
                Rectangle {
                    id: block
                    required property int index
                    readonly property string key: editor.config.order[index] || ""
                    readonly property var dataRow: editor.definition.slice(1).find(row => row[0] === key) || []
                    readonly property bool shown: Catalog.shown(editor.config,key)
                    readonly property bool held: editor.dragging === index
                    readonly property int position: {
                        const from = editor.dragging, to = editor.target
                        if (from < 0) return index
                        if (index > from && index <= to) return index-1
                        if (index < from && index >= to) return index+1
                        return index
                    }
                    objectName: "block-" + key
                    width: canvas.width
                    height: editor.stride-4
                    z: held ? 1 : 0
                    y: held ? index*editor.stride+editor.shift : position*editor.stride
                    Behavior on y {
                        enabled: editor.dragging >= 0 && !block.held && WidgetPrefs.panelAnimations && !WidgetPrefs.savingPower
                        NumberAnimation { duration: 85; easing.type: Easing.OutQuad }
                    }
                    color: held || handle.containsMouse ? editor.theme.hoverColor : editor.theme.color
                    border.color: held ? editor.theme.accent : editor.theme.line

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 6
                        spacing: 5
                        Label {
                            text: "⠿"
                            font.pixelSize: 19
                            color: block.held ? editor.theme.accent : editor.theme.muted
                        }
                        Label {
                            Layout.fillWidth: true
                            text: WidgetPrefs.label(block.dataRow[1] || "",block.dataRow[2] || "")
                            elide: Text.ElideRight
                            color: block.shown ? editor.theme.ink : editor.theme.muted
                            font.strikeout: !block.shown
                        }
                        Action {
                            id: up
                            text: "↑"
                            Accessible.name: WidgetPrefs.label("Поднять","Move up")
                            enabled: block.index > 0
                            onClicked: editor.move(block.key,block.index-1)
                        }
                        Action {
                            text: "↓"
                            Accessible.name: WidgetPrefs.label("Опустить","Move down")
                            enabled: block.index+1 < editor.config.order.length
                            onClicked: editor.move(block.key,block.index+1)
                        }
                        Action {
                            Layout.preferredWidth: 102
                            objectName: "toggle-" + block.key
                            enabled: !block.dataRow[3]
                            marked: !block.shown
                            text: block.dataRow[3] ? WidgetPrefs.label("Основной","Required")
                                : block.shown ? WidgetPrefs.label("Скрыть","Hide") : WidgetPrefs.label("Показать","Show")
                            onClicked: editor.toggle(block.key)
                        }
                    }
                    MouseArea {
                        id: handle
                        objectName: "handle-" + block.key
                        width: up.x
                        height: parent.height
                        preventStealing: true
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property real startY: 0
                        onPressed: mouse => {
                            startY = mapToItem(canvas,mouse.x,mouse.y).y
                            editor.dragging = block.index
                            editor.target = block.index
                        }
                        onPositionChanged: mouse => {
                            if (!pressed || !block.held) return
                            const y = mapToItem(canvas,mouse.x,mouse.y).y-startY
                            editor.shift = Math.max(-block.index*editor.stride,
                                Math.min((editor.config.order.length-1-block.index)*editor.stride,y))
                            editor.target = block.index+Math.round(editor.shift/editor.stride)
                        }
                        onCanceled: editor.cancelDrag()
                        onReleased: {
                            const to = editor.target
                            editor.cancelDrag()
                            editor.move(block.key,to)
                        }
                    }
                }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: editor.theme.muted
        text: WidgetPrefs.label("Тяни блок за название или используй стрелки. Некоторые блоки появляются только при наличии данных.",
                                "Drag a block by its name or use the arrows. Some blocks only appear when they have data.")
    }
}
