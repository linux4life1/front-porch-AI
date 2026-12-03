// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen/gen_parsing.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_state.dart';
import 'package:front_porch_ai/services/character_gen/gen_stages.dart';
import 'package:front_porch_ai/services/character_gen/greeting_recipe.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';

class GenEnhancer {
  GenEnhancer(this._s);

  final GenStages _s;
  GenRunState get _state => _s.state;

  Future<CharacterCard?> run({
    required CharacterCard source,
    required EnhanceSelection selection,
    required String chatGrounding,
    required String userPersonaContext,
    required String greetingLength,
    required bool nsfwEnabled,
    required bool reasoningEnabled,
    required bool abortInFlight,
    required String? narrativePerspective,
    required String? narrativeTense,
    required String? sex,
    required void Function(String accumulated)? onProgress,
    required void Function(String error)? onError,
    required void Function(String status)? onStatus,
  }) async {
    if (!selection.anySelected) return null;
    final name = source.name;

    String expand(String s) => s.replaceAll('{{char}}', name);
    final card = CharacterCard(
      name: name,
      description: expand(source.description),
      personality: expand(source.personality),
      scenario: expand(source.scenario),
      firstMessage: source.firstMessage,
      mesExample: source.mesExample,
      alternateGreetings: List.from(source.alternateGreetings),
    );

    debugPrint(
      'CharacterGen: Enhancing "$name" (${selection.toJson()}, '
      'grounding ${chatGrounding.length} chars)',
    );
    final int currentEpoch = _state.beginRun(
      abortInFlight: abortInFlight,
      reasoningEnabled: reasoningEnabled,
      includeDynamicMacros: false,
    );
    final resolved = resolveEnhanceVoice(
      narrativePerspective: narrativePerspective,
      narrativeTense: narrativeTense,
      sex: sex,
      source: source,
    );
    _state.narrativeVoice = resolved.voice;
    _state.narrativeSex = resolved.sex;

    final pronouns = resolveNarrativePronouns(resolved.sex);
    final questions = renderInterviewQuestions(
      null,
      voice: resolved.voice,
      pronouns: pronouns,
      relationship: '',
      nsfwEnabled: nsfwEnabled,
    );
    onStatus?.call('Interviewing $name about the chat...');
    onProgress?.call('');
    final interviewTranscript = await _s.interview.runInterview(
      card: card,
      name: name,
      questions: questions,
      voice: resolved.voice,
      pronouns: pronouns,
      onStatus: onStatus,
      onProgress: onProgress,
      chatGrounding: chatGrounding,
    );
    if (_state.isStale(currentEpoch)) return null;

    if (selection.needsEnrichment && interviewTranscript.isNotEmpty) {
      onStatus?.call('Rewriting profile from the chat...');
      onProgress?.call('');
      final origDescription = card.description;
      final origPersonality = card.personality;
      await _s.interview.enrichCardFromInterview(
        card: card,
        name: name,
        interviewTranscript: interviewTranscript,
        preserveUserScenario: !selection.scenario,
        chatGrounding: chatGrounding,
        onProgress: onProgress,
      );
      if (!selection.description) card.description = origDescription;
      if (!selection.personality) card.personality = origPersonality;
    }
    if (_state.isStale(currentEpoch)) return null;

    if (selection.exampleDialogue && interviewTranscript.isNotEmpty) {
      onStatus?.call('Writing example dialogue from real lines...');
      onProgress?.call('');
      await _s.interview.generateExampleDialogue(
        card: card,
        name: name,
        interviewTranscript: interviewTranscript,
        chatGrounding: chatGrounding,
        onProgress: onProgress,
      );
    }
    if (_state.isStale(currentEpoch)) return null;

    if (selection.lorebook) {
      onStatus?.call('Generating lorebook from the story so far...');
      onProgress?.call('');
      await _s.lore.generateLorebookSeparately(
        card: card,
        name: name,
        concept: card.description,
        loreCategories: const [],
        loreDepth: 'Standard',
        interviewTranscript: interviewTranscript,
        worldLore: chatGrounding,
        onProgress: onProgress,
      );
    }
    if (_state.isStale(currentEpoch)) return null;

    if (selection.greetings) {
      onStatus?.call('Writing first message...');
      onProgress?.call('');
      final firstMsgPrompt = _s.greetingPrompt(
        name: name,
        description: card.description,
        personality: card.personality,
        scenario: card.scenario,
        length: greetingLength,
        tone: 'Neutral',
        previousGreetings: [],
        characterContext: chatGrounding,
        userPersonaContext: userPersonaContext,
        interviewTranscript: interviewTranscript,
      );
      final firstMsgOutput = await _s.llm.call(firstMsgPrompt, maxLen: 4096, minLen: 512, onProgress: onProgress);
      if (firstMsgOutput != null && firstMsgOutput.trim().isNotEmpty) {
        card.firstMessage = cleanGeneratedGreeting(firstMsgOutput);
      }
      if (_state.isStale(currentEpoch)) return null;

      final altCount = source.alternateGreetings.length.clamp(0, 4);
      if (altCount > 0) {
        onStatus?.call('Planning alternate scenarios...');
        onProgress?.call('');
        final altScenarios = await _s.interview.generateAltScenarios(
          name: name,
          concept: card.description,
          defaultScenario: card.scenario,
          personality: card.personality,
          count: altCount,
          onProgress: onProgress,
        );
        final alts = <String>[];
        for (int i = 0; i < altCount; i++) {
          onStatus?.call('Writing alternate greeting ${i + 1} of $altCount...');
          onProgress?.call('');
          final altScenario = (i < altScenarios.length && altScenarios[i].isNotEmpty) ? altScenarios[i] : card.scenario;
          final altPrompt = _s.greetingPrompt(
            name: name,
            description: card.description,
            personality: card.personality,
            scenario: altScenario,
            length: greetingLength,
            tone: 'Neutral',
            previousGreetings: [card.firstMessage, ...alts],
            characterContext: chatGrounding,
            userPersonaContext: userPersonaContext,
            interviewTranscript: interviewTranscript,
          );
          final altOutput = await _s.llm.call(altPrompt, maxLen: 4096, minLen: 512, onProgress: onProgress);
          if (altOutput != null && altOutput.trim().isNotEmpty) {
            alts.add(cleanGeneratedGreeting(altOutput));
          }
        }
        card.assignRewrittenAlternateGreetings(alts);
      }
    }
    if (_state.isStale(currentEpoch)) return null;

    if (selection.porchLife) {
      onStatus?.call('Proposing wardrobe and ambitions...');
      onProgress?.call('');
      final sourceExt = source.frontPorchExtensions ?? FrontPorchExtensions(needsSimEnabled: true);
      final proposal = sourceExt.copyWith(
        ambitions: const [],
        likes: const [],
        dislikes: const [],
        intimateInto: const [],
        intimateNotInto: const [],
        inventory: const {},
        sex: () {
          final v = normalizeCharacterSex(resolved.sex);
          return v.isEmpty ? null : v;
        }(),
      );
      if (selection.greetings) {
        card.frontPorchExtensions = proposal.copyWith(
          greetingSeeds: compactRewrittenGreetingAlts(
            card.alternateGreetings,
            card.frontPorchExtensions?.greetingSeeds,
          ).seeds,
        );
      } else {
        card.frontPorchExtensions = proposal;
      }
      final facts = await _s.identity.read(
        name: name,
        age: '',
        sex: resolved.sex,
        relationship: '',
        description: card.description,
        personality: card.personality,
        scenario: card.scenario,
        interviewTranscript: interviewTranscript,
        nsfwEnabled: nsfwEnabled,
      );
      if (_state.isStale(currentEpoch)) return null;
      if (facts != null) {
        card.frontPorchExtensions = card.frontPorchExtensions!.copyWith(
          ambitions: facts.ambitions,
          likes: facts.likes,
          dislikes: facts.dislikes,
          intimateInto: facts.intimateInto,
          intimateNotInto: facts.intimateNotInto,
        );
      }
      await _s.porchLife.seedIdentity(
        card: card,
        name: name,
        interviewTranscript: interviewTranscript,
        nsfwEnabled: nsfwEnabled,
        identityDone: facts != null,
        onProgress: onProgress,
      );
    }
    if (_state.isStale(currentEpoch)) return null;

    applyCharMacroToCard(card, name);
    if (!selection.description) card.description = source.description;
    if (!selection.personality) card.personality = source.personality;
    if (!selection.scenario) card.scenario = source.scenario;
    if (selection.greetings) {
      stampGreetingRecipe(
        card,
        GreetingRecipe(
          greetingLength: greetingLength,
          tones: const ['Neutral'],
          reasoningEnabled: reasoningEnabled,
          nsfwEnabled: nsfwEnabled,
        ),
      );
    }
    onStatus?.call('Character enhanced!');
    return card;
  }
}
