# PROTOTYPE: which steps turn a raw scan into a printable model?

Throwaway code for [issue #7](https://github.com/dimaportenko/bloody-scanner/issues/7). The answer and the numbers are in that issue.

```sh
scripts/build.sh                                # Mac tool; fetches pinned sources into build/ first
.build/out/Products/Release/meshprep-cli run scan.usdz --method fill --out model.3mf | scripts/show.py
.build/out/Products/Release/meshprep-cli base scan.usdz      # the underside at a range of cut heights
scripts/compare.sh phone.usdz mac.usdz mug.ply banana.ply    # everything, checked with Bambu Studio
scripts/slice.sh model.3mf 0.9                  # stock A1 mini PLA profile, scaled to 90%
scripts/phone.sh scan.usdz                      # builds, installs AND LAUNCHES the test app on the iPhone 13 Pro
```

- `Sources/MeshPrep/Prepare.swift` is the pipeline; the same code runs in the Mac tool and in `App/`.
- `--method remesh` rebuilds the surface on a grid. `--method fill` keeps the original triangles and fills holes with PMP.
- `scripts/phone.sh` needs `Local.xcconfig` (see the example). It uses its own bundle ID and no camera.

No third-party code is committed. `scripts/fetch.sh` downloads it at fixed versions, with its licence files:
[Manifold-Swift](https://github.com/tomasf/manifold-swift) 1.2.1 (MIT) with [Manifold](https://github.com/elalish/manifold) 3.5.5 (Apache-2.0),
[Clipper2](https://github.com/AngusJohnson/Clipper2) (BSL-1.0) and [oneTBB](https://github.com/uxlfoundation/oneTBB) (Apache-2.0);
[PMP](https://github.com/pmp-library/pmp-library) at `2e24fdd` (MIT) with [Eigen](https://eigen.tuxfamily.org) (MPL-2.0).
The script changes two lines of Manifold's `sdf.cpp`; the reason is in the script.
