# Mesh tools for Preparation on iPhone

Research for [issue #4](https://github.com/dimaportenko/bloody-scanner/issues/4). Checked 2026-12-27 with Xcode 27.3 and the iOS 27.3 SDK.

## Answer

- **Main:** close the Raw Scan with a small hand-written voxel/signed-distance (SDF) remesh, surfaced by [Manifold](https://github.com/elalish/manifold); use Manifold for the base cut, component split and triangle reduction; write 3MF with [lib3mf](https://github.com/3MFConsortium/lib3mf).
- **Fallback:** keep the original triangles: fill holes and remove stray pieces with [PMP](https://github.com/pmp-library/pmp-library), then hand the result to Manifold for the cut and to lib3mf.
- **No good on-device option:** repairing self-intersections and non-manifold faces *while keeping the original triangles*, under a permissive licence. The remesh avoids the problem by rebuilding the surface.

Approval of this recommendation: delegated.

## Labels

- **Built:** compiled here for iOS arm64 (generic device). Nothing was run on a phone.
- **Ran:** executed here on the Mac, on a synthetic sphere, not on a Raw Scan.
- **Read:** taken from the project's source, headers or documentation.
- **Inferred:** my judgement, not tested.

## Reading the Reconstruction output

- On iOS, `PhotogrammetrySession.Request.Detail` has only `.reduced` (Read: `RealityFoundation.swiftinterface` in the iOS 27.3 SDK).
- A `modelFile` request writes a USDZ file, or a folder for OBJ output (Read: [Apple docs](https://developer.apple.com/documentation/realitykit/photogrammetrysession/request/modelfile(url:detail:geometry:))).
- Model I/O imports STL, OBJ, PLY, USDC and USDZ, and exports STL, OBJ, PLY and USDC. It neither imports nor exports 3MF (Ran on macOS with `canImportFileExtension` / `canExportFileExtension`; recheck on the phone).
- Inferred: textured output duplicates vertices along UV seams, so weld by position before any topology work.

## Apple frameworks

I found no hole filling, manifold repair, boolean, plane cut or decimation call in the Model I/O headers or the RealityKit interface searched.

`MDLVoxelArray` looks like a repair tool: its header says it applies "patches" of `patchRadius` to close holes ([docs](https://developer.apple.com/documentation/modelio/mdlvoxelarray)). **It did not do that here** (Ran on macOS). Input: a 30 mm radius sphere with a hole about 13 mm in radius, 64 divisions, `patchRadius` 0 and 20. Both gave the same result: a closed but blocky shell about one voxel thick, 18,394 mm³ against 112,937 mm³ for the solid, with no voxels across the hole. One synthetic case on macOS, so this is evidence against relying on it, not proof that it never patches.

## Candidates

| Candidate | Covers | Input it needs | iOS arm64 and Swift | Licence | Maintenance |
| --- | --- | --- | --- | --- | --- |
| [Manifold](https://github.com/elalish/manifold) | Booleans, plane cut and trim, split into components, simplify, SDF surfacing (`LevelSet`), hollow by subtracting an inset. No hole filling, no 3MF/STL | **Closed manifold only**; the SDF route takes no mesh | Built, with C bindings and through [Manifold-Swift](https://github.com/tomasf/manifold-swift) | Apache-2.0 | v4.0.0, 2026-12-09 |
| [meshoptimizer](https://github.com/zeux/meshoptimizer) | Decimation, pruning small parts | Any indexed triangles; output not guaranteed manifold (Inferred) | Built; C API | MIT | v1.3, 2026-09-25 |
| [PMP](https://github.com/pmp-library/pmp-library) | Hole filling, decimation, remeshing, smoothing, connected components, STL/OBJ/PLY read and write. No plane cut function, no 3MF | Holes fine. **Non-manifold faces are rejected** (`TopologyException`) | Built at iOS 26 target (`std::from_chars`); C++, needs interop | MIT; bundles Eigen (MPL-2.0) | Commits 2026-12; last release 3.0.0, 2023 |
| [lib3mf](https://github.com/3MFConsortium/lib3mf) | 3MF read and write, STL writer | Any triangles | Built and linked at iOS 26 target; C header type-checks from Swift | BSD-2-Clause | v2.5.0, 2026-02-24 |
| [MeshLib](https://github.com/MeshInspector/MeshLib) | Nearly everything, including repair, offset, trim, 3MF | Messy input | Not tried. README lists Windows, macOS, Linux, WebAssembly; no iOS | **Non-commercial, educational or evaluation only** | v3.2.1.282, 2026-12-23 |
| [CGAL](https://github.com/CGAL/cgal) | Alpha wrapping (watertight output from triangle soup), hole filling, clipping, simplification | Alpha wrap takes messy soup | Not tried; header-only C++ with Boost | **GPL-3.0+** for the packages checked; commercial licence sold | v6.2.1, 2026-09-04 |
| [libigl](https://github.com/libigl/libigl) | Winding number, signed distance, marching cubes, decimation: ingredients for a remesh | Winding number tolerates messy input | Not tried; header-only C++ with Eigen | MPL-2.0 core; `igl_copyleft` GPL; `igl_restricted` has other terms | v2.6.4, 2026-09-15 |
| [OpenVDB](https://github.com/AcademySoftwareFoundation/openvdb) | Mesh to level set, offset, surfacing | Signed conversion **requires a closed surface**; unsigned does not | Not tried; needs oneTBB | Apache-2.0 | v14.0.0, 2026-10-29 |
| [geogram](https://github.com/BrunoLevy/geogram) | Repair, hole filling, decimation, remeshing, CSG | Messy input (repair module) | Not tried; iOS build issues appear in its tracker | BSD-3-Clause; third-party parts not audited | v1.10.2, 2026-11-25 |
| [MeshFix](https://github.com/MarcoAttene/MeshFix-V2.1) | Repair of raw digitised meshes into one watertight mesh | Messy input; assumes one solid | Not tried | **GPL-3.0+**, or a commercial contract | Last push 2026-05 |
| [ManifoldPlus](https://github.com/hjwdzh/ManifoldPlus) | Watertight conversion | Triangle soup | Not tried | **Non-commercial only** | Last push 2023 |
| [Open3D](https://github.com/isl-org/Open3D) | General mesh and point cloud processing | Not checked | Not tried; very large | Not checked in detail | v0.20.0, 2026-09-16 |

### Size (Built)

- Manifold, oneTBB, Clipper2, Manifold-Swift and part of meshoptimizer, linked into one dylib and stripped: **2.3 MB**.
- lib3mf with everything force-loaded, stripped: **2.9 MB**.
- PMP static library, unstripped: 1.5 MB.
- Not measured for the others.

### What the licences mean here

This is a public repo and a personally installed app. Readings below are Inferred, not legal advice.

- **MIT, BSD, Apache-2.0:** use and publish freely; keep the copyright and licence texts, and include them if a binary is ever distributed. lib3mf's bundled libzip and zlib carry their own notices.
- **MPL-2.0** (Eigen, libigl core): changes to MPL files stay MPL; the app's own files are unaffected.
- **GPL** (CGAL, MeshFix, `igl_copyleft`): private use is unrestricted, but anyone distributing the combined app must license it under the GPL. A public repo that depends on it invites exactly that, so avoid.
- **MeshLib** ([LICENSE](https://github.com/MeshInspector/MeshLib/blob/master/LICENSE)): free only for non-commercial, evaluation or education, forbids modification, and AMV can terminate it. A personal app fits today; the public repo's users and any later sale would not.

## What ran on the synthetic sphere

| Step | Result |
| --- | --- |
| Manifold built from a sphere with its top cut off (56 open edges) | Rejected: `Not manifold` |
| Same after `MeshGL::Merge()` | Still `Not manifold`: `Merge` welds edges, it does not fill holes |
| Own SDF (brute-force distance, sign from winding number) into `LevelSet`, 2 mm edges | Closed, no error, genus 0, 111,747 mm³ against 112,937 mm³; the opening was closed with a flatter top |
| Hollow: subtract an inset level set, 1.6 mm wall | No error, one part |
| `TrimByPlane` on the closed sphere | No error, flat base at the requested height |
| meshoptimizer to one eighth of the triangles | Stayed closed; accepted by Manifold |
| `Manifold::Simplify(0.1)` | 8,192 to 3,314 triangles |

The test used macOS builds of the same sources. It shows the pipeline works on an easy shape, not that it works on a Raw Scan.

## Shortlist for the preparation prototype

### Main: SDF remesh, Manifold, lib3mf

1. Read USDZ or OBJ with Model I/O; convert metres to millimetres.
2. Weld by position and drop small components (own code, union-find).
3. Sample distance to the triangles (bounding volume tree) with the sign from a winding number; surface it with `Manifold.levelSet`.
4. `trim(by:originOffset:)` slightly above the scanned bottom for the flat base; `decompose()` and keep the largest part.
5. `simplify(epsilon:)`, which keeps the result manifold.
6. Write 3MF with lib3mf; binary STL by hand is the quick first check.

Why: it accepts holes, self-intersections and non-manifold input because the output surface is new, every later step has a manifold to work on, and all licences are permissive.

Risks to measure in the prototype:

- **Detail** is limited by the grid spacing. Start near the 0.4 mm nozzle width and compare.
- **Time and memory** grow with the cube of resolution. My brute-force sampler does not scale; it needs a bounding volume tree and a fast winding number. Not measured on the phone.
- **Large openings** (an unscanned underside) will be closed with a guessed surface; cut above it.
- **Sign convention:** Manifold's `LevelSet` is positive *inside* (Read: `src/sdf.cpp`). Manifold-Swift's doc comment says negative is inside but passes the function through unchanged, so follow the C++ rule.
- **Wrapper lag:** Manifold-Swift 1.2.1 (MIT, small project) pins a Manifold 3.5.x-era commit, not 4.0.0. If that hurts, call Manifold's C bindings directly. It needs Swift C++ interoperability.

meshoptimizer is optional: add it only if `simplify` is too slow or too weak.

### Fallback: PMP hole filling, Manifold, lib3mf

Weld, drop non-manifold faces (which opens more holes), remove small components, `pmp::fill_hole` on each boundary loop, then Manifold for `TrimByPlane` and the same writers. Try it if the remesh loses too much detail or is too slow. It keeps the original surface but does not repair self-intersections, and fails on tangled input.

### Hollowing

Recommend leaving it out of v1: Bambu Studio's infill already decides how much material goes inside (Inferred). The inset level set covers it if wanted.

## Not verified

- Anything on the iPhone itself: speed, memory, heat.
- Behaviour on a real Raw Scan.
- Whether Bambu Studio opens the 3MF or STL files at the right size; no file was written or opened.
- Build of MeshLib, CGAL, libigl, OpenVDB, geogram, MeshFix, ManifoldPlus or Open3D for iOS.

## How the builds were done

- CMake, `CMAKE_SYSTEM_NAME=iOS`, `arm64`, static, Release: Manifold (`MANIFOLD_PAR=OFF`) and meshoptimizer at iOS 18; PMP and lib3mf at iOS 26 (lib3mf needs its `libzip`, `zlib`, `fast_float` and `cpp-base64` submodules).
- PMP's library target compiled, though CMake reported an install-export error for `predicates`.
- `xcodebuild -destination 'generic/platform=iOS'` on a small Swift package calling Manifold-Swift and meshoptimizer.
