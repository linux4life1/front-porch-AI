#!/usr/bin/env bash
# Run the CI-parity Linux test jobs locally BEFORE pushing, inside the
# linux/amd64 `fpai-golden` Docker image (runs via Rosetta on Apple Silicon).
#
# Why this exists: the full test suite has to pass on Linux with the SAME
# command CI uses — a green macOS `flutter test` is not the evidence CI
# builds its verdict on. This script mirrors the GitHub `test` and
# `Widget Golden Tests` jobs byte-for-byte (same Flutter version as ci.yml,
# same flags, same path scope) so pushes can be gated on the same evidence
# CI uses. The golden modes were purged as dead in #788 and returned with
# the golden rebuild (2026-12-06).
#
# The image is built from scripts/ci-golden.Dockerfile — when ci.yml bumps
# its flutter-version, rebuild with the matching FLUTTER_VERSION build-arg
# and update the IMG default below, or the gate false-fails on pub get.
#
# Usage:
#   scripts/ci-local.sh                 # full unit/integration suite on Linux
#   scripts/ci-local.sh test            # same (the default mode)
#   scripts/ci-local.sh golden          # the pixel golden suite (CI parity)
#   scripts/ci-local.sh update-goldens  # regenerate pixel goldens on the
#                                       # pinned image, rsync them back
#   scripts/ci-local.sh all             # test + golden
#
# Every mode first refuses a stale base: CI tests a PR merged with Rawhide's
# head, so a green run on a branch that is not on the current Rawhide proves
# nothing about the tree CI builds (a PR that merged after the rebase can
# break the merge while this tree still passes). The
# script fetches origin Rawhide and exits 3 unless origin/Rawhide's head is
# the merge base of HEAD. It also exits 3 when GitHub does not answer within
# 20 seconds. FPAI_ALLOW_STALE_BASE=1 skips the check, for offline use.
#
# The macOS working tree is rsynced into a named Docker volume (incremental,
# a few seconds) instead of being mounted read-write, so the container's
# Linux .dart_tool/build artifacts can never pollute the Mac checkout.

set -euo pipefail
cd "$(dirname "$0")/.."

MODE="${1:-test}"
IMG="${FPAI_CI_IMAGE:-fpai-golden:3.47.7}"
VOL=fpai-ci-workspace
# The pub cache MUST persist across steps: every `docker run --rm` is a fresh
# container, and without this volume the cache `flutter pub get` builds is
# gone by the test step — which then re-resolves mid-compile and can see a
# half-fetched package (observed as "hooks.dart: No such file" while
# compiling objective_c's native-asset hook).
PUBVOL=fpai-pub-cache
PLATFORM=linux/amd64

# The WebUI bundle is built, not tracked; the server tests inside the image
# serve it from this tree (the image has no node). Build it here first.
if [ ! -f assets/web_app/index.html ]; then
  if command -v npm >/dev/null 2>&1 && [ -d web_ui/node_modules ]; then
    echo "── building the WebUI bundle (assets/web_app was empty)…"
    ( cd web_ui && npm run build ) || { echo "the WebUI bundle did not build" >&2; exit 1; }
  else
    echo "assets/web_app/index.html is missing: run 'cd web_ui && npm ci && npm run build' first." >&2
    exit 1
  fi
fi

# Stale-base refusal (see the header). Before any Docker work, for every mode.
if [ "${FPAI_ALLOW_STALE_BASE:-0}" = "1" ]; then
  echo "── skipping the Rawhide base check (FPAI_ALLOW_STALE_BASE=1)"
