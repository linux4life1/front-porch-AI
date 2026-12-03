// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen/gen_llm_caller.dart';
import 'package:front_porch_ai/services/character_gen/gen_parsing.dart';
import 'package:front_porch_ai/services/character_gen/gen_run_state.dart';
import 'package:front_porch_ai/services/character_gen/gen_prompts.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';

class GenInterviewSteps {
  GenInterviewSteps(this._state, this._llm);

  final GenRunState _state;
  final GenLlmCaller _llm;

  Future<List<String>> generateAltScenarios({
    required String name,
    required String concept,
    required String defaultScenario,
    required String personality,
    required int count,
    String? worldLore,
    void Function(String)? onProgress,
  }) async {
    final loreSection = (worldLore != null && worldLore.trim().isNotEmpty)
        ? '\n[ESTABLISHED WORLD LORE]:\n$worldLore\n\n(Use locations, situations, and systems specific to this world.)\n'
        : '';

    final prompt =
        '''Generate exactly $count completely different meeting scenarios for a roleplay character. Each scenario is where {{user}} and $name first encounter each other — or meet again in an unexpected context.

CHARACTER:
Name: $name
Concept: ${concept.length > 300 ? concept.substring(0, 300) + '...' : concept}
Personality: ${personality.length > 300 ? personality.substring(0, 300) + '...' : personality}

DEFAULT SCENARIO (do NOT repeat or closely resemble this):
$defaultScenario$loreSection

RULES:
- Each scenario must be a completely different TYPE of encounter (location, circumstances, and dynamic must all differ)
- No two scenarios can have the same setting or situation premise
- Scenarios should feel organic and character-appropriate — not random
- Each is 2-3 sentences: where they meet, why they're both there, and the immediate spark or tension
- Use {{user}} and {{char}} as placeholders
- Vary the energy: include a mix of (intimate, public, high-stakes, mundane-turned-interesting, unexpected)
- Scenarios must be self-contained — a writer can generate a full opening scene from just this text

Output ONLY a JSON object with a single key "scenarios" containing an array of exactly $count strings.
Example format: {"scenarios": ["Scenario one text.", "Scenario two text."]}

Respond with ONLY the JSON:''';

    final output = await _llm.call(prompt, maxLen: 1024, minLen: 100, isJsonMode: true, onProgress: onProgress);
    if (output == null) {
      debugPrint('CharacterGen: Alt scenario generation failed — using default scenario for all alts');
      return [];
    }

    try {
      final cleaned = stripGenContent(output);
      final data = json.decode(cleaned) as Map<String, dynamic>;
      final raw = data['scenarios'];
      if (raw is List) {
        final scenarios = raw.whereType<String>().where((s) => s.trim().isNotEmpty).toList();
        debugPrint('CharacterGen: Generated ${scenarios.length} alt scenarios');
        return scenarios;
      }
    } catch (e) {
      debugPrint('CharacterGen: Alt scenario parse failed: $e — using default for all alts');
    }
    return [];
  }

  Future<String> runInterview({
    required CharacterCard card,
    required String name,
    required List<String> questions,
    required NarrativeVoice voice,
    required NarrativePronouns pronouns,
    void Function(String)? onStatus,
    void Function(String)? onProgress,
    String? worldLore,
    String chatGrounding = '',
  }) async {
    if (questions.isEmpty) return '';
    final transcript = StringBuffer();
    final seed = interviewSeed(
      name: name,
      personality: card.personality,
      scenario: card.scenario,
      worldLore: worldLore,
      chatGrounding: chatGrounding,
      voice: voice,
      pronouns: pronouns,
      definesChar: questions.any((q) => q.contains('{{char}}')),
    );
    final lead = interviewAnswerLead(name, voice);

    for (int i = 0; i < questions.length; i++) {
      final q = questions[i];
      onStatus?.call('Character interview (${i + 1}/${questions.length})...');
      onProgress?.call('');

      final prompt =
          '$seed\n\n'
          '${transcript.isNotEmpty ? 'Previous answers:\n$transcript\n\n' : ''}'
          'Question: $q\n\n'
          '$lead';

      final answer = await _llm.call(prompt, maxLen: 350, minLen: 50, onProgress: onProgress);
      if (answer == null || answer.trim().isEmpty) {
        debugPrint('CharacterGen: Interview Q${i + 1} got empty answer — skipping');
        continue;
      }

      final cleanAnswer = stripThinkBlocks(answer);

      transcript.writeln('Q: $q');
      transcript.writeln('A: $cleanAnswer');
      transcript.writeln();
      debugPrint('CharacterGen: Interview Q${i + 1} answered (${cleanAnswer.length} chars)');
    }

    return transcript.toString().trim();
  }

