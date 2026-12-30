pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C

ColumnLayout {
    id: board
    required property var theme
    required property var mapped
    required property string selected
    signal chosen(string code)
    spacing: 4
    readonly property var rows: [
        ["Escape|Esc","F1","F2","F3","F4","F5","F6","F7","F8","F9","F10","F11","F12","Print|Prt","Pause|II"],
        ["grave|~","1","2","3","4","5","6","7","8","9","0","minus|-","equal|+","BackSpace|⌫|2"],
        ["Tab|Tab|1.6","Q","W","E","R","T","Y","U","I","O","P","bracketleft|[","bracketright|]","backslash|\\|1.4"],
        ["Caps_Lock|Caps|1.9","A","S","D","F","G","H","J","K","L","semicolon|;","apostrophe|'","Return|Enter|2.1"],
        ["Shift_L|Shift|2.4","Z","X","C","V","B","N","M","comma|,","period|.","slash|/","Shift_R|Shift|1.6","Up|↑"],
        ["Control_L|Ctrl|1.4","Super_L|Super|1.6","Alt_L|Alt|1.3","space|␣|5","Alt_R|Alt|1.3","Control_R|Ctrl|1.4","Left|←","Down|↓","Right|→"],
        ["Insert|Ins","Delete|Del","Home","End","Prior|Pg↑","Next|Pg↓","XF86AudioMute|M","XF86AudioLowerVolume|V−",
         "XF86AudioRaiseVolume|V+","XF86AudioPrev|◀","XF86AudioPlay|▶Ⅱ","XF86AudioNext|▶","XF86MonBrightnessDown|☀−","XF86MonBrightnessUp|☀+"]
    ]
    Repeater {
        model: board.rows
        Row {
            id: row
            required property var modelData
            Layout.fillWidth: true
            spacing: 4
            readonly property var keys: modelData.map(v => v.split("|"))
            readonly property real unit: Math.max(1, (width-spacing*(keys.length-1)) /
                keys.reduce((sum,v) => sum+Number(v[2] || 1),0))
            Repeater {
                model: row.keys
                C.Button {
                    id: keycap
                    required property var modelData
                    readonly property string code: modelData[0]
                    readonly property bool picked: board.selected === code
                    readonly property var assigned: board.mapped[code] || []
                    objectName: "key-" + code
                    Accessible.name: code
                    text: modelData[1] || code
                    width: Math.floor(row.unit * Number(modelData[2] || 1))
                    height: board.width < 540 ? 26 : 32
                    padding: 0
                    onClicked: board.chosen(code)
                    C.ToolTip.visible: hovered
                    C.ToolTip.delay: 350
                    C.ToolTip.text: [code].concat(assigned.map(item=>item.label)).join("\n")
                    background: Rectangle {
                        color: keycap.picked ? board.theme.accent : keycap.hovered || keycap.assigned.length ? board.theme.hoverColor : board.theme.surface
                        border.color: keycap.visualFocus ? board.theme.ink : keycap.assigned.length ? board.theme.accent : board.theme.line
                    }
                    contentItem: PageLabel {
                        theme: board.theme
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: board.width < 540 ? 10 : 12
                        minimumPixelSize: 7
                        fontSizeMode: Text.HorizontalFit
                        text: keycap.text
                        color: keycap.picked ? board.theme.color : keycap.assigned.length ? board.theme.accent : board.theme.muted
                    }
                }
            }
        }
    }
}
