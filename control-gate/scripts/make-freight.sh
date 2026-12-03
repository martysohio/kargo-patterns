#!/usr/bin/env bash
# Generate N pieces of Freight back-to-back without touching control-gate.
# Each iteration commits a version bump, pushes it, refreshes the Warehouse and
# waits so the Warehouse sees each commit individually (NewestFromBranch only
# picks up the head commit per discovery).
set -euo pipefail
N="${1:-3}"
WAIT="${WAIT:-45}"
PROJECT=control-gate
ROOT="$(git rev-parse --show-toplevel)"
FILE="$ROOT/control-gate/app/values.yaml"

for i in $(seq 1 "$N"); do
  v="$(date +%s)"
  printf '# Bump this file (scripts/make-freight.sh does it for you) to create new Freight.\nversion: "%s"\n' "$v" > "$FILE"
  git -C "$ROOT" add "$FILE"
  git -C "$ROOT" commit -q -m "control-gate: bump app to $v"
  git -C "$ROOT" push -q origin main
  kargo refresh warehouse --project "$PROJECT" app
  echo "[$i/$N] pushed version $v; waiting ${WAIT}s for Freight + dev auto-promotion"
  sleep "$WAIT"
done

echo
kargo get freight --project "$PROJECT"
kargo get stages --project "$PROJECT"
