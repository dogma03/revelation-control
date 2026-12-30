import QtQuick
import QtTest
import "../control/AsciiArt.js" as Art

TestCase {
    name: "AsciiWidgets"

    function render(w,h,drawFrame) {
        const g = Art.grid(w,h)
        g.clear()
        drawFrame(g)
        compare(g.glyph.length,w*h)
        let frame = ""
        for (let i=0; i<w*h; ++i) {
            const ch = g.glyph[i]
            if (!ch) continue
            compare(ch.length,1)
            verify(g.tone[i] >= 1 && g.tone[i] <= 4)
            frame += i + ch + g.tone[i]
        }
        verify(frame.length>10)
        g.clear()
        verify(g.glyph.every(ch => !ch))
        return frame
    }

    function test_scenes_data() {
        return [
            {tag:"sparse",w:18,h:8,ramp:"01#"},
            {tag:"card",w:40,h:10,ramp:"·:+=*#▓█"},
            {tag:"preview",w:96,h:18,ramp:"⠂⠆⠖⠶⣶⣿"}
        ]
    }

    function test_scenes(data) {
        const w=data.w,h=data.h,s=data.ramp
        const levels = Array.from({length:20}, (_,i)=>i%9)
        for (const draw of [
            (g,t)=>Art.planet(g,t,s),
            (g,t)=>Art.aquarium(g,t,s),
            (g,t)=>Art.weather(g,t,s,95,false),
            (g,t)=>Art.tree(g,t,s,7200),
            (g,t)=>Art.spectrum(g,t,s,levels)
        ]) {
            const first = render(w,h,g=>draw(g,0))
            const later = render(w,h,g=>draw(g,3.7))
            verify(first!==later)
            compare(render(w,h,g=>draw(g,0)),first)
        }
        verify(render(w,h,g=>Art.tree(g,0,s,0)) !== render(w,h,g=>Art.tree(g,0,s,86400)))
        verify(render(w,h,g=>Art.spectrum(g,0,s,[])) !== render(w,h,g=>Art.spectrum(g,0,s,levels)))
    }

    function test_batched_rows() {
        const g = Art.grid(10,3)
        g.clear()
        g.write(0,0,"ЛО",2)
        g.put(2,0,"+",4)
        g.write(4,0,"ГО",2)
        g.put(6,2,"*",1)
        const lines = []
        g.draw({
            measureText: s => ({width: s.length*5}),
            save: () => {}, restore: () => {},
            scale: (x,y) => {compare(x,2); compare(y,1)},
            fillStyle:"", textAlign:"",
            fillText: (s,x,y) => lines.push([s,x,y])
        },100,30,["","a","b","c","d"])
        compare(lines,[["ЛО  ГО",0,5],["+",10,5],["*",30,25]])
    }

    function test_weather() {
        for (const pair of [[0,"clear"],[2,"partly"],[3,"clouds"],[48,"fog"],[61,"rain"],
                           [71,"snow"],[82,"rain"],[86,"snow"],[95,"storm"]]) {
            compare(Art.condition(pair[0]),pair[1])
            const frame = day => render(19,10,g=>Art.weather(g,0.2,"░▒▓█",pair[0],day))
            verify(frame(true)!==frame(false))
        }
    }
}
