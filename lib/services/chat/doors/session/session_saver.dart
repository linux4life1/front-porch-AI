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

import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/prompt_injection/prompt_injection.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'session_store.dart';

class SessionSaver {
  SessionSaver(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  RealismScope get _scope => _s.realism();
  AppDatabase get _db => _s.db();
  GroupChat? get _activeGroup => _session.activeGroup;
  SessionHistoryWindow get _history => _store.history;
  GroupSessionConfig get _group => _store.groupConfig;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();
  ChaosModeService get _chaosModeService => _s.chaos();
  GroupRealismStore get _groupStore => _scope.groups;

  bool get _realismChatSwitch => _s.controls().chatRealism;

  Future<void> save({bool replaceAll = false}) async {
    if ((_session.activeCharacter == null && _activeGroup == null) || _session.currentSessionId == null) {
      return;
    }
    if (replaceAll) await _store.window.awaitHistoryHydrated();
    if (_session.messages.isEmpty) {
      debugPrint(
        '[Chat] ⚠ _saveChat called with empty messages for '
        'session ${_session.currentSessionId} — skipping to protect existing data.',
      );
      return;
    }
    final sessionId = _session.currentSessionId!;
    if (_store.deletingSessionIds.contains(sessionId)) return;
    final snapshot = List<ChatMessage>.from(_session.messages);
    final positionBase = _history.basePosition;
    _store.saveChain = _store.saveChain.then((_) async {
      for (var i = 0; i < 3; i++) {
        try {
          await writeRow(sessionId, snapshot, replaceAll: replaceAll, positionBase: positionBase);
          return;
        } catch (e) {
          debugPrint('[Chat] ⚠ persist ${i + 1}/3 failed: $e');
          if (i == 2) return; // keep the chain healthy
          await Future<void>.delayed(Duration(milliseconds: 40 * (i + 1)));
        }
      }
    });
    await _store.saveChain;
  }

  Future<void> writeRow(String sessionId, List<ChatMessage> snapshot, {bool replaceAll = false, int positionBase = 0}) async {
    if (snapshot.isEmpty || _store.deletingSessionIds.contains(sessionId)) return;

    if (_session.currentSessionId != sessionId) {
      await replaceMessages(sessionId, snapshot, positionBase: positionBase);
      return;
    }

    final genSettingsJson = _store.genSettings.toJsonString();

    final groupRealismJson = _groupRealismJson();

    String? characterDbId;
    String? groupDbId;
    if (_activeGroup != null) {
      groupDbId = _activeGroup!.id;
    } else if (_session.activeCharacter?.dbId != null) {
      characterDbId = _session.activeCharacter!.dbId;
    }

    var personaId = _s.personas.persona.id;
    final existing = await _db.getSessionById(sessionId);
    if (_store.preserveSessionPersona) {
      final kept = existing?.userPersonaId;
      if (kept != null && kept.isNotEmpty) {
        personaId = kept;
      }
    }
    final keptChar = existing?.characterId;
    if (keptChar != null && keptChar.isNotEmpty) {
      characterDbId = keptChar;
    }
    final keptGroup = existing?.groupId;
    if (keptGroup != null && keptGroup.isNotEmpty) {
      groupDbId = keptGroup;
    }

    final kept = recapColumnsForSave(
      boundToThisSession: _store.recapBoundSessionId == sessionId,
      clearArmed: _store.recapClearArmed,
      memory: _store.summary,
      memoryCursor: _store.summaryLastIndex,
      stored: existing?.summary,
      storedCursor: existing?.summaryLastIndex,
    );
    if (_store.recapBoundSessionId == sessionId && _store.summary.trim().isNotEmpty) {
      _store.recapClearArmed = false;
    }
    final summaryText = kept.text ?? '';
    final summaryIndex = kept.cursor ?? 0;

    final body = _nsfwService.refractory;
    final pockets = _s.graph().hostPockets;

    final timestamp = int.tryParse(sessionId) ?? 0;
    final createdAt = timestamp > 0 ? DateTime.fromMillisecondsSinceEpoch(timestamp) : DateTime.now();
    await _db.upsertSession(
      SessionsCompanion.insert(
        id: sessionId,
        characterId: drift.Value(characterDbId),
        groupId: drift.Value(groupDbId),
        name: drift.Value(_store.sessionName),
        description: drift.Value(_store.sessionDescription),
        userPersonaId: drift.Value(personaId),
        authorNote: drift.Value(_store.authorNote),
        authorNoteDepth: drift.Value(_store.authorNoteStrength),
        authorNoteEnabled: drift.Value(_store.authorNoteEnabled),
        summary: drift.Value(summaryText.isEmpty ? null : summaryText),
        summaryLastIndex: drift.Value(summaryIndex > 0 ? summaryIndex : null),
        parentSession: drift.Value(_store.parentSessionId),
        forkIndex: drift.Value(_store.forkIndex),
        affectionScore: drift.Value(_relationshipService.affectionScore),
        relationshipTier: drift.Value(_relationshipService.relationshipTier),
        longTermScore: drift.Value(_relationshipService.longTermScore),
        longTermTier: drift.Value(_relationshipService.longTermTier),
        turnsSinceLongTermCheck: drift.Value(_relationshipService.turnsSinceLongTermCheck),
        shortTermDeltasSummary: drift.Value(_relationshipService.shortTermDeltasSummary),
        realismEnabled: drift.Value(_realismChatSwitch),
        bbEnabled: drift.Value(_activeGroup == null ? _s.controls().bbChatSwitch : true),
        pocketsEnabled: drift.Value(_activeGroup == null ? _s.controls().pocketsChatSwitch : null),
        characterEmotion: drift.Value(_scope.emotion()),
        emotionIntensity: drift.Value(_scope.intensity()),
        emotionCause: drift.Value(_scope.cause()),
        innerLife: drift.Value(_activeGroup == null ? _session.innerLife.encodeSession(_session.innerLifeSwitch) : null),
        emotionHeldTurns: drift.Value(_scope.heldTurns()),
        timeOfDay: drift.Value(_timeService.timeOfDay),
        dayCount: drift.Value(_timeService.dayCount),
        startDayOfWeek: drift.Value(_timeService.startDayOfWeekAnchor),
        storyClock: drift.Value(_timeService.storyClockIso),
        storyStartDate: drift.Value(_timeService.storyStartDateIso),
        passageOfTimeEnabled: drift.Value(_timeService.passageOfTimeEnabled),
        passageOfTimeGateMigrated: const drift.Value(true),
        nsfwCooldownEnabled: drift.Value(_nsfwService.storedNsfwCooldownEnabled),
        needsSimEnabled: drift.Value(_scope.needsSimEnabled()),
        objectivesEnabled: drift.Value(_s.controls().objectivesEnabled),
        needsVector: drift.Value(_needsSimulation.vector.isNotEmpty ? jsonEncode(encodeNeedsPersist(_needsSimulation)) : '{}'),
        pockets: drift.Value(_activeGroup == null && pockets != null ? jsonEncode(pockets.toJson()) : null),
        groupRealismState: drift.Value(groupRealismJson),
        arousalLevel: drift.Value(_nsfwService.arousalLevel),
        heatLevel: drift.Value(_nsfwService.heatLevel), // v74
        refractoryMinutesRemaining: drift.Value(body.minutes),
        refractoryMinutesTotal: drift.Value(body.total),
        refractoryOpened: drift.Value(body.opened),
        refractorySoft: drift.Value(body.soft ? true : null),
        refractoryPeaks: drift.Value(body.peaks.isEmpty ? null : jsonEncode(body.peaks)),
        refractoryTailMinutes: drift.Value(body.tail?.minutes),
        refractoryTailTotal: drift.Value(body.tail?.total),
        trustLevel: drift.Value(_relationshipService.trustLevel),
        longTermTrustScore: drift.Value(_relationshipService.longTermTrust),
        turnsSinceTrustCheck: drift.Value(
          _relationshipService.turnsSinceTrustCheck,
        ),
        turnsSinceTrustDecayCheck: drift.Value(
          _relationshipService.turnsSinceTrustDecayCheck,
        ),
        turnsSinceTrustChange: drift.Value(
          _relationshipService.turnsSinceTrustChange,
        ),
        trustCapLevel: drift.Value(_relationshipService.trustCapLevel),
        trustBreachLevel: drift.Value(_relationshipService.trustBreachLevel),
        turnsSinceTrustBreach: drift.Value(
          _relationshipService.turnsSinceTrustBreach,
        ),
        trustCapHostility: drift.Value(_relationshipService.trustCapHostility),
        activeFixation: drift.Value(_relationshipService.activeFixation),
        fixationLifespan: drift.Value(_relationshipService.fixationLifespan),
        spatialStance: drift.Value(_relationshipService.spatialStance),
        withUser: drift.Value(_relationshipService.withUser),
        chaosModeEnabled: drift.Value(_chaosModeService.chaosModeEnabled),
        chaosPressure: drift.Value(_chaosModeService.chaosPressure),
        chaosNsfwEnabled: drift.Value(_chaosModeService.chaosNsfwEnabled),
        trustRepairPending: drift.Value(_relationshipService.pendingTrustRepair),
        createdAt: drift.Value(createdAt),
        updatedAt: drift.Value(DateTime.now()),
      ),
    );

    await _db.customUpdate(
      'UPDATE sessions SET generation_settings = ? WHERE id = ?',
      variables: [drift.Variable(genSettingsJson), drift.Variable(sessionId)],
      updates: {_db.sessions},
    );

    await _db.setThemeOverrides(sessionId, _store.themeOverrides.toJsonString());

    await _s.prompts().budget.persist(sessionId);

    await replaceMessages(sessionId, snapshot, replaceAll: replaceAll, positionBase: positionBase);
  }

  String _groupRealismJson() {
    String groupRealismJson = '{}';
    if (_activeGroup != null) {
      final perCharObjectives = <String, List<Map<String, dynamic>>>{};
      _s.objectives().groupObjectives.forEach((charId, list) {
        perCharObjectives[charId] = list.map((o) => {'id': o.id, 'objective': o.objective, 'isPrimary': o.isPrimary, 'active': o.active}).toList();
      });

      groupRealismJson = jsonEncode({
        'perChar': _groupStore.members,
        'hygiene_crisis_acked': _needsSimulation.hygieneCrisisAcked.toList(),
        'authorNotes': _group.authorNotes,
        'authorNoteStrengths': _group.authorNoteStrengths,
        'characterSystemPrompts': _group.characterSystemPrompts,
        'ragEnabled': _group.ragEnabled,
        'retrievalCount': _group.retrievalCount,
        'memoryBudgetPercent': _group.memoryBudgetPercent,
        'characterRAGPriorities': _group.characterRAGPriorities,
        'objectives': perCharObjectives,
        kDirectingSessionKey: _scope.observerMode(),
        kGroupAfterglowKey: _groupStore.afterglowOn,
        ..._s.cast().directorScene.toJsonFragment(),
        'savedAt': DateTime.now().toIso8601String(),
      });
    } else if (_activeGroup == null && _s.cast().guests.state.ids.isNotEmpty) {
      groupRealismJson = jsonEncode({'sceneGuests': _s.cast().guests.state.ids});
    }

    final loreTimedEffects = _s.loreTimers();
    final loreTimers = loreTimedEffects.toJsonFragment();
    final macroVars = loreTimedEffects.macroVarsFragment();
    final chatBook = loreTimedEffects.chatLorebookFragment();
    if (loreTimers != null || macroVars != null || chatBook != null) {
      final stateMap = jsonDecode(groupRealismJson) as Map<String, dynamic>;
      if (loreTimers != null) stateMap['lorebookTimers'] = loreTimers;
      if (macroVars != null) stateMap['macroVars'] = macroVars;
      if (chatBook != null) stateMap['chatLorebook'] = chatBook;
      groupRealismJson = jsonEncode(stateMap);
    }
    return groupRealismJson;
  }

  Future<void> replaceMessages(String sessionId, List<ChatMessage> snapshot, {bool replaceAll = false, int positionBase = 0}) async {
    final messageBatch = <MessagesCompanion>[];
    for (int i = 0; i < snapshot.length; i++) {
      final m = snapshot[i];
      if (m.isStatusBanner) continue;
      messageBatch.add(
        MessagesCompanion(
          sessionId: drift.Value(sessionId),
          position: drift.Value(persistMessagePosition(base: positionBase, index: i)),
          sender: drift.Value(m.sender),
          isUser: drift.Value(m.isUser),
          characterId: drift.Value(m.characterId),
          swipes: drift.Value(jsonEncode(m.swipes)),
          swipeIndex: drift.Value(m.swipeIndex),
          swipeDurations: drift.Value(jsonEncode(m.swipeDurations)),
          metadata: drift.Value(m.persistedMetadata != null ? jsonEncode(m.persistedMetadata) : null),
          swipeMetadata: drift.Value(m.swipeMetadata.any((e) => e != null) ? jsonEncode(m.swipeMetadata) : null),
        ),
      );
    }
    if (replaceAll) {
      await _db.transaction(() async {
        await _db.deleteMessagesForSession(sessionId);
        if (messageBatch.isNotEmpty) {
          await _db.insertMessages(messageBatch);
        }
      });
    } else if (messageBatch.isNotEmpty) {
      await _db.upsertMessagesPreservingTail(sessionId, messageBatch);
    }
  }
}
