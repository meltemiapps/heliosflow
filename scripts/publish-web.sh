#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests and builds the web app, then replaces the gh-pages branch with it. GitHub Pages serves that branch.
set -euo pipefail
source "$(dirname "$0")/env.sh"; cd "$ROOT/web"; npm test --silent > "$LOGS/web.log"; npm run build --silent
W="$BUILD/helios-pages"; rm -rf "$W"; cp -R dist "$W"; touch "$W/.nojekyll"; cd "$W"
git init -q -b gh-pages; git config user.name "$(git -C "$ROOT" config user.name)"; git config user.email "$(git -C "$ROOT" config user.email)"
git add -A; git commit -qm "Web app from $(git -C "$ROOT" rev-parse --short HEAD)"
git push -q --force "$(git -C "$ROOT" remote get-url origin)" gh-pages; echo "Pushed gh-pages"
