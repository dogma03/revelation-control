pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Rectangle {
    id: scene
    color: "black"
    clip: true
    property bool animated: true
    property bool paused: false
    property real speed: 1
    property string face: "DejaVu Sans Mono"
    property var grid: null
    readonly property bool ready: !!grid
    readonly property bool failed: file.failed
    readonly property string ramp: " .,:;!+*ox%#@▓▉█"
    readonly property int steps: 120
    property real elapsed: 0
    readonly property int goal: animated ? Math.min(steps,1+Math.floor(elapsed/50)) : steps
    readonly property real aspect: grid ? grid.cols*0.6/grid.rows : 1
    readonly property real pitch: grid ? Math.min(width/(grid.cols*0.6),height/grid.rows) : 1

    function decode(raw) {
        if (raw.length > 360000) return null
        let data
        try { data = JSON.parse(raw) } catch(e) { return null }
        if (data?.version !== 1 || !Number.isInteger(data.cols) || !Number.isInteger(data.rows)
            || data.cols < 1 || data.cols > 320 || data.rows < 1 || data.rows > 160
            || typeof data.cells !== "string" || data.cells.length !== data.cols * data.rows * 7
            || /[^0-9a-f]/.test(data.cells)) return null

        // Scatter the edge of a wave expanding from the centre. Each cell
        // is drawn only once per cycle. No photograph is used as a layer.
        const batches = Array.from({length:steps}, () => [])
        let count = 0
        for (let i = 0; i < data.cols*data.rows; ++i) {
            if (data.cells[i*7] === "0") continue
            const x = 2*(i%data.cols+0.5)/data.cols-1
            const y = 2*(Math.floor(i/data.cols)+0.5)/data.rows-1
            const noise = ((Math.imul(i+43,1103515245) >>> 12) & 1023) / 1024
            const distance = Math.sqrt((x*x+y*y)*0.5)
            const step = Math.min(steps-1,Math.floor((0.77*distance+0.23*noise)*steps))
            batches[step].push(i)
            ++count
        }
        data.batches = batches
        return count ? data : null
    }
    function replay() {
        elapsed = 0
        drawing.invalidate()
    }
    function reload() { file.reload() }

    FileView {
        id: file
        property bool failed: false
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/saver-photo.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: {
            scene.grid = null
            failed = true
        }
        onLoaded: {
            scene.grid = scene.decode(text())
            failed = !scene.grid
            scene.replay()
        }
    }

    Timer {
        id: timer
        property double previous: 0
        running: scene.visible && scene.ready && scene.animated && !scene.paused
        interval: 50
        repeat: true
        onRunningChanged: previous = Date.now()
        onTriggered: {
            const now = Date.now()
            const delta = Math.max(0,Math.min(180,now-previous))
            previous = now
            if (scene.elapsed >= 11500) scene.replay()
            else scene.elapsed += delta * scene.speed
        }
    }
    onFaceChanged: drawing.invalidate()
    onGoalChanged: if (ready) drawing.requestPaint()
    Canvas {
        id: drawing
        anchors.fill: parent
        visible: scene.ready
        opacity: scene.animated ? Math.min(1,Math.max(0,(11500-scene.elapsed)/1100)) : 1
        property int completed: 0
        readonly property real dpr: Screen.devicePixelRatio || 1
        function invalidate() {
            completed = 0
            if (visible && available) requestPaint()
        }
        onAvailableChanged: invalidate()
        onVisibleChanged: invalidate()
        onWidthChanged: invalidate()
        onHeightChanged: invalidate()
        onDprChanged: invalidate()
        onPaint: {
            if (!visible || !scene.ready || width < 2 || height < 2) return
            const grid = scene.grid, goal = scene.goal
            const ctx = getContext("2d")
            ctx.resetTransform()
            ctx.scale(1/dpr,1/dpr)
            if (completed > goal) completed = 0
            if (completed === 0) {
                ctx.fillStyle = "#000000"
                ctx.fillRect(0,0,Math.ceil(width*dpr),Math.ceil(height*dpr))
            }
            const ch = scene.pitch*dpr, cw = ch*0.6
            const x0 = (width*dpr-grid.cols*cw)/2, y0 = (height*dpr-grid.rows*ch)/2
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            ctx.font = Math.max(1,Math.round(ch)) + "px '" + scene.face + "', monospace"
            for (let step = completed; step < goal; ++step) {
                for (const i of grid.batches[step]) {
                    const offset = 7*i
                    ctx.fillStyle = "#" + grid.cells.slice(offset+1,offset+7)
                    ctx.fillText(scene.ramp[parseInt(grid.cells[offset],16)],
                        Math.round(x0+(i%grid.cols+0.5)*cw),
                        Math.round(y0+(Math.floor(i/grid.cols)+0.5)*ch))
                }
            }
            completed = goal
        }
    }
}
