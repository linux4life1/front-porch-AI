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

import 'package:front_porch_ai/models/bot_card.dart';
import 'package:front_porch_ai/models/scenario_card.dart';
import 'package:front_porch_ai/utils/reasoning_markers.dart';

const String kStatusBannerMeta = 'is_status_banner';

const String kDirectorNarrationMeta = 'is_director_narration';
const String kTranscriptOnlySpeakerKey = 'transcript_only_speaker';

enum GenerationMode { normal, continue_, impersonate }

enum GenerationPhase { idle, preparing, prefilling, thinking, buffering, generating, impersonating }

class ChatMessage {
  final List<String> swipes;
  int swipeIndex;
  final String sender;
  final bool isUser;
  final String? characterId; // which character card sent this (null = user or 1:1 mode)
  final List<int> swipeDurations; // thinking duration in ms per swipe
  bool isTranscriptOnly;
  int editRevision = 0; // Runtime only. Changes on an explicit transcript edit.

  String get text => (swipes.isNotEmpty && swipeIndex >= 0 && swipeIndex < swipes.length) ? swipes[swipeIndex] : '';
  set text(String value) {
    if (swipes.isNotEmpty && swipeIndex >= 0 && swipeIndex < swipes.length) {
      swipes[swipeIndex] = value;
    }
  }

  static final RegExp _closedThinkRe = RegExp(r'<think>[\s\S]*?</think>\s*', caseSensitive: false);
  static final RegExp _openThinkRe = RegExp(r'<think>[\s\S]*$', caseSensitive: false);
  static final RegExp _closedThinkCaptureRe = RegExp(r'<think>([\s\S]*?)</think>', caseSensitive: false);
  static final RegExp _openThinkCaptureRe = RegExp(r'<think>([\s\S]*?)$', caseSensitive: false);
  static final RegExp _hasThinkRe = RegExp(r'<think>', caseSensitive: false);
  String? _displayTextSource;
  String? _displayTextCache;
  String? _thinkingSource;
  String? _thinkingCache;

  String get displayText {
    final raw = text;
    if (identical(raw, _displayTextSource)) return _displayTextCache!;
    final source = reasoningMarkersMayBePresent(raw) ? canonicalizeReasoning(raw) : raw;
    final result = !_hasThinkRe.hasMatch(source) ? source.trim() : source.replaceAll(_closedThinkRe, '').replaceAll(_openThinkRe, '').trim();
    _displayTextSource = raw;
    _displayTextCache = result;
    return result;
  }

  String get promptText {
    final md = activeMetadata;
    if (md?['is_user_image'] == true) {
      final caption = (md?['image_caption'] as String? ?? '').trim();
      final marker = caption.isEmpty ? '[shared a photo]' : '[shared a photo: $caption]';
      final visible = displayText.trim();
      return visible.isEmpty ? marker : '$visible $marker';
    }
    return displayText;
  }

  bool get isBotProse =>
      !isUser && activeMetadata?['presentation'] == botPresentation;
  bool get isScenarioProse =>
      !isUser && activeMetadata?['presentation'] == scenarioPresentation;

  bool get isDream => activeMetadata?['is_dream'] == true;

  // The human transcript always keeps the row. Scene-wide readers must
  // exclude it even if the current setting or an imported audience changed.
  bool get isPrivateCutaway => !isUser && activeMetadata?['povCutaway'] is Map;

  bool get isStatusBanner => activeMetadata?[kStatusBannerMeta] == true;

  bool get isDirectorNarration => activeMetadata?[kDirectorNarrationMeta] == true;

  String toPromptHistoryLine() {
    if (isStatusBanner) return '';
    if (isDream) return '[$sender dreamed: $promptText]';
    if (isScenarioProse) return 'Narrator: $promptText';
    if (characterId == '__director__') {
      return isDirectorNarration ? '[Narration: $text]' : '[Director: $text]';
    }
    if (activeMetadata?['is_generated_image'] == true && displayText.isEmpty) {
      final prompt = (activeMetadata?['image_prompt'] as String? ?? '').trim();
      final short = prompt.length > 120 ? '${prompt.substring(0, 120)}…' : prompt;
      return '$sender: [shares a generated image'
          '${short.isEmpty ? '' : ': $short'}]';
    }
    return '$sender: $promptText';
  }

