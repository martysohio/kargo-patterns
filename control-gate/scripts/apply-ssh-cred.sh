#!/usr/bin/env bash
# Build the git credential Secret from a local SSH key and apply it via the
# kargo CLI. The rendered Secret only ever lives in a temp file.
set -euo pipefail
KEY="${1:-$HOME/.ssh/id_ed25519}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
{
  cat <<YAML
apiVersion: v1
kind: Secret
metadata:
  name: kargo-patterns-git
  namespace: control-gate
  labels:
    kargo.akuity.io/cred-type: git
stringData:
  repoURL: git@github.com:martysohio/kargo-patterns.git
  sshPrivateKey: |
YAML
  sed 's/^/    /' "$KEY"
} > "$tmp/secret.yaml"
kargo apply -f "$tmp/secret.yaml"
