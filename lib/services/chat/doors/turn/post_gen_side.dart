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

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/entry/entry_door.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';
import 'package:front_porch_ai/services/chat/doors/session/session_store.dart';
import 'package:front_porch_ai/services/chat/doors/turn/prompt_assembler.dart';
import 'package:front_porch_ai/services/chat/doors/turn/turn_engine.dart';
import 'package:front_porch_ai/services/chat/doors/turn/window_filer.dart';
import 'package:front_porch_ai/services/llm_provider.dart';
import 'package:front_porch_ai/services/memory/memory.dart';
import 'package:front_porch_ai/services/memory_service.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/tts_service.dart';

class PostGenSide {
  PostGenSide(this._e);

  final TurnEngine _e;
  late final WindowFiler _filer = WindowFiler(_e.deps);

  TurnDeps get _d => _e.deps;
  ChatSessionState get _session => _d.session;
  TurnProgress get _p => _e.progress;
  RealismGraph get _g => _d.doors.graph();
  EntryDoor get _entry => _d.doors.entry();
  SessionStore get _sessions => _d.doors.sessions();
  StorageService get _storageService => _d.services.storage;
  LLMProvider? get _llmProvider => _d.services.llmProvider();
  TtsService? get _ttsService => _d.services.tts();
  MemoryService? get _memoryService => _d.services.memory();
  String _getCharacterIdFromCard(CharacterCard card) => _session.characterIdFor(card);
  String _getCharacterId() => _session.ragCharacterId();

  AutoChatBudget get _autoChatBudget => _entry.autoChat;
  Future<void> _autoPlayNext() => _entry.director.autoPlayNext();
  Future<void> _awaitHistoryHydrated() => _sessions.window.awaitHistoryHydrated();
  String get _characterEmotion => _g.registers.emotion;
  DreamService get _dreamService => _g.dreams;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  SessionHistoryWindow get _history => _sessions.history;
  bool get _isSummaryGenerating => _sessions.isSummaryGenerating;
  JournalMaintenance get _journalMaintenance => _g.journalMaintenance;
  JournalStore get _journalStore => _g.journalStore;
  RelationshipService get _relationshipService => _g.relationship;
  String get _summary => _sessions.summary;
  int get _summaryLastIndex => _sessions.summaryLastIndex;
  bool get _summaryPaused => _sessions.summaryPaused;
  TimeService get _timeService => _g.time;

