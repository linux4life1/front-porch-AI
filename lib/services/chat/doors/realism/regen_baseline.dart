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

import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/realism/realism_graph.dart';

class RegenBaseline {
  RegenBaseline(this._g);

  final RealismGraph _g;

  ChatSessionState get _session => _g.session;
  GroupChat? get _activeGroup => _session.activeGroup;
  bool get _realismEnabled => _g.controls.realismEnabled;
  NeedsRewinds get _needsRewinds => _g.needsRewinds;
  AfterglowPass get _afterglow => _g.afterglow;
  RealismDance get _realismDance => _g.dance;
  RelationshipService get _relationshipService => _g.relationship;
  NsfwService get _nsfwService => _g.nsfw;
  NeedsSimulation get _needsSimulation => _g.needs;
  MoodRegisters get _mood => _g.mood;
  String get _characterEmotion => _g.registers.emotion;

  bool get _needsSimEnabled => _g.controls.needsSimEnabled;

  bool _storedNeedsOn(String sid) {
    if (_activeGroup == null || sid.isEmpty) return _needsSimEnabled;
    return _g.groups.needsOnFor(sid);
  }

  bool revert({
    required ChatMessage lastMsg,
    required CharacterCard? regenGuest,
    required CharacterCard? regenSpeakerCard,
    required String regenSpeakerSid,
  }) => regenGuest != null
      ? _revert(lastMsg, regenGuest, regenSpeakerCard, regenSpeakerSid)
      : _g.groups.asSpeaker(
          regenSpeakerSid,
          () => _revert(lastMsg, regenGuest, regenSpeakerCard, regenSpeakerSid),
        );

