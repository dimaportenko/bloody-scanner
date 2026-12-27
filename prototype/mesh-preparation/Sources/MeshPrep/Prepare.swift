// PROTOTYPE. The preparation pipeline itself, and the numbers that judge it.
import CPMPFill
import Foundation
import Manifold3D
import simd

struct V3: Vector3 { var x, y, z: Double; init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z } }
struct V2: Vector2 { var x, y: Double; init(x: Double, y: Double) { self.x = x; self.y = y } }
typealias Solid = Manifold<V3>

public struct Options: Codable, Sendable {
    public enum Method: String, Codable, Sendable { case remesh, fill }
    public var method = Method.remesh
    public var spacing = 0.5     // mm, remesh grid
    public var cut = -1.0        // mm above the lowest point; 0 = no cut; negative = choose
    public var simplify = 0.05   // mm tolerance; 0 = keep every triangle
    public var cull = true       // skip exact work in blocks away from the surface
    public init() {}
}

public struct Report: Codable, Sendable {
    public var name = "", options = Options(), error: String?
    public var rawTriangles = 0, rawOpen = 0, rawCrowded = 0, rawPieces = 0, droppedArea = 0.0, droppedVolume = 0.0
    public var trianglesBeforeSimplify = 0, triangles = 0, open = -1, crowded = -1, pieces = 0
    public var rawSize: [Double] = [], size: [Double] = [], volume = 0.0, rawVolume = 0.0
    public var seconds: [String: Double] = [:], total = 0.0, peakMB = 0.0, startMB = 0.0
    public var lost: [Double] = [], added: [Double] = []   // mm: median, 95%, 99%, worst. raw->output, output->raw
    public var cutHeight = 0.0, baseArea = 0.0, fileKB = 0, fill: [String: Int] = [:]
}

func footprint() -> Double {
    var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Double(info.phys_footprint) / 1e6
}
/// Samples the app's memory footprint every 2 ms, so several runs in one process can each have their own peak.
final class Peak: @unchecked Sendable {
    private var peak = footprint(), running = true
    private let lock = NSLock()
    init() { Thread.detachNewThread { [self] in while lock.withLock({ peak = max(peak, footprint()); return running }) { usleep(2000) } } }
    func stop() -> Double { lock.withLock { running = false; return peak } }
}

