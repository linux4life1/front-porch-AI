#!/usr/bin/env bash
# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
set -euo pipefail

if [[ $# != 1 ]]; then
    printf 'Usage: %s BUILD_DIRECTORY\n' "$0" >&2
    exit 2
fi
here=$(cd -- "$(dirname -- "$0")" && pwd)
cmake -S "$here" -B "$1" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$1" --target fpai_zonos3 zonos3-probe --parallel "${ZONOS3_BUILD_JOBS:-6}"
