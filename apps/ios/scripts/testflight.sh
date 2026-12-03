#!/bin/sh
# Archives the iOS app, signs it for the App Store, and uploads it to TestFlight (the app record is
# anomaly.furiten.mobile, under Anomaly's team 5NZ4Q7NXJ4).
#   apps/ios/scripts/testflight.sh [build-number]
#     build-number: defaults to the UTC time (date -u +%y%m%d%H%M), which is what every upload should use.
#     FURITEN_BUILD_NUMBER does the same without an argument.
#
# Signs and uploads with Anomaly's "Furiten Release" App Store Connect API key (Admin: cloud signing creates the
# distribution certificate and provisioning profile itself). The key lives in ~/.appstoreconnect/private_keys; the
# key ID and issuer ID aren't secrets. ASC_API_KEY_PATH, ASC_API_KEY_ID and ASC_API_KEY_ISSUER_ID override them.
# The version is MARKETING_VERSION in project.yml (0.1.0): keep it constant between TestFlight builds so beta review
# isn't triggered again.
set -eu

ios="$(cd "$(dirname "$0")/.." && pwd)"
build="$ios/build/testflight"
number="${1:-${FURITEN_BUILD_NUMBER:-$(date -u +%y%m%d%H%M)}}"
key="${ASC_API_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_FW9FBV5TKC.p8}"
key_id="${ASC_API_KEY_ID:-FW9FBV5TKC}"
issuer="${ASC_API_KEY_ISSUER_ID:-69a6de7a-2dc8-47e3-e053-5b8c7c11a4d1}"

[ -f "$key" ] || { echo "testflight: no App Store Connect API key at $key" >&2; exit 1; }

cd "$ios"
rm -rf "$build/Furiten.xcarchive" "$build/export"
mkdir -p "$build"
xcodegen generate --quiet

echo "testflight: archiving build $number"
xcodebuild -project Furiten.xcodeproj -scheme Furiten -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$build/derived" \
  -archivePath "$build/Furiten.xcarchive" \
  CURRENT_PROJECT_VERSION="$number" -allowProvisioningUpdates \
  -authenticationKeyPath "$key" -authenticationKeyID "$key_id" \
  -authenticationKeyIssuerID "$issuer" \
  -quiet archive

# Export (which for app-store-connect also uploads) with automatic signing, for the team's App Store profile.
options="$build/export-options.plist"
cat > "$options" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>5NZ4Q7NXJ4</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict></plist>
EOF

echo "testflight: signing and uploading build $number"
xcodebuild -archivePath "$build/Furiten.xcarchive" -exportPath "$build/export" \
  -exportOptionsPlist "$options" -allowProvisioningUpdates \
  -authenticationKeyPath "$key" -authenticationKeyID "$key_id" \
  -authenticationKeyIssuerID "$issuer" \
  -quiet -exportArchive

echo "testflight: build $number uploaded; it appears in App Store Connect's TestFlight tab once processed"
