#!/usr/bin/env bash
# Push a version bump for one or more services, so each named Warehouse creates
# one new Freight. With no arguments, bumps frontend, backend and worker.
#   ./scripts/make-freight.sh backend
#   ./scripts/make-freight.sh frontend worker
#   ./scripts/make-freight.sh ingest trainer evaluator
#   ./scripts/make-freight.sh
set -euo pipefail
PROJECT=multiple-warehouses
ROOT="$(git rev-parse --show-toplevel)"
SERVICES=("$@")
[ ${#SERVICES[@]} -eq 0 ] && SERVICES=(frontend backend worker)

v="$(date +%s)"
for s in "${SERVICES[@]}"; do
  case "$s" in frontend|backend|worker|ingest|trainer|evaluator) ;; *) echo "unknown service: $s" >&2; exit 1 ;; esac
  FILE="$ROOT/multiple-warehouses/apps/$s/values.yaml"
  printf '# Bump this file (scripts/make-freight.sh does it for you) to create new Freight.\nversion: "%s"\n' "$v" > "$FILE"
  git -C "$ROOT" add "$FILE"
done
git -C "$ROOT" commit -q -m "multiple-warehouses: bump ${SERVICES[*]} to $v"
git -C "$ROOT" push -q origin main
for s in "${SERVICES[@]}"; do
  kargo refresh warehouse --project "$PROJECT" "$s" >/dev/null
done
echo "pushed version $v for: ${SERVICES[*]}; Warehouses refreshed"
