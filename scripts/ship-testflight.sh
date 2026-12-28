#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Archives the iOS app, exports and checks the IPA, then uploads it to TestFlight with the account signed in to Xcode.
# It never submits anything to App Review.
set -euo pipefail
source "$(dirname "$0")/env.sh"; cd "$ROOT"; OUT="$BUILD/helios-ship"; A="$OUT/HeliosFlow.xcarchive"
rm -rf "$OUT"; mkdir -p "$OUT"; xcodegen generate --quiet
run() { local n=$1; shift; "$@" > "$LOGS/$n.log" 2>&1 || { echo "== $n failed"; grep -iE "error|fail" "$LOGS/$n.log" | sort -u | cut -c1-600 | tail -20; exit 1; }; echo "== $n: done"; }
run archive xcodebuild archive "${XC[@]}" -destination 'generic/platform=iOS' -archivePath "$A" -allowProvisioningUpdates
run export xcodebuild -exportArchive -archivePath "$A" -exportOptionsPlist ExportOptions.plist -exportPath "$OUT/ipa" -allowProvisioningUpdates
APP="$A/Products/Applications/HeliosFlow.app"
for k in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion ITSAppUsesNonExemptEncryption; do echo "$k: $(plutil -extract $k raw "$APP/Info.plist")"; done
plutil -p "$APP/PrivacyInfo.xcprivacy"; [ -f "$APP/LICENSE" ]; ls -la "$OUT/ipa"/*.ipa
sed 's/<string>export</<string>upload</' ExportOptions.plist > "$OUT/Upload.plist"
run upload xcodebuild -exportArchive -archivePath "$A" -exportOptionsPlist "$OUT/Upload.plist" -exportPath "$OUT/upload" -allowProvisioningUpdates
grep -iE "upload|processing" "$LOGS/upload.log" | tail -5