  Future<void> enrichCardFromInterview({
    required CharacterCard card,
    required String name,
    required String interviewTranscript,
    bool preserveUserScenario = false,
    void Function(String)? onProgress,
    String chatGrounding = '',
    String direction = '',
  }) async {
    final groundingSection = chatGrounding.trim().isNotEmpty
        ? '\nREAL CHAT EXCERPTS ($name as actually played with {{user}} — equally '
              'authoritative as the interview; match this voice, history, and '
              'relationship exactly):\n$chatGrounding\n'
        : '';
    final fieldVoice =
        cardFieldVoiceClause(voice: _state.narrativeVoice, pronouns: resolveNarrativePronouns(_state.narrativeSex)) ??
        'Third-person';
    final transcriptText = interviewTranscript.trim().isEmpty
        ? '(No interview was run. Work from the current fields and the '
              'direction.)'
        : interviewTranscript;
    final prompt =
        '''
You have just completed an in-character interview with $name.
Using the interview answers below as your source of truth, rewrite these three fields
for this character card. Output ONLY a JSON object with exactly three keys.
No markdown. No explanation. Just raw JSON.

INTERVIEW TRANSCRIPT:
$transcriptText
$groundingSection
CURRENT DESCRIPTION (physical appearance only):
${card.description}

CURRENT PERSONALITY (inner traits):
${card.personality}

CURRENT SCENARIO (the opening situation — keep its setup):
${card.scenario}

Rewrite these fields using the specific details, voice, and texture revealed in the interview:

- "description": (string) $fieldVoice. Physical appearance ONLY: body, face, hair, eyes, clothing, posture, distinguishing marks. Use specific concrete details that emerged in the interview — not generic adjectives like "beautiful" or "attractive." Replace vague descriptors with precise ones ("calloused hands" not "strong hands", "a crooked nose from an old break" not "an interesting face"). 2-3 paragraphs. Do NOT include personality, backstory, or scenario.
- "personality": (string) $fieldVoice. Write 2-3 rich paragraphs covering ALL of the following dimensions:
  * Core traits and their contradictions (e.g. "fiercely loyal but slow to trust")
  * Speech patterns and verbal habits (catchphrases, how they curse, whether they ramble or speak tersely)
  * Emotional triggers — what makes them angry, what softens them, what makes them shut down
  * How they behave differently around strangers vs. people they trust
  * Defense mechanisms — how they protect themselves emotionally
  * A distinctive behavioral quirk or habit that makes them memorable
  Ground every trait in what the character actually revealed in the interview. Do NOT repeat physical appearance or scenario.
- "scenario": (string) Keep the SAME situation, place, and time as the CURRENT SCENARIO above — do NOT relocate or restart the story. Sharpen it with what the interview revealed: the immediate stakes and tension, and (when a relationship exists) what {{char}} wants from {{user}} right now and what is unspoken between them. This is stage-direction for the opening moment — end on a clear dramatic question that gives {{user}} a reason to respond. 2-4 sentences. Do NOT restate personality or physical appearance.

Use {{char}} for the character name and {{user}} for the user throughout.

${authorDirection(direction, 'Rewrite the profile')}Respond with ONLY the JSON:''';

    final output = await _llm.call(prompt, maxLen: 4096, minLen: 200, isJsonMode: true, onProgress: onProgress);
    if (output == null) {
      debugPrint('CharacterGen: Interview enrichment got no response — keeping original fields');
      return;
    }

    final cleaned = stripGenContent(output);
    debugPrint('CharacterGen: Enrichment output cleaned (${cleaned.length} chars)');

    final data = regexExtractCardFields(cleaned);
    debugPrint('CharacterGen: Enrichment extracted keys: ${data.keys.toList()}');

    final newDesc = (data['description']?.toString() ?? '').trim();
    final newPers = (data['personality']?.toString() ?? '').trim();

    if (newDesc.isNotEmpty && newDesc.length >= card.description.length * 0.5) {
      card.description = newDesc;
      debugPrint('CharacterGen: Description enriched (${newDesc.length} chars)');
    }
    if (newPers.isNotEmpty && newPers.length >= card.personality.length * 0.5) {
      card.personality = newPers;
      debugPrint('CharacterGen: Personality enriched (${newPers.length} chars)');
    }
    final newScenario = (data['scenario']?.toString() ?? '').trim();
    if (!preserveUserScenario && newScenario.length >= 60) {
      card.scenario = newScenario;
      debugPrint('CharacterGen: Scenario enriched (${newScenario.length} chars)');
    }
  }

