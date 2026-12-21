// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/scenario_opening.dart';

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../models/models.dart';
import '../../models/zonos_accent.dart';
import '../tts_service.dart';
import 'doors/session/session_store.dart';
import 'scenario_speech.dart';
import 'session_state.dart';

/// Legacy messages keep the original routing. ZONOS3 resolves its own
/// inherited voice together with the accent. Other engines need an explicit
/// narrator in each cast segment, including Kokoro's built-in default.
String? castNarration(TtsService? tts, ScenarioCast cast, String? assigned) {
  if (cast.empty || tts == null || tts.usesZonos) return assigned;
  final voice = tts.castNarrator(assigned);
  return voice.isEmpty ? assigned : voice;
}

/// Capture one particular message and swipe. Never route by a displayed name.
class ScenarioTurn {
  ScenarioTurn(this.store, this.message, this.guests)
    : _session = store.voiceSession.currentSessionId,
      _swipe = message.swipeIndex,
      text = message.displayText,
      _revision = message.editRevision;

  final SessionStore store;
  final ChatMessage message;
  final List<CharacterCard> guests;
  final String? _session;
  final int _swipe;
  final String text;
  final int _revision;
  ChatSessionState get _state => store.voiceSession;
  bool get current =>
      _session == _state.currentSessionId &&
      message.isScenarioProse &&
      message.swipeIndex == _swipe &&
      message.editRevision == _revision &&
      message.displayText == text &&
      _state.messages.contains(message);
  bool get _group => _state.activeGroup != null;
  ScenarioCardSnapshot? get snapshot => _group ? store.genSettings.groupScenarios[message.characterId] : store.genSettings.soloScenario;

  CharacterCard? get host =>
      _group ? _state.groupCharacters.where((m) => _state.characterIdFor(m) == message.characterId).firstOrNull : _state.activeCharacter;
  ScenarioCast get cast => snapshot?.cast ?? const ScenarioCast();
  Map<String, String>? get _storedPicks {
    try {
      final metadata = message.activeMetadata;
      final primary = _swipe == 0 && (metadata?[kGreetingIndexMetadataKey] ?? 0) == 0;
      final stored = metadata?[castChoicesKey] ?? (primary ? (metadata?[openingChoicesKey]) : null);
      return ScenarioCast.readPicks(stored, cast.roles.map((role) => role.id).toSet(), narrateMissingRoles: true);
    } on FormatException {
      return null;
    }
  }

  Map<String, String> get picks => _storedPicks ?? {};

  // Only the latest bubble advertises a suggestion. Earlier replies still
  // have all their own choices when opened, without a trail of notifications.
  String? get suggestedName {
    if (cast.mode != 'suggest' || _state.messages.lastOrNull != message) return null;
    return plan(const []).suggestions.firstOrNull;
  }

  String get baseline => sha256.convert(utf8.encode(jsonEncode([cast.toJson(), picks, text]))).toString();

  ScenarioSpeech plan(Iterable<String> available, {ScenarioCast? draft, Map<String, String>? choices, TtsService? tts}) {
    final selected = draft ?? cast;
    final saved = choices ?? _storedPicks;
    final narration = castNarration(tts, selected, host?.ttsVoice);
    if (saved == null) return ScenarioSpeech([(text: text, voice: narration)], [], [], cast);
    return planScenarioSpeech(
      text,
      selected,
      available: available,
      editing: draft != null,
      narrator: narration,
      filters: tts?.castSettings ?? store.voiceSettings,
      breaks: message.activeMetadata?[castBreaksKey],
      effectiveNarrator: selected.mode == 'auto' ? tts?.castNarrator(host?.ttsVoice) : null,
      picks: saved,
      present: [...guests, ..._state.groupCharacters.where((c) => store.scenarioFor(c) == null)],
    );
  }

  void _replace(ScenarioCast? value) {
    final updated = snapshot!.withCast(value);
    if (_group) {
      store.genSettings.groupScenarios[message.characterId!] = updated;
    } else {
      store.genSettings.soloScenario = updated;
    }
  }

  /// Called before the ordinary turn save, including when autoplay is off.
  void rememberVoices(TtsService tts) {
    if (!current || cast.mode != 'auto') return;
    final next = plan(tts.activeVoices.map((v) => v.id), tts: tts).cast;
    if (!identical(next, cast)) _replace(next);
  }

  Future<void> apply(String expected, ScenarioCast? value, Map<String, String> choices, Iterable<String> voices, {TtsService? tts}) async {
    if (!current || snapshot == null || baseline != expected) throw StateError('This reply or cast has changed. Reopen Cast voices.');
    final selected = value ?? snapshot!.preset;
    final preview = plan(voices, draft: selected, choices: choices, tts: tts);
    // Pausing the cast must not erase a correction on this swipe.
    final lines = selected.mode == 'narrator'
        ? planScenarioSpeech(text, const ScenarioCast(), available: const [], breaks: message.activeMetadata?[castBreaksKey]).dialogue
        : preview.dialogue;
    final keys = lines.map((d) => d.key).toSet();

    Future<void> persist() async {
      // Another editor or a swipe can supersede us while waiting for the lock.
      if (!current || baseline != expected) throw StateError('This reply or cast has changed. Reopen Cast voices.');
      final metadata = {...?message.activeMetadata}..remove(castChoicesKey);
      // An explicit empty selection means Automatic, distinct from Reset.
      if (value != null && (choices.isNotEmpty || metadata.containsKey(openingChoicesKey))) {
        metadata[castChoicesKey] = {
          for (final entry in choices.entries)
            if (keys.contains(entry.key)) entry.key: entry.value,
        };
      }
      message.activeMetadata = metadata;
      _replace(value == null ? null : preview.cast);
      await store.save();
      store.notifyCastChanged();
    }

    final recordings = value == null ? const <String>{} : preview.cast.newRecordings(cast);
    if (tts == null || recordings.isEmpty) return persist();
    return tts.voiceCreation.withAssignments(recordings, persist);
  }

  Future<void> play(TtsService tts, String id) async {
    if (!current) return;
    final voices = tts.activeVoices.map((e) => e.id);
    final result = plan(voices, tts: tts);
    if (!identical(result.cast, cast)) {
      _replace(result.cast);
      // Claim playback synchronously so a Stop or later replay always wins.
      unawaited(store.save());
    }
    await tts.speakCast(result.parts, messageId: id, narrator: host?.ttsVoice, accent: host?.zonosAccent, isCurrent: () => current);
  }
}
