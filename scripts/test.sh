#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs every check that needs no simulator, side by side.
set -uo pipefail
source "$(dirname "$0")/env.sh"; cd "$ROOT"; S=0
swift test --scratch-path "$BUILD" > "$LOGS/swift.log" 2>&1 & A=$!
(cd web && npm test --silent && npm run build --silent) > "$LOGS/web.log" 2>&1 & B=$!
bash scripts/build.sh || S=1
wait $A || S=1; grep -E "error:|warning:|✘|Test run with" "$LOGS/swift.log"; wait $B || { S=1; cat "$LOGS/web.log"; }; tail -1 "$LOGS/web.log"
grep -rL "SPDX-License-Identifier" --include='*.swift' --include='*.js' --include='*.mjs' --include='*.css' --include='*.html' --include='*.sh' --include='*.py' --include='*.yml' --exclude-dir=dist . | sed 's/^/No licence header: /' | grep . && S=1
exit $S
