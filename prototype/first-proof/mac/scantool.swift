// PROTOTYPE, throwaway. Mac half of the first proof (issue #6).
//
//   scantool reconstruct <Images folder> <new output folder> [detail]   detail: full (default), medium, reduced, preview, raw
//   scantool convert <in.usdz|in.obj> <out.3mf|out.stl> [--unit m|cm|mm] [--up y|z]
//   scantool synth <folder>      synthetic models of known size, to test convert
//   scantool render <folder>     pictures of a synthetic textured subject, to test that reconstruct runs
//
// convert changes units, axis and position only. It repairs nothing.

import AppKit
import Foundation
import ModelIO
import RealityKit
import SceneKit
import SceneKit.ModelIO

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

@discardableResult
func run(_ tool: String, _ args: [String], in folder: URL? = nil) throws -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = args
    process.currentDirectoryURL = folder
    process.standardOutput = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fail("\(tool) exited with \(process.terminationStatus)") }
    return String(decoding: data, as: UTF8.self)
}

// MARK: - Mesh

struct Mesh {
    var points: [SIMD3<Double>] = []
    var triangles: [SIMD3<Int32>] = []

    /// Merges points at exactly the same position: importers split them along texture seams, which would look like holes.
    mutating func weld() -> Int {
        var index: [SIMD3<Double>: Int32] = [:], merged: [SIMD3<Double>] = []
        let map = points.map { p -> Int32 in
            if let i = index[p] { return i }
            let i = Int32(merged.count)
            index[p] = i
            merged.append(p)
            return i
        }
        points = merged
        let before = triangles.count
        triangles = triangles.map { SIMD3(map[Int($0.x)], map[Int($0.y)], map[Int($0.z)]) }
            .filter { $0.x != $0.y && $0.y != $0.z && $0.x != $0.z }
        return before - triangles.count
    }

    func corners(_ t: SIMD3<Int32>) -> [SIMD3<Double>] { [points[Int(t.x)], points[Int(t.y)], points[Int(t.z)]] }

    var volume: Double {
        triangles.reduce(0) { let c = corners($1); return $0 + dot(c[0], cross(c[1], c[2])) / 6 }
    }

    func bounds(_ ts: [SIMD3<Int32>]) -> (min: SIMD3<Double>, max: SIMD3<Double>) {
        var lo = SIMD3(repeating: Double.infinity), hi = -lo
        for t in ts { for p in corners(t) { lo = simd_min(lo, p); hi = simd_max(hi, p) } }
        return (lo, hi)
    }

