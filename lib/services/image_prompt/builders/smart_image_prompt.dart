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

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/image_prompt/image_gen_context.dart';
import 'package:front_porch_ai/services/image_prompt/visual_source_text.dart';
import 'package:front_porch_ai/utils/utils.dart' show stripQuotedSpeech;

import '../image_prompt_builder.dart' show cleanNarrativeForVisual, kImagePromptSceneRecentCap;

Future<String> generateSmartImagePrompt(LLMService llm, ImageGenContext ctx, {required String styleSuffix}) async {
  final suffix = styleSuffix;
  final isTags = ctx.paradigm == 'tags';

  final formatInstruction = isTags
      ? 'Write a flat, comma-separated list of visual danbooru-style tags describing ONLY the visible scene, characters, clothing, pose, lighting, and environment. NO prose sentences. NO character names. NO dialogue. Example: masterpiece, best quality, 1girl, long silver hair, determined expression, swinging sword, rain-soaked courtyard, moonlight, dynamic action, wet cloak'
      : 'Write ONE vivid paragraph in natural descriptive English. Focus exclusively on what can be seen: appearance, clothing, pose, expression, action, environment, lighting, mood, composition. NO character names. NO spoken dialogue or thoughts. Be specific and cinematic.';

  String modeInstruction;
  switch (ctx.mode) {
    case ImageGenMode.characterPortrait:
      modeInstruction =
          'TASK: Create a tight character portrait prompt. Use ONLY the supplied appearance description '
          'and current expression/pose. Emphasize face, eyes, hair, clothing details, expression, and '
          'a pleasing close-up composition. Do not invent a full-body scene or environment unless it is '
          'minimal and clearly implied by the appearance text.';
    case ImageGenMode.userAvatar:
      modeInstruction =
          'TASK: Portrait of the user character. Use the supplied persona appearance text and any '
          'expression/pose hints. Close-up, expressive, high-quality rendering.';
    case ImageGenMode.customPrompt:
      modeInstruction =
          'TASK: Describe the CURRENT VISUAL SCENE as a cinematic illustration. '
          'The "Recent messages" block below contains the most recent turns. '
          'These describe what the characters are *actually doing right now* (poses, actions this moment, clothing, spatial relations, mood, lighting). '
          'Base the visual prompt primarily on that recent action and the supplied character appearance. '
          'Who is present, what they are physically doing, wearing, holding, their spatial relationship '
          'to each other and the environment, the lighting (time of day + weather), and overall mood. '
          'Distill from the recent narrative; do not copy dialogue.';
  }

  final parts = <String>[];
  if (ctx.characterName != null && ctx.characterName!.isNotEmpty) {
    parts.add('Primary character: ${ctx.characterName}');
  }
  final app = ctx.effectiveCharacterAppearance;
  if (app.isNotEmpty) {
    parts.add('Appearance: ${ctx.resolveMacros(app)}');
  }

  final isPurePortrait = ctx.mode == ImageGenMode.characterPortrait || ctx.mode == ImageGenMode.userAvatar;

  if (ctx.personaName != null && ctx.personaName!.isNotEmpty) {
    parts.add('User: ${ctx.personaName}');
    if (ctx.personaText != null && ctx.personaText!.isNotEmpty) {
      parts.add('User persona: ${ctx.resolveMacros(ctx.personaText)}');
    }
  }

  if (ctx.timeOfDay != null && ctx.timeOfDay!.isNotEmpty) {
    parts.add('Time / lighting: ${ctx.timeOfDay}');
  }
  if (ctx.lightingHint != null && ctx.lightingHint!.isNotEmpty) {
    parts.add('Lighting hint: ${ctx.lightingHint}');
  }
  if (ctx.isGroupNonObserver &&
      ctx.currentSpeakerId != null &&
      ctx.currentSpeakerId!.isNotEmpty &&
      ctx.mode == ImageGenMode.customPrompt) {
    parts.add('Group scene focus / active speaker: ${ctx.currentSpeakerId}');
  }
  if (!isPurePortrait && ctx.recentMessages != null && ctx.recentMessages!.isNotEmpty) {
    List<String> src = ctx.recentMessages!;
    if (src.length > kImagePromptSceneRecentCap) {
      src = src.sublist(src.length - kImagePromptSceneRecentCap);
    }
    final joined = src.map((m) => cleanNarrativeForVisual(ctx.resolveMacros(m))).where((m) => m.isNotEmpty).join('\n');
    if (joined.isNotEmpty) {
      parts.add('Recent messages (most recent turns, <think> stripped for visual distillation):\n$joined');
    }
  }
  if (ctx.userInstruction != null && ctx.userInstruction!.trim().isNotEmpty) {
    parts.add('Additional instructions / guidance from user: ${ctx.resolveMacros(ctx.userInstruction)}');
  }

  final rawContext = ImageGenContext.truncate(parts.join('\n'), 1800);

  final llmPrompt =
      'You are an expert visual prompt engineer for high-quality image models (FLUX, SD3, SDXL, Illustrious, etc.).\n'
      'Your job is to produce a single, concise, highly effective image prompt.\n\n'
      '$formatInstruction\n\n'
      '$modeInstruction\n\n'
      'STRICT RULES:\n'
      '- Keep the final prompt under ~90 words (natural) or ~60 tags.\n'
      '- NEVER include character names in the output prompt.\n'
      '- NEVER include spoken dialogue, quotes, or internal thoughts as text.\n'
      '- For backgrounds: repeat the "no people" rule in the prompt itself.\n'
      '- End the prompt with the art style description.${suffix.isNotEmpty ? " Art style: $suffix" : ""}\n\n'
      'Context (visual material only):\n$rawContext\n\n'
      'Output ONLY the image prompt text. No JSON, no explanations, no markdown, no extra lines.';

  String accumulated = '';
  await for (final token in llm.generateStream(
    GenerationParams(
      prompt: llmPrompt,
      maxLength: 600,
      temperature: 0.25,
      repeatPenalty: 1.0,
      reasoningEnabled: false,
      reasoningMaxTokens: 0,
      mandatoryReasoningHeadroom: true,
      stopSequences: ['\n\n', '<END>', '</END>', '```'],
    ),
  )) {
    accumulated += token;
  }

  String prompt = accumulated.trim();

  prompt = prompt
      .replaceAll(RegExp(r'^```[a-z]*\s*'), '')
      .replaceAll(RegExp(r'```$'), '')
      .replaceAll(RegExp(r'^(prompt|image prompt|output)[:\s]+', caseSensitive: false), '')
      .replaceAll(RegExp(r'\n+'), ' ')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  prompt = stripThinkForVisual(prompt);
  prompt = prompt.replaceAll(RegExp(r'Realism evaluation interrupted.*?(?:\n|$)', caseSensitive: false), '');

  if (prompt.isEmpty) {
    throw Exception('LLM returned empty prompt');
  }

  if (ctx.characterName != null && ctx.characterName!.isNotEmpty) {
    final name = RegExp.escape(ctx.characterName!);
    prompt = prompt.replaceAll(RegExp('\\b$name\\b', caseSensitive: false), 'the character');
  }

  prompt = stripQuotedSpeech(prompt);

  return prompt;
}
