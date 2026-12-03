#!/usr/bin/env bash
# Push a version bump to main so the Warehouse creates one new Freight.
set -euo pipefail
PROJECT=promotion-controls
ROOT="$(git rev-parse --show-toplevel)"
FILE="$ROOT/promotion-controls/app/values.yaml"
v="$(date +%s)"
printf '# Bump this file (scripts/make-freight.sh does it for you) to create new Freight.\nversion: "%s"\n' "$v" > "$FILE"
git -C "$ROOT" add "$FILE"
git -C "$ROOT" commit -q -m "promotion-controls: bump app to $v"
git -C "$ROOT" push -q origin main
kargo refresh warehouse --project "$PROJECT" app >/dev/null
echo "pushed version $v; Warehouse refreshed"
