#!/bin/zsh
# The comparison on the Mac: every input, both methods, four grids, one process per run. Bambu Studio checks every file.
#   scripts/compare.sh <phone.usdz> <mac.usdz> <mug tsdf .ply> <banana tsdf .ply>
cd "${0:A:h:h}"
args=("${@:A}")
bin=$(scripts/build.sh) || exit 1
mkdir -p build/compare; rm -f build/compare/*(N)
one() { # label, input, extra options
  local label=$1 input=$2; shift 2
  for m in fill 1 0.7 0.5 0.4; do
    [[ $m == fill ]] && o=(--method fill) || o=(--spacing $m)
    local out=build/compare/$label-$m.3mf
    timeout -k 5 300 $bin run "$input" $o "$@" --out $out | sed "s/\"name\":\"[^\"]*\"/\"name\":\"$label\"/" | tee -a build/compare/all.jsonl >/dev/null
    [[ -f $out ]] && echo "$label $m $(scripts/bambu-info.sh $out | tr -s ' \n' ' ')" >> build/compare/bambu.txt
  done
}
one scan-phone $args[1]; one scan-mac $args[2]
one mug $args[3] --unit metres-zup; one banana $args[4] --unit metres-zup
for s in box box-open box-strays box-inverted overlap sphere sphere-hole sphere-327k fins; do one $s $s; done
scripts/show.py < build/compare/all.jsonl > build/compare/table.md
/usr/bin/python3 -I - <<'P'
import json, re
ours = [json.loads(l) for l in open("build/compare/all.jsonl")]
ours = {(r["name"], "fill" if r["options"]["method"] == "fill" else f"{r['options']['spacing']:g}"): r for r in ours if not r.get("error")}
bad = n = 0
for line in open("build/compare/bambu.txt"):
    label, m = line.split()[:2]; r = ours[(label, m)]; n += 1
    v = dict(re.findall(r"(\w+) = +(\S+)", line))
    size = [float(v[f"size_{a}"]) for a in "xyz"]
    ok = "open_edges" not in v and v["number_of_parts"] == "1" and v["manifold"] == "yes" and int(v["number_of_facets"]) == r["triangles"] and max(abs(a - b) for a, b in zip(size, r["size"])) < 0.01
    ours_ok = r["open"] == 0 and r["pieces"] == 1
    if not (ok and ours_ok): bad += 1; print("DISAGREE", line.strip(), r["open"], r["pieces"])
print(f"Bambu Studio and our checker agree on {n - bad} of {n} files: closed, one part, same size and triangle count")
P
