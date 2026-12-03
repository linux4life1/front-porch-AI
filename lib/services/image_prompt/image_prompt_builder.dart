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
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/image_prompt/image_gen_context.dart';
import 'package:front_porch_ai/services/image_prompt/visual_source_text.dart';
import 'package:front_porch_ai/utils/utils.dart' show stripQuotedSpeech;

import 'builders/builders.dart';

const int kImagePromptSceneRecentCap = 6;

String cleanNarrativeForVisual(String text) {
  text = stripQuotedSpeech(text);
  text = stripThinkForVisual(text);
  text = text.replaceAll(RegExp(r'Realism evaluation interrupted.*?(?:\n|$)', caseSensitive: false), '');
  text = text.replaceAll(RegExp(r'Auto-imported from character card:.*?(?:\n|$)', caseSensitive: false), '');
  text = text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  return text;
}

class ImagePromptBuilder {
  final LLMService? _llmService;

  static const Map<String, String> styleModifiers = {
    'photorealistic': 'Photorealistic with cinematic lighting, sharp focus, and highly detailed textures.',
    'anime': 'Anime-style illustration with clean linework, expressive eyes, vibrant colors, and cel shading.',
    'fantasy_art':
        'Epic fantasy digital art with dramatic lighting, rich environmental detail, and a painterly quality.',
    'oil_painting': 'Classical oil painting with visible brushstrokes, rich color depth, and fine art composition.',
    'digital_art': 'Polished digital art with vibrant colors, clean lines, and professional illustration quality.',
    'watercolor':
        'Soft watercolor illustration with flowing color washes, delicate edges, and gentle translucent tones.',
  };

  static const Map<String, String> legacyStyleModifiers = {
    'photorealistic': 'photorealistic, cinematic lighting, sharp focus, highly detailed, 8k',
    'anime': 'anime style, masterpiece, best quality, highly detailed, cel shading',
    'fantasy_art': 'fantasy art, epic, dramatic lighting, highly detailed, painterly',
    'oil_painting': 'oil painting, traditional media, brushstrokes, fine art',
    'digital_art': 'digital art, polished, vibrant, illustration, high quality',
    'watercolor': 'watercolor, translucent, soft washes, pastel, traditional media',
  };

  static const int _maxPromptLength = 1000;

  ImagePromptBuilder({LLMService? llmService}) : _llmService = llmService;

  Future<String> buildPrompt(ImageGenContext ctx) async {
    if (ctx.mode == ImageGenMode.customPrompt && (ctx.lastMessage ?? '').trim().isNotEmpty) {
      final suffix = _getStyleSuffix(ctx.style, ctx.paradigm);
      final glue = ctx.paradigm == 'tags' ? ', ' : '. ';
      final raw = '${ctx.lastMessage!.trim()}$glue$suffix';
      return ImageGenContext.truncate(raw, _maxPromptLength);
    }

    final llm = _llmService;
    if (llm != null && llm.isReady) {
      try {
        final smart = await generateSmartImagePrompt(llm, ctx, styleSuffix: _getStyleSuffix(ctx.style, ctx.paradigm));
        if (smart.isNotEmpty) {
          return _ensureStyleAndCap(smart, ctx.style, ctx.paradigm);
        }
      } catch (e) {
        debugPrint('ImagePromptBuilder: LLM smart prompt failed ($e) — falling back to static');
      }
    }

    final fallback = buildStaticImagePrompt(ctx);
    return _ensureStyleAndCap(fallback, ctx.style, ctx.paradigm);
  }

  String getStyleSuffix(String style, String paradigm) => _getStyleSuffix(style, paradigm);

  String buildStaticPrompt(ImageGenContext ctx) {
    final raw = buildStaticImagePrompt(ctx);
    return _ensureStyleAndCap(raw, ctx.style, ctx.paradigm);
  }

  String getStylePreviewNote(String style, String paradigm) {
    final suffix = _getStyleSuffix(style, paradigm);
    return paradigm == 'tags'
        ? 'Tags mode: will be appended as comma-separated visual tags.'
        : 'Natural language: "$suffix"';
  }

  String _getStyleSuffix(String style, String paradigm) {
    final map = paradigm == 'tags' ? legacyStyleModifiers : styleModifiers;
    return map[style] ?? '';
  }

  String _ensureStyleAndCap(String base, String style, String paradigm) {
    String cleaned = base.trim();
    if (paradigm == 'tags') {
      cleaned = cleaned.replaceAll('.', ',').replaceAll(RegExp(r',,+'), ',');
    }
    final suffix = _getStyleSuffix(style, paradigm);
    if (suffix.isEmpty) {
      return ImageGenContext.truncate(cleaned, _maxPromptLength);
    }
    final lower = cleaned.toLowerCase();
    final glue = paradigm == 'tags' ? ', ' : '. ';
    final head = suffix.substring(0, suffix.length.clamp(0, 8)).toLowerCase();
    if (lower.contains(head)) {
      return ImageGenContext.truncate(cleaned, _maxPromptLength);
    }
    if (cleaned.isEmpty) {
      return ImageGenContext.truncate(suffix, _maxPromptLength);
    }
    final joined = '$cleaned$glue$suffix';
    return ImageGenContext.truncate(joined, _maxPromptLength);
  }
}
