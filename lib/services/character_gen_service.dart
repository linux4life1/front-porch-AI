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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/llm_service.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';
import 'package:front_porch_ai/services/character_gen/character_gen.dart';

export 'package:front_porch_ai/services/character_gen/creator_inputs_stamp.dart';
export 'package:front_porch_ai/services/character_gen/gen_paused_run.dart';
export 'package:front_porch_ai/services/character_gen/gen_profile_writer.dart' show ProfileRewrite;
export 'package:front_porch_ai/services/character_gen/gen_run_inputs.dart';
export 'package:front_porch_ai/services/character_gen/greeting_recipe.dart';

class CharacterGenService {
  CharacterGenService(this._llmService, {Duration Function(int attempt)? retryDelay}) : _retryDelay = retryDelay;

  final LLMService _llmService;
  final Duration Function(int attempt)? _retryDelay;
  late final GenRunState _state = GenRunState(_llmService, retryDelay: _retryDelay);
  late final GenStages _stages = GenStages(_state);
  late final GenCharacterGenerator _generator = GenCharacterGenerator(_stages);
  late final GenEnhancer _enhancer = GenEnhancer(_stages);
  late final GenGreetingWriter _greetings = GenGreetingWriter(_stages);
  late final GenProfileWriter _profile = GenProfileWriter(_stages);
  late final GenReviewRewrites _review = GenReviewRewrites(_stages);

  String? get lastRawOutput => _state.lastRawOutput;
  set lastRawOutput(String? value) => _state.lastRawOutput = value;

  String? get generatedImagePrompt => _state.generatedImagePrompt;
  set generatedImagePrompt(String? value) => _state.generatedImagePrompt = value;

  GreetingRecipe? get greetingRecipe => _state.greetingRecipe;
  set greetingRecipe(GreetingRecipe? value) => _state.greetingRecipe = value;

  bool get isAborted => _state.aborted;

  String? get lastFailure => _state.lastFailure;

  void abort() {
    _state.aborted = true;
    _state.generationEpoch++; // Invalidate any in-flight retry loops
    _llmService.abortGeneration();
    debugPrint('CharacterGen: Abort requested by user');
  }

  Future<CharacterCard?> generateCharacter({
    required String name,
    required String concept,
    String personalityKeywords = '',
    String artStyle = '',
    String imageGenPromptParadigm = 'natural',
    String greetingLength = 'Medium (2-4 paragraphs)',
    int altGreetingCount = 2,
    List<String> greetingTones = const ['Neutral'],
    bool generateLorebook = true,
    List<String> loreCategories = const [],
    String loreDepth = 'Standard',
    String apiSystemPrompt = '',
    String age = '',
    String sex = '',
    String relationship = '',
    String descriptionDetail = '2-3 paragraphs',
    String backstory = '',
    String scenario = '',
    String characterContext = '',
    String userPersonaContext = '',
    String? worldLore,
    bool generateDescription = false,
    bool nsfwEnabled = false,
    bool reasoningEnabled = false,
    bool includeDynamicMacros = false,
    String narrativePerspective = 'first',
    String narrativeTense = 'present',
    String? descriptionOverride,
    bool includeIdentityFacts = true,
    List<InterviewQuestion>? interviewQuestions,
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
    void Function(String error)? onError,
    void Function(String status)? onStatus,
  }) => _generator.run(
    GenRunInputs(
      name: name,
      concept: concept,
      personalityKeywords: personalityKeywords,
      artStyle: artStyle,
      imageGenPromptParadigm: imageGenPromptParadigm,
      greetingLength: greetingLength,
      altGreetingCount: altGreetingCount,
      greetingTones: greetingTones,
      generateLorebook: generateLorebook,
      loreCategories: loreCategories,
      loreDepth: loreDepth,
      apiSystemPrompt: apiSystemPrompt,
      age: age,
      sex: sex,
      relationship: relationship,
      descriptionDetail: descriptionDetail,
      backstory: backstory,
      scenario: scenario,
      characterContext: characterContext,
      userPersonaContext: userPersonaContext,
      worldLore: worldLore,
      generateDescription: generateDescription,
      nsfwEnabled: nsfwEnabled,
      reasoningEnabled: reasoningEnabled,
      includeDynamicMacros: includeDynamicMacros,
      narrativePerspective: narrativePerspective,
      narrativeTense: narrativeTense,
      descriptionOverride: descriptionOverride,
      includeIdentityFacts: includeIdentityFacts,
      interviewQuestions: interviewQuestions,
    ),
    abortInFlight: abortInFlight,
    onProgress: onProgress,
    onError: onError,
    onStatus: onStatus,
  );

