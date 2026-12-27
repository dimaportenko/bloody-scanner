// PROTOTYPE, throwaway (issue #7).
//   meshprep-cli run <synthetic name | file> [--method remesh|fill] [--spacing mm] [--cut mm] [--simplify mm] [--nocull] [--unit metres-zup] [--out f.3mf] [--png f.png] [--rawpng f.png]
//   meshprep-cli base <file>      how the underside looks at a range of cut heights
import AppKit
import Foundation
import MeshPrep
import SceneKit

var args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    defer { args.removeSubrange(i...i + 1) }
    return args[i + 1]
}
func flag(_ name: String) -> Bool { let i = args.firstIndex(of: name); if let i { args.remove(at: i) }; return i != nil }

/// Clay-shaded pictures of the bare mesh: three-quarter view, side, and straight up at the underside.
@MainActor func render(_ mesh: Mesh, _ url: URL) throws {
    var points: [SCNVector3] = [], normals: [SCNVector3] = []
    for t in mesh.triangles {
        let c = [t.x, t.y, t.z].map { mesh.points[Int($0)] }, n = simd_normalize(simd_cross(c[1] - c[0], c[2] - c[0]))
        for p in c { points.append(SCNVector3(p.x, p.y, p.z)); normals.append(SCNVector3(n.x, n.y, n.z)) }
    }
    let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)],
                               elements: [SCNGeometryElement(indices: (0..<UInt32(points.count)).map { $0 }, primitiveType: .triangles)])
    let clay = SCNMaterial(); clay.diffuse.contents = NSColor(white: 0.75, alpha: 1); clay.lightingModel = .lambert; clay.isDoubleSided = true
    geometry.materials = [clay]
    let scene = SCNScene(); scene.background.contents = NSColor(white: 0.15, alpha: 1); scene.rootNode.addChildNode(SCNNode(geometry: geometry))
    let camera = SCNNode(); camera.camera = SCNCamera(); camera.camera!.usesOrthographicProjection = true; camera.camera!.zFar = 5000; camera.camera!.zNear = 1
    let light = SCNNode(); light.light = SCNLight(); light.light!.type = .directional; light.eulerAngles = SCNVector3(-0.7, 0.6, 0); camera.addChildNode(light)
    scene.rootNode.addChildNode(camera)
    let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil); renderer.scene = scene; renderer.pointOfView = camera
    let b = mesh.bounds, centre = (b.min + b.max) / 2, reach = simd_length(b.max - b.min)
    camera.camera!.orthographicScale = reach * 0.5
    let image = NSImage(size: NSSize(width: 800, height: 1500))
    let views: [(P3, P3)] = [(P3(0.5, -1, 0.6), P3(0, 0, 1)), (P3(0, -1, -0.05), P3(0, 0, 1)), (P3(0, -0.001, -1), P3(0, 1, 0))]
    let shots = views.map { way, up in
        let at = centre + simd_normalize(way) * reach * 2
        camera.position = SCNVector3(at.x, at.y, at.z)
        camera.look(at: SCNVector3(centre.x, centre.y, centre.z), up: SCNVector3(up.x, up.y, up.z), localFront: SCNVector3(0, 0, -1))
        return renderer.snapshot(atTime: 0, with: CGSize(width: 1600, height: 1000), antialiasingMode: .multisampling4X)
    }
    image.lockFocus()
    for (i, s) in shots.enumerated() { s.draw(in: NSRect(x: 0, y: 1000 - 500 * i, width: 800, height: 500)) }
    image.unlockFocus()
    try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: url)
}

let unit = option("--unit")
func input(_ name: String) throws -> Mesh {
    if let m = Synthetic.make(name) { return m }
    return try load(URL(fileURLWithPath: name), yUp: unit != "metres-zup")
}
var o = Options()
if let v = option("--method") { o.method = .init(rawValue: v)! }
if let v = option("--spacing") { o.spacing = Double(v)! }
if let v = option("--cut") { o.cut = Double(v)! }
if let v = option("--simplify") { o.simplify = Double(v)! }
if flag("--nocull") { o.cull = false }
let out = option("--out"), png = option("--png"), rawpng = option("--rawpng")
guard args.count == 2 else { print("see the top of main.swift"); exit(2) }
let raw = try input(args[1])
switch args[0] {
case "run":
    let label = Synthetic.make(args[1]) != nil ? args[1] : URL(fileURLWithPath: args[1]).deletingPathExtension().lastPathComponent
    let (report, result, main) = prepare(raw, name: label, o, output: out.map { URL(fileURLWithPath: $0) })
    let json = JSONEncoder(); json.outputFormatting = [.sortedKeys]
    print(String(decoding: try json.encode(report), as: UTF8.self))
    if let png, let result { try MainActor.assumeIsolated { try render(result, URL(fileURLWithPath: png)) } }
    if let rawpng, let main { try MainActor.assumeIsolated { try render(main, URL(fileURLWithPath: rawpng)) } }
    exit(report.error == nil ? 0 : 1)
case "base":
    for row in baseProfile(raw) { print(row) }
default: exit(2)
}
