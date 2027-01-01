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
import 'dart:convert';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/database/database.dart' hide AvatarImage, World;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/utils/utils.dart';

import 'session_store.dart';

class SessionScalars {
  SessionScalars(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  SessionShellHooks get _h => _d.hooks;
  RealismScope get _scope => _s.realism();
  AppDatabase get _db => _s.db();
  GroupChat? get _activeGroup => _session.activeGroup;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();

  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);
  set _bbChatSwitch(bool on) => _s.controls().setChatBb(on);

  set _pocketsChatSwitch(bool on) => _s.controls().setChatPockets(on);

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  set _needsSimEnabled(bool on) => _s.controls().needsSimEnabled = on;

  Future<void> hydrate(Session s) async {
    _store.authorNote = s.authorNote;
    _store.authorNoteStrength = s.authorNoteDepth;
    _store.authorNoteEnabled = s.authorNoteEnabled;
    _store.summary = s.summary ?? '';
    _store.summaryLastIndex = s.summaryLastIndex ?? 0;
    _store.recapBoundSessionId = s.id;
    _store.recapClearArmed = false;
    _store.sessionName = s.name;
    _store.sessionDescription = s.description;
    _store.selectedLooks = decodeSelectedLooks(s.selectedLookAvatarId);
    _store.parentSessionId = s.parentSession;
    _store.forkIndex = s.forkIndex;
    _relationshipService.loadScalars(
      affectionScore: s.affectionScore,
      longTermScore: s.longTermScore,
      trustLevel: s.trustLevel,
      longTermTrust: s.longTermTrustScore,
      turnsSinceTrustCheck: s.turnsSinceTrustCheck,
      turnsSinceTrustDecayCheck: s.turnsSinceTrustDecayCheck,
      turnsSinceTrustChange: s.turnsSinceTrustChange,
      trustCapLevel: s.trustCapLevel,
      trustBreachLevel: s.trustBreachLevel,
      turnsSinceTrustBreach: s.turnsSinceTrustBreach,
      trustCapHostility: s.trustCapHostility,
      activeFixation: s.activeFixation,
      fixationLifespan: s.fixationLifespan,
      spatialStance: s.spatialStance,
      withUser: s.withUser,
      trustRepairPending: s.trustRepairPending,
      turnsSinceLongTermCheck: s.turnsSinceLongTermCheck,
      shortTermDeltasSummary: s.shortTermDeltasSummary,
    );
    _relationshipService.sanitizeFixationIfTooLong();
    _realismChatSwitch = s.realismEnabled;
    _bbChatSwitch = s.bbEnabled;
    _pocketsChatSwitch = s.pocketsEnabled ?? (_session.activeCharacter?.frontPorchExtensions?.pocketsEnabled ?? true);
    _scope.setEmotion(s.characterEmotion);
    _scope.setIntensity(s.emotionIntensity);
    _scope.setCause(s.emotionCause);
    _scope.setHeldTurns(s.emotionHeldTurns);
    final inner = InnerLife.readSession(_activeGroup == null ? s.innerLife : null);
    _session.innerLife = inner.life;
    _session.innerLifeSwitch = inner.enabled;
    _timeService.loadTimeScalars(
      timeOfDay: s.timeOfDay,
      dayCount: s.dayCount,
      startDayOfWeek: s.startDayOfWeek,
      storyClock: s.storyClock,
      storyStartDate: s.storyStartDate,
    );
    if (!s.passageOfTimeGateMigrated) {
      final leftover = s.passageOfTimeEnabled;
      _timeService.markClockGateLeftover(leftover);
      debugPrint(
        '[Clock] migrate leftover=$leftover ignored '
        'source=${_timeService.clockGateSource}',
      );
      unawaited(_db.patchSession(SessionsCompanion(id: drift.Value(s.id), passageOfTimeGateMigrated: const drift.Value(true))));
    } else {
      _timeService.markClockGateSource('porch_life');
    }
    if (_timeService.canonicalClockWasSynthesised) {
      unawaited(
        _db.patchSession(
          SessionsCompanion(
            id: drift.Value(s.id),
            storyClock: drift.Value(_timeService.storyClockIso),
            storyStartDate: drift.Value(_timeService.storyStartDateIso),
            startDayOfWeek: drift.Value(_timeService.startDayOfWeekAnchor),
            timeOfDay: drift.Value(_timeService.timeOfDay),
            dayCount: drift.Value(_timeService.dayCount),
          ),
        ),
      );
    }
    _nsfwService.loadNsfwScalars(
      nsfwCooldownEnabled: s.nsfwCooldownEnabled,
      arousalLevel: s.arousalLevel,
      heatLevel: s.heatLevel,
      refractory:
          Refractory.read({
            RefractoryKeys.minutes: s.refractoryMinutesRemaining,
            RefractoryKeys.total: s.refractoryMinutesTotal,
            RefractoryKeys.opened: s.refractoryOpened,
            RefractoryKeys.soft: s.refractorySoft,
            RefractoryKeys.peaks: _peakStampsFromColumn(s.refractoryPeaks),
            if (s.refractoryTailMinutes != null)
              RefractoryKeys.tail: {RefractoryKeys.minutes: s.refractoryTailMinutes, RefractoryKeys.total: s.refractoryTailTotal ?? s.refractoryTailMinutes},
            RefractoryKeys.legacyTurns: s.cooldownTurnsRemaining,
            RefractoryKeys.legacyTotal: s.cooldownTurnsTotal,
          }) ??
          Refractory.none,
    );
    final nv = s.needsVector;
    final hasSavedNeeds = nv is String && nv.isNotEmpty;
    final savedKit = hasSavedNeeds ? jsonDecode(nv) : null;
    final hasKit = savedKit is Map && savedKit.isNotEmpty;
    final cardWantsNeeds = _activeGroup == null && _s.needsPass().seedNeedsSim(_session.activeCharacter?.frontPorchExtensions?.needsSimChoice);
    _needsSimEnabled = needsSimAfterHydrate(
      sessionEnabled: s.needsSimEnabled,
      cardEnabled: cardWantsNeeds,
      hasSavedVector: hasSavedNeeds,
      isGroup: _activeGroup != null,
    );
    _s.controls().objectivesEnabled = s.objectivesEnabled;
    if (_needsSimEnabled) {
      final ext = _session.activeCharacter?.frontPorchExtensions;
      if (ext != null && _activeGroup == null) {
        _needsSimulation.initializeFreshWithDefaults(NeedsSimulation.baselinesFromExtensions(ext));
      } else {
        _needsSimulation.initializeFresh();
      }
      if (hasKit) applyNeedsPersist(_needsSimulation, savedKit);
    } else if (hasKit) {
      applyNeedsPersist(_needsSimulation, savedKit);
    } else {
      _needsSimulation.clearVector();
    }

    final pj = s.pockets;
    _s.graph().hostPockets = (pj is String && pj.isNotEmpty) ? Pockets.fromJson(jsonDecode(pj)) : null;
    _s.graph().seedPocketsFromCards();

    _store.today.todayObjectiveId = s.todayObjectiveId;
    _store.today.todayObjectiveText = null;

    _s.controls().chatEnjoysLowHygiene = _session.activeCharacter?.frontPorchExtensions?.enjoysLowHygiene ?? false;

    try {
      final themeJson = await _db.getThemeOverrides(s.id);
      _store.themeOverrides = ChatThemeOverrides.fromJsonString(themeJson);
    } catch (_) {
      _store.themeOverrides = ChatThemeOverrides();
    }

    try {
      await _s.prompts().budget.load(s.id);
    } catch (_) {
      _s.prompts().budget.clear();
    }

    _needsSimulation.resetBuffers();
    _s.chaos().loadScalars(modeEnabled: s.chaosModeEnabled, pressure: s.chaosPressure, nsfwEnabled: _activeGroup == null ? s.chaosNsfwEnabled : null);
    debugPrint(
      '[Chat] session scalars hydrated: arousal=${_nsfwService.arousalLevel}, fixation=${_relationshipService.activeFixation}/${_relationshipService.fixationLifespan}',
    );

    _store.summaryPaused = false;
    _store.isSummaryGenerating = false;
    _s.graph().growthPassRunning = false;

    await _s.growthDesk().refreshCache();
  }

