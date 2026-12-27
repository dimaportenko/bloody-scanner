#!/bin/zsh
# Copy the app's whole Documents folder (captures, models, logs) into the git-ignored captures/ folder.
set -e -o pipefail
source "${0:h}/phone.sh"
dest=captures/$(date +%Y%m%d-%H%M%S)
timeout -k 5 1800 xcrun devicectl device copy from --device "$PHONE" --domain-type appDataContainer \
  --domain-identifier $BUNDLE --source Documents --destination "$dest" 2>&1 | hide
for d in $dest/*(N/); do
  echo "$d: $(ls "$d/Images" 2>/dev/null | wc -l | tr -d ' ') files in Images, $(ls "$d/Models" 2>/dev/null | tr '\n' ' ')"
done
