#!/usr/bin/python3 -I
"""Reports (JSON lines on stdin) as a table."""
import json, sys
f = lambda v, n=2: "/".join(f"{x:.{n}f}" for x in v)
print("| input | method | grid | cut | time s | peak MB | triangles (before simplify) | open | crowded | pieces | size mm | lost med/95/99/worst mm | added med/95/99/worst mm | base mm2 | note |")
print("|" + " --- |" * 15)
for line in sys.stdin:
    if not line.startswith("{"): continue
    r = json.loads(line); o = r["options"]; m = o["method"]
    note = r.get("error") or ""
    if m == "fill": note += " " + ",".join(f"{k}={v}" for k, v in r["fill"].items())
    if "-v" in sys.argv: note += " raw:%d tri,%d open,%d crowded,%d pc, dropped area %.2f%% vol %.2f%%, size %s vol %.1f->%.1f " % (r["rawTriangles"], r["rawOpen"], r["rawCrowded"], r["rawPieces"], 100*r["droppedArea"], 100*r["droppedVolume"], f(r["rawSize"]), r["rawVolume"], r["volume"]) + ",".join(f"{k}={v:.2f}" for k, v in r["seconds"].items())
    print(f"| {r['name']} | {m} | {o['spacing'] if m=='remesh' else '-'} | {r['cutHeight']} | {r['total']:.2f} | {r['peakMB']:.0f} | {r['triangles']} ({r['trianglesBeforeSimplify']}) | {r['open']} | {r['crowded']} | {r['pieces']} | {f(r['size'])} | {f(r['lost'])} | {f(r['added'])} | {r['baseArea']:.0f} | {note} |")
