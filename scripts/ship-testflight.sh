#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Archives the app, exports and checks it, then uploads it to TestFlight with the account signed in to Xcode.
# Usage: ship-testflight.sh [ios|mac]
# It never submits anything to App Review.
set -euo pipefail
source "$(dirname "$0")/env.sh"; cd "$ROOT"; P="${1:-ios}"; OUT="$BUILD/helios-ship-$P"; A="$OUT/HeliosFlow.xcarchive"
case "$P" in ios) NAME=iOS; IN=""; EXT=ipa ;; mac) NAME=macOS; IN=/Contents; EXT=pkg ;; *) echo "Use ios or mac"; exit 1 ;; esac
rm -rf "$OUT"; mkdir -p "$OUT"; xcodegen generate --quiet
run() { local n=$1; shift; "$@" > "$LOGS/$n.log" 2>&1 || { echo "== $n failed"; grep -iE "error|fail" "$LOGS/$n.log" | sort -u | cut -c1-600 | tail -20; exit 1; }; echo "== $n: done"; }
run "archive-$P" xcodebuild archive "${XC[@]}" -destination "generic/platform=$NAME" -archivePath "$A" -allowProvisioningUpdates
run "export-$P" xcodebuild -exportArchive -archivePath "$A" -exportOptionsPlist ExportOptions.plist -exportPath "$OUT/app" -allowProvisioningUpdates
APP="$A/Products/Applications/HeliosFlow.app"
for k in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion ITSAppUsesNonExemptEncryption; do echo "$k: $(plutil -extract $k raw "$APP$IN/Info.plist")"; done
R="$APP$IN"; [ "$P" = ios ] || R="$R/Resources"
plutil -p "$R/PrivacyInfo.xcprivacy"; [ -f "$R/LICENSE" ]; ls -la "$OUT/app"/*."$EXT"
sed 's/<string>export</<string>upload</' ExportOptions.plist > "$OUT/Upload.plist"
run "upload-$P" xcodebuild -exportArchive -archivePath "$A" -exportOptionsPlist "$OUT/Upload.plist" -exportPath "$OUT/upload" -allowProvisioningUpdates
grep -iE "upload|processing" "$LOGS/upload-$P.log" | tail -5
