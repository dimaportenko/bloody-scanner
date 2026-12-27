// PROTOTYPE, throwaway (issue #7). Mesh, loading, topology and 3MF, shared by macOS and iOS.
import Foundation
import ModelIO
import simd

public typealias P3 = SIMD3<Double>
public struct Failure: Error, CustomStringConvertible { public let description: String; public init(_ s: String) { description = s } }

public struct Mesh {
    public var points: [P3], triangles: [SIMD3<Int32>]
    public init(points: [P3] = [], triangles: [SIMD3<Int32>] = []) { self.points = points; self.triangles = triangles }

    @inline(__always) func corners(_ t: SIMD3<Int32>) -> (P3, P3, P3) { (points[Int(t.x)], points[Int(t.y)], points[Int(t.z)]) }
    public func area(_ t: SIMD3<Int32>) -> Double { let (a, b, c) = corners(t); return length(cross(b - a, c - a)) / 2 }
    public var volume: Double { triangles.reduce(0) { let (a, b, c) = corners($1); return $0 + dot(a, cross(b, c)) / 6 } }
    public var bounds: (min: P3, max: P3) {
        var lo = P3(repeating: .infinity), hi = -lo
        for t in triangles { let (a, b, c) = corners(t); lo = min(lo, min(a, min(b, c))); hi = max(hi, max(a, max(b, c))) }
        return (lo, hi)
    }
    public var size: P3 { let b = bounds; return b.max - b.min }

    /// Merge points at exactly the same position, drop collapsed triangles and unused points.
    public mutating func weld() {
        var index: [P3: Int32] = [:], merged: [P3] = []
        index.reserveCapacity(points.count)
        func id(_ i: Int32) -> Int32 {
            let p = points[Int(i)]
            if let k = index[p] { return k }
            let k = Int32(merged.count); index[p] = k; merged.append(p); return k
        }
        triangles = triangles.map { SIMD3(id($0.x), id($0.y), id($0.z)) }.filter { $0.x != $0.y && $0.y != $0.z && $0.x != $0.z }
        points = merged
    }
    public mutating func flip() { triangles = triangles.map { SIMD3($0.x, $0.z, $0.y) } }

    public struct Topology { public var open = 0, crowded = 0; public var pieces: [[Int]] = [] }
    /// Edges used once, edges used more than twice, and pieces joined through shared edges (largest area first).
    public func topology() -> Topology {
        var edges: [(UInt64, Int32)] = []; edges.reserveCapacity(triangles.count * 3)
        for (i, t) in triangles.enumerated() {
            for (a, b) in [(t.x, t.y), (t.y, t.z), (t.z, t.x)] { edges.append((UInt64(min(a, b)) << 32 | UInt64(max(a, b)), Int32(i))) }
        }
        edges.sort { $0.0 < $1.0 }
        var parent = Array(triangles.indices), r = Topology()
        func root(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        var i = 0
        while i < edges.count {
            var j = i + 1
            while j < edges.count && edges[j].0 == edges[i].0 { parent[root(Int(edges[j].1))] = root(Int(edges[i].1)); j += 1 }
            if j - i == 1 { r.open += 1 } else if j - i > 2 { r.crowded += 1 }
            i = j
        }
        let groups = Dictionary(grouping: triangles.indices) { root($0) }.values
        r.pieces = groups.map { g in (g, g.reduce(0) { $0 + area(triangles[$1]) }) }.sorted { $0.1 > $1.1 }.map(\.0)
        return r
    }
}

/// Read with Model I/O; returns millimetres, Z up. Object Capture files are metres and Y up; other callers say so.
public func load(_ url: URL, toMillimetres scale: Double = 1000, yUp: Bool = true) throws -> Mesh {
    let asset = MDLAsset(url: url)
    var mesh = Mesh()
    for case let part as MDLMesh in asset.childObjects(of: MDLMesh.self) {
        guard let data = part.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3) else { throw Failure("no positions") }
        let transform = MDLTransform.globalTransform(with: part, atTime: 0), base = Int32(mesh.points.count)
        for i in 0..<part.vertexCount {
            let p = data.dataStart.advanced(by: i * data.stride).loadUnaligned(as: (Float, Float, Float).self)
            let q = transform * SIMD4(p.0, p.1, p.2, 1), v = P3(Double(q.x), Double(q.y), Double(q.z)) * scale
            mesh.points.append(yUp ? P3(v.x, -v.z, v.y) : v)
        }
        for case let raw as MDLSubmesh in part.submeshes ?? [] {
            guard let sub = raw.geometryType == .triangles && raw.indexType == .uInt32 ? raw
                : MDLSubmesh(mdlSubmesh: raw, indexType: .uInt32, geometryType: .triangles) else { throw Failure("not triangles") }
            let map = sub.indexBuffer.map(), n = UnsafeRawBufferPointer(start: map.bytes, count: sub.indexCount * 4).bindMemory(to: UInt32.self)
            for t in stride(from: 0, to: sub.indexCount - 2, by: 3) {
                let tri = SIMD3(base + Int32(n[t]), base + Int32(n[t + 1]), base + Int32(n[t + 2]))
                mesh.triangles.append(transform.determinant < 0 ? SIMD3(tri.x, tri.z, tri.y) : tri)
            }
        }
    }
    guard !mesh.triangles.isEmpty else { throw Failure("no triangles in \(url.lastPathComponent)") }
    return mesh
}

