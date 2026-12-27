#!/bin/zsh
# Build the committed app, sign it, install it over the old one and launch it. The team comes from app/Local.xcconfig.
set -e -o pipefail
source "${0:h}/phone.sh"
[[ -f app/Local.xcconfig ]] || { echo "Copy app/Local.xcconfig.example to app/Local.xcconfig and set your team."; exit 1; }
commit=$(git rev-parse --short HEAD)
[[ -z $(git status --porcelain -- app) ]] || commit+=-dirty
timeout -k 5 900 xcodebuild build -quiet -project app/GuidedCaptureSample/GuidedCaptureSample.xcodeproj \
  -scheme GuidedCaptureSample -configuration Debug -destination "id=$PHONE" \
  -derivedDataPath build/ios -allowProvisioningUpdates GIT_COMMIT=$commit > build/xcodebuild.log 2>&1 \
  || { grep -E 'error' build/xcodebuild.log | hide; exit 1; }
timeout -k 5 180 xcrun devicectl device install app --device "$PHONE" \
  build/ios/Build/Products/Debug-iphoneos/GuidedCaptureSample.app > build/install.log 2>&1 || { hide < build/install.log; exit 1; }
echo "Installed commit $commit. Launching for 12 s of its log:"
timeout -k 5 12 xcrun devicectl device process launch --device "$PHONE" --terminate-existing --console $BUNDLE 2>&1 | hide || true
