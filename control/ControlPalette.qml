import QtQuick
import Quickshell
import Quickshell.Io

// Follow the same two palette files as the shell without starting Wallpaper
// (Control can run even before the user profile has been installed).
QtObject {
    id: colors
    readonly property WalPalette wal: WalPalette { custom: false }
    readonly property FileView preset: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/wallpaper-preset"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: colors.wal.custom = text().trim().startsWith("custom:")
        onLoadFailed: colors.wal.custom = false
    }
    readonly property color background: WidgetPrefs.tone(wal.scheme?.special.background ?? "#081020")
    readonly property color foreground: WidgetPrefs.tone(wal.scheme?.special.foreground ?? "#c9d1db")
    readonly property color paletteAccent: wal.scheme?.colors.color4 ?? "#4fa3ae"
    readonly property color rawAccent: WidgetPrefs.tone(WidgetPrefs.accent || paletteAccent)
    readonly property color ink: readable(foreground, background, 7)
    readonly property color accent: readable(rawAccent, background, 4.5)
    readonly property color surface: wal.blend(background, ink, 0.06)
    readonly property color muted: readable(wal.blend(background, ink, 0.75), surface, 4.5)
    readonly property color line: wal.blend(background, accent, 0.35)
    readonly property color hover: wal.blend(surface, accent, 0.16)

    function luminance(value) {
        function linear(c) {
            return c <= 0.04045 ? c/12.92 : Math.pow((c+0.055)/1.055, 2.4)
        }
        return 0.2126*linear(value.r) + 0.7152*linear(value.g) + 0.0722*linear(value.b)
    }
    // Only adjust a low-contrast color. Keep the original wallpaper and the
    // saved palette untouched, including manual accent overrides.
    function readable(value, base, minimum) {
        const bg = luminance(base) + 0.05
        const end = bg < Math.sqrt(0.0525) ? Qt.rgba(1,1,1,1) : Qt.rgba(0,0,0,1)
        for (let i=0; i<20; ++i) {
            const color = i ? wal.blend(value,end,i/20) : value
            const fg = luminance(color) + 0.05
            if (Math.max(fg/bg,bg/fg) >= minimum) return color
        }
        return end
    }
}
