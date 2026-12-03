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
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';
import 'package:front_porch_ai/services/chat/pass_support.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'package:front_porch_ai/services/chat/expression_classifier/expression_classifier.dart';

class ExpressionService {
  final VoidCallback onNotify;
  final Future<void> Function() onSaveChat;

  final bool Function() getIsEvaluatingRealism;
  final StorageService Function() getStorageService;
  final LLMService Function() getLlmServiceForReclass;
  final bool Function() getIsGenerating;
  final String Function() getCharacterEmotion;
  final List<ChatMessage> Function() getMessages;
  final bool Function() getIsThinkingModelForReclass;

  final bool Function() getRealismEvalCancelled;
  final void Function(bool) setRealismEvalCancelled;
  final void Function(bool) setIsEvaluatingRealism;
  final Future<void> Function() onHandleRealismEvalCancelledDuringOnnx;

  final Map<String, String> _stableExpressionPicks = {};
  String? _manualExpressionLabel;
  final Random _expressionRandom = Random();
  String? _cachedExpressionLabel;
  String? _cachedForEmotion;
  final Map<String, String> _reclassified = {};
  final Set<String> _reclassifying = {};

  late final OnnxExpressionClassifier _onnx = OnnxExpressionClassifier(
    onNotify: onNotify,
    getStorageService: getStorageService,
    getIsGenerating: getIsGenerating,
    getCharacterEmotion: getCharacterEmotion,
    getMessages: getMessages,
    getRealismEvalCancelled: getRealismEvalCancelled,
    onHandleRealismEvalCancelledDuringOnnx: onHandleRealismEvalCancelledDuringOnnx,
  );

  final Object? fireToolEval;
  final ToolTransportProbe? probe;
  final String Function()? getBackendIdentity;

  ExpressionService({
    required this.onNotify,
    required this.onSaveChat,
    required this.getIsEvaluatingRealism,
    required this.getStorageService,
    required this.getLlmServiceForReclass,
    required this.getIsGenerating,
    required this.getCharacterEmotion,
    required this.getMessages,
    required this.getIsThinkingModelForReclass,
    required this.getRealismEvalCancelled,
    required this.setRealismEvalCancelled,
    required this.setIsEvaluatingRealism,
    required this.onHandleRealismEvalCancelledDuringOnnx,
    this.fireToolEval,
    this.probe,
    this.getBackendIdentity,
  });

  String? get manualExpressionLabel => _manualExpressionLabel;

  String? get currentExpressionLabel {
    if (_manualExpressionLabel != null && _manualExpressionLabel!.isNotEmpty) {
      return _manualExpressionLabel!.toLowerCase();
    }

    final lower = getCharacterEmotion().toLowerCase();
    final messageCount = getMessages().length;

    final lastAiMsgText = getMessages().isNotEmpty && !getMessages().last.isUser ? getMessages().last.text : '';

    if (getStorageService().expressionSettings.expressionClassificationMode == 'onnx') {
      return _onnx.currentLabel(lower, messageCount: messageCount, lastAiMsgText: lastAiMsgText);
    }

    if (getCharacterEmotion().isEmpty) return 'neutral';

    if (_cachedForEmotion == lower && _cachedExpressionLabel != null) {
      return _cachedExpressionLabel;
    }

    if (EmotionLabels.all.contains(lower)) {
      debugPrint('[Expression] emotion=$lower -> label=$lower (direct match)');
      _cachedForEmotion = lower;
      _cachedExpressionLabel = lower;
      return lower;
    }

    final mapped = EmotionLabels.nuancedToStandard[lower];
    if (mapped != null) {
      debugPrint('[Expression] emotion=$lower -> label=$mapped (nuanced mapping)');
      _cachedForEmotion = lower;
      _cachedExpressionLabel = mapped;
      return mapped;
    }

    debugPrint('[Expression] emotion=$lower -> UNMAPPED, triggering LLM re-classification');
    _reclassifyEmotionAsync(lower);
    _cachedForEmotion = lower;
    _cachedExpressionLabel = 'neutral';
    return 'neutral';
  }

  String labelForEmotion(String emotion) {
    final manual = _manualExpressionLabel;
    if (manual != null && manual.isNotEmpty) return manual.toLowerCase();
    final lower = emotion.toLowerCase();
    if (lower.isEmpty) return 'neutral';
    if (EmotionLabels.all.contains(lower)) return lower;
    final mapped = EmotionLabels.nuancedToStandard[lower] ?? _reclassified[lower];
    if (mapped != null) return mapped;
    if (getStorageService().expressionSettings.expressionClassificationMode == 'onnx') {
      return 'neutral';
    }
    if (_reclassifying.add(lower)) {
      _reclassifyEmotionAsync(lower, onLabel: (l) => _reclassified[lower] = l)
          .then((asked) {
            if (asked) _reclassified.putIfAbsent(lower, () => 'neutral');
          })
          .whenComplete(() => _reclassifying.remove(lower));
    }
    return 'neutral';
  }