  bool _revert(
    ChatMessage lastMsg,
    CharacterCard? regenGuest,
    CharacterCard? regenSpeakerCard,
    String regenSpeakerSid,
  ) {
    if (regenGuest != null) {
      _needsRewinds.restorePresentBodiesForReplay(lastMsg);
      _afterglow.restoreBeforeBeat(lastMsg);
      return true;
    }
    final directing = _activeGroup != null && _g.scope.observerMode();

    if (_storedNeedsOn(regenSpeakerSid)) {
      if (_activeGroup == null) {
        _needsRewinds.restoreBaselineForReplay(lastMsg);
      } else if (!_realismEnabled) {
        _needsRewinds.restorePresentBodiesForReplay(lastMsg);
      }
    }

    final isGroupHostRegen =
        _activeGroup != null &&
        regenGuest == null &&
        regenSpeakerSid.isNotEmpty;
    final canRevertRealism = _activeGroup == null || isGroupHostRegen;

    CharacterCard? preRegenActiveCharacter;
    if (_realismEnabled && regenGuest == null && canRevertRealism) {
      if (isGroupHostRegen) {
        preRegenActiveCharacter = _session.activeCharacter;
        _session.activeCharacter = regenSpeakerCard;
        _realismDance.loadIntoScalars(regenSpeakerSid);
      }
      Map<String, dynamic>? previousMessageState;
      var unreadableBaseline = false;
      if (_session.messages.isNotEmpty) {
        for (int i = _session.messages.length - 1; i >= 0; i--) {
          if (!_session.messages[i].isUser &&
              _session.messages[i].sender != 'System') {
            final meta = _session.messages[i].activeMetadata;
            if (meta == null || !meta.containsKey('realism_state')) continue;
            if (meta['realism_state'] is! Map) {
              unreadableBaseline = true;
              continue;
            }
            final state = Map<String, dynamic>.from(
              meta['realism_state'] as Map,
            );
            final priorSpeaker = isGroupHostRegen
                ? resolveGroupSpeakerForMessage(
                    _session.groupCharacters,
                    _session.messages[i],
                    logOnMiss: false,
                  )
                : null;
            if (!isGroupHostRegen ||
                (priorSpeaker != null &&
                    _session.characterIdFor(priorSpeaker) == regenSpeakerSid)) {
              previousMessageState = state;
              debugPrint(
                '[Realism:Regen] Found previous accepted message baseline state at message index $i',
              );
              break;
            }
          }
        }
      }
      if (previousMessageState == null && unreadableBaseline) {
        return false;
      }

      final splitTrust = _relationshipService.trustSplitEnabled;
      final preJudge = lastMsg.activeMetadata?[kTrustPreJudge];
      final hasTrustBaseline = preJudge is Map && preJudge['trustLevel'] is num;
      bool restoredNeedsFromPreTurn = false;

      if (lastMsg.activeMetadata != null) {
        final bondDelta = lastMsg.activeMetadata!['bond_delta'] as int? ?? 0;
        final arousalDelta =
            lastMsg.activeMetadata!['arousal_delta'] as int? ?? 0;
        final trustDelta = lastMsg.activeMetadata!['trust_delta'] as int? ?? 0;
        final heatDelta = lastMsg.activeMetadata!['heat_delta'] as int? ?? 0;

        if (!directing && bondDelta != 0) {
          _relationshipService.applyScoreDelta(
            -bondDelta,
            recordMilestone: false,
          );
        }
        if (!directing && !hasTrustBaseline && trustDelta != 0) {
          _relationshipService.setTrustLevelForRevert(
            _relationshipService.activeTrustLevel - trustDelta,
          );
        }

        final climaxTriggered =
            lastMsg.activeMetadata!['climax_triggered'] as bool? ?? false;
        if (climaxTriggered && _nsfwService.nsfwCooldownEnabled) {
          final meta = lastMsg.activeMetadata!;
          final preClimaxArousal = meta['pre_climax_arousal'] as int? ?? 0;
          final stamped = meta['pre_climax_refractory'];
          final preBody = stamped is Map
              ? Refractory.read(Map<dynamic, dynamic>.from(stamped))
              : null;
          _nsfwService.setArousalLevel(preClimaxArousal);
          final preClimaxHeat = meta['pre_climax_heat'];
          if (preClimaxHeat is num) {
            _nsfwService.setHeatLevel(preClimaxHeat.toInt());
          }
          _nsfwService.setRefractory(preBody ?? Refractory.none);
          debugPrint(
            '[Realism:Regen] Reverted climax state: arousal restored to '
            '$preClimaxArousal, cooldown '
            '${preBody == null ? 'cleared' : 'restored to $preBody'}',
          );
        } else if (arousalDelta != 0 && _nsfwService.nsfwCooldownEnabled) {
          _nsfwService.setArousalLevel(
            (_nsfwService.arousalLevel - arousalDelta).clamp(-100, 100),
          );
        }
        if (!climaxTriggered &&
            heatDelta != 0 &&
            _nsfwService.nsfwCooldownEnabled) {
          _nsfwService.setHeatLevel(_nsfwService.heatLevel - heatDelta);
        }

        final preTurnNeeds =
            lastMsg.activeMetadata!['needs_pre_turn_vector'] as Map?;
        if (preTurnNeeds != null && _storedNeedsOn(regenSpeakerSid)) {
          final preTurnCarry = lastMsg.activeMetadata![kNeedsPreTurnCarry];
          _needsSimulation.restoreFromSnapshot({
            'vector': Map<String, int>.from(preTurnNeeds),
            if (preTurnCarry is Map) kNeedsWearCarryKey: preTurnCarry,
          });
          restoredNeedsFromPreTurn = true;
          debugPrint(
            '[Realism:Regen] Restored needs vector from pre-turn snapshot on rejected message',
          );
        }
      }

      if (previousMessageState != null) {
        if (!directing) {
          _relationshipService.restoreFromMessageState(
            previousMessageState,
            groupSpeakerId: isGroupHostRegen ? regenSpeakerSid : null,
          );
          final rejectedMeta = lastMsg.activeMetadata?['realism_state'];
          final patch = rejectedTurnRewindPatch(
            rejectedMeta is Map ? rejectedMeta : null,
          );
          if (patch.isNotEmpty) {
            _relationshipService.restoreFromMessageState(
              patch,
              groupSpeakerId: isGroupHostRegen ? regenSpeakerSid : null,
            );
          }
        }
        _mood.restoreFromStamp(previousMessageState);

        _nsfwService.restoreNsfwFromMessageState(previousMessageState);

        if (!restoredNeedsFromPreTurn &&
            previousMessageState.containsKey('needs') &&
            previousMessageState['needs'] is Map &&
            _storedNeedsOn(regenSpeakerSid)) {
          final needsData = previousMessageState['needs'] as Map;
          if (needsData['vector'] is Map) {
            final vector = Map<String, int>.from(needsData['vector'] as Map);
            _needsSimulation.restoreFromSnapshot({'vector': vector});
          }
        }

        debugPrint(
          '[Realism:Regen] ✓ Restored baseline from previous accepted message: bond=${_relationshipService.affectionScore}, emotion=$_characterEmotion, trust=${_relationshipService.trustLevel}, arousal=${_nsfwService.arousalLevel}',
        );
      } else {
        debugPrint(
          '[Realism:Regen] ⚠ No previous message baseline found, continuing with current reverted state',
        );
      }

      final before = InnerLifeDays.beforeReading(lastMsg, regenSpeakerSid);
      if (before != null || previousMessageState == null) {
        _session.innerLife = InnerLife.read(before);
      }

      if (!directing) {
        if (hasTrustBaseline) {
          // A post-generation promise can change trust after the previous
          // reply's stamp. This is the state after that promise and this turn's drift.
          _relationshipService.restoreTrustJudgeStateForRevert(preJudge);
          _relationshipService.skipTrustDriftForReplay = true;
        } else if (splitTrust && previousMessageState == null) {
          _relationshipService.suppressNextTrustTick =
              lastMsg.activeMetadata?[kFeelingsUnscoredMeta] != true;
          _relationshipService.skipTrustDriftForReplay = true;
        }

        final preTurnStance = lastMsg.activeMetadata?[kSpatialStancePreTurn];
        if (preTurnStance is String) {
          _relationshipService.setSpatialStance(preTurnStance);
          debugPrint(
            '[Realism:Regen] Rewound spatial stance to the pre-reply '
            'position: "${_relationshipService.spatialStance}"',
          );
        }
        final glanceMeta = lastMsg.activeMetadata;
        if (glanceMeta != null && glanceMeta.containsKey(kWithUserPreTurn)) {
          final pre = glanceMeta[kWithUserPreTurn];
          _relationshipService.setWithUser(pre is bool ? pre : null);
        }
      }

      if (isGroupHostRegen) {
        _needsRewinds.restorePresentBodiesForReplay(lastMsg);
        _realismDance.saveScalarsIntoGroup(regenSpeakerSid);
        _session.activeCharacter = preRegenActiveCharacter;
      }
    }
    _afterglow.restoreBeforeBeat(lastMsg);
    return true;
  }
}
