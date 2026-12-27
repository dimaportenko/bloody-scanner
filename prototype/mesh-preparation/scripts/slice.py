#!/usr/bin/python3 -I
"""Flatten Bambu Studio's own A1 mini profiles (they inherit from each other) into a folder: slice.py <out folder>"""
import json, pathlib, sys
root = pathlib.Path("/Applications/BambuStudio.app/Contents/Resources/profiles/BBL")
def flat(kind, name):
    d = json.loads((root / kind / f"{name}.json").read_text())
    base = flat(kind, d["inherits"]) if d.get("inherits") else {}
    for inc in d.get("include", []) or []:
        base.update({k: v for k, v in flat(kind, inc).items() if k not in ("name", "type", "from")})
    base.update(d); return base
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
for kind, name in [("machine", "Bambu Lab A1 mini 0.4 nozzle"), ("process", "0.20mm Standard @BBL A1M"), ("filament", "Bambu PLA Basic @BBL A1M")]:
    d = flat(kind, name); d.pop("inherits", None); d["from"] = "system"
    (out / f"{kind}.json").write_text(json.dumps(d))
