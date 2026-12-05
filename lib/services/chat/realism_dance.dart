// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart' show Objective;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/needs_pass.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/mood_registers.dart';
import 'package:front_porch_ai/services/chat/realism_judges.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/realism_snapshot.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';

class RealismDance {
  RealismDance(
    this._scope, {
    required this.needsPass,
    required this.judges,
    required this.snapshot,
    required this.realismActiveThisMode,
    required this.speakerIsSoft,
    required this.withWorkerLane,
    required this.tickRefractoryPerReply,
    required this.stampGroupUserTurnBaseline,
    required this.applyMoodDecay,
    required this.seedOpeningPosture,
    required this.objectives,
    required this.setObjectives,
    required this.objectivesFor,
    required this.evalCancelled,
    required this.setEvaluating,
    required this.streamText,
    required this.setStreamText,
    required this.chunkTimer,
    required this.setChunkTimer,
  });

  final RealismScope _scope;
  final NeedsPass Function() needsPass;
  final RealismJudges Function() judges;
  final RealismSnapshot Function() snapshot;

  final bool Function() realismActiveThisMode;
  final bool Function(CharacterCard speaker) speakerIsSoft;
  final Future<void> Function(Future<void> Function() work) withWorkerLane;

  final void Function({String? loadedId}) tickRefractoryPerReply;
  final void Function(String charId) stampGroupUserTurnBaseline;
  final void Function() applyMoodDecay;
  final Future<void> Function() seedOpeningPosture;
  final List<Objective> Function() objectives;
  final void Function(List<Objective>) setObjectives;
  final Future<List<Objective>> Function(CharacterCard) objectivesFor;
  final bool Function() evalCancelled;

  final void Function(bool) setEvaluating;
  final String Function() streamText;
  final void Function(String) setStreamText;
  final Timer? Function() chunkTimer;
  final void Function(Timer?) setChunkTimer;

