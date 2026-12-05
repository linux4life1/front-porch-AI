// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tests for GenerationParams — the shared generation parameters sent to all LLM backends.
// Covers default values and field preservation.

import 'package:flutter_test/flutter_test.dart';
import 'package:front_porch_ai/services/llm_service.dart';

void main() {
  group('defaults', () {
    // One construction, every documented default asserted. XTC probability
    // defaults to 0.0 (off): it was 0.5 back when XTC never reached the model,
    // and defaulting a creativity-cutter ON now would change every caller.
    test(
      'an unconfigured GenerationParams carries every documented default',
      () {
        final params = GenerationParams(prompt: 'test');
        expect(params.maxLength, 200);
        expect(params.minLength, 0);
        expect(params.temperature, 0.7);
        expect(params.repeatPenalty, 1.1);
        expect(params.topP, 0.9);
        expect(params.minP, 0.0);
        expect(params.repPenTokens, 64);
        expect(params.xtcThreshold, 0.1);
        expect(params.xtcProbability, 0.0);
        expect(params.topK, 0);
        expect(params.dryMultiplier, 0.0);
        expect(params.reasoningEnabled, isFalse);
        expect(params.reasoningEffort, 'medium');
        expect(params.banEosToken, isFalse);
        expect(params.trimStop, isTrue);
        expect(params.systemPrompt, isNull);
        expect(params.grammar, isNull);
        expect(params.stopSequences, isNull);
        expect(params.bannedPhrases, isNull);
        expect(params.dynatempRange, isNull);
        // Text-only user content: no images, so the prompt is the whole payload.
        expect(params.images, isNull);
        expect(params.openAiUserContent, 'test');
      },
    );
  });

  group('custom values', () {
    test('every named argument reaches the field it names', () {
      final params = GenerationParams(
        prompt: 'test',
        maxLength: 500,
        minLength: 50,
        temperature: 1.2,
        repeatPenalty: 1.5,
        topP: 0.95,
        minP: 0.05,
        repPenTokens: 128,
        dynatempRange: 0.5,
        xtcThreshold: 0.5,
        xtcProbability: 0.3,
        stopSequences: ['\n\n', 'User:'],
        reasoningEnabled: true,
        reasoningEffort: 'high',
        bannedPhrases: ['bad word'],
        systemPrompt: 'You are a helpful assistant.',
        grammar: 'root ::= "hello"',
        banEosToken: true,
        trimStop: false,
        images: ['QUFB'],
      );
      expect(params.maxLength, 500);
      expect(params.minLength, 50);
      expect(params.temperature, 1.2);
      expect(params.repeatPenalty, 1.5);
      expect(params.topP, 0.95);
      expect(params.minP, 0.05);
      expect(params.repPenTokens, 128);
      expect(params.dynatempRange, 0.5);
      expect(params.xtcThreshold, 0.5);
      expect(params.xtcProbability, 0.3);
      expect(params.stopSequences, ['\n\n', 'User:']);
      expect(params.reasoningEnabled, isTrue);
      expect(params.reasoningEffort, 'high');
      expect(params.bannedPhrases, ['bad word']);
      expect(params.systemPrompt, 'You are a helpful assistant.');
      expect(params.grammar, 'root ::= "hello"');
      expect(params.banEosToken, isTrue);
      expect(params.trimStop, isFalse);
      expect(params.images, ['QUFB']);
    });
  });

  group('prompt preservation', () {
    test('empty, long and special-character prompts all survive untouched', () {
      expect(GenerationParams(prompt: '').prompt, '');

      final long = 'a' * 10000;
      expect(GenerationParams(prompt: long).prompt.length, 10000);

      final special = 'Hello\n\nWorld!\t"quoted"\n*asterisks*';
      expect(GenerationParams(prompt: special).prompt, special);
    });
  });
}