    /// Footprint of the smallest upright box round these triangles, turned about the vertical in 0.25 degree steps.
    /// A scan's compass direction is arbitrary, so the plain x and y sizes are not what a caliper reads.
    func tightestFootprint(_ ts: [SIMD3<Int32>]) -> (Double, Double) {
        let used = Set(ts.flatMap { [$0.x, $0.y, $0.z] }).map { points[Int($0)] }
        var best = (Double.infinity, 0.0)
        for step in 0..<360 {
            let a = Double(step) * .pi / 720, c = cos(a), s = sin(a)
            var x0 = Double.infinity, x1 = -x0, y0 = x0, y1 = -x0
            for p in used {
                let x = p.x * c + p.y * s, y = p.y * c - p.x * s
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
            if (x1 - x0) * (y1 - y0) < best.0 * best.1 || step == 0 { best = (x1 - x0, y1 - y0) }
        }
        return (max(best.0, best.1), min(best.0, best.1))
    }

    /// Open edges (used once), edges used by more than two triangles, and pieces joined through shared edges.
    func topology() -> (open: Int, crowded: Int, pieces: [[SIMD3<Int32>]]) {
        var owners: [SIMD2<Int32>: (count: Int, first: Int)] = [:]
        var parent = Array(triangles.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        for (i, t) in triangles.enumerated() {
            for (a, b) in [(t.x, t.y), (t.y, t.z), (t.z, t.x)] {
                let key = SIMD2(min(a, b), max(a, b))
                if let owner = owners[key] {
                    owners[key] = (owner.count + 1, owner.first)
                    parent[root(i)] = root(owner.first)
                } else {
                    owners[key] = (1, i)
                }
            }
        }
        let groups = Dictionary(grouping: triangles.indices) { root($0) }
        return (owners.values.filter { $0.count == 1 }.count, owners.values.filter { $0.count > 2 }.count,
                groups.values.map { $0.map { triangles[$0] } }.sorted { $0.count > $1.count })
    }
}

func load(_ url: URL) -> Mesh {
    let asset = MDLAsset(url: url)
    var mesh = Mesh()
    for case let part as MDLMesh in asset.childObjects(of: MDLMesh.self) {
        guard let data = part.vertexAttributeData(forAttributeNamed: MDLVertexAttributePosition, as: .float3) else {
            fail("a mesh in \(url.lastPathComponent) has no positions")
        }
        let transform = MDLTransform.globalTransform(with: part, atTime: 0)
        let base = Int32(mesh.points.count)
        for i in 0..<part.vertexCount {
            let p = data.dataStart.advanced(by: i * data.stride).loadUnaligned(as: (Float, Float, Float).self)
            let q = transform * SIMD4(p.0, p.1, p.2, 1)
            mesh.points.append(SIMD3(Double(q.x), Double(q.y), Double(q.z)))
        }
        for case let raw as MDLSubmesh in part.submeshes ?? [] {
            guard let sub = raw.geometryType == .triangles && raw.indexType == .uInt32 ? raw
                : MDLSubmesh(mdlSubmesh: raw, indexType: .uInt32, geometryType: .triangles) else {
                fail("could not turn a submesh into triangles")
            }
            let map = sub.indexBuffer.map()
            let indices = UnsafeRawBufferPointer(start: map.bytes, count: sub.indexCount * 4).bindMemory(to: UInt32.self)
            for t in stride(from: 0, to: sub.indexCount - 2, by: 3) {
                var tri = SIMD3(base + Int32(indices[t]), base + Int32(indices[t + 1]), base + Int32(indices[t + 2]))
                if transform.determinant < 0 { tri = SIMD3(tri.x, tri.z, tri.y) }
                mesh.triangles.append(tri)
            }
        }
    }
    if mesh.triangles.isEmpty { fail("no triangles in \(url.path)") }
    return mesh
}

/// Reads the declared unit and up axis from the USD layer itself. Nil where the file does not say.
func usdMetadata(_ url: URL) throws -> (metres: Double?, up: String?) {
    let text = try run("/usr/bin/usdcat", ["--layerMetadata", url.path])
    func value(_ key: String) -> String? {
        text.split(separator: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key + " =") }
            .map { $0.split(separator: "=")[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"\r")) }
    }
    return (value("metersPerUnit").flatMap(Double.init), value("upAxis")?.lowercased())
}

func convert(_ input: URL, _ output: URL, unit: String?, up: String?) throws {
    var metres = try unit.map { name -> Double in
        guard let m = ["m": 1.0, "cm": 0.01, "mm": 0.001][name] else { fail("--unit takes m, cm or mm") }
        return m
    }
    var axis = up
    if ["usdz", "usda", "usdc", "usd"].contains(input.pathExtension.lowercased()) {
        let found = try usdMetadata(input)
        print("input declares: metersPerUnit \(found.metres.map { "\($0)" } ?? "nothing"), upAxis \(found.up ?? "nothing")")
        metres = metres ?? found.metres
        axis = axis ?? found.up
    } else {
        print("input declares: nothing (\(input.pathExtension) has no unit or up axis)")
    }
    guard let metres, let axis, ["y", "z"].contains(axis) else {
        fail("the file does not declare both unit and up axis; pass --unit and --up")
    }

    var mesh = load(input)
    let asRead = mesh.bounds(mesh.triangles)
    print("raw numbers in the file: \(fmt(asRead.max - asRead.min, 4))")
    let scale = metres * 1000
    mesh.points = mesh.points.map { (axis == "y" ? SIMD3($0.x, -$0.z, $0.y) : $0) * scale }
    let collapsed = mesh.weld()
    if mesh.volume < 0 {
        print("faces pointed inwards: flipped")
        mesh.triangles = mesh.triangles.map { SIMD3($0.x, $0.z, $0.y) }
    }
    let lo = mesh.bounds(mesh.triangles).min
    mesh.points = mesh.points.map { $0 - lo }

    if output.pathExtension.lowercased() == "3mf" { try write3MF(mesh, output) } else { try writeSTL(mesh, output) }

    let topology = mesh.topology(), whole = mesh.bounds(mesh.triangles).max
    let turned = mesh.tightestFootprint(mesh.triangles)
    print("wrote \(output.path), \(try output.resourceValues(forKeys: [.fileSizeKey]).fileSize! / 1000) kB, millimetres, Z up")
    print("size as placed (mm):       \(fmt(whole, 2))")
    print("size, tightest turn (mm):  \(fmt(SIMD3(turned.0, turned.1, whole.z), 2))   <- compare with the caliper")
    print("triangles: \(mesh.triangles.count) (\(collapsed) zero-size dropped)")
    print("open edges: \(topology.open)" + (topology.open == 0 ? " (closed)" : " (HAS HOLES)"))
    print("edges shared by more than two triangles: \(topology.crowded)")
    print("separate pieces: \(topology.pieces.count)")
    if topology.pieces.count > 1 {
        for piece in topology.pieces.prefix(5) {
            let b = mesh.bounds(piece), t = mesh.tightestFootprint(piece)
            print("  piece: \(piece.count) triangles, tightest turn \(fmt(SIMD3(t.0, t.1, b.max.z - b.min.z), 2)) mm")
        }
    }
    print("volume: \(String(format: "%.1f", mesh.volume / 1000)) cm3" + (topology.open == 0 ? "" : " (unreliable: not closed)"))
    if whole.x > 180 || whole.y > 180 || whole.z > 180 { print("does NOT fit the 180 mm build volume at true size") }
}

