#!/bin/zsh
# Raw scan (USDZ or OBJ) -> millimetre, Z-up 3MF beside it, our own check, then Bambu Studio's. Extra options go to `scantool convert`.
set -e
in=$1; shift
out=${in:r}.3mf
"${0:h}/mac-tool.sh" convert "$in" "$out" "$@"
echo "--- Bambu Studio --info"
"${0:h}/bambu-info.sh" "$out"
