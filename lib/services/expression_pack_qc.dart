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

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/expression_pack_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

typedef VisionEvalFn = Future<String?> Function({required String prompt, required List<String> imagesB64});

class ExpressionPackQc extends ChangeNotifier {
  ExpressionPackQc({required List<ExpressionSlot> slots, required String baseImageB64, required VisionEvalFn fire})
    : _slots = slots,
      _baseImageB64 = baseImageB64,
      _fire = fire;

  final List<ExpressionSlot> _slots;
  final String _baseImageB64;
  final VisionEvalFn _fire;

  bool _running = false;
  bool _cancelRequested = false;
  bool _disposed = false;
  int _checkedCount = 0;
  int _totalToCheck = 0;
  int _unparsedCount = 0;

  bool get isRunning => _running;

  int get checkedCount => _checkedCount;

  int get totalToCheck => _totalToCheck;

  int get flaggedCount => _slots.where((s) => s.qc != null && !s.qc!.pass).length;

  int get unparsedCount => _unparsedCount;

  Future<void> run() async {
    if (_running) return;
    final targets = _slots.where((s) => s.state == ExpressionSlotState.done && s.bytes != null).toList();
    _running = true;
    _cancelRequested = false;
    _checkedCount = 0;
    _unparsedCount = 0;
    _totalToCheck = targets.length;
    notifyListeners();
    for (final slot in targets) {
      if (_cancelRequested) break;
      final checkedBytes = slot.bytes!;
      final reply = await _fire(prompt: _qcPrompt(), imagesB64: [_baseImageB64, base64Encode(checkedBytes)]);
      if (_disposed) return;
      if (identical(slot.bytes, checkedBytes)) {
        final verdict = reply == null ? null : _parseVerdict(reply, slot.emotion);
        if (verdict != null) {
          slot.qc = verdict;
        } else {
          _unparsedCount++;
        }
      }
      _checkedCount++;
      notifyListeners();
    }
    _running = false;
    notifyListeners();
  }

  void cancel() {
    _cancelRequested = true;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String _qcPrompt() =>
    'Image 1 is the reference portrait of a character. Image 2 is a variant '
    'of the same portrait. Reply with ONLY this JSON: '
    '{"same_person": true/false, "expression": "one or two words naming the '
    'facial expression shown in Image 2", "flaw": "none" or a very short '
    'description of any visual defect (warped face, extra limbs, artifacts)}';

PackQcVerdict? _parseVerdict(String reply, String targetEmotion) {
  final m = RegExp(r'"same_person"\s*:\s*(true|false)').firstMatch(reply);
  final samePerson = m != null ? (m.group(1) == 'true') : null;
  final observed = evalJsonString(reply, 'expression')?.trim().toLowerCase() ?? '';
  if (samePerson == null || observed.isEmpty) return null;

  final matches = _observedMatchesTarget(observed, targetEmotion);
  final flawRaw = evalJsonString(reply, 'flaw')?.trim() ?? '';
  final flaw = flawRaw.toLowerCase() == 'none' ? '' : flawRaw;
  return PackQcVerdict(
    samePerson: samePerson,
    expressionMatches: matches,
    note: [if (!matches) 'reads as "$observed"', if (flaw.isNotEmpty) flaw].join('; '),
  );
}

bool _observedMatchesTarget(String observed, String target) {
  if (observed.contains(target)) return true;
  for (final word in observed.split(RegExp(r'[^a-z]+'))) {
    if (word.isEmpty) continue;
    if (word == target) return true;
    if (EmotionLabels.nuancedToStandard[word] == target) return true;
    final n = word.length < target.length ? word.length : target.length;
    if (n >= 5 && word.substring(0, 5) == target.substring(0, 5)) return true;
  }
  return false;
}
