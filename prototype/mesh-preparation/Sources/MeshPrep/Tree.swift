// PROTOTYPE. Bounding-volume tree: nearest distance, and the fast winding number (dipole per far node, Barill et al. 2018).
import Foundation
import simd

/// A plain struct over raw memory, freed by hand: a class would be retained and released on every sample, by every thread at once.
public struct Tree: @unchecked Sendable {
    struct Node { var lo, hi, centre, normal: P3; var radius: Double; var first, count, right: Int32 } // count > 0: leaf; else left child is next
    private let nodes: UnsafeMutableBufferPointer<Node>, tris: UnsafeMutableBufferPointer<(P3, P3, P3)>

    public init(_ mesh: Mesh) {
        tris = .allocate(capacity: mesh.triangles.count)
        for (i, t) in mesh.triangles.enumerated() { tris.initializeElement(at: i, to: mesh.corners(t)) }
        var list: [Node] = []; list.reserveCapacity(tris.count)
        let tris = tris
        func build(_ from: Int, _ to: Int) {
            var lo = P3(repeating: .infinity), hi = -lo, normal = P3.zero, centre = P3.zero, area = 0.0
            for i in from..<to {
                let (a, b, c) = tris[i], n = cross(b - a, c - a) / 2, l = length(n)
                lo = min(lo, min(a, min(b, c))); hi = max(hi, max(a, max(b, c)))
                normal += n; centre += (a + b + c) / 3 * l; area += l
            }
            centre = area > 0 ? centre / area : (lo + hi) / 2
            let me = list.count, reach = max(hi - centre, centre - lo)
            list.append(Node(lo: lo, hi: hi, centre: centre, normal: normal, radius: length(reach), first: Int32(from), count: Int32(to - from), right: 0))
            if to - from <= 4 { return }
            let e = hi - lo, axis = e.x > e.y ? (e.x > e.z ? 0 : 2) : (e.y > e.z ? 1 : 2), middle = (from + to) / 2
            var part = UnsafeMutableBufferPointer(rebasing: tris[from..<to])
            part.sort { (s: (P3, P3, P3), t: (P3, P3, P3)) -> Bool in
                let u: P3 = s.0 + s.1 + s.2, v: P3 = t.0 + t.1 + t.2
                return u[axis] < v[axis]
            }
            list[me].count = 0
            build(from, middle)
            list[me].right = Int32(list.count)
            build(middle, to)
        }
        build(0, tris.count)
        nodes = .allocate(capacity: list.count)
        _ = nodes.initialize(from: list)
    }
    public func free() { nodes.deallocate(); tris.deallocate() }

    @inline(__always) private func boxDistance2(_ n: Int, _ p: P3) -> Double {
        let d = max(max(nodes[n].lo - p, p - nodes[n].hi), P3(repeating: 0)); return dot(d, d)
    }

    /// Distance to the nearest triangle, or `limit` if nothing is closer.
    public func distance(_ p: P3, limit: Double = .infinity) -> Double {
        var best = limit * limit
        withUnsafeTemporaryAllocation(of: (Int32, Double).self, capacity: 128) { stack in
            var top = 1; stack[0] = (0, boxDistance2(0, p))
            while top > 0 {
                top -= 1
                let (i, d) = stack[top]
                if d >= best { continue }
                let n = nodes[Int(i)]
                if n.count > 0 {
                    for k in Int(n.first)..<Int(n.first + n.count) { best = min(best, pointTriangle2(p, tris[k])) }
                } else {
                    let l = Int(i) + 1, r = Int(n.right), dl = boxDistance2(l, p), dr = boxDistance2(r, p)
                    if dl < dr { stack[top] = (Int32(r), dr); stack[top + 1] = (Int32(l), dl) }
                    else { stack[top] = (Int32(l), dl); stack[top + 1] = (Int32(r), dr) }
                    top += 2
                }
            }
        }
        return best.squareRoot()
    }

    /// 1 inside a closed outward-facing surface, 0 outside; in between near holes.
    public func winding(_ p: P3) -> Double {
        var sum = 0.0
        withUnsafeTemporaryAllocation(of: Int32.self, capacity: 128) { stack in
            var top = 1; stack[0] = 0
            while top > 0 {
                top -= 1
                let i = Int(stack[top]), d = nodes[i].centre - p, l2 = dot(d, d), r = nodes[i].radius
                if l2 > 6.25 * r * r { sum += dot(nodes[i].normal, d) / (l2 * l2.squareRoot()); continue }
                if nodes[i].count > 0 {
                    for k in Int(nodes[i].first)..<Int(nodes[i].first + nodes[i].count) {
                        let a = tris[k].0 - p, b = tris[k].1 - p, c = tris[k].2 - p, la = length(a), lb = length(b), lc = length(c)
                        sum += 2 * atan2(dot(a, cross(b, c)), la * lb * lc + dot(a, b) * lc + dot(b, c) * la + dot(c, a) * lb)
                    }
                } else { stack[top] = nodes[i].right; stack[top + 1] = Int32(i + 1); top += 2 }
            }
        }
        return sum / (4 * .pi)
    }
}

/// Squared distance from a point to a triangle (Ericson, Real-Time Collision Detection, 5.1.5).
@inline(__always) private func pointTriangle2(_ p: P3, _ t: (P3, P3, P3)) -> Double {
    let (a, b, c) = t, ab = b - a, ac = c - a, ap = p - a
    let d1 = dot(ab, ap), d2 = dot(ac, ap)
    if d1 <= 0 && d2 <= 0 { return dot(ap, ap) }
    let bp = p - b, d3 = dot(ab, bp), d4 = dot(ac, bp)
    if d3 >= 0 && d4 <= d3 { return dot(bp, bp) }
    let vc = d1 * d4 - d3 * d2
    if vc <= 0 && d1 >= 0 && d3 <= 0 { let q = ap - ab * (d1 / (d1 - d3)); return dot(q, q) }
    let cp = p - c, d5 = dot(ab, cp), d6 = dot(ac, cp)
    if d6 >= 0 && d5 <= d6 { return dot(cp, cp) }
    let vb = d5 * d2 - d1 * d6
    if vb <= 0 && d2 >= 0 && d6 <= 0 { let q = ap - ac * (d2 / (d2 - d6)); return dot(q, q) }
    let va = d3 * d6 - d5 * d4
    if va <= 0 && d4 - d3 >= 0 && d5 - d6 >= 0 { let q = bp - (c - b) * ((d4 - d3) / (d4 - d3 + d5 - d6)); return dot(q, q) }
    let s = 1 / (va + vb + vc), q = ap - ab * (vb * s) - ac * (vc * s)
    return dot(q, q)
}