/// raw must be millimetres and Z up. Returns the printable mesh, sitting on Z = 0, plus the raw scan's main piece in the same place.
public func prepare(_ raw: Mesh, name: String, _ o: Options, output: URL? = nil) -> (Report, result: Mesh?, main: Mesh?) {
    var r = Report(); r.name = name; r.options = o; r.startMB = footprint()
    let peak = Peak(), begin = Date()
    var last = begin
    func lap(_ step: String) { let now = Date(); r.seconds[step] = now.timeIntervalSince(last); last = now }
    var main = raw, result: Mesh?
    do {
        // 1. Weld, 2. drop crumbs (under 1% of the largest piece; the fallback can only use one piece), turn it the right way out
        main.weld()
        let t = main.topology(), all = main.triangles
        r.rawTriangles = all.count; r.rawOpen = t.open; r.rawCrowded = t.crowded; r.rawPieces = t.pieces.count
        let areas = t.pieces.map { $0.reduce(0) { $0 + main.area(all[$1]) } }
        let keep = o.method == .fill ? 1 : areas.prefix { $0 >= areas[0] / 100 }.count
        main.triangles = t.pieces.prefix(keep).flatMap { $0.map { all[$0] } }
        let total = all.reduce(0) { $0 + main.area($1) }, kept = main.triangles.reduce(0) { $0 + main.area($1) }
        r.droppedArea = 1 - kept / total
        main.weld() // drops unused points
        if main.volume < 0 { main.flip() }
        let shift = main.bounds.min
        main.points = main.points.map { $0 - shift }
        r.rawSize = arr(main.size); r.rawVolume = main.volume
        lap("weld+strays")

        // 3. Close
        var solid: Solid
        switch o.method {
        case .remesh: solid = try remesh(main, o, lap)
        case .fill:
            var flat = main.points.flatMap { [$0.x, $0.y, $0.z] }, index = main.triangles.flatMap { [$0.x, $0.y, $0.z] }
            let f = pmp_fill(&flat, Int32(main.points.count), &index, Int32(main.triangles.count))
            defer { pmp_fill_free(f) }
            r.fill = ["droppedFaces": Int(f.droppedFaces), "filled": Int(f.filled), "failed": Int(f.failed), "largestLoop": Int(f.largestLoop)]
            let points = (0..<Int(f.pointCount)).map { V3(x: f.points[$0 * 3], y: f.points[$0 * 3 + 1], z: f.points[$0 * 3 + 2]) }
            let tris = (0..<Int(f.triangleCount)).map { Triangle(Int(f.triangles[$0 * 3]), Int(f.triangles[$0 * 3 + 1]), Int(f.triangles[$0 * 3 + 2])) }
            solid = try Solid(MeshGL(vertices: points, triangles: tris))
            lap("fill")
        }
        let closed = solid.volume
        solid = largest(solid)
        r.droppedVolume = 1 - solid.volume / closed
        // 4. Flat base, measured from the raw scan's lowest point (Z = 0 here), because a filled hole can bulge below it
        r.cutHeight = o.cut < 0 ? chooseCut(solid) : o.cut
        if r.cutHeight > 0 { solid = largest(solid.trim(by: V3(x: 0, y: 0, z: 1), originOffset: r.cutHeight)) }
        r.trianglesBeforeSimplify = solid.triangleCount
        lap("cut+pieces")
        // 5. Fewer triangles
        if o.simplify > 0 { solid = largest(solid.simplify(epsilon: o.simplify)); _ = solid.triangleCount; lap("simplify") }
        // 6. Write
        let gl = solid.meshGL()
        var out = Mesh(points: gl.vertices.map { P3($0.x, $0.y, $0.z) }, triangles: gl.triangles.map { SIMD3(Int32($0.a), Int32($0.b), Int32($0.c)) })
        guard !out.triangles.isEmpty else { throw Failure("nothing left") }
        let base = out.bounds.min.z
        out.points = out.points.map { P3($0.x, $0.y, $0.z - base) }
        main.points = main.points.map { P3($0.x, $0.y, $0.z - base) }
        if let output { try write3MF(out, to: output); r.fileKB = (try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) / 1000 }
        lap("write")
        result = out
    } catch { r.error = "\(error)" }
    r.total = Date().timeIntervalSince(begin); r.peakMB = peak.stop()

    if let out = result {
        // Judge what the file holds: single-precision coordinates, welded by position.
        var file = out
        file.points = file.points.map { P3(Double(Float($0.x)), Double(Float($0.y)), Double(Float($0.z))) }
        file.weld()
        let t = file.topology()
        r.triangles = out.triangles.count; r.open = t.open; r.crowded = t.crowded; r.pieces = t.pieces.count
        r.size = arr(file.size); r.volume = file.volume
        r.baseArea = file.triangles.reduce(0) { let (a, b, c) = file.corners($1); return $0 + (max(a.z, b.z, c.z) < 1e-3 ? file.area($1) : 0) }
        // The cut takes everything below Z = 0; the ring where it meets the sides is not lost detail either.
        let skip = r.cutHeight > 0 ? 2.0 : -Double.infinity
        r.lost = deviation(from: main, to: file, above: skip); r.added = deviation(from: file, to: main, above: skip)
    }
    return (r, result, result == nil ? nil : main)
}
func arr(_ p: P3) -> [Double] { [p.x, p.y, p.z] }

private func largest(_ s: Solid) -> Solid { s.decompose().max { $0.surfaceArea < $1.surfaceArea } ?? s }

/// The lowest cut whose flat face is at least half the widest slice found in the bottom fifth. 0.5 mm to a fifth of the height.
private func chooseCut(_ solid: Solid) -> Double {
    let height = solid.bounds.max.z, steps = Array(stride(from: 0.5, through: max(0.5, height / 5), by: 0.5))
    let areas = steps.map { z -> Double in let s: CrossSection<V2> = solid.slice(at: z); return s.area }
    return steps[areas.firstIndex { $0 >= areas.max()! / 2 } ?? 0]
}

