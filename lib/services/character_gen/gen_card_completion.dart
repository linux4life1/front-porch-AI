// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen/gen_parsing.dart';
import 'package:front_porch_ai/services/character_gen/gen_paused_run.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_state.dart';
import 'package:front_porch_ai/services/character_gen/gen_stages.dart';
import 'package:front_porch_ai/services/character_gen/greeting_recipe.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';

class GenCardCompletion {
  GenCardCompletion(this._s);

  final GenStages _s;
  GenRunState get _state => _s.state;

  Future<CharacterCard?> complete({
    required GenPausedRun paused,
    required bool abortInFlight,
    void Function(String accumulated)? onProgress,
    void Function(String error)? onError,
    void Function(String status)? onStatus,
  }) async {
    final inputs = paused.inputs;
    _state.narrativeVoice = NarrativeVoice.parse(
      perspective: inputs.narrativePerspective,
      tense: inputs.narrativeTense,
    );
    _state.narrativeSex = inputs.sex;
    final card = GenPausedRun.copyCard(paused.card.toJson());
    if (card == null) {
      onError?.call('The paused character could not be read back.');
      return null;
    }
    final epoch = _state.beginRun(
      abortInFlight: abortInFlight,
      reasoningEnabled: inputs.reasoningEnabled,
      includeDynamicMacros: inputs.includeDynamicMacros,
    );
    return finish(paused: paused, card: card, epoch: epoch, onProgress: onProgress, onStatus: onStatus);
  }

  Future<CharacterCard?> finish({
    required GenPausedRun paused,
    required CharacterCard card,
    required int epoch,
    void Function(String accumulated)? onProgress,
    void Function(String status)? onStatus,
  }) async {
    final inputs = paused.inputs;
    final name = inputs.name;
    final transcript = paused.interviewTranscript;

    onStatus?.call('Writing example dialogue...');
    onProgress?.call('');
    await _s.interview.generateExampleDialogue(
      card: card,
      name: name,
      interviewTranscript: transcript,
      onProgress: onProgress,
    );
    if (_state.isStale(epoch)) return null;

    if (inputs.generateLorebook && (card.lorebook == null || card.lorebook!.entries.isEmpty)) {
      debugPrint('CharacterGen: Generating lorebook after interview...');
      onStatus?.call('Generating world lore...');
      onProgress?.call('');
      await _s.lore.generateLorebookSeparately(
        card: card,
        name: name,
        concept: inputs.concept,
        loreCategories: inputs.loreCategories,
        loreDepth: inputs.loreDepth,
        interviewTranscript: transcript,
        worldLore: inputs.worldLore,
        onProgress: onProgress,
      );
    }
    if (_state.isStale(epoch)) return null;

    _state.greetingRecipe = inputs.recipe(transcript);

    final tones = inputs.greetingTones;
    onStatus?.call('Writing first message...');
    onProgress?.call('');
    final firstOut = await _s.llm.call(
      _greeting(
        paused,
        card,
        scenario: card.scenario,
        tone: tones.isNotEmpty ? tones[0] : 'Neutral',
        previous: const [],
      ),
      maxLen: 4096,
      minLen: 512,
      onProgress: onProgress,
    );
    if (firstOut != null && firstOut.trim().isNotEmpty) {
      card.firstMessage = cleanGeneratedGreeting(firstOut);
    }
    if (_state.isStale(epoch)) return null;

    final altCount = inputs.altGreetingCount;
    if (altCount > 0) {
      onStatus?.call('Planning alternate scenarios...');
      onProgress?.call('');
      final altScenarios = await _s.interview.generateAltScenarios(
        name: name,
        concept: inputs.concept,
        defaultScenario: card.scenario,
        personality: card.personality,
        count: altCount,
        worldLore: inputs.worldLore,
        onProgress: onProgress,
      );
      final alts = <String>[];
      for (int i = 0; i < altCount; i++) {
        onStatus?.call('Writing alternate greeting ${i + 1} of $altCount...');
        onProgress?.call('');
        final altScenario = (i < altScenarios.length && altScenarios[i].isNotEmpty) ? altScenarios[i] : card.scenario;
        final altOut = await _s.llm.call(
          _greeting(
            paused,
            card,
            scenario: altScenario,
            tone: tones.isNotEmpty ? tones[(i + 1) % tones.length] : 'Neutral',
            previous: [card.firstMessage, ...alts],
          ),
          maxLen: 4096,
          minLen: 512,
          onProgress: onProgress,
        );
        if (altOut != null && altOut.trim().isNotEmpty) {
          alts.add(cleanGeneratedGreeting(altOut));
        }
      }
      card.assignRewrittenAlternateGreetings(alts);
    }
    if (_state.isStale(epoch)) return null;

    onStatus?.call('Seeding wardrobe and ambitions...');
    onProgress?.call('');
    await _s.porchLife.seedIdentity(
      card: card,
      name: name,
      interviewTranscript: transcript,
      nsfwEnabled: inputs.nsfwEnabled,
      identityDone: paused.facts != null,
      onProgress: onProgress,
    );
    if (_state.isStale(epoch)) return null;

    onStatus?.call('Drafting illustration prompt...');
    onProgress?.call('');
    _state.generatedImagePrompt = await _s.lore.generateImagePrompt(
      name: name,
      description: card.description,
      scenario: card.scenario,
      artStyle: inputs.artStyle,
      imageGenPromptParadigm: inputs.imageGenPromptParadigm,
      onProgress: onProgress,
    );

    applyCharMacroToCard(card, name);
    stampNarrativeVoice(card, voice: _state.narrativeVoice, sex: _state.narrativeSex);
    final structuredSex = normalizeCharacterSex(_state.narrativeSex);
    if (structuredSex.isNotEmpty) {
      card.frontPorchExtensions = (card.frontPorchExtensions ?? FrontPorchExtensions()).copyWith(sex: structuredSex);
    }
    final recipe = _state.greetingRecipe?.withProfileFingerprint(
      profileFingerprintOf(card.description, card.personality, name: name),
    );
    _state.greetingRecipe = recipe;
    if (recipe != null) stampGreetingRecipe(card, recipe);
    stampLoreFingerprints(card.lorebook);

    onStatus?.call('Character generated!');
    return card;
  }

  String _greeting(
    GenPausedRun paused,
    CharacterCard card, {
    required String scenario,
    required String tone,
    required List<String> previous,
  }) {
    final inputs = paused.inputs;
    return _s.greetingPrompt(
      name: inputs.name,
      description: card.description,
      personality: card.personality,
      scenario: scenario,
      length: inputs.greetingLength,
      tone: tone,
      previousGreetings: previous,
      characterContext: inputs.characterContext,
      userPersonaContext: inputs.userPersonaContext,
      interviewTranscript: paused.interviewTranscript,
      worldLore: inputs.worldLore,
    );
  }
}