  Future<void> generateExampleDialogue({
    required CharacterCard card,
    required String name,
    required String interviewTranscript,
    void Function(String)? onProgress,
    String chatGrounding = '',
    String direction = '',
  }) async {
    final groundingSection = chatGrounding.trim().isNotEmpty
        ? '\nREAL CHAT LINES ($name speaking in an actual roleplay — the '
              'strongest reference for voice; prefer adapting the best genuine '
              'exchanges over inventing new ones):\n$chatGrounding\n'
        : '';
    final voiceRule = exampleDialogueVoiceRule(
      name: name,
      voice: _state.narrativeVoice,
      pronouns: resolveNarrativePronouns(_state.narrativeSex),
    );
    final voiceRuleLine = voiceRule == null ? '' : '\n$voiceRule';
    final sourceSection = interviewTranscript.trim().isEmpty
        ? ''
        : "\nSOURCE MATERIAL — $name's own words from an in-character "
              'interview:\n$interviewTranscript\n';
    final prompt =
        '''Write example dialogue exchanges for a roleplay character named $name.
These examples teach the AI how $name speaks — their vocabulary, sentence structure, emotional reactions, and mannerisms.
$sourceSection$groundingSection
CHARACTER PERSONALITY:
${card.personality}

WRITE exactly 3 example exchanges in this EXACT format (copy it precisely):

<START>
{{user}}: [a question, comment, or action that prompts a response]
{{char}}: [an in-character response showing $name's authentic voice — 2-4 sentences minimum]

<START>
{{user}}: [a different situation — vary the emotional context]
{{char}}: [response showing a different side of $name — longer responses are better]

<START>
{{user}}: [a third scenario — ideally emotionally charged or revealing]
{{char}}: [response that reveals $name's deeper personality — include inner thoughts with *asterisks* for actions]

RULES:
- Each {{char}} response MUST be 2-6 sentences — never one-liners
- Show RANGE: one casual, one emotional, one that reveals depth
- Use the EXACT speech patterns from the interview — if they use slang, contractions, or unusual phrasing, replicate it
- Include *action descriptions* and emotional reactions, not just dialogue
- {{char}} responses should feel like they come from a real person with opinions, not a generic AI
- Use {{char}} and {{user}} as placeholders — never real names$voiceRuleLine

${authorDirection(direction, 'Write these exchanges')}Output ONLY the example dialogue. No commentary, no JSON, no explanation. Start directly with <START>:''';

    final output = await _llm.call(prompt, maxLen: 3072, minLen: 200, onProgress: onProgress);
    if (output == null || output.trim().isEmpty) {
      debugPrint('CharacterGen: Example dialogue generation got no response');
      return;
    }

    String cleaned = stripThinkBlocks(output);

    final startIdx = cleaned.indexOf('<START>');
    if (startIdx >= 0) {
      cleaned = cleaned.substring(startIdx);
    } else {
      final startIdxCI = cleaned.toLowerCase().indexOf('<start>');
      if (startIdxCI >= 0) {
        cleaned = cleaned.substring(startIdxCI);
      }
    }

    if (cleaned.contains('<START>') && cleaned.contains('{{char}}')) {
      card.mesExample = cleaned.trim();
      debugPrint('CharacterGen: Example dialogue generated (${cleaned.length} chars)');
    } else {
      debugPrint('CharacterGen: Example dialogue output invalid — missing <START> or {{char}} markers');
    }
  }
}
