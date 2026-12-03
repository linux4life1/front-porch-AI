// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen/gen_card_completion.dart';
import 'package:front_porch_ai/services/character_gen/gen_parsing.dart';
import 'package:front_porch_ai/services/character_gen/gen_paused_run.dart';
import 'package:front_porch_ai/services/character_gen/gen_prompts.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_inputs.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_state.dart';
import 'package:front_porch_ai/services/character_gen/gen_stages.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/utils/utils.dart';

class GenCharacterGenerator {
  GenCharacterGenerator(this._s) : _completion = GenCardCompletion(_s);

  final GenStages _s;
  final GenCardCompletion _completion;
  GenRunState get _state => _s.state;

  Future<CharacterCard?> run(
    GenRunInputs inputs, {
    required bool abortInFlight,
    required void Function(String accumulated)? onProgress,
    required void Function(String error)? onError,
    required void Function(String status)? onStatus,
  }) async {
    final started = await _profile(
      inputs,
      abortInFlight: abortInFlight,
      onProgress: onProgress,
      onError: onError,
      onStatus: onStatus,
    );
    if (started == null) return null;
    final (paused, epoch) = started;
    return _completion.finish(
      paused: paused,
      card: paused.card,
      epoch: epoch,
      onProgress: onProgress,
      onStatus: onStatus,
    );
  }

  Future<GenPausedRun?> generateProfile(
    GenRunInputs inputs, {
    required bool abortInFlight,
    required void Function(String accumulated)? onProgress,
    required void Function(String error)? onError,
    required void Function(String status)? onStatus,
  }) async {
    final started = await _profile(
      inputs,
      abortInFlight: abortInFlight,
      onProgress: onProgress,
      onError: onError,
      onStatus: onStatus,
    );
    if (started == null) return null;
    onStatus?.call('Profile ready');
    return started.$1;
  }

  Future<CharacterCard?> complete({
    required GenPausedRun paused,
    required bool abortInFlight,
    required void Function(String accumulated)? onProgress,
    required void Function(String error)? onError,
    required void Function(String status)? onStatus,
  }) => _completion.complete(
    paused: paused,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
    onError: onError,
    onStatus: onStatus,
  );