else
  echo "── checking this branch is on the current Rawhide…"
  # The fetch gets 20 seconds. A network that drops packets would leave it
  # waiting for minutes, and macOS has no `timeout`, so the script watches it
  # and stops it (and its transport helper) at the deadline.
  git fetch --quiet origin Rawhide &
  fetch_pid=$!
  deadline=$((SECONDS + 20))
  while kill -0 "$fetch_pid" 2>/dev/null && [ "$SECONDS" -lt "$deadline" ]; do
    sleep 0.2
  done
  if kill -0 "$fetch_pid" 2>/dev/null; then
    pkill -TERM -P "$fetch_pid" 2>/dev/null || true
    kill -TERM "$fetch_pid" 2>/dev/null || true
  fi
  if ! wait "$fetch_pid" 2>/dev/null; then
    echo "✗ Could not reach GitHub to check the current Rawhide. Connect and try again, or run with FPAI_ALLOW_STALE_BASE=1." >&2
    exit 3
  fi
  if [ "$(git merge-base HEAD origin/Rawhide)" != "$(git rev-parse origin/Rawhide)" ]; then
    echo "✗ This branch is not on the current Rawhide (another PR merged since your rebase). Rebase first, or run with FPAI_ALLOW_STALE_BASE=1." >&2
    exit 3
  fi
fi

if ! docker image inspect "$IMG" >/dev/null 2>&1; then
  echo "✗ Docker image $IMG not found — build/pull it first." >&2
  exit 1
fi

docker volume create "$VOL" >/dev/null
docker volume create "$PUBVOL" >/dev/null

echo "── syncing sources into $VOL (incremental)…"
docker run --rm --platform "$PLATFORM" \
  -v "$PWD":/src:ro -v "$VOL":/build "$IMG" \
  bash -lc "rsync -a --delete \
    --exclude build/ --exclude .dart_tool/ --exclude .git/ \
    --exclude node_modules/ --exclude web_ui/node_modules/ \
    /src/ /build/"

run_in() {
  docker run --rm --platform "$PLATFORM" \
    -v "$VOL":/build -v "$PUBVOL":/root/.pub-cache -w /build "$IMG" \
    bash -lc "$1"
}

echo "── flutter pub get…"
run_in "flutter pub get"

case "$MODE" in
  test)
    echo "── full test suite on Linux (CI parity)…"
    # Must stay byte-identical to the `test` job's command in ci.yml — that is
    # this script's entire reason to exist. It said bare `flutter test` for a
    # long time, which is NOT what CI runs: no --exclude-tags golden (so the
    # pixel suite ran twice, once here and once in the golden step) and default
    # concurrency instead of CI's explicit flag. Fixed 2026-08-07 alongside the
    # concurrency=1 → 4 change.
    run_in "flutter test --concurrency=4 --exclude-tags golden"
    ;;
  golden)
    echo "── widget golden suite on Linux (CI parity)…"
    # Must stay byte-identical to the `Widget Golden Tests` job's command in
    # ci.yml — same flags, same path scope (the old pre-#788 mode lacked the
    # scope and loaded every test file in the repo). The image is the pinned
    # ubuntu-24.04 fpai-golden:3.47.7, so the render matches CI's baselines.
    run_in "flutter test --concurrency=4 --reporter expanded --tags golden test/golden"
    ;;
  all)
    echo "── full test suite on Linux (CI parity)…"
    # Must stay byte-identical to the `test` job's command in ci.yml — that is
    # this script's entire reason to exist. It said bare `flutter test` for a
    # long time, which is NOT what CI runs: no --exclude-tags golden (so the
    # pixel suite ran twice, once here and once in the golden step) and default
    # concurrency instead of CI's explicit flag. Fixed 2026-08-07 alongside the
    # concurrency=1 → 4 change.
    run_in "flutter test --concurrency=4 --exclude-tags golden"
    echo "── widget golden suite on Linux (CI parity)…"
    run_in "flutter test --concurrency=4 --reporter expanded --tags golden test/golden"
    ;;
  update-goldens)
    echo "── regenerating pixel goldens…"
    # Byte-identical to the Update Goldens workflow's command (minus the
    # artifact upload, which cannot happen inside the image).
    run_in "flutter test --concurrency=4 --tags golden --update-goldens test/golden"
    echo "── syncing refreshed goldens back into the repo…"
    docker run --rm --platform "$PLATFORM" \
      -v "$PWD":/src -v "$VOL":/build "$IMG" \
      bash -lc "rsync -a /build/test/golden/ /src/test/golden/"
    echo "✓ goldens updated — review the PNG diffs before committing."
    ;;
  *)
    echo "Unknown mode: $MODE (use test | golden | all | update-goldens)" >&2
    exit 1
    ;;
esac

echo "✓ ci-local ($MODE) passed"
