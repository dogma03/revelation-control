import QtQuick
import QtTest
import "../control/PanelCatalog.js" as Catalog
import "../control/ResourceMap.js" as Tree

TestCase {
    name: "PanelCatalog"

    function test_required_and_order() {
        for (const name of Object.keys(Catalog.panels)) {
            const blocks = Catalog.panels[name].slice(1)
            const keys = blocks.map(data => data[0])
            const invalid = {order:keys.slice().reverse().concat([keys[0],"missing",4]),hidden:keys.slice(),compact:"no"}
            const result = Catalog.layout(name,invalid)
            compare(result.order,keys.slice().reverse())
            compare(result.compact,false)
            verify(blocks.some(data => data[3]))
            for (const data of blocks) compare(Catalog.shown(result,data[0]),!!data[3])
            const moved = Catalog.move(result,keys[0],0)
            compare(moved.order[0],keys[0])
            compare(moved.order.length,keys.length)
            compare(result.order[keys.length-1],keys[0])
            compare(Catalog.move(result,"bad",0),result)
        }
    }

    function test_added_modules_and_defaults() {
        const old = {order:["list","header"], hidden:[]}
        compare(Catalog.layout("audio",old).hidden,["volume"])
        verify(Catalog.shown(Catalog.layout("audio",{order:["volume"],hidden:[]}),"volume"))
        compare(Catalog.layout("power",null).order[0],"header")
        compare(Catalog.layout("actions",{order:["reboot","lock"],hidden:["shutdown","lock"]}).hidden,["shutdown"])
    }

    function test_branches() {
        const nodes = [
            {bytes:60,url:"a",children:[{bytes:20,url:"b",children:[{bytes:20,url:""}]},{bytes:40,url:""}]},
            {bytes:40,url:"c"}]
        compare(Tree.branches(nodes,[]).length,2)
        const expanded = Tree.branches(nodes,["a","b"])
        compare(expanded.length,5)
        compare(expanded[0].lead,"├─[-]")
        compare(expanded[2].lead,"│ │ └─   ")
        compare(expanded[2].share,1)
        compare(expanded[4].share,0.4)
    }
}
