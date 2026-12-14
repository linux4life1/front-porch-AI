#!/usr/bin/env bash
# Copyright (C) 2026 Front Porch AI
# SPDX-License-Identifier: AGPL-3.0-or-later
set -euo pipefail

if [[ "${FPAI_BUILD_ZONOS3:-}" != ON &&
      ( "${CONFIGURATION:-}" != Release || "${CI:-}" != true ) ]]; then
    exit 0
fi

here=$(cd -- "$(dirname -- "$0")" && pwd)
read -r -a architectures <<< "$ARCHS"
frameworks="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
resources="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
work="$TARGET_TEMP_DIR/zonos3"
runtime="$frameworks/libfpai_zonos3.dylib"
libraries=()

# ggml configures CPU kernels for one architecture per CMake build.
for arch in "${architectures[@]}"; do
    case "$arch" in
        arm64|x86_64) ;;
        *) printf 'Unsupported ZONOS3 macOS architecture: %s\n' "$arch" >&2; exit 1 ;;
    esac
    cmake -S "$here" -B "$work/$arch" -G 'Unix Makefiles' -DCMAKE_BUILD_TYPE=Release \
        "-DCMAKE_OSX_ARCHITECTURES=$arch" \
        "-DCMAKE_OSX_DEPLOYMENT_TARGET=$MACOSX_DEPLOYMENT_TARGET"
    cmake --build "$work/$arch" --target fpai_zonos3 --parallel "${ZONOS3_BUILD_JOBS:-3}"
    libraries+=("$work/$arch/bin/libfpai_zonos3.dylib")
done

mkdir -p "$frameworks" "$resources/zonos3-notices"
lipo -create "${libraries[@]}" -output "$runtime"
cp "$work/${architectures[0]}/bin/zonos3-notices/"*.txt "$resources/zonos3-notices/"
lipo "$runtime" -verify_arch "${architectures[@]}"
# Xcode seals the app after this phase. Release and nightly re-sign nested
# dylibs with their existing Developer ID pass before notarizing the app.
codesign --force --sign - "$runtime"

if [[ "${FPAI_BUILD_VOICE_CREATOR:-}" == OFF ]]; then
    exit 0
fi
creator_source="$here/../voice_creator"
creator_work="$TARGET_TEMP_DIR/voice-creator"
creator="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/fpai_voice_creator"
workers=()
for arch in "${architectures[@]}"; do
    cmake -S "$creator_source" -B "$creator_work/$arch" -G 'Unix Makefiles' -DCMAKE_BUILD_TYPE=Release \
        "-DCMAKE_OSX_ARCHITECTURES=$arch" \
        "-DCMAKE_OSX_DEPLOYMENT_TARGET=$MACOSX_DEPLOYMENT_TARGET"
    cmake --build "$creator_work/$arch" --target fpai_voice_creator --parallel "${ZONOS3_BUILD_JOBS:-3}"
    workers+=("$creator_work/$arch/bin/fpai_voice_creator")
done
mkdir -p "$(dirname "$creator")" "$resources/voice-creator-notices"
lipo -create "${workers[@]}" -output "$creator"
cp "$creator_work/${architectures[0]}/bin/voice-creator-notices/"*.txt "$resources/voice-creator-notices/"
lipo "$creator" -verify_arch "${architectures[@]}"
codesign --force --sign - "$creator"
