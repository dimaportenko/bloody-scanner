# PROTOTYPE: first proof

Throwaway code for one question ([issue #6](https://github.com/dimaportenko/bloody-scanner/issues/6)): does a real scan, made on the iPhone 13 Pro, reach Bambu Studio with a good enough shape and size? Never merge this branch to main.

| Step | Command (from this folder) |
| --- | --- |
| Build, sign, install and launch on the phone | `scripts/build-install.sh` |
| Copy captures, models and logs off the phone | `scripts/copy-captures.sh` |
| Reconstruct a capture on the Mac at `.full` | `scripts/mac-tool.sh reconstruct <capture>/Images <capture>/Mac` |
| Convert to a millimetre 3MF and check it | `scripts/convert-check.sh <model.usdz>` |

- **Signing:** copy `app/Local.xcconfig.example` to `app/Local.xcconfig` (git-ignored) and put the team ID there. Xcode must be signed in to an account in that team (Settings > Accounts). Picking the team in Xcode's Signing tab instead writes it into the project file, which must not be committed.
- **Captures** land in `captures/`, which is git-ignored. They show the room: never post them.
- **OBJ** has no unit or up axis, so add for example `--unit m --up y` to the convert command.
- **Sizes:** compare the "tightest turn" line with the caliper. If there are stray pieces, use the main piece's line.
- **Test inputs:** `scripts/mac-tool.sh synth build/synth` writes models of known size; `scripts/mac-tool.sh render build/pictures` writes pictures to try `reconstruct` on.

## Where the app comes from

`app/` is Apple's sample [Scanning objects using Object Capture](https://developer.apple.com/documentation/realitykit/scanning-objects-using-object-capture), under the terms in `app/LICENSE.txt`. Changes:

- our bundle ID, signing from `Local.xcconfig`, iPhone only (the iPad videos are removed), file sharing on, a standard scene manifest
- a start screen with the commit, support flags and limits; the camera stays off until Start scan
- `log.txt` in each capture folder, and `launch.log` in Documents for anything outside a capture
- `.reduced` asked for explicitly, reconstruction errors shown instead of a stuck screen, and a result screen with a share button
- leaving a capture early keeps the photos, and folder names have no colons
