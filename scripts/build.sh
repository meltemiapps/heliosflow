#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the iOS Simulator and Mac apps side by side and lists every error and warning.
set -uo pipefail
source "$(dirname "$0")/env.sh"; cd "$ROOT"; xcodegen generate --quiet || exit 1
xcodebuild build-for-testing "${XC[@]}" -destination 'generic/platform=iOS Simulator' > "$LOGS/ios.log" 2>&1 & A=$!
MAC=("${XC[@]}"); MAC[5]="$DERIVED/mac"
xcodebuild build "${MAC[@]}" -destination 'platform=macOS' CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= > "$LOGS/mac.log" 2>&1 & B=$!
S=0; wait $A || S=1; wait $B || S=1
for l in ios mac; do echo "== $l: $(tail -3 "$LOGS/$l.log" | grep -E '\*\*')"; problems "$LOGS/$l.log"; done
exit $S
