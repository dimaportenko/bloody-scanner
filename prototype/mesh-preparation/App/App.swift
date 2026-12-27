// PROTOTYPE, throwaway (issue #7). Runs the preparation pipeline on the phone and shows time and memory. No camera, no network.
// On launch it works through Documents/input/*.usdz and a few synthetic meshes, printing one JSON line per run.
import MeshPrep
import SwiftUI

@main struct MeshPrepApp: App {
    @State private var lines: [String] = ["commit \(Bundle.main.infoDictionary?["GitCommit"] as? String ?? "?")"]
    var body: some Scene {
        WindowGroup {
            ScrollView { Text(lines.joined(separator: "\n\n")).font(.caption.monospaced()).padding() }
                .task {
                    UIApplication.shared.isIdleTimerDisabled = true
                    await Task.detached(priority: .userInitiated) { runAll { line in Task { @MainActor in lines.append(line) } } }.value
                    UIApplication.shared.isIdleTimerDisabled = false
                }
        }
    }
}

func runAll(_ show: (String) -> Void) {
    let documents = URL.documentsDirectory, input = documents.appending(path: "input"), output = documents.appending(path: "output")
    try? FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
    try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let files = ((try? FileManager.default.contentsOfDirectory(at: input, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "usdz" }.sorted { $0.path < $1.path }
    var jobs: [(String, () throws -> Mesh, Options.Method, Double)] = [("sphere-327k", { Synthetic.make("sphere-327k")! }, .remesh, 0.5), ("box-open", { Synthetic.make("box-open")! }, .remesh, 0.5)]
    for (method, spacing) in [(Options.Method.fill, 0.0), (.remesh, 1), (.remesh, 0.7), (.remesh, 0.5), (.remesh, 0.4)] {
        for f in files { jobs.append((f.deletingPathExtension().lastPathComponent, { try load(f) }, method, spacing)) }
    }
    print("START \(files.count) files, low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled), thermal \(ProcessInfo.processInfo.thermalState.rawValue), memory left \(os_proc_available_memory() / 1_000_000) MB"); fflush(stdout)
    for (name, make, method, spacing) in jobs {
        print("RUN \(name) \(method) \(spacing)"); fflush(stdout)
        do {
            let start = Date(), mesh = try make(), read = Date().timeIntervalSince(start)
            var o = Options(); o.method = method; o.spacing = spacing
            let r = prepare(mesh, name: name, o, output: output.appending(path: "\(name)-\(method)-\(spacing).3mf")).0
            print(String(decoding: try JSONEncoder().encode(r), as: UTF8.self))
            print(String(format: "read %.2f s, thermal %d, memory left %d MB", read, ProcessInfo.processInfo.thermalState.rawValue, os_proc_available_memory() / 1_000_000))
            show(String(format: "%@ %@ %.1f mm: %.1f s, peak %.0f MB, %d triangles, %d open edges, %d piece", name, method.rawValue, spacing, r.total, r.peakMB, r.triangles, r.open, r.pieces) + (r.error.map { " ERROR \($0)" } ?? ""))
        } catch { print("ERROR \(name): \(error)"); show("\(name): \(error)") }
        fflush(stdout)
    }
    print("DONE"); fflush(stdout); show("Done.")
}
