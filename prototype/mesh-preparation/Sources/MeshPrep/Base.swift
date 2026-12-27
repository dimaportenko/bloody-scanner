// PROTOTYPE. How uneven is the underside? Looks up from below on a 0.5 mm grid.
import Foundation
import simd

/// For each cut height: the flat area a cut would give there, and how much of the final footprint is still dented above the cut.
public func baseProfile(_ raw: Mesh) -> [String] {
    var m = raw; m.weld()
    let all = m.triangles; m.triangles = m.topology().pieces[0].map { all[$0] }
    let lo = m.bounds.min, size = m.size, g = 0.5, nx = Int(size.x / g) + 1, ny = Int(size.y / g) + 1
    // Every height at which a vertical line through each grid cell crosses the surface.
    var hits = [[Double]](repeating: [], count: nx * ny)
    for t in m.triangles {
        let (a, b, c) = m.corners(t), d = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
        if abs(d) < 1e-12 { continue }
        let x0 = Int((min(a.x, b.x, c.x) - lo.x) / g), x1 = Int((max(a.x, b.x, c.x) - lo.x) / g), y0 = Int((min(a.y, b.y, c.y) - lo.y) / g), y1 = Int((max(a.y, b.y, c.y) - lo.y) / g)
        for x in x0...x1 { for y in y0...y1 where x < nx && y < ny {
            let px = lo.x + (Double(x) + 0.5) * g, py = lo.y + (Double(y) + 0.5) * g
            let u = ((px - a.x) * (c.y - a.y) - (c.x - a.x) * (py - a.y)) / d, v = ((b.x - a.x) * (py - a.y) - (px - a.x) * (b.y - a.y)) / d
            if u >= 0 && v >= 0 && u + v <= 1 { hits[x * ny + y].append(a.z + u * (b.z - a.z) + v * (c.z - a.z) - lo.z) }
        } }
    }
    let cells = hits.map { $0.sorted() }.filter { $0.count >= 2 }
    func inside(_ h: [Double], _ z: Double) -> Bool { h.filter { $0 < z }.count % 2 == 1 }
    var rows = ["cut mm | flat base mm2 | volume removed cm3 | mm2 whose lowest point is still 0-1 / 1-2 / 2-5 / 5-10 mm above the cut"]
    for z in [0.25, 0.5, 1, 1.5, 2, 3, 4, 5, 6, 8, 10, 12, 15] {
        let flat = cells.filter { inside($0, z) }.count
        var removed = 0.0
        for h in cells { for i in stride(from: 0, to: h.count - 1, by: 2) { removed += max(0, min(h[i + 1], z) - h[i]) } }
        let above = [(0.0, 1.0), (1, 2), (2, 5), (5, 10)].map { r in cells.filter { !inside($0, z) && $0[0] >= z + r.0 && $0[0] < z + r.1 }.count }
        rows.append(String(format: "%5.2f | %6.0f | %6.2f | ", z, Double(flat) * g * g, removed * g * g / 1000) + above.map { String(format: "%.0f", Double($0) * g * g) }.joined(separator: " / "))
    }
    return rows
}
