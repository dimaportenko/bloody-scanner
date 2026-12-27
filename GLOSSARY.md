# Bloody Scanner

Turning a small real object into a file a 3D printer can print, starting from an iPhone.

## Language

**Subject**:
The small physical thing being scanned, roughly 5-50 cm across.
_Avoid_: Object (ambiguous with a 3D object), item, target

**Capture**:
The set of photos and depth data recorded while moving the phone around one **Subject**.
_Avoid_: Scan, session, recording

**Reconstruction**:
The step that turns a **Capture** into a **Raw Scan**.
_Avoid_: Processing, rendering, conversion

**Raw Scan**:
The 3D surface that comes out of **Reconstruction**, before any **Preparation**. It may have holes, stray pieces or no flat base.
_Avoid_: Model, mesh, output

**Preparation**:
The changes that turn a **Raw Scan** into a **Printable Model**.
_Avoid_: Cleanup, post-processing, repair (repair is only one part of it)

**Printable Model**:
A closed solid with a known size in millimetres and a flat base, small enough for the printer's **Build Volume**.
_Avoid_: Model, final mesh, export

**True Size**:
The **Subject**'s real-world dimensions, as opposed to a size chosen for the print.
_Avoid_: Scale, original size

**Build Volume**:
The largest space the printer can print in.
_Avoid_: Bed size, print area

**Hand-off**:
The passing of a **Printable Model** from the app to the slicer.
_Avoid_: Export, share, upload
