// swift-tools-version: 6.0
// PROTOTYPE, throwaway. Run scripts/fetch.sh first: the fallback compiles PMP from build/fetch.
import PackageDescription

let pmp = "build/fetch/pmp-library"
let package = Package(
    name: "MeshPrep",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [.library(name: "MeshPrep", targets: ["MeshPrep"])],
    dependencies: [.package(path: "build/fetch/manifold-swift")],
    targets: [
        .target(name: "PMP", path: pmp,
                sources: ["src/pmp/surface_mesh.cpp"] + ["hole_filling", "fairing", "remeshing", "numerics", "laplace", "triangulation",
                    "normals", "curvature", "differential_geometry", "distance_point_triangle", "utilities"]
                    .map { "src/pmp/algorithms/\($0).cpp" },
                publicHeadersPath: "src",
                cxxSettings: [.headerSearchPath("external/eigen-5.0.1"), .unsafeFlags(["-Wno-everything"])]),
        .target(name: "CPMPFill", dependencies: ["PMP"],
                cxxSettings: [.headerSearchPath("../../\(pmp)/external/eigen-5.0.1"), .headerSearchPath("../../\(pmp)/src")]),
        .target(name: "MeshPrep", dependencies: ["CPMPFill", .product(name: "Manifold", package: "manifold-swift")],
                swiftSettings: [.interoperabilityMode(.Cxx), .swiftLanguageMode(.v5), .unsafeFlags(["-Ounchecked"])]),
        .executableTarget(name: "meshprep-cli", dependencies: ["MeshPrep"],
                          swiftSettings: [.interoperabilityMode(.Cxx), .swiftLanguageMode(.v5)]),
    ],
    cxxLanguageStandard: .cxx20
)