  Future<void> activateSessionPersona(Session session) async {
    final personas = _s.personas;
    final sessionPersonaId = session.userPersonaId;
    final knownPersona = sessionPersonaId != null && personas.personas.any((p) => p.id == sessionPersonaId);
    await personas.setActivePersona(knownPersona ? sessionPersonaId : personas.defaultPersonaId);
  }

  Future<List<PorchDiaryTarget>> _buildPorchDiaryTargets() async {
    final idFor = _h.characterIdFor;
    if (_activeGroup == null && _session.activeCharacter != null) {
      final id = idFor(_session.activeCharacter!);
      return [PorchDiaryTarget(libraryStableGroupId: id, diaryCharacterId: id)];
    }
    if (_activeGroup == null) return const [];

    final repo = _s.groupRepository();
    if (repo == null) {
      return [for (final c in _session.groupCharacters) PorchDiaryTarget(libraryStableGroupId: idFor(c), diaryCharacterId: idFor(c))];
    }

    final rows = await repo.getMembersForGroup(_activeGroup!.id);
    final library = _s.characters()?.characters ?? const <CharacterCard>[];
    final targets = <PorchDiaryTarget>[];
    for (final m in rows) {
      if (m.avatarFilename == null) continue;
      final resolvedPath = path.join(_s.storage.groupsDir.path, _activeGroup!.id, 'avatars', m.avatarFilename!);
      final diaryId = path.basenameWithoutExtension(resolvedPath);
      final origin = m.originStableId;
      final matchId = (origin != null && origin.isNotEmpty)
          ? origin
          : (MemberOriginResolver.resolve(stampedOriginStableId: null, memberName: m.name, libraryCharacters: library)?.stableGroupId ?? diaryId);
      targets.add(PorchDiaryTarget(libraryStableGroupId: matchId, diaryCharacterId: diaryId));
    }
    return targets;
  }

  Future<void> maybeImportPorchMemories() async {
    final sessionId = _session.currentSessionId;
    if (sessionId == null) return;
    final personaId = _s.personas.persona.id;
    if (personaId.isEmpty) return;
    try {
      final targets = await _buildPorchDiaryTargets();
      if (targets.isEmpty) return;
      await _s.porchImport().tryImportForSession(sessionId: sessionId, userPersonaId: personaId, targets: targets);
    } catch (e) {
      debugPrint('[PorchMemories] session hook failed: $e');
    }
  }
}

List<int> _peakStampsFromColumn(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    return Refractory.readPeakStamps(jsonDecode(raw));
  } catch (_) {
    return const [];
  }
}