/// A 3MF is a zip of three small XML files. Written by hand: Apple's Model I/O has no 3MF and this needs no library.
public func write3MF(_ mesh: Mesh, to url: URL) throws {
    var xml = Data("""
    <?xml version="1.0" encoding="UTF-8"?>
    <model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
    <resources><object id="1" type="model"><mesh><vertices>

    """.utf8)
    for p in mesh.points { xml.append(contentsOf: "<vertex x=\"\(Float(p.x))\" y=\"\(Float(p.y))\" z=\"\(Float(p.z))\"/>\n".utf8) }
    xml.append(contentsOf: "</vertices><triangles>\n".utf8)
    for t in mesh.triangles { xml.append(contentsOf: "<triangle v1=\"\(t.x)\" v2=\"\(t.y)\" v3=\"\(t.z)\"/>\n".utf8) }
    xml.append(contentsOf: "</triangles></mesh></object></resources><build><item objectid=\"1\"/></build></model>\n".utf8)
    let head = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
    let types = head + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"model\" ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/></Types>\n"
    let rels = head + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Target=\"/3D/3dmodel.model\" Id=\"rel0\" Type=\"http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel\"/></Relationships>\n"
    var zip = Data(), directory = Data()
    func put(_ d: inout Data, _ values: [(Int, Int)]) { for (v, bytes) in values { for b in 0..<bytes { d.append(UInt8(truncatingIfNeeded: v >> (8 * b))) } } }
    let files = [("[Content_Types].xml", Data(types.utf8)), ("_rels/.rels", Data(rels.utf8)), ("3D/3dmodel.model", xml)]
    for (name, data) in files {
        let packed = try (data as NSData).compressed(using: .zlib) as Data // raw deflate, which is what zip wants
        let common = [(20, 2), (0, 2), (8, 2), (0, 2), (0x21, 2), (Int(crc32(data)), 4), (packed.count, 4), (data.count, 4), (name.utf8.count, 2), (0, 2)]
        let offset = zip.count
        put(&zip, [(0x04034b50, 4)] + common); zip.append(contentsOf: name.utf8); zip.append(packed)
        put(&directory, [(0x02014b50, 4), (20, 2)] + common + [(0, 2), (0, 2), (0, 2), (0, 4), (offset, 4)]); directory.append(contentsOf: name.utf8)
    }
    let start = zip.count
    zip.append(directory)
    put(&zip, [(0x06054b50, 4), (0, 2), (0, 2), (files.count, 2), (files.count, 2), (directory.count, 4), (start, 4), (0, 2)])
    try zip.write(to: url)
}
private let crcTable: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 } }
private func crc32(_ d: Data) -> UInt32 { ~d.reduce(~UInt32(0)) { crcTable[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) } }
