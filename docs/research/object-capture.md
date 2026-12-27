# Object Capture on iPhone 13 Pro, and what the Mac adds

Research for [issue #2](https://github.com/dimaportenko/bloody-scanner/issues/2). Checked 2026-12-27 with Xcode 27.3 (iOS 27.3 and macOS 27.3 SDKs) on an M1 Pro Mac with 16 GB. The phone was not touched.

Each claim is marked:

- **[doc]** stated by Apple in documentation, a WWDC session or sample code
- **[SDK]** read from, or typechecked against, the installed SDK
- **[Mac]** observed by running code on the Mac
- **[unverified]** inferred, reported by a third party, or not found

## Short answer

The iPhone 13 Pro meets Apple's stated requirements for both guided capture and reconstruction on the device. The phone offers one detail level, `.reduced` (under 50k triangles). The Mac can reconstruct the same images at `.medium`, `.full`, `.raw` or `.custom`. Start from Apple's guided capture sample, reconstruct on the phone, then reconstruct the same images again on the Mac.

One finding affects the product: Apple's sample tells the user a subject should be larger than 8 cm (3 in) in each dimension, so the 5-8 cm end of our range is doubtful.

## Support

- The sample needs a LiDAR Scanner, an A14 or later, and iOS 18 or later. **[doc]** [1] Object Capture is available on iPhone 12 Pro, iPad Pro 2021 and later models. **[doc]** [2] The 13 Pro (A15, LiDAR) meets this.
- The same sample captures and reconstructs on the device. **[doc]** [1][2]
- Capture and reconstruction have separate checks: `ObjectCaptureSession.isSupported` and `PhotogrammetrySession.isSupported`. **[SDK]** Their values on this phone are **[unverified]** until a run.
- This Mac: `PhotogrammetrySession.isSupported` is `true`. **[Mac]**
- `ObjectCaptureSession` and `ObjectCaptureView` are iOS only. `PhotogrammetrySession` is on both platforms. **[SDK]**

## Detail levels and formats

The iOS SDK declares a single case. **[SDK]**

```swift
public enum Detail : Int, Hashable {   // iOS interface
  case reduced
  ...
}
```

The macOS interface adds `preview`, `medium`, `full`, `raw` (each `@available(iOS, unavailable)`) and `custom` (macOS 14). `PhotogrammetrySession.Request.Detail.medium` fails to typecheck for iOS. **[SDK]**

| Level | Triangles | File | Texture | Phone | Mac |
| --- | --- | --- | --- | --- | --- |
| preview | <25k | ~5 MB | 1k | no | yes |
| reduced | <50k | ~10 MB | 2k | **yes** | yes |
| medium | <100k | ~30 MB | 4k | no | yes |
| full | <250k | ~100 MB | 8k | no | yes |
| raw | <30M | varies | 8k, several | no | yes |
| custom | you choose | varies | up to 16k | no | yes |

Numbers from [3]. **[doc]** A third party measured about 25k triangles from `.reduced` on a phone and 331k from `.raw` on a Mac with the same images, of a room [10]. **[unverified]**

Mac only, also: `Configuration.customDetailSpecification` (maximum polygon count, texture maps) and `meshPrimitive` (`.triangle` or `.quad`, macOS 15). **[SDK]**

**Output files**

- `.modelFile(url:)` writes USDZ when the URL ends in `.usdz`, and OBJ with USDA and textures when the URL is a directory. **[doc]** [4][5] The documentation gives no platform limit for the directory form, but Apple's iOS sample only writes USDZ. OBJ output on the phone is **[unverified]**.
- There is no STL or 3MF output from `PhotogrammetrySession`. **[SDK]**

**Mesh access on the phone**

- `.modelEntity` returns a `ModelEntity` on iOS, and its vertex positions and triangle indices can be read through `mesh.contents`. Typechecked for iOS. **[SDK]**
- `.pointCloud`, `.poses` and `.bounds` requests are also on iOS. **[SDK]**
- ModelIO on the Mac reports it can import USDZ and export STL and OBJ, but not export USDZ. **[Mac]** A real USDZ to STL conversion was not run.

## Size and accuracy

- "If your source images contain depth data, RealityKit uses it to calculate the real-world size of the scanned object." Without depth the model may need scaling by hand. **[doc]** [6]
- Guided capture saves LiDAR data in the images, and Mac reconstruction uses it. **[doc]** [2]
- A hand-made `PhotogrammetrySample` takes `depthDataMap` (for scale) and `gravity`. `PhotogrammetrySample(contentsOf:)` loads them from a captured file. **[SDK]** **[doc]** [7]
- Units are metres (RealityKit's unit). The `metersPerUnit` value in the files is **[unverified]** until we read a real one.
- **No accuracy figure was found** in Apple's documentation or the sessions read here. **[unverified]**
- One forum answer signed as Apple DTS reports a 130 x 80 x 50 mm box coming out about 135 x 86 x 55 mm (4-10% large) after guided capture and Mac reconstruction [11]. I could only read it through a third-party mirror, because Apple's forum blocked the fetch. **[unverified]** If it is typical, the 3% pass mark in #6 fails and the app would need a scale correction.

## Subjects and flipping

- Size: the sample's help says "Between 3in and 6ft in size" and, when detection fails, "It should be larger than 3in (8cm) in each dimension." **[doc]** [1]
- Avoid subjects that are very thin, highly reflective, transparent or translucent. Single-colour or very smooth surfaces may not give enough detail to match. **[doc]** [6]
- LiDAR improves low-texture subjects. Reflective, transparent and very thin ones still fail. **[doc]** [2]
- Use diffuse light and about 70% overlap between shots. **[doc]** [6]

**Underside**

- After a pass, call `beginNewScanPassAfterFlip()`, turn the subject, and select the box again. All images go to the same folder and reconstruction stitches the passes. **[doc]** [2][8]
- `.objectNotFlippable` feedback means stitching a flipped pass is unlikely, usually for low-texture subjects. Use `beginNewScanPass()` at another height instead. **[doc]** [9]
- Flip only rigid subjects. Avoid flipping ones with symmetric or repeating texture. Apple recommends three passes, with overlap between them. **[doc]** [2]
- `.stitchingIncomplete` is reported when passes could not be joined. **[SDK]**

## Raw data and the Mac

- `ObjectCaptureSession.start(imagesDirectory:configuration:)` writes images to a folder we choose, which must be empty. **[doc]** [12] The images carry LiDAR data and can be copied to a Mac and reconstructed there. **[doc]** [2]
- `isOverCaptureEnabled = true` keeps capturing past the phone's limit. The phone skips the extra images and the Mac can use them. **[doc]** [13] The sample already sets it. **[doc]** [1]
- The sample stores each capture in `Documents/<timestamp>/` with `Images/`, `Checkpoint/` and `Models/`. It deletes `Checkpoint/` after reconstruction and keeps the images. **[doc]** [1]
- The sample does **not** enable file sharing in its build settings, although a source comment says to. **[doc]** [1] To get images off the phone, add `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`, or run `xcrun devicectl device copy from --domain-type appDataContainer`. Neither was tried. **[unverified]**
- Mac-only extras: the higher detail levels, custom settings, and more images. Apple says high-memory Macs take up to 2000. **[doc]** [14] This Mac reports 1000 images and 16384 px maximum. **[Mac]**

## Limits

| Limit | What is known |
| --- | --- |
| Images on phone | Read `session.maximumNumberOfInputImages` or `PhotogrammetrySession.limits` at run time. **[SDK]** Apple publishes no number. **[unverified]** |
| Minimum images | The sample waits for 10 before offering to move on. **[doc]** [1] Apple's 2021 guidance was 20-200. **[doc]** [5] |
| Memory | No published figure. The session may emit `.automaticDownsampling`. **[SDK]** The sample releases the capture session before reconstructing to free GPU and memory. **[doc]** [1] |
| Storage | Both sessions have an `insufficientStorage(requiredBytes:)` error. **[SDK]** Sizes per capture are **[unverified]**. |
| Heat | Nothing found. **[unverified]** |
| Foreground | Capture pauses when `ObjectCaptureView` is hidden. **[doc]** [1] The sample disables the idle timer. **[doc]** [1] Whether reconstruction survives backgrounding on iOS is not documented. `BGContinuedProcessingTask` with GPU depends on device support [15], which is **[unverified]** for this phone. Keep the app in front. |

## Starting point

**[Scanning objects using Object Capture](https://developer.apple.com/documentation/realitykit/scanning-objects-using-object-capture)** (`GuidedCaptureSample`) is the shortest way to a first scan. It does guided capture, flip passes and on-device reconstruction to `model-mobile.usdz`. **[doc]** It builds with Xcode 27.3 for a generic iOS device with signing off. **[SDK]** It does not run in the Simulator. **[doc]**

For the Mac there is [Building an object reconstruction app](https://developer.apple.com/documentation/realitykit/building-an-object-reconstruction-app), or the short script below.

**Licence.** Both downloads carry a `LICENSE.txt` with "Copyright © 2024 Apple Inc." and MIT-style terms: use, copy, modify, publish and distribute are allowed if the copyright and permission notice stay with the code. **[doc]** It can go in this public repo with `LICENSE.txt` kept. The sample puts the development team ID into the bundle identifier through `SAMPLE_CODE_DISAMBIGUATOR`, so set our own identifier and keep the team in the git-ignored `Local.xcconfig`.

## Only a run on the phone can settle

1. Both `isSupported` values.
2. The image limit and maximum image size on this phone.
3. Reconstruction time, peak memory, heat and battery.
4. Images and file sizes per capture.
5. Real triangle count at `.reduced`, and whether the mesh is closed, has a floor attached or has stray pieces.
6. Size error against a ruler, on the phone and on the Mac.
7. Whether flipped passes stitch for our subject.
8. Whether OBJ directory output works on the phone, and the units in the USDZ.
9. What happens if the app is backgrounded or locked during reconstruction.
10. The smallest subject that is detected.

## Recommended recipe for the first real scan

Approval delegated.

**Subject:** rigid, matte, with plenty of non-repeating texture, 10-15 cm, at least 8 cm in every dimension, no private details.

**Setup:** plain surface with room to walk all round, even diffuse light, no direct sun or lamp glare. Measure three dimensions first.

**App** (on a `prototype/` branch, sample plus `LICENSE.txt`):

1. Change the bundle identifier and signing as above.
2. Add `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`.
3. Log both `isSupported` values, `PhotogrammetrySession.limits`, the image count, reconstruction start and end, and every session output.
4. Leave `isOverCaptureEnabled` and the default `.reduced` as they are.

**Capture:** object mode (not area mode). Adjust the box to fit the subject. Three passes: one orbit, then flip and orbit, then flip again and orbit. If the app says the subject should not be flipped, take three heights without flipping.

**Reconstruct:** on the phone, app in front, screen awake, preferably charged and cool.

**Then on the Mac:** copy the whole capture folder into the git-ignored `captures/`, and run this on `Images/` (typechecked, not run):

```swift
// swift recon.swift <Images folder> <new output folder>
import Foundation
import RealityKit

let args = CommandLine.arguments
let input = URL(fileURLWithPath: args[1], isDirectory: true)
let output = URL(fileURLWithPath: args[2], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let session = try PhotogrammetrySession(input: input)
try session.process(requests: [
    .modelFile(url: output, detail: .full),   // OBJ, USDA and textures
    .modelFile(url: output.appendingPathComponent("full.usdz"), detail: .full),
])
for try await message in session.outputs {
    switch message {
    case .requestError(_, let error): print("error", error)
    case .invalidSample(let id, let reason): print("invalid", id, reason)
    case .skippedSample(let id): print("skipped", id)
    case .automaticDownsampling: print("downsampled")
    case .stitchingIncomplete: print("stitching incomplete")
    case .requestComplete(_, let result): print("done", result)
    case .processingComplete: exit(0)
    case .processingCancelled: exit(1)
    default: break
    }
}
```

**Compare:** triangle count, holes, stray pieces and the three dimensions, for the phone's `.reduced` and the Mac's `.full`. Under 250k triangles is plenty to judge the shape; try `.raw` only if detail looks lacking. The OBJ is in metres, so scale by 1000 for millimetres (#3 covers what Bambu Studio does with units).

## Sources

1. [Scanning objects using Object Capture](https://developer.apple.com/documentation/realitykit/scanning-objects-using-object-capture), and the downloaded sample's source and strings
2. [WWDC23 10191, Meet Object Capture for iOS](https://developer.apple.com/videos/play/wwdc2023/10191/)
3. [PhotogrammetrySession.Request.Detail](https://developer.apple.com/documentation/realitykit/photogrammetrysession/request/detail)
4. [Request.modelFile(url:detail:geometry:)](https://developer.apple.com/documentation/realitykit/photogrammetrysession/request/modelfile(url:detail:geometry:))
5. [WWDC21 10076, Create 3D models with Object Capture](https://developer.apple.com/videos/play/wwdc2021/10076/)
6. [Capturing photographs for RealityKit Object Capture](https://developer.apple.com/documentation/realitykit/capturing-photographs-for-realitykit-object-capture)
7. [PhotogrammetrySample.depthDataMap](https://developer.apple.com/documentation/realitykit/photogrammetrysample/depthdatamap)
8. [beginNewScanPassAfterFlip()](https://developer.apple.com/documentation/realitykit/objectcapturesession/beginnewscanpassafterflip())
9. [Feedback.objectNotFlippable](https://developer.apple.com/documentation/realitykit/objectcapturesession/feedback-swift.enum/objectnotflippable)
10. [Third-party notes on quality limits](https://github.com/burakSahinkaya/ObjectScanner/blob/main/docs/what-limits-quality.md)
11. [Apple Developer Forums 762525](https://developer.apple.com/forums/thread/762525), read through a mirror
12. [start(imagesDirectory:configuration:)](https://developer.apple.com/documentation/realitykit/objectcapturesession/start(imagesdirectory:configuration:))
13. [isOverCaptureEnabled](https://developer.apple.com/documentation/realitykit/objectcapturesession/configuration-swift.struct/isovercaptureenabled)
14. [WWDC24 10107, Discover area mode for Object Capture](https://developer.apple.com/videos/play/wwdc2024/10107/)
15. [Performing long-running tasks on iOS and iPadOS](https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados)

SDK claims come from `RealityFoundation.swiftinterface` (`PhotogrammetrySession`, `PhotogrammetrySample`) and `_RealityKit_SwiftUI.swiftinterface` (`ObjectCaptureSession`) in the iPhoneOS and MacOSX 27.3 SDKs.
