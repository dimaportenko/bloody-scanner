#!/bin/zsh
# Build and install the test app on the paired iPhone 13 Pro, copy the given USDZ files into it, run it and keep its log.
#   scripts/phone.sh [scan.usdz ...]
set -e -o pipefail
cd "${0:A:h:h}"
bundle=com.dimaportenko.bloodyscanner.meshprep
[[ -f Local.xcconfig ]] || { echo "Copy Local.xcconfig.example to Local.xcconfig and set your team."; exit 1; }
scripts/fetch.sh
list=$(mktemp)
timeout -k 5 60 xcrun devicectl list devices --json-output "$list" >/dev/null 2>&1
phone=$(/usr/bin/python3 -I -c '
import json, sys
found = [d["hardwareProperties"]["udid"] for d in json.load(open(sys.argv[1]))["result"]["devices"]
         if d["hardwareProperties"].get("marketingName") == "iPhone 13 Pro" and d["hardwareProperties"].get("reality") == "physical"]
print(found[0] if len(found) == 1 else "")' "$list")
rm -f "$list"
[[ -n $phone ]] || { echo "Did not find exactly one paired iPhone 13 Pro."; exit 1; }
hide() { sed -E "s/$phone/<phone>/g; s/[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}/<id>/g"; }
xcodegen generate -q --project build --project-root .
timeout -k 5 1200 xcodebuild build -quiet -project build/MeshPrepApp.xcodeproj -scheme MeshPrepApp -configuration Release \
  -destination "id=$phone" -derivedDataPath build/ios -allowProvisioningUpdates GIT_COMMIT=$(git rev-parse --short HEAD) > build/xcodebuild.log 2>&1 \
  || { grep -E 'error' build/xcodebuild.log | cut -c1-300 | sort -u | head -20 | hide; exit 1; }
timeout -k 5 180 xcrun devicectl device install app --device $phone build/ios/Build/Products/Release-iphoneos/MeshPrepApp.app > build/install.log 2>&1 || { hide < build/install.log; exit 1; }
for f in "$@"; do
  timeout -k 5 120 xcrun devicectl device copy to --device $phone --domain-type appDataContainer --domain-identifier $bundle \
    --source "$f" --destination "Documents/input/${f:t}" 2>&1 | hide | tail -1
done
timeout -k 5 ${LIMIT:-500} xcrun devicectl device process launch --device $phone --terminate-existing --console $bundle 2>&1 | hide | tee build/phone.log | grep --line-buffered -vE '^\{' | sed '/^DONE/q' || true