  Future<GenPausedRun?> generateProfile({
    required GenRunInputs inputs,
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
    void Function(String error)? onError,
    void Function(String status)? onStatus,
  }) => _generator.generateProfile(
    inputs,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
    onError: onError,
    onStatus: onStatus,
  );

  Future<CharacterCard?> completeCharacter({
    required GenPausedRun paused,
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
    void Function(String error)? onError,
    void Function(String status)? onStatus,
  }) => _generator.complete(
    paused: paused,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
    onError: onError,
    onStatus: onStatus,
  );

  Future<ProfileRewrite?> rewriteProfile({
    required GenPausedRun paused,
    required String description,
    required String personality,
    required String scenario,
    String direction = '',
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
  }) => _profile.rewriteProfile(
    paused: paused,
    description: description,
    personality: personality,
    scenario: scenario,
    direction: direction,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
  );

  Future<IdentityFacts?> rereadIdentityFacts({
    required GenPausedRun paused,
    required String description,
    required String personality,
    required String scenario,
    bool abortInFlight = true,
  }) => _profile.rereadIdentityFacts(
    paused: paused,
    description: description,
    personality: personality,
    scenario: scenario,
    abortInFlight: abortInFlight,
  );

  Future<String?> regenerateExampleDialogue({
    required CharacterCard card,
    GreetingRecipe recipe = const GreetingRecipe(),
    String direction = '',
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
  }) => _review.regenerateExampleDialogue(
    card: card,
    recipe: recipe,
    direction: direction,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
  );

  Future<Lorebook?> rewriteLorebook({
    required CharacterCard card,
    required String concept,
    GreetingRecipe recipe = const GreetingRecipe(),
    List<String> loreCategories = const [],
    String loreDepth = 'Standard',
    String direction = '',
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
  }) => _review.rewriteLorebook(
    card: card,
    recipe: recipe,
    concept: concept,
    loreCategories: loreCategories,
    loreDepth: loreDepth,
    direction: direction,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
  );

  Future<CharacterCard?> enhanceCharacter({
    required CharacterCard source,
    required EnhanceSelection selection,
    required String chatGrounding,
    String userPersonaContext = '',
    String greetingLength = 'Medium (2-4 paragraphs)',
    bool nsfwEnabled = false,
    bool reasoningEnabled = false,
    bool abortInFlight = false,
    String? narrativePerspective,
    String? narrativeTense,
    String? sex,
    void Function(String accumulated)? onProgress,
    void Function(String error)? onError,
    void Function(String status)? onStatus,
  }) => _enhancer.run(
    source: source,
    selection: selection,
    chatGrounding: chatGrounding,
    userPersonaContext: userPersonaContext,
    greetingLength: greetingLength,
    nsfwEnabled: nsfwEnabled,
    reasoningEnabled: reasoningEnabled,
    abortInFlight: abortInFlight,
    narrativePerspective: narrativePerspective,
    narrativeTense: narrativeTense,
    sex: sex,
    onProgress: onProgress,
    onError: onError,
    onStatus: onStatus,
  );

  Future<String?> regenerateGreeting({
    required CharacterCard card,
    required int index,
    String direction = '',
    GreetingRecipe recipe = const GreetingRecipe(),
    bool abortInFlight = true,
    void Function(String accumulated)? onProgress,
  }) => _greetings.regenerateGreeting(
    card: card,
    index: index,
    direction: direction,
    recipe: recipe,
    abortInFlight: abortInFlight,
    onProgress: onProgress,
  );

  Future<PorchLifeIdentity?> rereadOpeningWardrobe({
    required CharacterCard card,
    GreetingRecipe recipe = const GreetingRecipe(),
    bool abortInFlight = true,
  }) => _greetings.rereadOpeningWardrobe(card: card, recipe: recipe, abortInFlight: abortInFlight);
}
