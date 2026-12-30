import QtQuick

Item {
    id: mark
    required property color ink
    required property string style
    required property int stroke
    readonly property bool plus: style === "cross"
    readonly property int offset: plus ? 5 : 0
    implicitWidth: 23
    implicitHeight: 23
    visible: !!style
    Rectangle { y: mark.offset; width: mark.width; height: mark.stroke; color: mark.ink }
    Rectangle { x: mark.offset; width: mark.stroke; height: mark.height; color: mark.ink }
    Rectangle {
        visible: !mark.plus
        x: 6; y: 6; width: 3; height: 3
        color: mark.ink
    }
}