  bool get _realismEnabled => _scope.realismEnabled();
  bool get _realismEvalCancelled => evalCancelled();
  bool get _observerMode => _scope.observerMode();
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  set _activeCharacter(CharacterCard? c) => _scope.session.activeCharacter = c;
  List<Objective> get _activeObjectives => objectives();
  set _activeObjectives(List<Objective> v) => setObjectives(v);
  String get _realismEvalStreamText => streamText();
  set _realismEvalStreamText(String v) => setStreamText(v);
  Timer? get _evalChunkTimer => chunkTimer();
  set _evalChunkTimer(Timer? t) => setChunkTimer(t);
  NeedsSimulation get _needsSimulation => _scope.needs();
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  String get _characterEmotion => _scope.emotion();
  late final MoodRegisters _mood = MoodRegisters(_scope);
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);
  Future<void> _saveChat() => _scope.saveChat();
  void notifyListeners() => _scope.notify();

  bool get hasBaseline =>
      _characterEmotion.isNotEmpty ||
      _relationshipService.affectionScore != 0 ||
      _nsfwService.arousalLevel != 0 ||
      _relationshipService.activeFixation.isNotEmpty;

  Future<void> evaluateForUpcomingSpeaker(CharacterCard speaker) async {
    if (!realismActiveThisMode()) return;
    if (speakerIsSoft(speaker)) {
      debugPrint('[Realism:Unified] skip lite speaker: ${speaker.name}');
      return;
    }
    return withWorkerLane(() => _evaluateRealismForUpcomingSpeakerUnheld(speaker));
  }

  void prepareDirectedSpeaker(CharacterCard speaker, {required bool stamp}) {
    final sid = _getCharacterIdFromCard(speaker);
    if (sid.isEmpty) return;
    if (!stamp || needsPass().stampPreTurn(groupSpeaker: speaker) == null) {
      loadIntoScalars(sid);
    }
    if (stamp) {
      tickRefractoryPerReply(loadedId: sid);
      _nsfwService.saveNsfwScalarsToGroup(sid);
    }
    if (_realismEnabled) {
      _relationshipService.ensureInterCharacterRelationshipsSeeded(sid);
    }
  }

  Future<void> _evaluateRealismForUpcomingSpeakerUnheld(CharacterCard speaker) async {
    final charId = _getCharacterIdFromCard(speaker);
    if (charId.isEmpty) return;

    debugPrint(
      '[Realism:Unified] Pre-turn eval for upcoming speaker: ${speaker.name} '
      '($charId) — mode=${_activeGroup == null ? "1:1" : "group"}',
    );

    final previousActiveCharacter = _activeCharacter;

    _activeCharacter = speaker;

    if (_activeGroup != null && !_observerMode) {
      stampGroupUserTurnBaseline(charId);
      applyMoodDecay();
    }

    if (_activeGroup != null && !_observerMode && needsPass().active) {
      needsPass().stampPreTurn(groupSpeaker: speaker);
    } else if (_activeGroup != null) {
      loadIntoScalars(charId);
    }

    if (_activeGroup != null && !_observerMode) {
      tickRefractoryPerReply(loadedId: charId);
      _nsfwService.saveNsfwScalarsToGroup(charId);
    }

    _relationshipService.ensureInterCharacterRelationshipsSeeded(charId);

    setEvaluating(true);
    _realismEvalStreamText = '';
    notifyListeners();

    Map<String, int>? preTurnVector;
    if (needsPass().active && _needsSimulation.vector.isNotEmpty) {
      preTurnVector = Map<String, int>.from(_needsSimulation.vector);
    }

    final previousObjectives = List<Objective>.from(_activeObjectives);
    final speakerObjectives = await objectivesFor(speaker);
    _activeObjectives = speakerObjectives.where((o) => o.active).toList();

    void handleChunk(String chunk) {
      _realismEvalStreamText += chunk;
      _evalChunkTimer?.cancel();
      _evalChunkTimer = Timer(const Duration(milliseconds: 150), () {
        try {
          notifyListeners();
        } catch (_) {
          /* no-op */
        }
      });
    }

    try {
      if (_realismEvalCancelled) {
        debugPrint('[Realism:Group] Evaluation cancelled before LLM calls for ${speaker.name}');
        return;
      }

      try {
        await seedOpeningPosture();
      } catch (e) {
        debugPrint('[Realism:Posture] Opening seed failed (continuing): $e');
      }

      await judges().runPreGenJudges(onChunk: handleChunk, logSpeakerName: speaker.name);

      if (_realismEvalCancelled) {
        debugPrint('[Realism:Unified] Evaluation cancelled during/after LLM calls for ${speaker.name}');
        return;
      }

      if (_activeGroup != null) {
        saveScalarsIntoGroup(charId);
      }

      _pendingRealismMetadata ??= {};
      _pendingRealismMetadata!['emotion_label'] = _characterEmotion;
      _pendingRealismMetadata!['realism_state'] = snapshot().capture(preTurn: preTurnVector);

      if (needsPass().active) {
        final needsDeltas = _needsSimulation.computeNeedsDeltasWithReasons(preTurnVector ?? const <String, int>{});
        if (needsDeltas.isNotEmpty) {
          _pendingRealismMetadata!['needs_deltas'] = needsDeltas;
        }
      }

      _saveChat();
    } finally {
      if (_activeGroup == null) {
        _activeCharacter = previousActiveCharacter;
      } else if (stillLentTo(_activeCharacter, speaker)) {
        _activeCharacter = null;
      }
      _activeObjectives = previousObjectives;
      _evalChunkTimer?.cancel();
      _evalChunkTimer = null;
      setEvaluating(false);
      notifyListeners();
    }
  }

  void loadIntoScalars(String charId) {
    _relationshipService.loadRelationshipScalarsForSpeaker(charId);
    _relationshipService.pendingTrustRepair = _scope.groups.members[charId]?.trustRepairPending ?? false;
    _nsfwService.loadNsfwScalarsForSpeaker(charId);

    _mood.loadFromMember(charId);

    _needsSimulation.restoreFromSnapshot({'vector': _scope.groups.needsOf(charId)});
  }

  void saveScalarsIntoGroup(String charId) {
    _relationshipService.saveRelationshipScalarsToGroup(charId);
    _scope.groups.memberForWrite(charId).trustRepairPending = _relationshipService.pendingTrustRepair;
    _nsfwService.saveNsfwScalarsToGroup(charId);

    _mood.saveToMember(charId);

    if (_needsSimulation.vector.isNotEmpty) {
      _scope.groups.setNeeds(charId, Map<String, int>.from(_needsSimulation.vector));
    }
  }
}

bool stillLentTo(CharacterCard? held, CharacterCard speaker) =>
    held != null && (identical(held, speaker) || (speaker.dbId != null && held.dbId == speaker.dbId));
