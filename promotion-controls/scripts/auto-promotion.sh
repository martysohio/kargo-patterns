#!/usr/bin/env bash
# Pause or resume auto-promotion for one Stage by setting or removing the
# company/auto-promotion=paused label. Uses only the kargo CLI.
#   ./scripts/auto-promotion.sh pause  prod
#   ./scripts/auto-promotion.sh resume prod
set -euo pipefail
ACTION="${1:?pause|resume}"; STAGE="${2:?stage name}"
PROJECT="${PROJECT:-promotion-controls}"
LABEL=company/auto-promotion

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
kargo get stage "$STAGE" --project "$PROJECT" -o yaml > "$tmp/stage.yaml"
case "$ACTION" in
  pause)  yq -i ".metadata.labels.\"$LABEL\" = \"paused\"" "$tmp/stage.yaml" ;;
  resume) yq -i "del(.metadata.labels.\"$LABEL\")" "$tmp/stage.yaml" ;;
  *) echo "usage: $0 pause|resume <stage>" >&2; exit 1 ;;
esac
yq -i 'del(.status)' "$tmp/stage.yaml"
kargo apply -f "$tmp/stage.yaml" >/dev/null

# Refresh so a resumed Stage picks up the newest Freight now, not on next reconcile.
kargo refresh stage "$STAGE" --project "$PROJECT" >/dev/null
echo "$STAGE: auto-promotion $ACTION"
kargo get stage "$STAGE" --project "$PROJECT" -o yaml | yq '.metadata.labels // {}'
