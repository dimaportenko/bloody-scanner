# Publishable fixtures that stand in for a real scan

Research for [#5](https://github.com/dimaportenko/bloody-scanner/issues/5), done 2026-12-27. The recommendation is recorded as "approval delegated".

## Short answer

Use three kinds of fixture:

1. **Synthetic meshes generated in test code**, for exact dimensions and known defects. No files, runs anywhere.
2. **Three YCB meshes (CC BY 4.0, about 3.1 MB)**, committed with attribution, for real scan noise: holes and stray pieces.
3. **Apple's Rock36 sample**: commit the 4.6 MB USDZ for the loading path; download the 36 photos only for a reconstruction test run on a Mac.

**Reconstruction cannot run in the iOS Simulator or on standard GitHub-hosted macOS runners.** It runs on the M1 Pro Mac. CI covers only the steps after reconstruction.

## Where reconstruction runs

`PhotogrammetrySession.isSupported` "returns true if the current hardware supports Object Capture" ([Apple](https://developer.apple.com/documentation/realitykit/photogrammetrysession/issupported)). A small program printed it, with the Metal device's capabilities:

| Where | Metal device | Ray tracing / Apple7 | `isSupported` |
|---|---|---|---|
| M1 Pro Mac, Xcode 27.3 | Apple M1 Pro | yes / yes | **true** |
| iOS 27.2 Simulator on that Mac | Apple iOS simulator GPU | no / no | **false** |
| `macos-15` (M1 virtual, 7 GB) | Apple Paravirtual device | no / no | **false** |
| `macos-26` (M1 virtual, 7 GB) | Apple Paravirtual device | no / no | **false** |
| `xcode-27` (M1 virtual, 7 GB, macOS 27.0.1) | Apple Paravirtual device | no / no | **false** |
| `macos-26-intel` | Apple Paravirtual device | no / no | **false** |

The runner rows come from [workflow run 52160654450](https://github.com/dimaportenko/bloody-scanner/actions/runs/52160654450), a temporary probe whose branch was deleted afterwards. GitHub deletes run logs after a retention period.

- That the missing GPU features are *why* it is unsupported is an inference. Apple's pages checked here give no hardware list; [WWDC21](https://developer.apple.com/videos/play/wwdc2021/10076/) says only that the API runs on "recent Intel-based Macs" and Apple silicon. Gate on `isSupported`, not on a chip name.
- Not tested: GitHub's paid larger runners. `macos-*-xlarge` is M2 with "GPU hardware acceleration" ([larger runners](https://docs.github.com/en/actions/reference/runners/larger-runners)).
- A self-hosted Mac runner is a bad fit: GitHub says they "should almost never be used for public repositories" ([secure use](https://docs.github.com/en/actions/reference/security/secure-use)).
- Standard runners are free for public repositories ([runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)).
- On-device capture cannot be simulated: Apple's [Object Capture sample](https://developer.apple.com/documentation/realitykit/scanning-objects-using-object-capture) "does not compile for Simulator" and needs a LiDAR iPhone or iPad with A14 or later.

### Measured on the M1 Pro (Rock36, 36 photos)

| Detail | Time | Peak resident memory of the test process | Output | Triangles | Open edges | Pieces |
|---|---|---|---|---|---|---|
| `.preview` | 49 s | 2.1 GB | 1.9 MB USDZ | 25,000 | 0 | 1 |
| `.reduced` | 106 s | 3.0 GB | 9.7 MB USDZ | 25,000 | 0 | 1 |

One run each. Both printed an Apple Neural Engine compile error and still finished. A good photo set gives a clean, closed mesh, so **reconstruction output is not a source of defect fixtures**.

## Fixture 1: synthetic meshes (generated, not committed as files)

Suggested home: `Tests/Fixtures/SyntheticMeshes.swift`. These are our own code, so there is no third-party licence. The counts are what the construction should give; they have not been implemented yet.

| Fixture | Construction | What a test can assert |
|---|---|---|
| Reference box | 40 × 30 × 20 mm, 12 triangles | exact size, closed, volume 24,000 mm³ |
| Hole | reference box minus one face (2 triangles) | 4 open edges |
| Non-manifold edge | two cubes sharing one edge | 1 edge with 4 faces |
| Floating piece | reference box plus a 2 mm cube 10 mm away | 2 pieces; small one removed |
| No flat base | icosphere, radius 20 mm | base cut leaves a flat face of known diameter |
| Wrong units | reference box in metres (0.04 × 0.03 × 0.02) | converted to millimetres once, not twice |
| Too large | 200 mm cube | exceeds the A1 mini's 180 × 180 × 180 mm [Build Volume](https://bambulab.com/en/a1-mini/tech-specs) |
| Too many triangles | icosphere, 7 subdivisions | 327,680 triangles (20 × 4⁷) before simplification |
| Inverted normals | reference box with reversed winding | negative signed volume detected |

## Fixture 2: YCB real-scan meshes (commit)

Source and file table: [YCB Object and Model Set download page](http://ycb-benchmarks.s3-website-us-east-1.amazonaws.com/), which states:

> License for the data set: Creative Commons Attribution 4.0 International (CC BY 4.0)

The [AWS Open Data entry](https://registry.opendata.aws/ycb-benchmarks/) says the same and names Yale and Berkeley as managers. The [licence](https://creativecommons.org/licenses/by/4.0/legalcode.txt) grants the right to "reproduce and Share the Licensed Material, in whole or in part" and to share adapted material. **Redistribution in this public repo is allowed**, provided we credit the creators, link the licence and the source, and say if we changed a file.

Files are at `https://ycb-benchmarks.s3.amazonaws.com/data/…`. Counts below were measured after welding identical vertex positions.

| Commit as `Tests/Fixtures/ycb/…` | From | Size | Triangles | Open edges | Pieces (triangles each) |
|---|---|---|---|---|---|
| `025_mug_tsdf.ply` | `berkeley/025_mug/025_mug_berkeley_meshes.tgz` (12.8 MB), `tsdf/nontextured.ply` | 1.49 MB | 30,341 | 2,385 | 5 (30,297 / 25 / 16 / 2 / 1) |
| `011_banana_tsdf.ply` | `berkeley/011_banana/011_banana_berkeley_meshes.tgz` (9.0 MB), `tsdf/nontextured.ply` | 0.63 MB | 12,777 | 1,003 | 2 (12,771 / 6) |
| `077_rubiks_cube_16k.ply` | `google/077_rubiks_cube_google_16k.tgz` (5.8 MB), `google_16k/nontextured.ply` | 0.99 MB | 16,384 | 0 | 1 |

- The two TSDF meshes are the defective Raw Scans. The Rubik's cube is a clean closed control.
- Keep the bytes unchanged. The TSDF files are binary PLY with unshared vertices (three per triangle), so a loader must weld them. The cube is ASCII PLY, so both readers get exercised.
- The `textured.obj` versions of the same TSDF meshes give different open-edge counts (mug 555, banana 529). Assert only against the files listed.
- Units are metres. This is inferred from the extents (mug 0.094 × 0.112 × 0.075); no caliper reference for these files was checked.
- Add `Tests/Fixtures/ycb/ATTRIBUTION.md`: "YCB Object and Model Set, http://www.ycbbenchmarks.com/, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Files renamed, otherwise unchanged."

YCB also has photos, but the high-resolution set for one object is 1.4 to 1.6 GB, too large for a test download. Their reconstruction was not tried.

## Fixture 3: Apple's Rock36 sample

From [Creating a photogrammetry command-line app](https://developer.apple.com/documentation/realitykit/creating-a-photogrammetry-command-line-app); direct [zip](https://docs-assets.developer.apple.com/published/8ca2a2cfae7e/CreatingAPhotogrammetryCommandLineApp.zip), 283 MB. Its `LICENSE.txt`, apart from the Swift Argument Parser notice (Apache 2.0):

> Copyright © 2025 Apple Inc.
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

**Redistribution is allowed if the notice travels with the files.** The licence does not mention the `Data/` folder by name; reading it as covering the photos and models ("the rest of this sample") is our interpretation.

| Item | Size | Use |
|---|---|---|
| `Data/Rock36_reduced.usdz` | 4.6 MB, 25,000 triangles, 12 open edges, 1 piece | commit to `Tests/Fixtures/apple/` with `LICENSE.txt`: tests loading USDZ, the reconstruction output format |
| `Data/Rock36Images.zip` | 72 MB, 36 HEIC at 4032 × 3024 | **do not commit**; download into a git-ignored cache for a local reconstruction test |

All 36 photos carry a disparity map and none carries GPS data. Apple says that with depth data RealityKit works out the real size ([capturing photographs](https://developer.apple.com/documentation/realitykit/capturing-photographs-for-realitykit-object-capture)). The rock's true dimensions are not published, so it cannot prove True Size.

## Rejected or not needed

| Source | Why |
|---|---|
| [Stanford 3D Scanning Repository](https://graphics.stanford.edu/data/3Dscanrep/) | free to redistribute, but "not to be used for commercial purposes" without permission |
| [ETH3D](https://www.eth3d.net/) | CC BY-NC-SA 4.0: non-commercial and share-alike; room and scene scale |
| [Google Scanned Objects](https://research.google/blog/scanned-objects-by-google-research-a-dataset-of-3d-scanned-common-household-items/) | CC BY 4.0 and usable, but adds nothing over YCB for this set; meshes not inspected |
| [Three D Scans](https://threedscans.com/) | search results quote "free to use without copyright restrictions", but that statement was not found on the site pages fetched |

## Repository limits

GitHub warns above 50 MiB per file, blocks above 100 MiB and recommends repositories under 1 GB ([large files](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github)). The committed set is about 8 MB, so Git LFS is not needed (its free quota is 10 GiB storage and 10 GiB bandwidth on GitHub Free, [billing](https://docs.github.com/en/billing/concepts/product-billing/git-lfs)).

## What runs where

| Where | What |
|---|---|
| CI (hosted runner or Simulator) | mesh loading, defect detection, preparation, sizing, export, with fixtures 1, 2 and the USDZ |
| This Mac only | reconstruction from Rock36, gated on `isSupported` so a skip is visible rather than a pass |
| iPhone only | guided capture, on-device reconstruction, heat, memory and storage behaviour there |
| A person | True Size against a caliper, print quality, whether a real Subject reconstructs well |
