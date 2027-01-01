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

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, Objective;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/edits/edit_deps.dart';
import 'package:front_porch_ai/services/chat/doors/edits/reprocess_targets.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';

export 'package:front_porch_ai/services/chat/doors/edits/reprocess_targets.dart';

const List<String> _kJudgedRegisters = [
  'affectionScore',
  'relationshipTier',
  'longTermScore',
  'longTermTier',
  'turnsSinceLongTermCheck',
  'shortTermDeltasSummary',
  'trustLevel',
  'pendingTrustRepair',
  ...GroupRealismKeys.trustRegisters,
  'activeFixation',
  'fixationLifespan',
  'characterEmotion',
  'emotionIntensity',
  'emotionCause',
  'emotionHeldTurns',
  'innerLife',
];

const List<String> _kJudgedMetaKeys = [
  'bond_delta',
  'trust_delta',
  'bond_reason',
  'trust_reason',
  'arousal_delta',
  'arousal_reason',
  'heat_delta',
  kTrustPreJudge,
  kTrustPreRepair,
  'trust_repair_verdict',
  'trust_repair_recovery',
  'trust_repair_reason',
  kFeelingsUnscoredMeta,
];

enum FeelingsRescore { scored, refused, unreadable }

class Reprocessor {
  Reprocessor(this._d) : targets = ReprocessTargets(_d.view);

  final EditDeps _d;

  final ReprocessTargets targets;

  bool rescoringFeelings = false;
  final List<TierCrossing> rescoreCrossings = [];

