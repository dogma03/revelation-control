pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

// Identical in the greeter and the session. Use public model descriptors
// only. The optional installation seed is a decoration, never a device ID.
Text {
    id: mark
    property int cell: 11
    property string face: "DejaVu Sans Mono"
    color: "#a4a8b2"
    textFormat: Text.PlainText
    font.family: face
    font.pixelSize: cell
    font.kerning: false
    lineHeightMode: Text.FixedHeight
    lineHeight: cell
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    wrapMode: Text.NoWrap
    Accessible.ignored: true

    component Descriptor: FileView {
        printErrors: false
        watchChanges: false
        property string value: ""
        onLoaded: value = text().trim().slice(0,96)
        onLoadFailed: value = ""
    }
    Descriptor { id: board; path: "/sys/class/dmi/id/board_name" }
    Descriptor { id: model; path: "/sys/class/dmi/id/product_name" }
    Descriptor { id: cores; path: "/sys/devices/system/cpu/present" }
    Descriptor { id: seed; path: "/usr/local/share/kiroshi-greeter/mark-seed" }

    function emblem(description) {
        let state = 5381
        for (let i = 0; i < description.length; ++i)
            state = ((state * 33) ^ description.charCodeAt(i)) >>> 0
        function pick(variants) {
            state = (state * 1664525 + 1013904223) >>> 0
            return variants[(state >>> 16) % variants.length]
        }
        const reflect = {"▐":"▌","▌":"▐","╱":"╲","╲":"╱","├":"┤","└":"┘","┌":"┐","▖":"▗","▛":"▜","▙":"▟"}
        const bands = [
            ["      ▄", "   ▄  ▀", "  ░ ▄▄▀", "     ▄▌"],
            ["  ▀▄▄ ▀", "  ░▀█▄ ", "   └─╲ ", "  ▄ ▀▌ "],
            ["▀▀█▄▄  ", "▀▄ ▀▀▀▄", " ▄██▄▀ ", " ▀▀▄  ▄"],
            [" ░ ▀██▄", "  ▀▄ ▀█", " ▖ ▀▄▄ ", " ▄██▙ ▀"],
            ["  ──├─ ", "▄ ░ ▀▐ ", "  ▄ █▀ ", "─┌───▀ "],
            ["  ▄█▀ ▄", " ▄▄▀  ░", "  ▐▀▄ ▀", "  ░ ▄█▀"],
            [" ▀▀ ▄█▀", "    ▀▄ ", "  ▄▀▀ ▄", "  └─╱  "],
            ["    ▀ ▄", "  ▄▀  ▐", "   ▀▄ ▄", "     ▄▀"],
            ["       ", "     ▀ ", "     ░ ", "      ▀"]
        ]
        const iris = pick(["▓","█","▒","▌"])
        const core = [" ▀▄ ▄▄▄ ","  ▐█▀  ▀","▄█▀ ▄██▄","█  ▐█  ▀","▌ ▄█  "+iris+iris,
                      "█  ▐█  ▄","▀█▄ ▀██▀","  ▐█▄  ▄"," ▄▀ ▀▀▀ "]
        const axis = ["▄","▀","█"," ","█"," ","█","▄","▀"]
        return bands.map((options,i) => {
            const left = pick(options) + core[i]
            return left + axis[i] + left.split("").reverse().map(c => reflect[c] || c).join("")
        }).join("\n")
    }
    text: emblem([board.value,model.value,cores.value,seed.value].join("|"))
}
