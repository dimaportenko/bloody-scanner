#!/bin/zsh
# Ask Bambu Studio's command line what it sees in a model. Runs with a throwaway home, no network and no writes to the real home.
set -e -o pipefail
file=${1:A}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/bambu-info.XXXXXX"); scratch=${scratch:A}
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/home" "$scratch/data" "$scratch/out"
cp "$file" "$scratch/"
cat > "$scratch/profile.sb" <<P
(version 1)
(allow default)
(deny network*)
(deny file-write* (subpath "$HOME"))
P
cd "$scratch"
HOME=$scratch/home CFFIXED_USER_HOME=$scratch/home timeout -k 5 120 sandbox-exec -f profile.sb \
  /Applications/BambuStudio.app/Contents/MacOS/BambuStudio --datadir "$scratch/data" --outputdir "$scratch/out" \
  --info "${file:t}" 2>&1 | grep -E 'size_|facets|manifold|open_edges|parts|volume|rror' || { echo "Bambu Studio printed no model info"; exit 1; }
