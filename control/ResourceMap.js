.pragma library

// Split along the longest side, balancing the allocated bytes in each half.
function layout(rows, width, height) {
    const rects = []
    function split(a, b, total, x, y, w, h) {
        if (a === b || total <= 0) return
        if (a+1 === b) {
            rects.push({x,y,w,h,index:a})
            return
        }
        let mid = a+1, left = rows[a].bytes
        while (mid+1 < b && Math.abs(total/2-left-rows[mid].bytes) < Math.abs(total/2-left))
            left += rows[mid++].bytes
        const portion = left/total
        if (w >= h) {
            const first = w*portion
            split(a,mid,left,x,y,first,h)
            split(mid,b,total-left,x+first,y,w-first,h)
        } else {
            const first = h*portion
            split(a,mid,left,x,y,w,first)
            split(mid,b,total-left,x,y+first,w,h-first)
        }
    }
    if (width > 0 && height > 0)
        split(0,rows.length,rows.reduce((n,r) => n+r.bytes,0),0,0,width,height)
    return rects
}

// Reuse the same disk scan as the map. Only materialize expanded branches.
function branches(entries, expanded) {
    const rows = []
    function append(nodes, prefix, parentSize) {
        nodes.forEach((node,i) => {
            const last = i === nodes.length-1
            const open = node.url && expanded.includes(node.url)
            const marker = node.children?.length ? (open ? "[-]" : "[+]") : node.url ? "[>]" : "   "
            const share = node.bytes/Math.max(1,parentSize)
            rows.push({node,lead:prefix+(last ? "└─" : "├─")+marker,share})
            if (open && node.children) append(node.children,prefix+(last ? "  " : "│ "),node.bytes)
        })
    }
    append(entries,"",entries.reduce((total,e) => total+e.bytes,0))
    return rows
}