  ChatSessionState get _session => _d.session;
  EditServices get _s => _d.services;
  late final RealismScope _scope = _s.graph().scope;
  GroupChat? get _activeGroup => _session.activeGroup;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  GroupRealismStore get _groupStore => _scope.groups;
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);

  String _getCharacterIdFromCard(CharacterCard c) => _d.characterIdFor(c);
  void notifyListeners() => _d.notify();

  Future<bool> manualReprocessNeeds(int index, String critique, {Set<String> onlyNeeds = const <String>{}}) =>
      _s.graph().needsReprocess.manualReprocessNeeds(index, critique, onlyNeeds: onlyNeeds);

  Future<bool> revertNeedsReprocess(int index) => _s.graph().needsReprocess.revertNeedsReprocess(index);

  Future<FeelingsRescore> reprocessFeelings(int index) async {
    const refused = FeelingsRescore.refused;
    if (_d.engine().isTurnBusy || !_s.graph().realismActiveThisMode) {
      return refused;
    }
    if (targets.reprocessFeelingsTargetFor(index) == null) return refused;
    final msg = _session.messages[index];
    final userMsg = _session.messages[_session.messages.lastIndexWhere((m) => m.isUser, index - 1)];
    final inGroup = _activeGroup != null;
    final speaker = inGroup ? resolveGroupSpeakerForMessage(_session.groupCharacters, msg) : _session.activeCharacter;
    if (speaker == null) return refused;
    final sid = inGroup ? _getCharacterIdFromCard(speaker) : '';
    final userMeta = userMsg.metadata ?? const <String, dynamic>{};
    final bySpeaker = userMeta[kRealismPreTurnBySpeaker];
    final rawStamp = !inGroup ? userMeta[kRealismPreTurn] : (bySpeaker is Map ? bySpeaker[sid] : null);
    if (rawStamp is! Map) return refused;

    final objectives = _s.objectives();
    final preActive = _session.activeCharacter;
    final prePin = _groupStore.turnSpeakerId;
    final preObjectives = objectives.activeObjectives;
    _d.engine().progress.holdPostGenerating();
    _s.graph().evalStatus.evaluating = true;
    _d.engine().stops.clearPostGenAbortFlags();
    notifyListeners();
    var result = FeelingsRescore.unreadable;
    try {
      final ok = await _d.services.lanes.withWorkerLane(
        () => _rescoreFeelingsHeld(msg, index: index, speaker: speaker, sid: sid, stamp: Map<String, dynamic>.from(rawStamp)),
      );
      if (ok) result = FeelingsRescore.scored;
    } catch (e, st) {
      debugPrint('[Realism:Rescore] failed, reply kept as it was: $e\n$st');
    } finally {
      rescoringFeelings = false;
      rescoreCrossings.clear();
      _pendingRealismMetadata = null;
      _session.activeCharacter = preActive;
      _groupStore.turnSpeakerId = prePin;
      objectives.activeObjectives = preObjectives;
      _s.graph().evalStatus.stopChunkTimer();
      _s.graph().evalStatus.evaluating = false;
      _d.engine().progress.releasePostGenerating();
      _d.engine().stops.clearPostGenAbortFlags();
    }
    await _d.saveChat();
    notifyListeners();
    return result;
  }

  Future<bool> _rescoreFeelingsHeld(
    ChatMessage msg, {
    required int index,
    required CharacterCard speaker,
    required String sid,
    required Map<String, dynamic> stamp,
  }) async {
    final inGroup = sid.isNotEmpty;
    final groupSid = inGroup ? sid : null;
    _session.activeCharacter = speaker;
    if (inGroup) {
      _groupStore.turnSpeakerId = sid;
      _s.graph().dance.loadIntoScalars(sid);
    }
    _s.objectives().activeObjectives = await _objectivesBeforeTurn(speaker, msg.activeMetadata?['objective_turn_ops']);
    final now = _s.graph().snapshot.capture();
    final nowCadence = _relationshipService.captureCadenceAndFeelings();
    final nowTiers = {
      'bond': _relationshipService.relationshipTier,
      'long_term': _relationshipService.longTermTier,
      'trust': _relationshipService.trustTier,
      'long_term_trust': _relationshipService.longTermTrustLevel,
    };

    try {
      return await _rescoreFromSnapshot(
        msg,
        index: index,
        speaker: speaker,
        stamp: stamp,
        now: now,
        nowCadence: nowCadence,
        nowTiers: nowTiers,
        groupSid: groupSid,
      );
    } catch (_) {
      _putJudgedRegisters(now, now['arousalLevel'], groupSid, heat: now['heatLevel']);
      rethrow;
    }
  }

  Future<bool> _rescoreFromSnapshot(
    ChatMessage msg, {
    required int index,
    required CharacterCard speaker,
    required Map<String, dynamic> stamp,
    required Map<String, dynamic> now,
    required Map<String, dynamic> nowCadence,
    required Map<String, int> nowTiers,
    required String? groupSid,
  }) async {
    _putJudgedRegisters(
      {
        for (final k in [..._kJudgedRegisters, 'turnsSinceDecayCheck'])
          if (stamp.containsKey(k)) k: stamp[k],
      },
      stamp['arousalLevel'],
      groupSid,
      heat: stamp['heatLevel'],
    );
    final before = InnerLifeDays.beforeReading(msg, groupSid ?? '');
    if (before is Map) {
      _s.graph().mood.restoreFromStamp({'innerLife': before});
      if (groupSid != null) _s.graph().mood.writeMemberFromStamp(groupSid, {'innerLife': before});
    }
    _s.graph().restores.applyMoodDecay();
    if (groupSid != null) _s.graph().dance.loadIntoScalars(groupSid);
    final stanceBefore = msg.activeMetadata?[kSpatialStancePreTurn] ?? stamp['spatialStance'];
    if (stanceBefore is String) {
      _relationshipService.setSpatialStance(stanceBefore);
    }

    _pendingRealismMetadata = <String, dynamic>{};
    rescoringFeelings = true;
    _s.graph().evalStatus.evaluating = true;
    _s.graph().evalStatus.streamText = '';
    notifyListeners();
    final idle = _d.services.lanes.mouthIdle();
    if (idle != null) await idle;
    // Recreate the pre-reply view. A rescore must not show the judge a
    // scene this member missed or the reply it is about to re-evaluate.
    final graph = _s.graph();
    final previousView = graph.turnTranscript;
    final history = graph.memorySpeakerHistory(speaker);
    final view = (history?.visibleMessages ?? _session.messages).takeWhile((m) => !identical(m, msg)).toList();
    graph.turnTranscript = view;
    try {
      await graph.judges.runPreGenJudges(onChunk: graph.evalStatus.onChunk, logSpeakerName: speaker.name);
    } finally {
      if (identical(graph.turnTranscript, view)) graph.turnTranscript = previousView;
      rescoringFeelings = false;
    }

    final pending = _pendingRealismMetadata ?? const <String, dynamic>{};
    final scored =
        !_d.services.graph().evalStatus.cancelled &&
        pending[kFeelingsUnscoredMeta] != true &&
        (pending.containsKey('bond_delta') || pending.containsKey('trust_delta') || pending.containsKey('trust_repair_verdict'));
    if (!scored) {
      debugPrint(
        '[Realism:Rescore] ${speaker.name}: no readable answer — the reply '
        'keeps what it had',
      );
      _putJudgedRegisters(now, now['arousalLevel'], groupSid, heat: now['heatLevel']);
      return false;
    }

    final meta = Map<String, dynamic>.from(msg.activeMetadata!);
    // A bond-only rescore (including a disabled Inner Life) must not
    // replace the accepted variant's feelings with its pre-turn state.
    if (pending.containsKey('innerLifeBefore')) {
      meta['innerLifeBefore'] = pending['innerLifeBefore'];
      final mood = _s.graph().mood;
      mood.inner = InnerLifeDays.replay(meta, groupSid ?? '', mood.inner);
    } else {
      _s.graph().mood.restoreFromStamp({'innerLife': now['innerLife']});
    }
    final nowArousal = (now['arousalLevel'] as num?)?.toInt() ?? 0;
    final oldArousal = (meta['arousal_delta'] as num?)?.toInt() ?? 0;
    final newArousal = (pending['arousal_delta'] as num?)?.toInt() ?? 0;
    final arousal = meta['climax_triggered'] == true ? nowArousal : nowArousal - oldArousal + newArousal;
    final nowHeat = (now['heatLevel'] as num?)?.toInt() ?? 0;
    final heat = meta['climax_triggered'] == true
        ? nowHeat
        : nowHeat - ((meta['heat_delta'] as num?)?.toInt() ?? 0) + ((pending['heat_delta'] as num?)?.toInt() ?? 0);
    _putJudgedRegisters({...nowCadence, 'spatialStance': now['spatialStance']}, arousal, groupSid, heat: heat);

    meta.removeWhere((k, _) => _kJudgedMetaKeys.contains(k));
    for (final k in _kJudgedMetaKeys) {
      if (pending.containsKey(k)) meta[k] = pending[k];
    }
    meta['emotion_label'] = _scope.emotion();
    _s.graph().mood.stampCause(meta);
    final verdict = pending[RealismVerification.kMetaKey];
    if (verdict is Map) {
      // The bubble and Needs reprocessor read this before a JSON round trip.
      // Keep independent notes, but never reuse the prior verdict's reason.
      final previous = meta[RealismVerification.kMetaKey];
      final updated = previous is Map ? Map<String, dynamic>.from(previous) : <String, dynamic>{};
      updated.remove('reason');
      updated.addAll(verdict.cast<String, dynamic>());
      meta[RealismVerification.kMetaKey] = updated;
    }
    final live = _s.graph().snapshot.capture();
    meta['realism_state'] = {
      ...Map<String, dynamic>.from(meta['realism_state'] as Map),
      for (final k in [..._kJudgedRegisters, 'arousalLevel', 'heatLevel'])
        if (live.containsKey(k)) k: live[k],
    };
    for (final c in rescoreCrossings) {
      if (c.newTier != nowTiers[c.axis]) {
        _s.graph().plantTierCrossing(c, citeLength: index + 1);
      }
    }
    msg.activeMetadata!
      ..clear()
      ..addAll(meta);
    debugPrint(
      '[Realism:Rescore] ${speaker.name}: bond ${meta['bond_delta']} '
      'trust ${meta['trust_delta']} mood ${_scope.emotion()}',
    );
    return true;
  }

  Future<List<Objective>> _objectivesBeforeTurn(CharacterCard speaker, Object? turnOps) async {
    final created = <String>{};
    final demoted = <String>{};
    final setAside = <String>{};
    if (turnOps is List) {
      for (final op in turnOps.whereType<Map>()) {
        final id = op['id'];
        if (id is! String) continue;
        switch (op['op']) {
          case 'created':
            created.add(id);
          case 'demoted':
            demoted.add(id);
          case 'deactivated' || 'evicted':
            setAside.add(id);
        }
      }
    }
    final session = _session.currentSessionId;
    if (session == null) return const [];
    final List<Objective> all;
    try {
      all = setAside.isEmpty
          ? await _s.objectives().getActiveObjectivesFor(speaker)
          : await _s.db().getObjectivesForCharacter(_getCharacterIdFromCard(speaker), chatId: session);
    } catch (e) {
      debugPrint('[Realism:Rescore] Could not read quests: $e');
      return _s.objectives().activeObjectives;
    }
    return [
      for (final o in all)
        if ((o.active || setAside.contains(o.id)) && !created.contains(o.id)) demoted.contains(o.id) ? o.copyWith(isPrimary: true) : o,
    ];
  }

  void _putJudgedRegisters(Map<String, dynamic> state, Object? arousal, String? groupSid, {Object? heat}) {
    _relationshipService.restoreFromMessageState(state, groupSpeakerId: groupSid);
    _s.graph().mood.restoreFromStamp(state);
    if (arousal is num && _nsfwService.nsfwCooldownEnabled) {
      _nsfwService.setArousalLevel(arousal.toInt());
    }
    if (heat is num && _nsfwService.nsfwCooldownEnabled) {
      _nsfwService.setHeatLevel(heat.toInt());
    }
    if (groupSid == null) return;
    _s.graph().dance.saveScalarsIntoGroup(groupSid);
    _s.graph().mood.saveToMember(groupSid, evenIfEmpty: true);
  }
}
