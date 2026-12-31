#!/usr/bin/env bash
# Compiles build/ios (from tools/build-ios.sh) and uploads it to TestFlight. Needs a Mac with
# Xcode; signing is managed by Xcode through an App Store Connect team API key.
# Needs: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY (the .p8 file's contents), TEAM_ID.
# Optional: BUILD_NUMBER, which must rise with every upload.
set -euo pipefail

: "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY:?}" "${TEAM_ID:?}"
build_number="${BUILD_NUMBER:-$(date +%s)}"
cd "$(dirname "${BASH_SOURCE[0]}")/../build/ios"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
(umask 077; printf '%s\n' "$ASC_KEY" > "$work/key.p8")

# Archived unsigned: a signed archive would ask for a development profile, and those need a
# registered device. The export signs for the App Store.
xcodebuild archive -project Hopernova.xcodeproj -scheme Hopernova -configuration Release \
  -destination generic/platform=iOS -archivePath "$work/Hopernova.xcarchive" \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$build_number" -quiet

app="$work/Hopernova.xcarchive/Products/Applications/Hopernova.app"
[ -s "$app/Hopernova.pck" ] || { echo "The game data did not reach the app." >&2; exit 1; }
# iPhone only: iPad support is hard to take back once a version with it is on sale.
families="$(plutil -extract UIDeviceFamily json -o - "$app/Info.plist")"
[ "$families" = "[1]" ] || { echo "The app supports device families $families, not only iPhone." >&2; exit 1; }
codesign -f -s - --entitlements Hopernova/Hopernova.entitlements "$app"

cat > "$work/ExportOptions.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive -archivePath "$work/Hopernova.xcarchive" \
  -exportOptionsPlist "$work/ExportOptions.plist" -exportPath "$work/export" \
  -allowProvisioningUpdates -authenticationKeyPath "$work/key.p8" \
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"

echo "Uploaded build $build_number. Apple processes it before TestFlight offers it."
