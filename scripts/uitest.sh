#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs the UI tests on one existing simulator, saves the screenshots, then removes the app and shuts the simulator down.
# Usage: uitest.sh [simulator name]   (build.sh first)
set -uo pipefail
source "$(dirname "$0")/env.sh"; NAME="${1:-Basket iPhone}"; TAG="$(tr ' ' - <<< "$NAME")"; OUT="$LOGS/$TAG"
python3 "$ROOT/scripts/fake_gx.py" & GX=$!
rm -rf "$OUT.xcresult" "$OUT"; mkdir -p "$OUT"
xcodebuild test-without-building "${XC[@]}" "-DVTSimulatorSetLocation=$SIM_DEVICES" -destination "platform=iOS Simulator,name=$NAME" -parallel-testing-enabled NO -resultBundlePath "$OUT.xcresult" > "$OUT.log" 2>&1; S=$?
kill $GX; wait $GX 2> /dev/null
xcrun xcresulttool export attachments --path "$OUT.xcresult" --output-path "$OUT" > /dev/null 2>&1
python3 - "$OUT" <<'P'
import json, os, sys
o = sys.argv[1]
for t in json.load(open(f"{o}/manifest.json")):
    for a in t["attachments"]:
        n = a["suggestedHumanReadableName"].split("_")[0]
        os.rename(f"{o}/{a['exportedFileName']}", f"{o}/{n}{os.path.splitext(a['exportedFileName'])[1]}")
P
sim boot "$NAME" 2> /dev/null; sim uninstall "$NAME" uk.co.meltemiapps.heliosflow; sim shutdown "$NAME"
grep -E "Test Case.*(passed|failed)|error:|\*\* TEST" "$OUT.log" | sort -u | cut -c1-300
exit $S
