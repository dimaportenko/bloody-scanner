# Sourced by the other scripts. Sets PHONE to the paired iPhone 13 Pro without printing its identifier.
BUNDLE=com.dimaportenko.bloodyscanner
cd "$(dirname "$0")/.."
mkdir -p build captures
phone_json=$(mktemp)
timeout -k 5 60 xcrun devicectl list devices --json-output "$phone_json" >/dev/null 2>&1
PHONE=$(/usr/bin/python3 -I -c '
import json, sys
found = [d["hardwareProperties"]["udid"] for d in json.load(open(sys.argv[1]))["result"]["devices"]
         if d["hardwareProperties"].get("marketingName") == "iPhone 13 Pro"
         and d["hardwareProperties"].get("reality") == "physical"]
print(found[0] if len(found) == 1 else "")' "$phone_json")
rm -f "$phone_json"
[[ -n $PHONE ]] || { echo "Did not find exactly one paired iPhone 13 Pro."; exit 1; }
hide() { sed -E "s/$PHONE/<phone>/g; s/[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}/<phone>/g"; }