/// Signed distance sampled near the surface, surfaced by Manifold. Its level set wants positive INSIDE.
private func remesh(_ mesh: Mesh, _ o: Options, _ lap: (String) -> Void) throws -> Solid {
    let tree = Tree(mesh), h = o.spacing, pad = 2 * h
    let lo = mesh.bounds.min - pad, hi = mesh.bounds.max + pad
    defer { tree.free() }
    lap("tree")
    // Blocks of 3 grid steps. Far from every triangle and clearly in or out: one value does for the block.
    // "Clearly" matters because across a hole the winding number passes 0.5 with no triangle nearby.
    let side = 3 * h, half = side * 3.0.squareRoot() / 2
    let n = SIMD3<Int>(Int(((hi.x - lo.x) / side).rounded(.up)), Int(((hi.y - lo.y) / side).rounded(.up)), Int(((hi.z - lo.z) / side).rounded(.up)))
    let blocks = UnsafeMutableBufferPointer<Float>.allocate(capacity: n.x * n.y * n.z)
    defer { blocks.deallocate() }
    if o.cull {
        DispatchQueue.concurrentPerform(iterations: n.x) { x in
            for y in 0..<n.y { for z in 0..<n.z {
                let p = lo + (P3(Double(x), Double(y), Double(z)) + 0.5) * side, d = tree.distance(p)
                var value: Float = 0
                if d > half + 1.1 * h { let w = tree.winding(p); if w < 0.2 || w > 0.8 { value = Float(w > 0.5 ? d : -d) } }
                blocks[(x * n.y + y) * n.z + z] = value
            } }
        }
    } else { blocks.initialize(repeating: 0) }
    lap("blocks")
    let solid = Solid.levelSet(bounds: (V3(x: lo.x, y: lo.y, z: lo.z), V3(x: hi.x, y: hi.y, z: hi.z)), edgeLength: h, tolerance: h / 50) { v in
        let p = P3(v.x, v.y, v.z), q = (p - lo) / side
        let x = min(max(Int(q.x), 0), n.x - 1), y = min(max(Int(q.y), 0), n.y - 1), z = min(max(Int(q.z), 0), n.z - 1)
        let block = blocks[(x * n.y + y) * n.z + z]
        if block != 0 { return Double(block) }
        let d = tree.distance(p)
        return tree.winding(p) > 0.5 ? d : -d
    }
    _ = solid.triangleCount
    lap("surface")
    return solid
}

/// Distances from about 100,000 evenly spread points of one surface to another: median, 95%, 99%, worst.
func deviation(from mesh: Mesh, to other: Mesh, above z: Double) -> [Double] {
    let tree = Tree(other)
    defer { tree.free() }
    let step = mesh.triangles.reduce(0) { $0 + mesh.area($1) } / 100_000
    var points: [P3] = mesh.points, debt = 0.0, k = 0.0
    for t in mesh.triangles {
        debt += mesh.area(t)
        let (a, b, c) = mesh.corners(t)
        while debt > step {
            debt -= step; k += 1
            var u = (k * 0.754877666).truncatingRemainder(dividingBy: 1), v = (k * 0.569840291).truncatingRemainder(dividingBy: 1)
            if u + v > 1 { u = 1 - u; v = 1 - v }
            points.append(a + (b - a) * u + (c - a) * v)
        }
    }
    points = points.filter { $0.z > z }
    guard !points.isEmpty else { return [] }
    var d = [Double](repeating: 0, count: points.count)
    d.withUnsafeMutableBufferPointer { out in
        nonisolated(unsafe) let out = out
        let points = points
        DispatchQueue.concurrentPerform(iterations: 64) { j in for i in stride(from: j, to: points.count, by: 64) { out[i] = tree.distance(points[i]) } }
    }
    d.sort()
    return [0.5, 0.95, 0.99, 1].map { d[min(d.count - 1, Int(Double(d.count) * $0))] }
}
