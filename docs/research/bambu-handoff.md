# Getting a model into Bambu Studio at the right size

Research for [issue #3](https://github.com/dimaportenko/bloody-scanner/issues/3), done 2026-12-27.

Each claim is marked by how it is known:

- **[test]** run here against the installed Bambu Studio 02.09.02.65 (macOS)
- **[source]** read in [bambulab/BambuStudio at tag v02.09.02.65](https://github.com/bambulab/BambuStudio/tree/v02.09.02.65)
- **[doc]** the vendor's or standard's own documentation
- **[inferred]** reasoning from the above, not checked directly

## Short answer

Have the app write a **3MF with `unit="millimeter"`** (Z up, one object, closed, flat base on Z = 0), share it with the system share sheet, **AirDrop** it to the Mac and open it from Downloads in Bambu Studio. Binary STL with millimetre values is an acceptable fallback. Never hand over STL, OBJ or USDZ with values in metres. (Recommendation; approval delegated.)

## Formats and units

Bambu Studio on macOS imports 3MF, STL, STEP, OBJ, AMF, SVG, OLTP, glTF/GLB, FBX, USD/USDA/USDC/USDZ, ABC and PLY ([Top toolbar wiki][toolbar] [doc]; [`GUI_App.cpp`][guiapp], [`Model.cpp`][model] [source]).

| Format | Unit in the file | What Bambu Studio does |
| --- | --- | --- |
| 3MF | `unit` on `<model>`: micron, millimeter, centimeter, inch, foot, meter; default millimeter ([3MF core spec][3mf] [doc]) | Converts to mm. A 20 mm cube written as mm, as `2` cm, as `0.02` m and with no unit all loaded as 20 mm [test]. `foot` is not in the converter and would be read as mm ([`bbs_3mf.cpp`][bbs] `bbs_get_unit_factor` [source]) |
| STL | None: only normals and vertices ([Library of Congress][stl] [doc]) | Numbers are taken as mm. A `0.02` cube loaded as 0.02 mm [test] |
| OBJ | None used | Numbers are taken as mm [test] |
| USD/USDZ | `metersPerUnit` ([Apple][usd] [doc]) | **Ignored.** Converted through Apple's ModelIO to a temporary STL ([`ModelIO.mm`][modelio] [source]). Cubes declared as 0.02 m and 2 cm loaded as 0.02 mm and 2 mm [test] |
| STEP | Carries units | A CAD solid format, not a sensible target for a scanned mesh [inferred] |
| AMF, glTF, FBX, PLY, ABC | | Unit handling not checked |

### When the file has no unit

In the window only ([`Plater.cpp`][plater], around line 13322 [source]; the dialog itself was not triggered here):

- Total mesh volume of 8 mm³ or more: nothing happens, the numbers are millimetres.
- Below 8 mm³: it asks "The object size in the file is very small. Would you like to import it using millimeters as the default unit?". Yes multiplies by **1000 if the volume is below 0.008**, otherwise by **25.4** (inches).

So a unitless file in metres is only converted correctly if the subject's volume is under 8 litres (a 20 cm cube). A larger subject in metres would be scaled by 25.4 and come out about 40 times too small [inferred from the thresholds]. This falls inside the app's 5-50 cm range.

The command line does none of this guessing [test].

Object Capture and RealityKit work in metres ([Apple][usd] [doc] for RealityKit; the raw scan's own units are issue #2's subject), so the app must multiply by 1000 or declare `unit="meter"` in 3MF.

### Other import behaviour

- A 3MF not made by Bambu loads geometry and colour only, not settings ([`Plater.cpp`][plater] [source]).
- Opening a single 3MF from Finder starts a new project and imports it as a model, without the settings-or-geometry dialog; saving does not overwrite the source file (`Plater::open_files_from_desktop` [source]). Not tried in the window.
- Imported objects are centred and dropped onto the plate ([`Plater.cpp`][plater], around line 13955 [source]).
- STL and 3MF are not re-oriented, and 3MF is Z up ([3MF core spec][3mf] [doc]), so the app should rotate a Y-up scan before writing [inferred].
- An object more than 10 times the bed width or depth prompts to scale down. Between 1 and 10 times there is no prompt and it simply does not fit ([`Plater.cpp`][plater] line 13973 onward [source]).

### Writing the file on the iPhone

ModelIO exports STL and OBJ ([Apple][modelio-doc] [doc]); 3MF export is not listed, so the app would write the 3MF itself: a zip holding `[Content_Types].xml`, `_rels/.rels` and `3D/3dmodel.model`. A minimal file of that shape, with no Bambu extensions, loaded correctly [test]. The spec also requires a closed, consistently oriented mesh with outward normals ([3MF core spec][3mf] [doc]).

## Routes from iPhone to Mac

| Route | Status |
| --- | --- |
| Share sheet, then AirDrop | Recommended. SwiftUI [`ShareLink`][sharelink] presents the sheet; on a Mac, AirDropped files generally land in Downloads ([Apple][airdrop] [doc]) |
| Share sheet, Save to Files, iCloud Drive | Works as a fallback when the Mac is not nearby ([Apple Files][files] [doc]) |
| Bambu Studio file association | The macOS app registers as a viewer for `.3mf`, `.stl`, `.obj`, `.amf`, `.gcode` (its `Info.plist` [test]). Which app is the default on a given Mac was not checked |

None of these was tried end to end from the phone.

### Bambu Handy

**No evidence that it accepts a model file from another app.** Neither its [App Store description][handy] nor the [quick start guide][handyqs] mentions importing or uploading a file [doc]; its "Files" screen lists what is on the printer's storage. Community posts say a model reaches Handy only through MakerWorld with a Bambu print profile, or as a file already sliced and on the printer ([forum][handyforum], not official). Not tested on a device.

### Direct to the printer

There is no supported route for an unsliced model. Printing takes sliced output, so slicing would have to move into the app, which is out of scope ([third-party integration][third] [doc]):

- Other software starts prints through **Bambu Connect** (Windows and macOS, sliced files only).
- **Developer Mode** (LAN only) opens MQTT and FTP to third parties; it disconnects the printer from Bambu Cloud and Handy.
- The microSD card takes sliced files.

## A1 mini limits, 0.4 mm nozzle

- **Build volume:** 180 × 180 × 180 mm ([tech specs][specs] [doc]). The stock profile agrees: printable area 0-180 × 0-180, height 180 ([machine profiles][profiles] [source]).
- **Excluded area:** none. `bed_exclude_area` is empty for the A1 mini [source]. Brim, skirt or supports still need room inside the 180 mm [inferred].
- **Stock "0.20mm Standard" process:** layer 0.2 mm (printer range 0.08-0.28), line width 0.42 mm, 2 walls, **Classic** wall generator, "Detect thin wall" off [source].
- **Thin features:** with Classic walls, parts too small for a closed wall loop can be **missing** from the slice ([wall generator wiki][walls] [doc]). With Arachne, the defaults drop anything under 0.1 mm (25% of the nozzle) and widen thinner features to 0.34 mm (85%) ([same page][walls] [doc]).
- **Design minimum:** Bambu publishes no single "minimum wall" figure that was found. A working rule is **at least 0.8-0.9 mm** (two lines) for a wall, and treat anything under about 0.4 mm as likely to vanish [inferred; not sliced or printed].

## What Bambu Studio already does

| Need | On macOS |
| --- | --- |
| Scale by percent or by size in mm; uniform or per axis | Yes ([toolbar][toolbar] [doc]) |
| Scale so that one measured distance has a known value | Yes, Measure, "Edit to scale" ([toolbar][toolbar] [doc]) |
| Lay on face, auto orient, arrange | Yes ([toolbar][toolbar] [doc]) |
| Plane cut at any angle, keep either side, place on cut, connectors, dovetail | Yes ([cut tool][cut] [doc]) |
| Split into objects or parts (drop stray pieces) | Yes ([`GUI_Factories.cpp`][factories] [source]) |
| Simplify (reduce triangles) | Yes ([simplify][simplify] [doc]) |
| Mesh boolean | Yes ([`GLGizmosManager.cpp`][gizmos] [source]) |
| Hollow | No tool: the hollow gizmo is commented out ([`GLGizmosManager.cpp`][gizmos] [source]). Infill settings cover material saving [inferred] |
| **Repair** (close holes, fix non-manifold edges) | **No. Windows only** ([fix model wiki][fix] [doc]). The menu item is added only when `is_windows10()` is true ([`GUI_Factories.cpp`][factories] [source]) |

So on this Mac, **the app has to deliver a closed mesh**. Loading does not close holes: a cube with one face removed still reported 4 open edges [test]. The [fix model page][fix] also says scanned, uneven surfaces often print poorly and suggests smoothing in other software such as MeshLab [doc].

## Checking a file from the command line

It works and needs no window [test]:

```sh
timeout 60 /Applications/BambuStudio.app/Contents/MacOS/BambuStudio \
  --datadir "$TMP/datadir" --outputdir "$TMP/out" --info model.3mf
```

It prints `size_x/y/z`, min and max, `number_of_facets`, `manifold`, `open_edges`, `number_of_parts` and `volume`.

Caveats:

- **`manifold = yes` does not mean closed.** The open cube printed `manifold = yes` with `open_edges = 4`. A check must require no `open_edges` line as well [test].
- It reports raw geometry: no unit guessing, no bed-fit check, no self-intersection check.
- It applies 3MF units but reads STL, OBJ and USDZ numbers as they are.

The test runs used a throwaway data directory and `HOME`, inside `sandbox-exec` with network access and writes to the real home folder denied; nothing in the real Bambu Studio settings folder changed. Test inputs were synthetic cubes.

## Not verified

- Anything in the Bambu Studio window: opening from Finder, the unit dialog, warnings.
- AirDrop or iCloud from the phone; Bambu Handy on a device.
- Whether the stock profile really drops walls below a given thickness (no slice or print was made).
- Unit handling for AMF, glTF, FBX, PLY, ABC.

[toolbar]: https://wiki.bambulab.com/en/bambu-studio/Top-Toolbar-Features
[cut]: https://wiki.bambulab.com/en/software/bambu-studio/cut-tool
[simplify]: https://wiki.bambulab.com/en/software/bambu-studio/simplify-model
[fix]: https://wiki.bambulab.com/en/software/bambu-studio/fix-model
[walls]: https://wiki.bambulab.com/en/software/bambu-studio/wall-generator
[third]: https://wiki.bambulab.com/en/software/third-party-integration
[specs]: https://bambulab.com/en/a1-mini/tech-specs
[handyqs]: https://wiki.bambulab.com/en/studio-handy/handy/bambu-handy-quick-start
[handy]: https://apps.apple.com/us/app/bambu-handy/id1625671285
[handyforum]: https://forum.bambulab.com/t/open-stl-or-3mf-files-directly-in-the-app/92605
[3mf]: https://github.com/3MFConsortium/spec_core/blob/master/3MF%20Core%20Specification.md
[stl]: https://www.loc.gov/preservation/digital/formats/fdd/fdd000504.shtml
[usd]: https://developer.apple.com/documentation/usd/creating-usd-files-for-apple-devices
[modelio-doc]: https://developer.apple.com/documentation/modelio/mdlasset/canexportfileextension(_:)
[sharelink]: https://developer.apple.com/documentation/SwiftUI/ShareLink
[airdrop]: https://support.apple.com/guide/mac-help/mh35868/mac
[files]: https://support.apple.com/en-us/102570
[model]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/libslic3r/Model.cpp
[bbs]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/libslic3r/Format/bbs_3mf.cpp
[modelio]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/libslic3r/Format/ModelIO.mm
[plater]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/slic3r/GUI/Plater.cpp
[guiapp]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/slic3r/GUI/GUI_App.cpp
[factories]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/slic3r/GUI/GUI_Factories.cpp
[gizmos]: https://github.com/bambulab/BambuStudio/blob/v02.09.02.65/src/slic3r/GUI/Gizmos/GLGizmosManager.cpp
[profiles]: https://github.com/bambulab/BambuStudio/tree/v02.09.02.65/resources/profiles/BBL
