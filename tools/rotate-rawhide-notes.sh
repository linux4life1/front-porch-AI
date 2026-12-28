#!/usr/bin/env bash
# Purge bullets from all published Rawhide nightlies.
# Usage: tools/rotate-rawhide-notes.sh [--dry-run] [published-tag]
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

if [ -z "${GITHUB_REPOSITORY:-}" ]; then
  GITHUB_REPOSITORY=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
  export GITHUB_REPOSITORY
fi

exec node tools/rawhide-notes.cjs rotate "$@"
