#!/usr/bin/env bash
# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
set -euo pipefail

if [[ $# != 1 ]]; then
    printf 'Usage: %s BUILD_DIRECTORY\n' "$0" >&2
    exit 2
fi
here=$(cd -- "$(dirname -- "$0")" && pwd)
mkdir -p -- "$1"
work=$(cd -- "$1" && pwd)
runtime_rev=2d58fb251e4eb396f2b07f25c60d2fde16cd633c
miniaudio_rev=f40cf03f80cdb7e741d43e53b7e706e8c1394bcf
miniaudio_hash=7e4f3f13c8fe66df2080ac3dd12a89193e3c2463cb7f067c798abd7331cd8ee6

source_dir="$work/audio.cpp"
if [[ ! -d "$source_dir/.git" ]]; then
    git init -q "$source_dir"
    git -C "$source_dir" fetch --depth=1 https://github.com/0xShug0/audio.cpp.git "$runtime_rev"
    git -C "$source_dir" switch --detach FETCH_HEAD
fi
test "$(git -C "$source_dir" rev-parse HEAD)" = "$runtime_rev"
for patch in audio-cpp.patch no-debugger.patch; do
    if ! git -C "$source_dir" apply --check --reverse "$here/$patch" 2>/dev/null; then
        git -C "$source_dir" apply "$here/$patch"
    fi
done

if [[ ! -f "$work/miniaudio.h" ]]; then
    curl -fLsS "https://raw.githubusercontent.com/mackron/miniaudio/$miniaudio_rev/miniaudio.h" -o "$work/miniaudio.h"
fi
printf '%s  %s\n' "$miniaudio_hash" "$work/miniaudio.h" | sha256sum -c -

build="$work/runtime"
cmake -S "$source_dir" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DAUDIOCPP_BUILD_C_API=ON -DAUDIOCPP_DEPLOYMENT_BUILD=ON \
    -DAUDIOCPP_MODEL_SET=custom -DAUDIOCPP_MODELS=zonos3 \
    -DAUDIOCPP_ZONOS3_TEXTNORM=OFF -DENGINE_ENABLE_CUDA=OFF \
    -DENGINE_ENABLE_VULKAN=OFF -DENGINE_ENABLE_NATIVE_CPU=OFF -DENGINE_ENABLE_CPU_ALL_VARIANTS=OFF
cmake --build "$build" --target audiocpp --parallel "${ZONOS3_BUILD_JOBS:-6}"

bin="$work/bin"
mkdir -p "$bin"
cp -a "$build/bin"/libaudiocpp.so* "$bin/"
cc -O2 -fPIC -I "$work" -c "$here/miniaudio_bridge.c" -o "$build/miniaudio.o"
c++ -std=c++20 -O2 -Wall -Wextra -pthread -I "$source_dir/include" \
    -I "$source_dir/external/ggml/include" -I "$work" \
    "$here/zonos_native.cpp" "$here/playback.cpp" "$here/probe.cpp" "$build/miniaudio.o" \
    "$build/ggml/src/libggml-base.a" -L "$bin" -laudiocpp -ldl -lm -Wl,-rpath,'$ORIGIN' -o "$bin/zonos3-probe"
c++ -std=c++20 -O2 -Wall -Wextra -fvisibility=hidden -fPIC -shared -pthread \
    -I "$source_dir/include" -I "$source_dir/external/ggml/include" -I "$work" \
    "$here/zonos_native.cpp" "$here/playback.cpp" "$here/bridge.cpp" "$build/miniaudio.o" \
    "$build/ggml/src/libggml-base.a" -L "$bin" -laudiocpp -ldl -lm \
    -Wl,--version-script,"$here/exports.map" -Wl,-rpath,'$ORIGIN' -o "$bin/libfpai_zonos3.so"
notices="$bin/zonos3-notices"
mkdir -p "$notices"
cp "$source_dir/LICENSE" "$notices/audio-cpp.txt"
cp "$source_dir/external/ggml/LICENSE" "$notices/ggml.txt"
cp "$source_dir/external/sentencepiece/LICENSE" "$notices/sentencepiece.txt"
curl -fLsS --retry 2 "https://raw.githubusercontent.com/mackron/miniaudio/$miniaudio_rev/LICENSE" -o "$notices/miniaudio.txt"
curl -fLsS --retry 2 "https://raw.githubusercontent.com/Zyphra/ZONOS3-Mini/aaa1a9887046592759f950d60931141ff759a5ed/LICENSE" -o "$notices/zonos3.txt"
printf '%s  %s\n' \
    457f1b500e0adf6bc059edddfa78a2f62012e7c3bb43476c20e0bd23b25ba0eb "$notices/miniaudio.txt" \
    98216c34413fa17aeaaba8aeec41d157609b6b8f6c07cf6250239128cf616bb5 "$notices/zonos3.txt" | sha256sum -c -
printf 'Built %s and %s\n' "$bin/zonos3-probe" "$bin/libfpai_zonos3.so"
