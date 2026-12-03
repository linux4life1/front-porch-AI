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
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/utils/utils.dart';

class OnnxExpressionClassifier {
  OnnxExpressionClassifier({
    required this.onNotify,
    required this.getStorageService,
    required this.getIsGenerating,
    required this.getCharacterEmotion,
    required this.getMessages,
    required this.getRealismEvalCancelled,
    required this.onHandleRealismEvalCancelledDuringOnnx,
  });

  final VoidCallback onNotify;
  final StorageService Function() getStorageService;
  final bool Function() getIsGenerating;
  final String Function() getCharacterEmotion;
  final List<ChatMessage> Function() getMessages;
  final bool Function() getRealismEvalCancelled;
  final Future<void> Function() onHandleRealismEvalCancelledDuringOnnx;

  ExpressionClassifierService? _service;
  String? _label;
  ChatMessage? _labelSource;
  String? _cachedForEmotion;
  int _lastMessageCount = 0;
  String? _lastMessageText;
  bool _classifying = false;
  Timer? _debounce;

  String? currentLabel(String lower, {required int messageCount, required String lastAiMsgText}) {
    if (getIsGenerating()) {
      return _label ?? EmotionLabels.nuancedToStandard[lower] ?? 'neutral';
    }

    if ((_cachedForEmotion != lower || messageCount != _lastMessageCount || lastAiMsgText != _lastMessageText) &&
        !_classifying &&
        _debounce == null) {
      _debounce = Timer(const Duration(milliseconds: 500), () {
        _debounce = null;
        classify(lower);
      });
    }

    if (_cachedForEmotion == lower && _label != null) {
      return _label;
    }
    return _label ?? EmotionLabels.nuancedToStandard[lower] ?? 'neutral';
  }

  void init() {
    _service ??= ExpressionClassifierService(getStorageService());
  }

  void setService(ExpressionClassifierService service) {
    _service = service;
  }

  ChatMessage? get labelSource => _label == null ? null : _labelSource;

  void reset() {
    _label = null;
    _labelSource = null;
    _cachedForEmotion = null;
    _lastMessageCount = 0;
    _lastMessageText = null;
    _classifying = false;
    _debounce?.cancel();
    _debounce = null;
  }

  void invalidateForNewResponse() {
    _cachedForEmotion = null;
    _label = null;
    _labelSource = null;
    _lastMessageText = null;
  }

  Future<void> classify(String emotion) async {
    if (_service == null) {
      init();
    }
    if (_service == null) return;

    _classifying = true;
    _lastMessageCount = getMessages().length;
    _lastMessageText = getMessages().isNotEmpty && !getMessages().last.isUser ? getMessages().last.text : '';
    stdout.writeln(
      '>>> [CHAT:ONNX] Starting classification for message count: $_lastMessageCount',
    ); // verbatim from original (for >>> marker visibility in logs; dart:io import for this only; no change for mechanical fidelity)
    try {
      await _service!.ensureInitialized(
        getCurrentEmotion: getCharacterEmotion,
        reclassify: (unknown) async {
          return 'neutral';
        },
      );

      String text = '';
      ChatMessage? source;
      for (int i = getMessages().length - 1; i >= 0; i--) {
        if (!getMessages()[i].isUser && getMessages()[i].text.isNotEmpty) {
          source = getMessages()[i];
          text = source.text;
          break;
        }
      }
      text = stripThinkTags(text);
      if (text.isEmpty) text = emotion;

      final result = await _service!.classify(text);
      if (result != null) {
        final label = result.emotion.toLowerCase();
        if (EmotionLabels.all.contains(label)) {
          debugPrint('[Expression:ONNX] emotion=$emotion -> label=$label (confidence: ${result.confidence})');
          _label = label;
          _labelSource = source;
          _cachedForEmotion = emotion;
          onNotify();
          return;
        }
      }
      _label = 'neutral';
      _labelSource = null;
      _cachedForEmotion = emotion;
      onNotify();
      if (getRealismEvalCancelled()) {
        await onHandleRealismEvalCancelledDuringOnnx();
        return;
      }
    } catch (e) {
      debugPrint('[Expression:ONNX] classification error: $e');
      _label = 'neutral';
      _labelSource = null;
      _cachedForEmotion = emotion;
      onNotify();
    } finally {
      _classifying = false;
    }
  }
}