  ChatMessage? get onnxLabelSource => _onnx.labelSource;

  AvatarImage? resolveExpressionAvatar(CharacterCard character, {bool rerollIfSame = false}) =>
      resolveExpressionAvatarFor(character, labelOf: () => currentExpressionLabel, rerollIfSame: rerollIfSame);

  AvatarImage? resolveExpressionAvatarFor(
    CharacterCard character, {
    required String? Function() labelOf,
    bool rerollIfSame = false,
  }) {
    final avatars = expressionsFrom(character.avatarImages);
    if (avatars.isEmpty) {
      return null;
    }
    final label = labelOf();

    if (label == null) {
      return avatars.where((a) => a.displayOrder + 1 == character.primeAvatarIndex).isEmpty
          ? avatars.first
          : avatars.firstWhere((a) => a.displayOrder + 1 == character.primeAvatarIndex);
    }

    final matches = avatars.where((a) => a.label?.toLowerCase() == label).toList();

    if (matches.isEmpty) {
      final neutral = avatars.where((a) => a.label?.toLowerCase() == 'neutral').toList();
      if (neutral.isNotEmpty) {
        return neutral.first;
      }
      return avatars.where((a) => a.displayOrder + 1 == character.primeAvatarIndex).isEmpty
          ? avatars.first
          : avatars.firstWhere((a) => a.displayOrder + 1 == character.primeAvatarIndex);
    }

    if (matches.length == 1) {
      return matches.first;
    }

    final stableKey = '${character.dbId ?? character.name}:$label';
    final msgs = getMessages();
    final tipStamp = msgs.isEmpty ? '0' : '${msgs.length}:${msgs.last.sender}';
    final turnKey = '$stableKey@$tipStamp';
    final thisTurn = _stableExpressionPicks[turnKey];
    if (thisTurn != null) {
      final match = matches.where((a) => a.id == thisTurn).firstOrNull;
      if (match != null) return match;
    }
    final lastForLabel = _stableExpressionPicks[stableKey];
    if (rerollIfSame && lastForLabel != null) {
      final different = matches.where((a) => a.id != lastForLabel).toList();
      if (different.isNotEmpty) {
        final picked = different[_expressionRandom.nextInt(different.length)];
        _stableExpressionPicks[turnKey] = picked.id;
        _stableExpressionPicks[stableKey] = picked.id;
        return picked;
      }
    }
    final picked = lastForLabel != null
        ? (matches.where((a) => a.id == lastForLabel).firstOrNull ?? matches[_expressionRandom.nextInt(matches.length)])
        : matches[_expressionRandom.nextInt(matches.length)];
    _stableExpressionPicks[turnKey] = picked.id;
    _stableExpressionPicks[stableKey] = picked.id;
    return picked;
  }

  void setManualExpression(String? label) {
    _manualExpressionLabel = label;
    _stableExpressionPicks.clear();
    onNotify();
  }

  Future<String> reclassifyEmotion(String unknownEmotion) async {
    _reclassifyEmotionAsync(unknownEmotion);
    return 'neutral';
  }

  void initExpressionClassifier() => _onnx.init();

  void setExpressionClassifierService(ExpressionClassifierService service) {
    _onnx.setService(service);
  }

  void resetForFreshChat() {
    _manualExpressionLabel = null;
    _stableExpressionPicks.clear();
    _cachedExpressionLabel = null;
    _cachedForEmotion = null;
    _reclassified.clear();
    _reclassifying.clear();
    _onnx.reset();
  }

  void invalidateOnnxCacheForNewResponse() => _onnx.invalidateForNewResponse();

  Future<bool> _reclassifyEmotionAsync(String unknownEmotion, {void Function(String label)? onLabel}) =>
      ExpressionReclassifier(
        getIsEvaluatingRealism: getIsEvaluatingRealism,
        getLlmServiceForReclass: getLlmServiceForReclass,
        getIsThinkingModelForReclass: getIsThinkingModelForReclass,
        fireToolEval: fireToolEval,
        probe: probe,
        getBackendIdentity: getBackendIdentity,
      ).reclassify(
        unknownEmotion,
        onLabel: (label) {
          if (onLabel != null) {
            onLabel(label);
          } else {
            _cachedExpressionLabel = label;
          }
          onNotify();
        },
      );
}
