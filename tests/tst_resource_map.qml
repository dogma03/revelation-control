import QtQuick
import QtTest
import "../control/ResourceMap.js" as Treemap

TestCase {
    name: "resource_map"

    function test_map_proportions() {
        const rows = [45,33,13,6,2,1].map(bytes => ({bytes}))
        const tiles = Treemap.layout(rows,600,200)
        compare(tiles.length,rows.length)
        for (const tile of tiles) {
            fuzzyCompare(tile.w*tile.h,1200*rows[tile.index].bytes,0.01)
            verify(tile.x >= 0 && tile.y >= 0 && tile.x+tile.w <= 600.01 && tile.y+tile.h <= 200.01)
            for (const other of tiles) {
                if (tile === other) continue
                verify(tile.x+tile.w <= other.x+0.01 || other.x+other.w <= tile.x+0.01
                    || tile.y+tile.h <= other.y+0.01 || other.y+other.h <= tile.y+0.01)
            }
        }
        compare(Treemap.layout([],800,400).length,0)
    }
}
