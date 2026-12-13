// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';
import 'package:front_porch_ai/services/chat/mood_registers.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/needs_wear.dart';
import 'package:front_porch_ai/services/chat/nsfw_service.dart';
import 'package:front_porch_ai/services/chat/pockets/pockets_record.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/relationship_service.dart';
import 'package:front_porch_ai/services/chat/story_clock_claims.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';

const String kSpatialStancePreTurn = 'spatial_stance_pre_turn';

const String kWithUserPreTurn = 'with_user_pre_turn';

const String kRealismPreTurn = 'realism_pre_turn';
const String kRealismPreTurnBySpeaker = 'realism_pre_turn_by_speaker';

const String kTrustPreJudge = 'trust_pre_judge';
const String kTrustPreRepair = 'trust_pre_repair';

class RealismSnapshot {
  RealismSnapshot(this._scope, {required this.needsActive, required this.pocketsFor, required this.wearBeatOn});

  final RealismScope _scope;

  final bool Function() needsActive;

  final Pockets? Function(String characterId) pocketsFor;

  final void Function(ChatMessage target) wearBeatOn;

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  bool get _clockRunning => _scope.clockRunning();
  NeedsSimulation get _needsSimulation => _scope.needs();
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  late final MoodRegisters _mood = MoodRegisters(_scope);
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);

  Map<String, dynamic> capture({Map<String, int>? preTurn}) {
    final state = {
      'affectionScore': _relationshipService.affectionScore,
      'relationshipTier': _relationshipService.relationshipTier,
      'longTermScore': _relationshipService.longTermScore,
      'longTermTier': _relationshipService.longTermTier,
      'turnsSinceLongTermCheck': _relationshipService.turnsSinceLongTermCheck,
      'shortTermDeltasSummary': _relationshipService.shortTermDeltasSummary,
      ..._relationshipService.captureCadenceAndFeelings(),
      ..._mood.state.toStamp(),
      'timeOfDay': _timeService.timeOfDay,
      'dayCount': _timeService.dayCount,
      'startDayOfWeek': _timeService.startDayOfWeekAnchor,
      'storyClock': _timeService.storyClockIso,
      'storyStartDate': _timeService.storyStartDateIso,
      'arousalLevel': _nsfwService.arousalLevel,
      'heatLevel': _nsfwService.heatLevel,
      ..._nsfwService.refractory.toSnapshot(),
      ..._relationshipService.captureTrustState(),
      'activeFixation': _relationshipService.activeFixation,
      'fixationLifespan': _relationshipService.fixationLifespan,
      'spatialStance': _relationshipService.spatialStance,
      'withUser': _relationshipService.withUser,
      ...(() {
        final c = _activeCharacter;
        if (c == null) return const <String, dynamic>{};
        final p = pocketsFor(_getCharacterIdFromCard(c));
        return p == null ? const <String, dynamic>{} : {'pockets': p.toJson()};
      })(),
    };

    if (needsActive() && _needsSimulation.vector.isNotEmpty) {
      final needsSnap = <String, dynamic>{
        'vector': Map<String, int>.from(_needsSimulation.vector),
        'hygiene_crisis_acked': _needsSimulation.hygieneCrisisAcked.toList(),
        kNeedsWearCarryKey: Map<String, double>.from(_needsSimulation.wearCarry),
      };
      state['needs'] = needsSnap;

      final needsDeltas = _needsSimulation.computeNeedsDeltasWithReasons(preTurn ?? const <String, int>{});
      if (needsDeltas.isNotEmpty) {
        needsSnap['deltas'] = needsDeltas;
      }
    }

    return state;
  }

  Future<void> restampPostGen(ChatMessage msg) async {
    if (msg.isUser) return;
    if (_clockRunning) {
      final named = clockNamedInReply(msg.text, _timeService.clock);
      if (named != null) {
        await _timeService.applyReconciledClock(named);
        wearBeatOn(msg);
      }
    }
    final meta = msg.activeMetadata;
    final rs = meta?['realism_state'];
    if (rs is! Map) return;
    final inGroup = _scope.session.activeGroup != null;
    final speakerOn = inGroup && _scope.groups.needsOnFor(_scope.groups.currentSpeakerId());
    if ((speakerOn || !inGroup && _needsSimEnabled) && _needsSimulation.vector.isNotEmpty && rs['needs'] is Map) {
      final needs = rs['needs'] as Map;
      needs['vector'] = Map<String, int>.from(_needsSimulation.vector);
      needs[kNeedsWearCarryKey] = Map<String, double>.from(_needsSimulation.wearCarry);
    }
    if (rs.containsKey('arousalLevel')) {
      rs['arousalLevel'] = _nsfwService.arousalLevel;
      rs['heatLevel'] = _nsfwService.heatLevel;
      rs.addAll(_nsfwService.refractory.toSnapshot());
    }
    if (rs.containsKey('spatialStance')) {
      meta!.putIfAbsent(kSpatialStancePreTurn, () => rs['spatialStance'] as String? ?? '');
      rs['spatialStance'] = _relationshipService.spatialStance;
    }
    if (rs.containsKey('withUser')) {
      meta!.putIfAbsent(kWithUserPreTurn, () => rs['withUser']);
      rs['withUser'] = _relationshipService.withUser;
    }
    if (rs.containsKey(kMoodStampLabel)) {
      rs.addAll(_mood.state.toStamp());
    }
    if (_activeCharacter != null) {
      final p = pocketsFor(_getCharacterIdFromCard(_activeCharacter!));
      if (p != null) {
        rs['pockets'] = p.toJson();
      }
    }
    rs['storyClock'] = _timeService.storyClockIso;
    rs['timeOfDay'] = _timeService.timeOfDay;
    rs['dayCount'] = _timeService.dayCount;
  }
}