func fmt(_ v: SIMD3<Double>, _ digits: Int) -> String {
    [v.x, v.y, v.z].map { String(format: "%.\(digits)f", $0) }.joined(separator: " x ")
}

func writeSTL(_ mesh: Mesh, _ url: URL) throws {
    var data = Data(count: 80)
    func put<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
    put(UInt32(mesh.triangles.count).littleEndian)
    for t in mesh.triangles {
        let c = mesh.corners(t), n = cross(c[1] - c[0], c[2] - c[0]), l = length(n)
        for p in [l > 0 ? n / l : n] + c { for value in [p.x, p.y, p.z] { put(Float(value)) } }
        put(UInt16(0))
    }
    try data.write(to: url)
}

func write3MF(_ mesh: Mesh, _ url: URL) throws {
    var xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
    <resources><object id="1" type="model"><mesh><vertices>

    """
    for p in mesh.points { xml += "<vertex x=\"\(Float(p.x))\" y=\"\(Float(p.y))\" z=\"\(Float(p.z))\"/>\n" }
    xml += "</vertices><triangles>\n"
    for t in mesh.triangles { xml += "<triangle v1=\"\(t.x)\" v2=\"\(t.y)\" v3=\"\(t.z)\"/>\n" }
    xml += "</triangles></mesh></object></resources><build><item objectid=\"1\"/></build></model>\n"
    let types = """
    <?xml version="1.0" encoding="UTF-8"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/></Types>
    """
    let rels = """
    <?xml version="1.0" encoding="UTF-8"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/></Relationships>
    """
    let files = FileManager.default
    let temp = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? files.removeItem(at: temp) }
    for (path, text) in [("[Content_Types].xml", types), ("_rels/.rels", rels), ("3D/3dmodel.model", xml)] {
        let file = temp.appendingPathComponent(path)
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
    if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
    try run("/usr/bin/zip", ["-q", "-X", "-D", "-r", url.standardizedFileURL.path, "."], in: temp)
}

// MARK: - Reconstruction

func reconstruct(_ images: URL, _ output: URL, _ name: String) async throws {
    let details: [String: PhotogrammetrySession.Request.Detail] =
        ["full": .full, "medium": .medium, "reduced": .reduced, "preview": .preview, "raw": .raw]
    guard let detail = details[name] else { fail("unknown detail \(name)") }
    guard PhotogrammetrySession.isSupported else { fail("reconstruction is not supported on this Mac") }
    if FileManager.default.fileExists(atPath: output.path) { fail("\(output.path) already exists") }
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let model = output.appendingPathComponent("mac-\(name).usdz")
    let start = Date()
    func say(_ text: String) { print("[\(Int(Date().timeIntervalSince(start))) s] \(text)"); fflush(stdout) }
    let session = try PhotogrammetrySession(input: images)
    try session.process(requests: [.modelFile(url: model, detail: detail)])
    var failed = false, stage = ""
    for try await message in session.outputs {
        switch message {
            case .requestProgress: break
            case .requestProgressInfo(_, let info):
                let now = info.processingStage.map { "\($0)" } ?? stage
                if now != stage { stage = now; say("stage \(now)") }
            case .requestError(_, let error): failed = true; say("ERROR \(error)")
            case .processingComplete:
                say(failed ? "failed" : "wrote \(model.path)")
                exit(failed ? 1 : 0)
            case .processingCancelled: fail("cancelled")
            default: say("\(message)")
        }
    }
    fail("the session ended without a result")
}

// MARK: - Synthetic inputs

/// A 100 x 60 x 40 mm box, 100 wide (x), 60 up, 40 deep, written in several units and axes; plus an open one and a two-piece one.
func synth(_ folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func box(_ size: SIMD3<Double>, _ at: SIMD3<Double> = .zero) -> [SIMD3<Double>] {
        (0..<8).map { at + SIMD3($0 & 1 == 0 ? 0 : size.x, $0 & 2 == 0 ? 0 : size.y, $0 & 4 == 0 ? 0 : size.z) }
    }
    let quads = [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
    func usda(_ points: [SIMD3<Double>], _ faces: [[Int]], metres: Double?, up: String?, extra: String = "") -> String {
        """
        #usda 1.0
        (
            defaultPrim = "Root"
        \(metres.map { "    metersPerUnit = \($0)\n" } ?? "")\(up.map { "    upAxis = \"\($0)\"\n" } ?? ""))
        def Xform "Root"
        {
        \(extra)
            def Mesh "Mesh"
            {
                int[] faceVertexCounts = [\(faces.map { "\($0.count)" }.joined(separator: ", "))]
                int[] faceVertexIndices = [\(faces.flatMap { $0 }.map(String.init).joined(separator: ", "))]
                point3f[] points = [\(points.map { "(\($0.x), \($0.y), \($0.z))" }.joined(separator: ", "))]
                texCoord2f[] primvars:st = [\(faces.flatMap { $0.indices.map { "(\($0 % 2), \($0 / 2))" } }.joined(separator: ", "))] (interpolation = "faceVarying")
                uniform token subdivisionScheme = "none"
            }
        }

        """
    }
    func usdz(_ name: String, _ text: String) throws {
        let source = folder.appendingPathComponent(name + ".usda")
        try Data(text.utf8).write(to: source)
        try run("/usr/bin/usdzip", [name + ".usdz", name + ".usda"], in: folder)
    }
    let yUp = SIMD3(0.1, 0.06, 0.04), zUp = SIMD3(100.0, 40, 60)
    try usdz("metres-yup", usda(box(yUp), quads, metres: 1, up: "Y"))
    try usdz("millimetres-zup", usda(box(zUp), quads, metres: 0.001, up: "Z"))
    try usdz("centimetres-yup", usda(box(yUp * 100), quads, metres: 0.01, up: "Y"))
    try usdz("scaled-parent", usda(box(yUp / 2), quads, metres: 1, up: "Y",
                                   extra: "    float3 xformOp:scale = (2, 2, 2)\n    uniform token[] xformOpOrder = [\"xformOp:scale\"]"))
    try usdz("turned-30", usda(box(yUp), quads, metres: 1, up: "Y",
                               extra: "    float xformOp:rotateY = 30\n    uniform token[] xformOpOrder = [\"xformOp:rotateY\"]"))
    try usdz("open-top", usda(box(yUp), quads.filter { $0 != [2, 6, 7, 3] }, metres: 1, up: "Y"))
    try usdz("inside-out", usda(box(yUp), quads.map { $0.reversed() }, metres: 1, up: "Y"))
    try usdz("two-pieces", usda(box(yUp) + box(SIMD3(repeating: 0.01), SIMD3(0.12, 0, 0)),
                                quads + quads.map { $0.map { $0 + 8 } }, metres: 1, up: "Y"))
    try usdz("undeclared", usda(box(yUp), quads, metres: nil, up: nil))
    let obj = box(yUp).map { "v \($0.x) \($0.y) \($0.z)\n" }.joined()
        + quads.map { "f " + $0.map { "\($0 + 1)" }.joined(separator: " ") + "\n" }.joined()
    try Data(obj.utf8).write(to: folder.appendingPathComponent("metres-yup.obj"))
}

/// Three heights of pictures round a noise-covered box, ball and cone. Tests only that the reconstruction command runs.
@MainActor
func render(_ folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var random = SystemRandomNumberGenerator()
    func texture() -> NSImage {
        NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { rect in
            NSColor.gray.setFill(); rect.fill()
            for _ in 0..<2500 {
                NSColor(hue: .random(in: 0...1, using: &random), saturation: .random(in: 0.3...1, using: &random),
                        brightness: .random(in: 0.15...1, using: &random), alpha: 1).setFill()
                let s = CGFloat.random(in: 6...60, using: &random)
                let spot = NSRect(x: .random(in: 0...1024, using: &random), y: .random(in: 0...1024, using: &random), width: s, height: s * .random(in: 0.4...1.6, using: &random))
                (Bool.random(using: &random) ? NSBezierPath(rect: spot) : NSBezierPath(ovalIn: spot)).fill()
            }
            return true
        }
    }
    func frozen(_ image: NSImage) -> CGImage { image.cgImage(forProposedRect: nil, context: nil, hints: nil)! }
    let scene = SCNScene()
    func add(_ shape: SCNGeometry, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) {
        shape.materials = (0..<6).map { _ in
            let m = SCNMaterial()
            m.diffuse.contents = frozen(texture()); m.lightingModel = .lambert
            return m
        }
        let node = SCNNode(geometry: shape)
        node.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(node)
    }
    add(SCNBox(width: 0.12, height: 0.08, length: 0.09, chamferRadius: 0), 0, 0.04, 0)
    add(SCNSphere(radius: 0.03), 0.025, 0.1, 0.01)
    add(SCNCone(topRadius: 0.005, bottomRadius: 0.02, height: 0.05), -0.035, 0.105, -0.015)
    add(SCNBox(width: 0.6, height: 0.01, length: 0.6, chamferRadius: 0), 0, -0.005, 0)
    scene.background.contents = NSColor(white: 0.75, alpha: 1)
    let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light!.type = .ambient; ambient.light!.intensity = 900
    let camera = SCNNode(); camera.camera = SCNCamera(); camera.camera!.zNear = 0.01; camera.camera!.fieldOfView = 40
    scene.rootNode.addChildNode(ambient); scene.rootNode.addChildNode(camera)
    let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    renderer.scene = scene; renderer.pointOfView = camera
    var count = 0
    for tilt in [15.0, 35, 55] {
        for turn in stride(from: 0.0, to: 360, by: 18) {
            let t = tilt * .pi / 180, a = turn * .pi / 180, r = 0.38
            camera.position = SCNVector3(r * cos(t) * sin(a), 0.05 + r * sin(t), r * cos(t) * cos(a))
            camera.look(at: SCNVector3(0, 0.05, 0))
            let image = frozen(renderer.snapshot(atTime: 0, with: CGSize(width: 1600, height: 1200), antialiasingMode: .multisampling4X))
            let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.92])!
            try jpeg.write(to: folder.appendingPathComponent(String(format: "synthetic-%03d.jpg", count)))
            count += 1
        }
    }
    print("wrote \(count) pictures")
}

// MARK: - Entry

var args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    defer { args.removeSubrange(i...i + 1) }
    return args[i + 1]
}
func path(_ i: Int) -> URL { URL(fileURLWithPath: args[i]) }
let unit = option("--unit"), up = option("--up")
switch (args.first, args.count) {
    case ("reconstruct", 3...4): try await reconstruct(path(1), path(2), args.count == 4 ? args[3] : "full")
    case ("convert", 3): try convert(path(1), path(2), unit: unit, up: up)
    case ("synth", 2): try synth(path(1))
    case ("render", 2): try render(path(1))
    default: fail("usage: scantool reconstruct <Images> <new folder> [detail] | convert <in> <out.3mf|out.stl> [--unit m|cm|mm] [--up y|z] | synth <folder> | render <folder>")
}
