// PROTOTYPE. Meshes with known sizes and known defects, in millimetres.
import Foundation
import simd

public enum Synthetic {
    static func box(_ size: P3, at: P3 = .zero, skipTop: Bool = false) -> Mesh {
        let p = (0..<8).map { at + P3($0 & 1 == 0 ? 0 : size.x, $0 & 2 == 0 ? 0 : size.y, $0 & 4 == 0 ? 0 : size.z) }
        let quads: [[Int32]] = [[0, 2, 3, 1], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]] + (skipTop ? [] : [[4, 5, 7, 6]])
        return Mesh(points: p, triangles: quads.flatMap { [SIMD3($0[0], $0[1], $0[2]), SIMD3($0[0], $0[2], $0[3])] })
    }
    static func sphere(_ radius: Double, at: P3 = .zero, level: Int) -> Mesh {
        let g = (1 + 5.0.squareRoot()) / 2
        var p = [P3(-1, g, 0), P3(1, g, 0), P3(-1, -g, 0), P3(1, -g, 0), P3(0, -1, g), P3(0, 1, g), P3(0, -1, -g), P3(0, 1, -g), P3(g, 0, -1), P3(g, 0, 1), P3(-g, 0, -1), P3(-g, 0, 1)].map(normalize)
        var t: [SIMD3<Int32>] = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
        for _ in 0..<level {
            var mid: [UInt64: Int32] = [:]
            func m(_ a: Int32, _ b: Int32) -> Int32 {
                let k = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
                if let i = mid[k] { return i }
                p.append(normalize(p[Int(a)] + p[Int(b)])); mid[k] = Int32(p.count - 1); return Int32(p.count - 1)
            }
            t = t.flatMap { v -> [SIMD3<Int32>] in let a = m(v.x, v.y), b = m(v.y, v.z), c = m(v.z, v.x); return [SIMD3(v.x, a, c), SIMD3(v.y, b, a), SIMD3(v.z, c, b), SIMD3(a, b, c)] }
        }
        return Mesh(points: p.map { $0 * radius + at }, triangles: t)
    }
    public static let names = ["box", "box-open", "box-strays", "box-inverted", "shared-edge", "overlap", "sphere", "sphere-hole", "sphere-327k", "fins"]
    public static func make(_ name: String) -> Mesh? {
        let size = P3(40, 30, 20)
        switch name {
        case "box": return box(size)
        case "box-open": return box(size, skipTop: true)
        case "box-strays": return box(size) + box(P3(2, 2, 2), at: P3(50, 0, 0)) + sphere(1, at: P3(-8, 5, 15), level: 2)
        case "box-inverted": var m = box(size); m.flip(); return m
        case "shared-edge": return box(P3(20, 20, 20)) + box(P3(20, 20, 20), at: P3(20, 20, 0))  // touch along one vertical edge
        case "overlap": return box(size) + box(P3(10, 10, 30), at: P3(15, 10, 5))                 // two closed pieces run through each other
        case "sphere": return sphere(20, level: 5)
        case "sphere-hole": var m = sphere(20, level: 5); m.triangles.removeAll { m.points[Int($0.x)].x > 16 }; return m // hole about 24 mm across, on the side
        case "sphere-327k": return sphere(20, level: 7)
        case "fins": // one solid comb: a 40 x 30 x 5 block with upright walls 0.4, 0.8, 1.2 and 2 mm thick
            var outline: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(40, 0), SIMD2(40, 5)]
            for (x, w) in [(32.0, 2.0), (23, 1.2), (14, 0.8), (5, 0.4)] { outline += [SIMD2(x + w, 5), SIMD2(x + w, 20), SIMD2(x, 20), SIMD2(x, 5)] }
            outline.append(SIMD2(0, 5))
            let k = Int32(outline.count)
            var m = Mesh(points: outline.map { P3($0.x, 0, $0.y) } + outline.map { P3($0.x, 30, $0.y) })
            for i in 0..<k { let j = (i + 1) % k; m.triangles += [SIMD3(i, j + k, j), SIMD3(i, i + k, j + k)] }
            var caps: [SIMD3<Int32>] = []
            for f in 0..<4 { let b = Int32(3 + 4 * f); caps += [SIMD3(b, b + 1, b + 2), SIMD3(b, b + 2, b + 3)] }
            let top: [Int32] = [2] + (3..<(k - 1)).filter { ($0 - 3) % 4 == 0 || ($0 - 3) % 4 == 3 } + [k - 1] // the points at height 5
            for i in 0..<(top.count - 1) { caps.append(SIMD3(0, top[i], top[i + 1])) }
            caps.append(SIMD3(0, 1, 2))
            m.triangles += caps + caps.map { SIMD3($0.x + k, $0.z + k, $0.y + k) }
            return m
        default: return nil
        }
    }
}

private func + (a: Mesh, b: Mesh) -> Mesh {
    let base = SIMD3<Int32>(repeating: Int32(a.points.count))
    return Mesh(points: a.points + b.points, triangles: a.triangles + b.triangles.map { $0 &+ base })
}
