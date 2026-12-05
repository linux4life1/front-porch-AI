// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/character_gen/gen_refusal.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_state.dart';
import 'package:front_porch_ai/services/kobold_service.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GenLlmCaller {
  GenLlmCaller(this._state);

  final GenRunState _state;

  Future<String?> call(
    String prompt, {
    int maxLen = 8192,
    int minLen = 64,
    int maxRetries = 3,
    bool isJsonMode = false,
    void Function(String accumulated)? onProgress,
  }) async {
    final int myEpoch = _state.generationEpoch;
    final llm = _state.llm;
    final promptEstTokens = (prompt.length / 4).ceil();
    String? lastError;
    debugPrint('CharacterGen: Prompt size: ${prompt.length} chars (~$promptEstTokens tokens), maxLen: $maxLen');
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      if (_state.isStale(myEpoch)) {
        debugPrint('CharacterGen: Aborting before attempt $attempt');
        return null;
      }

      String accumulated = '';
      int tokenCount = 0;
      bool repetitionDetected = false;
      try {
        if (llm is KoboldService) {
          _state.abortInFlight ? await llm.ensureServerIdle() : await llm.waitForIdle();
        }
        if (_state.isStale(myEpoch)) return null;

        final stops = ['<END>', '</END>'];

        await for (final token in llm.generateStream(
          GenerationParams(
            prompt: prompt,
            maxLength: maxLen,
            minLength: minLen,
            temperature: isJsonMode ? 0.7 : 0.85,
            repeatPenalty: 1.15,
            minP: 0.05,
            topP: isJsonMode ? 0.90 : 0.95,
            reasoningEnabled: _state.reasoningEnabled,
            reasoningMaxTokens: _state.reasoningEnabled ? null : 0,
            mandatoryReasoningHeadroom: !_state.reasoningEnabled,
            stopSequences: stops,
          ),
        )) {
          if (_state.isStale(myEpoch)) {
            llm.abortGeneration();
            break;
          }
          accumulated += token;
          tokenCount++;

          if (tokenCount > 100 && tokenCount % 50 == 0 && accumulated.length > 400) {
            final tail = accumulated.substring(accumulated.length - 300);
            final earlier = accumulated.substring(0, accumulated.length - 300);
            if (earlier.contains(tail)) {
              debugPrint('CharacterGen: Repetition loop detected at token $tokenCount — aborting');
              repetitionDetected = true;
              break;
            }

            final recentText = accumulated.length > 500 ? accumulated.substring(accumulated.length - 500) : accumulated;
            final words = recentText.toLowerCase().split(RegExp(r'\s+'));
            if (words.length > 20) {
              final uniqueRatio = words.toSet().length / words.length;
              if (uniqueRatio < 0.30) {
                debugPrint(
                  'CharacterGen: Word-salad detected at token $tokenCount '
                  '(unique ratio: ${(uniqueRatio * 100).toStringAsFixed(1)}%) — aborting',
                );
                repetitionDetected = true;
                break;
              }
            }
          }

          if (isJsonMode && JsonSanitizer.hasCompleteObject(stripThinkBlocks(accumulated))) {
            break;
          }

          if (onProgress != null) {
            onProgress(stripThinkBlocks(accumulated));
          }
        }

        if (_state.isStale(myEpoch)) return null;

        debugPrint(
          'CharacterGen: Stream done. Tokens: $tokenCount, '
          'Raw: ${accumulated.length} chars${repetitionDetected ? ' (truncated due to repetition)' : ''}',
        );

        if (stripThinkBlocks(accumulated).isNotEmpty) return accumulated;

        debugPrint(
          'CharacterGen: Empty/think-only response on attempt $attempt/$maxRetries. '
          'Prompt ~$promptEstTokens tokens. If this exceeds your model\'s context window, '
          'try a shorter concept or reduce lore depth.',
        );
      } catch (e) {
        if (_state.isStale(myEpoch)) return null;
        if (e is SilentMandatoryReasoningStarveException) {
          debugPrint('CharacterGen: $e — failing this step (no more retries)');
          _state.lastFailure = '$e';
          return null;
        }
        if (isBackendRefusal(e)) {
          debugPrint('CharacterGen: backend refused the request: $e');
          _state.lastFailure = refusalMessage(e);
          _state.refused = true;
          return null;
        }
        lastError = '$e';
        debugPrint('CharacterGen: LLM error on attempt $attempt/$maxRetries: $e');
      }

      if (attempt < maxRetries) {
        final delay = _state.retryDelay(attempt);
        debugPrint('CharacterGen: Retrying in ${delay.inSeconds}s...');
        onProgress?.call('[Retrying in ${delay.inSeconds}s... (attempt ${attempt + 1}/$maxRetries)]');
        final deadline = DateTime.now().add(delay);
        while (DateTime.now().isBefore(deadline)) {
          if (_state.isStale(myEpoch)) return null;
          await Future.delayed(const Duration(milliseconds: 250));
        }
        onProgress?.call(''); // Clear retry message
      }
    }

    debugPrint('CharacterGen: All $maxRetries attempts failed');
    if (!_state.isStale(myEpoch)) {
      _state.lastFailure = lastError ?? 'The model sent back nothing.';
    }
    return null;
  }
}
