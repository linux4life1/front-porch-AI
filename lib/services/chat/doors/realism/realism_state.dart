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

import 'dart:async';

import 'package:front_porch_ai/services/chat/llm_eval_engine/eval_window.dart';

class RealismRegisters {
  String emotion = '';

  String intensity = '';

  String cause = '';
  int heldTurns = 0;

  Map<String, dynamic>? pending;
}

class RealismEvalStatus {
  RealismEvalStatus(this._notify);

  final void Function() _notify;

  bool evaluating = false;
  bool cancelling = false;

  bool cancelled = false;
  String streamText = '';

  String? _cleanSrc, _cleanOut;

  String get streamTextClean => identical(streamText, _cleanSrc) ? _cleanOut! : _cleanOut = stripEvalThinkBlocks(_cleanSrc = streamText);

  Timer? chunkTimer;

  bool verifying = false;
  int verificationPass = 0;
  int verificationMaxPasses = 1;

  void onChunk(String chunk) {
    streamText += chunk;
    chunkTimer?.cancel();
    chunkTimer = Timer(const Duration(milliseconds: 150), () {
      try {
        _notify();
      } catch (_) {
        /* no-op */
      }
    });
  }

  void stopChunkTimer() {
    chunkTimer?.cancel();
    chunkTimer = null;
  }
}