  Future<(GenPausedRun, int)?> _profile(
    GenRunInputs inputs, {
    required bool abortInFlight,
    required void Function(String accumulated)? onProgress,
    required void Function(String error)? onError,
    required void Function(String status)? onStatus,
  }) async {
    final name = inputs.name;
    final concept = inputs.concept;
    final personalityKeywords = inputs.personalityKeywords;
    final apiSystemPrompt = inputs.apiSystemPrompt;
    final age = inputs.age;
    final sex = inputs.sex;
    final relationship = inputs.relationship;
    final backstory = inputs.backstory;
    final scenario = inputs.scenario;
    final worldLore = inputs.worldLore;
    final nsfwEnabled = inputs.nsfwEnabled;
    final reasoningEnabled = inputs.reasoningEnabled;

    _state.narrativeVoice = NarrativeVoice.parse(
      perspective: inputs.narrativePerspective,
      tense: inputs.narrativeTense,
    );
    _state.narrativeSex = sex;

    onStatus?.call('Generating character profile...');
    final basePrompt = buildBaseCardPrompt(
      voice: _state.narrativeVoice,
      narrativeSex: _state.narrativeSex,
      name: name,
      concept: concept,
      personalityKeywords: personalityKeywords,
      generateLorebook: inputs.generateLorebook,
      loreCategories: inputs.loreCategories,
      loreDepth: inputs.loreDepth,
      apiSystemPrompt: apiSystemPrompt,
      age: age,
      sex: sex,
      relationship: relationship,
      descriptionDetail: inputs.descriptionDetail,
      generateDescription: inputs.generateDescription,
      scenario: scenario,
      worldLore: worldLore,
    );

    debugPrint('CharacterGen: Starting generation for "$name" (reasoning: $reasoningEnabled)');
    final int currentEpoch = _state.beginRun(
      abortInFlight: abortInFlight,
      reasoningEnabled: reasoningEnabled,
      includeDynamicMacros: inputs.includeDynamicMacros,
    );

    int attempts = 0;
    CharacterCard? card;

    while (attempts < 3 && card == null) {
      if (_state.isStale(currentEpoch)) return null;
      if (attempts > 0) {
        onStatus?.call('JSON Parse failed. Retrying generation...');
        debugPrint('CharacterGen: Retrying generation (Attempt ${attempts + 1})');
      }

      final baseOutput = await _s.llm.call(basePrompt, isJsonMode: true, onProgress: attempts == 0 ? onProgress : null);
      _state.lastRawOutput = baseOutput; // Store for image prompt extraction

      if (baseOutput == null) {
        if (_state.refused) {
          onError?.call('The model refused the request: ${_state.lastFailure}');
          return null;
        }
        attempts++;
        continue;
      }

      final strippedLen = stripThinkBlocks(baseOutput).length;
      if (strippedLen < 100) {
        debugPrint('CharacterGen: Output too short ($strippedLen chars) — likely placeholder, retrying');
        attempts++;
        continue;
      }

      final cleaned = JsonSanitizer.sanitize(baseOutput);
      debugPrint('CharacterGen: Base output cleaned (${cleaned.length} chars)');

      if (cleaned.contains('"..."') || cleaned.contains('"…"')) {
        debugPrint('CharacterGen: Detected placeholder "..." values — retrying');
        attempts++;
        continue;
      }

      card = parseGeneratedCardJson(cleaned, name);
      attempts++;
    }

    if (card == null) {
      onError?.call('Failed to parse base card JSON after multiple attempts. Try a different model or prompt.');
      return null;
    }

    if (scenario.trim().isNotEmpty) {
      card.scenario = scenario.trim();
      debugPrint('CharacterGen: Using user-provided scenario verbatim');
    }

    final missingFields = <String>[];
    if (card.personality.trim().isEmpty) missingFields.add('personality');
    if (card.scenario.trim().isEmpty) missingFields.add('scenario');

    if (missingFields.isNotEmpty) {
      debugPrint('CharacterGen: Truncation detected — missing: ${missingFields.join(", ")}');
      onStatus?.call('Recovering truncated fields...');
      onProgress?.call('');

      final recoveryCard = await _s.lore.recoverMissingFields(
        name: name,
        concept: concept,
        personalityKeywords: personalityKeywords,
        missingFields: missingFields,
        apiSystemPrompt: apiSystemPrompt,
        age: age,
        sex: sex,
        relationship: relationship,
        backstory: backstory,
        onProgress: onProgress,
      );

      if (recoveryCard != null) {
        if (card.personality.trim().isEmpty && recoveryCard.personality.trim().isNotEmpty) {
          card.personality = recoveryCard.personality;
        }
        if (card.scenario.trim().isEmpty && recoveryCard.scenario.trim().isNotEmpty) {
          card.scenario = recoveryCard.scenario;
        }
        debugPrint(
          'CharacterGen: Recovery filled ${missingFields.length - [if (card.personality.trim().isEmpty) 'personality', if (card.scenario.trim().isEmpty) 'scenario'].length} fields',
        );
      }
    }
    if (_state.isStale(currentEpoch)) return null;

    final pronouns = resolveNarrativePronouns(_state.narrativeSex);
    final questions = renderInterviewQuestions(
      inputs.interviewQuestions,
      voice: _state.narrativeVoice,
      pronouns: pronouns,
      relationship: relationship,
      nsfwEnabled: nsfwEnabled,
    );
    var interviewTranscript = '';
    if (questions.isNotEmpty) {
      onStatus?.call('Running character interview...');
      onProgress?.call('');
      interviewTranscript = await _s.interview.runInterview(
        card: card,
        name: name,
        questions: questions,
        voice: _state.narrativeVoice,
        pronouns: pronouns,
        onStatus: onStatus,
        onProgress: onProgress,
        worldLore: worldLore,
      );
    }

    if (interviewTranscript.isNotEmpty) {
      onStatus?.call('Enriching character profile from interview...');
      onProgress?.call('');
      await _s.interview.enrichCardFromInterview(
        card: card,
        name: name,
        interviewTranscript: interviewTranscript,
        preserveUserScenario: scenario.trim().isNotEmpty,
        onProgress: onProgress,
      );
    }
    if (_state.isStale(currentEpoch)) return null;

    final override = inputs.descriptionOverride;
    if (override != null) card.description = override;

    IdentityFacts? facts;
    if (inputs.includeIdentityFacts) {
      onStatus?.call("Reading the character's facts...");
      onProgress?.call('');
      facts = await _s.identity.read(
        name: name,
        age: age,
        sex: sex,
        relationship: relationship,
        description: card.description,
        personality: card.personality,
        scenario: card.scenario,
        interviewTranscript: interviewTranscript,
        nsfwEnabled: nsfwEnabled,
        onProgress: onProgress,
      );
      if (_state.isStale(currentEpoch)) return null;
      if (facts != null) {
        applyIdentityFacts(card, facts, nsfw: nsfwEnabled);
      }
    }

    return (
      GenPausedRun(inputs: inputs, card: card, interviewTranscript: interviewTranscript, facts: facts),
      currentEpoch,
    );
  }
}
