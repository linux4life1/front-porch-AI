// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'package:front_porch_ai/models/models.dart';

const int defaultContextSize = 16384;

const int tightThresholdMb = 2048; // 2 GB

class VramEstimator {
  static int estimateVramNeeded({
    required int fileSizeBytes,
    int contextSize = defaultContextSize,
    int? kvBytesPerToken,
    double? paramCountB,
  }) {
    final weightsBytes = fileSizeBytes;

    final kvBytes = kvBytesPerToken ?? _estimateKvBytesPerToken(paramCountB);
    final kvCacheBytes = kvBytes * contextSize;

    final totalBytes = weightsBytes + kvCacheBytes;

    final withOverhead = (totalBytes * 1.05).toInt();

    return withOverhead ~/ (1024 * 1024);
  }

  static VramFitStatus getFitStatus({required int neededMb, required int availableMb}) {
    if (availableMb <= 0) return VramFitStatus.exceeds;

    final headroom = availableMb - neededMb;

    if (headroom < 0) {
      return VramFitStatus.exceeds;
    } else if (headroom < tightThresholdMb) {
      return VramFitStatus.tight;
    }
    return VramFitStatus.fits;
  }

  static int estimateForHfFile({
    required HFModelFile file,
    int contextSize = defaultContextSize,
    int? kvBytesPerToken,
  }) {
    return estimateVramNeeded(
      fileSizeBytes: file.sizeBytes,
      contextSize: contextSize,
      kvBytesPerToken: kvBytesPerToken,
      paramCountB: file.paramCountB,
    );
  }

  static String formatVramEstimate(int mb) {
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '$mb MB';
  }

  static int _estimateKvBytesPerToken(double? paramCountB) {
    if (paramCountB == null) return _defaultKvBytes;

    if (paramCountB >= 128) {
      return 8192; // 128B+ class (e.g., Mixtral 8x22B, Command R+)
    }
    if (paramCountB >= 70) return 4096; // 70B class (e.g., Llama-3-70B)
    if (paramCountB >= 34) return 3072; // 34B class (e.g., Yi-34B)
    if (paramCountB >= 13) {
      return 2048; // 13B class (e.g., Mistral-7B-v3, Llama-2-13B)
    }
    if (paramCountB >= 8) return 1536; // 8B class (e.g., Llama-3-8B)
    if (paramCountB >= 3) return 1024; // 3B class (e.g., Phi-3)
    if (paramCountB >= 1) return 512; // 1-2B class
    return _defaultKvBytes; // <1B or unknown
  }

  static const int _defaultKvBytes = 1024;
}
