#!/bin/zsh
# Slice with Bambu Studio's stock A1 mini PLA profile, no network, throwaway home. slice.sh <model.3mf> [scale]
file=${1:A}; here=${0:A:h}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/bambu-slice.XXXXXX"); scratch=${scratch:A}
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/home" "$scratch/data" "$scratch/out"
cp "$file" "$scratch/in.3mf"; /usr/bin/python3 -I "$here/slice.py" "$scratch/p"
print -r "(version 1)(allow default)(deny network*)(deny file-write* (subpath \"$HOME\"))" > "$scratch/profile.sb"
cd "$scratch"
HOME=$scratch/home CFFIXED_USER_HOME=$scratch/home timeout -k 5 300 sandbox-exec -f profile.sb /Applications/BambuStudio.app/Contents/MacOS/BambuStudio \
  --datadir "$scratch/data" --outputdir "$scratch/out" --load-settings "p/machine.json;p/process.json" --load-filaments p/filament.json \
  --scale ${2:-1} --ensure-on-bed --arrange 1 --slice 0 --debug 2 in.3mf > log 2>&1
echo "exit $?"; [[ -n $KEEP ]] && { cp log $KEEP; }
grep -iE "error|warn|floating|empty layer|fail" log | cut -c1-220 | sort -u | head -8
g=$(ls out/*.gcode 2>/dev/null | head -1)
[[ -n $g ]] && grep -E "total layer number|total estimated time|filament weight|max_z_height" $g | head -5; [[ -n $g ]] && grep -E "^; FEATURE" $g | sort | uniq -c
[[ -n $GCODE && -n $g ]] && cp $g $GCODE
cat out/result.json 2>/dev/null | head -c 700; echo