  String? get thinkingContent {
    final raw = text;
    if (identical(raw, _thinkingSource)) return _thinkingCache;
    final source = reasoningMarkersMayBePresent(raw) ? canonicalizeReasoning(raw) : raw;
    String? result;
    if (_hasThinkRe.hasMatch(source)) {
      final closed = _closedThinkCaptureRe.firstMatch(source);
      result = closed != null ? closed.group(1)?.trim() : _openThinkCaptureRe.firstMatch(source)?.group(1)?.trim();
    }
    _thinkingSource = raw;
    _thinkingCache = result;
    return result;
  }

  bool get hasThinking => thinkingContent != null || thinkingDurationMs > 0;

  int get thinkingDurationMs => (swipeIndex >= 0 && swipeIndex < swipeDurations.length) ? swipeDurations[swipeIndex] : 0;
  set thinkingDurationMs(int value) {
    if (swipeIndex < 0) return;
    while (swipeDurations.length <= swipeIndex) {
      swipeDurations.add(0);
    }
    swipeDurations[swipeIndex] = value;
  }

  int? thinkingStartTime; // Runtime only, for live timer
  Map<String, dynamic>? metadata; // Legacy single metadata
  List<Map<String, dynamic>?> swipeMetadata; // Per-swipe metadata

  // The SQL row has no provenance column. Keep the envelope out of live reply metadata.
  Map<String, dynamic>? get persistedMetadata =>
      isTranscriptOnly ? {...?metadata, kTranscriptOnlySpeakerKey: true} : metadata;

  Map<String, dynamic>? get activeMetadata {
    if (swipeIndex >= 0 && swipeIndex < swipeMetadata.length) {
      return swipeMetadata[swipeIndex] ?? metadata;
    }
    return metadata;
  }

  set activeMetadata(Map<String, dynamic>? value) {
    if (swipeIndex < 0) return;
    while (swipeMetadata.length <= swipeIndex) {
      swipeMetadata.add(null);
    }
    swipeMetadata[swipeIndex] = value;
  }

  ChatMessage({
    required String text,
    required this.sender,
    required this.isUser,
    this.characterId,
    this.isTranscriptOnly = false,
    List<String>? swipes,
    int? swipeIndex,
    List<int>? swipeDurations,
    this.metadata,
    List<Map<String, dynamic>?>? swipeMetadata,
  }) : swipes = swipes ?? [text],
       swipeIndex = swipeIndex ?? 0,
       swipeDurations = swipeDurations ?? [0],
       swipeMetadata = swipeMetadata ?? [metadata] {
    final int listLen = this.swipes.length;
    if (this.swipeIndex < 0 || this.swipeIndex >= listLen) {
      this.swipeIndex = 0;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'sender': sender,
      'is_user': isUser,
      if (characterId != null) 'character_id': characterId,
      if (isTranscriptOnly) kTranscriptOnlySpeakerKey: true,
      'swipes': swipes,
      'swipe_index': swipeIndex,
      'swipe_durations': swipeDurations,
      if (metadata != null) 'metadata': metadata,
      if (swipeMetadata.any((e) => e != null)) 'swipe_metadata': swipeMetadata,
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final List<String>? savedSwipes = (json['swipes'] as List<dynamic>?)?.map((e) => e.toString()).toList();
    final List<int>? savedDurations = (json['swipe_durations'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList();
    final String fallbackText = json['text'] ?? '';
    final List<Map<String, dynamic>?>? savedSwipeMetadata = (json['swipe_metadata'] as List<dynamic>?)
        ?.map((e) => e != null ? Map<String, dynamic>.from(e as Map) : null)
        .toList();

    return ChatMessage(
      text: fallbackText,
      sender: json['sender'] ?? '',
      isUser: json['is_user'] ?? false,
      characterId: json['character_id'],
      isTranscriptOnly: json[kTranscriptOnlySpeakerKey] == true,
      swipes: savedSwipes ?? [fallbackText],
      swipeIndex: json['swipe_index'] ?? 0,
      swipeDurations: savedDurations ?? [0],
      metadata: json['metadata'] != null ? Map<String, dynamic>.from(json['metadata']) : null,
      swipeMetadata: savedSwipeMetadata,
    );
  }
}
