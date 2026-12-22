#!/bin/zsh
# Builds the app and installs it on the connected iPhone. Data already on the phone is kept.
set -euo pipefail
cd "${0:A:h}"
[[ -f Local.xcconfig ]] || { echo "Make ios/Local.xcconfig first, holding: DEVELOPMENT_TEAM = your team ID"; exit 1 }

mkdir -p build
xcrun devicectl list devices --json-output build/devices.json > /dev/null
phone=$(/usr/bin/python3 - <<'PY'
import json
for d in json.load(open("build/devices.json"))["result"]["devices"]:
    if (d["hardwareProperties"].get("deviceType") == "iPhone"
            and d["connectionProperties"].get("tunnelState") != "unavailable"):
        print(d["identifier"])
        break
PY
)
[[ -n "$phone" ]] || { echo "No iPhone found. Connect it with a cable and unlock it."; exit 1 }

echo "Building..."
xcodebuild -quiet -project PersonalFinance.xcodeproj -scheme PersonalFinance \
  -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device "$phone" \
  build/Build/Products/Debug-iphoneos/PersonalFinance.app > /dev/null
echo "Installed on your iPhone."