  void waitForTtsThenContinue(int run) {
    if (!(_session.groupManager?.autoPlayActive ?? false) || !(_session.groupManager?.observerMode ?? false)) {
      return;
    }

    Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!(_session.groupManager?.autoPlayActive ?? false) || !(_session.groupManager?.observerMode ?? false)) {
        timer.cancel();
        return;
      }
      if (_ttsService == null || !_ttsService!.isSpeaking) {
        timer.cancel();
        final delayMs = ((_session.groupManager?.directorDelaySec ?? 15.0) * 1000).round();
        Future.delayed(Duration(milliseconds: delayMs), () {
          if ((_session.groupManager?.autoPlayActive ?? false) && !_p.isGenerating && _autoChatBudget.run == run) {
            _autoPlayNext();
          }
        });
      }
    });
  }

  void maybeRunJournalPass() {
    if (!_storageService.memorySettings.journalEnabled) return;
    if (_summaryPaused) return;
    if (_isSummaryGenerating) return;
    if (_llmProvider == null) return;

    unawaited(() async {
      await _awaitHistoryHydrated();
      if (!_storageService.memorySettings.journalEnabled) return;
      if (_summaryPaused || _isSummaryGenerating) return;
      final windowStart = _summaryLastIndex.clamp(0, _session.messages.length);
      var userMessagesSincePass = 0;
      for (var i = windowStart; i < _session.messages.length; i++) {
        if (_session.messages[i].isUser) userMessagesSincePass++;
      }
      if (userMessagesSincePass == 0) return;
      final due = userMessagesSincePass >= _storageService.memorySettings.journalInterval;
      if (due || _journalMaintenance.eventKickPending) {
        _journalMaintenance.runMaintenancePass();
      }
    }());
  }

  void maybeEmbedMessages({String? characterIdOverride}) {
    final ragOn =
        _storageService.memorySettings.ragEnabled && (_session.activeGroup == null || _entry.members.groupRagEnabled);
    if (_memoryService == null || !ragOn) return;
    if (_session.currentSessionId == null) return;

    final sessionId = _session.currentSessionId!;
    final characterId = characterIdOverride ?? _getCharacterId();
    final group = _session.activeGroup != null && characterIdOverride == null;
    unawaited(() async {
      await _awaitHistoryHydrated();
      if (_session.currentSessionId != sessionId || _memoryService == null) {
        return;
      }
      if (_session.messages.length < _storageService.memorySettings.ragWindowSize) {
        return;
      }
      final formatted = formatForRagEmbedding(_session.messages);
      debugPrint(
        '[RAG:Chat] ▶ Triggering background embedding (session: $sessionId, '
        'char: ${group ? 'each member present' : characterId}, '
        '${formatted.length} msgs, base=${_history.basePosition})',
      );
      await embedWindows(sessionId: sessionId, characterIdOverride: characterIdOverride);
    }());
  }

  Future<EmbedPassResult> embedWindows({
    required String sessionId,
    String? characterIdOverride,
    int? maxWindows,
    bool Function()? shouldContinue,
  }) {
    final messages = List<ChatMessage>.of(_session.messages);
    return _filer.file(
      memory: _memoryService!,
      sessionId: sessionId,
      messages: messages,
      lines: formatForRagEmbedding(messages),
      positionOffset: _history.basePosition,
      characterIdOverride: characterIdOverride,
      maxWindows: maxWindows,
      shouldContinue: shouldContinue,
    );
  }

  List<String> formatForRagEmbedding(List<ChatMessage> messages) {
    return messages.map((m) {
      if (m.characterId == '__director__') {
        return m.toPromptHistoryLine(); // note or narration
      }
      return '${m.sender}: ${m.text}';
    }).toList();
  }

  void maybeKickDreamPrefetch() {
    _dreamService.checkRollover(sessionId: _session.currentSessionId, dayCount: _timeService.dayCount);
    if (!_dreamService.pending || _session.currentSessionId == null) return;
    _dreamService.clear();
    String? lastCharId;
    var lastSpeakerFound = false;
    for (final m in _session.messages.reversed) {
      if (!m.isUser && m.sender != 'System' && m.activeMetadata?['is_dream'] != true) {
        lastCharId = m.characterId;
        lastSpeakerFound = true;
        break;
      }
    }
    final ownerCard = !lastSpeakerFound
        ? null
        : lastCharId == null
        ? _session.activeCharacter
        : (_groupCharacters.where((c) => _getCharacterIdFromCard(c) == lastCharId).firstOrNull ??
              _session.activeCharacter);
    if (ownerCard == null) return;
    final ownerId = _getCharacterIdFromCard(ownerCard);
    final sessionId = _session.currentSessionId!;
    final fixation = _relationshipService.activeFixation;
    final emotion = _characterEmotion;
    final recap = _summary.length > 300 ? _summary.substring(0, 300) : _summary;
    final weatherLine = switch (_g.weather.currentWeather) {
      null => null,
      final w => WeatherEngine.prose(w, seasonLabels: _g.weather.activeChatBiome.seasonLabels),
    };
    Future<String?> generate() async {
      try {
        final cards = await _journalStore.cardsFor(sessionId, ownerId);
        final sorted = [...cards]..sort((a, b) => JournalPhysics.cooledHeat(b).compareTo(JournalPhysics.cooledHeat(a)));
        return await _dreamService.generateDream(
          characterName: ownerCard.name,
          memoryFragments: [for (final c in sorted.take(5)) c.content],
          fixation: fixation,
          emotion: emotion,
          recap: recap,
          weatherLine: weatherLine,
          ambitions: ownerCard.frontPorchExtensions?.ambitions ?? const [],
        );
      } catch (e) {
        debugPrint('[Dreams] prefetch skipped: $e');
        return null;
      }
    }

    _dreamService.parkPrefetch(
      sessionId: sessionId,
      ownerName: ownerCard.name,
      ownerId: ownerId,
      ownerCharacterId: lastCharId,
      dream: generate(),
    );
  }
}
