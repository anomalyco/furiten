#!/bin/sh
# Builds the iOS app for the booted simulator, installs it and launches it with any launch arguments, such as
# `-pair <ticket>` to pair with a computer (from `furiten host pair`) or `-screen history` (see `Scripted`).
#   apps/ios/scripts/simulate.sh [launch arguments…]    e.g. -pair rchub1… -screen settings
set -eu

ios="$(cd "$(dirname "$0")/.." && pwd)"
build="$ios/build/xcode-sim"

cd "$ios"
xcodegen generate --quiet
xcodebuild -project Furiten.xcodeproj -scheme Furiten -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$build" CODE_SIGNING_ALLOWED=NO \
  -quiet build
app="$build/Build/Products/Debug-iphonesimulator/Furiten.app"
# Debug is Furiten Dev (project.yml), a bundle ID of its own: take whatever this build was made as.
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
xcrun simctl install booted "$app"
xcrun simctl launch --terminate-running-process booted "$bundle" "$@"
