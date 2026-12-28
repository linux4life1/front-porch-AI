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

import '../group_realism_keys.dart';
import '../relationship_service.dart';
import 'relationship_scalars.dart';

Map<String, dynamic> rejectedTurnRewindPatch(Map? realismState) {
  if (realismState == null) return const {};
  final rels = realismState['interCharacterRelationships'];
  if (rels is! Map) return const {};
  return {'interCharacterRelationships': Map<dynamic, dynamic>.from(rels)};
}

class RelationshipRewinder {
  RelationshipRewinder(this._h, this._s);

  final RelationshipService _h;
  final RelationshipScalars _s;

  Map<String, dynamic> captureCadenceAndFeelings() {
    final id = _h.decaySpeakerId;
    return <String, dynamic>{
      'turnsSinceDecayCheck': _h.perSpeakerDecay ? _h.getGroupCounter!(id, 'turnsSinceDecayCheck', defaultValue: 0) : _s.turnsSinceDecayCheck,
      if (_h.getIsGroupActive() && _h.getShouldTrackInterCharacterRelationships())
        'interCharacterRelationships': Map<String, int>.from(_h.getInterCharacterRelationships(id)),
    };
  }

  void updateInterCharacterRelationship(String fromCharId, String toCharId, int delta) {
    if (!_h.getIsGroupActive()) return;
    final full = _h.getCurrentGroupMemberIds();
    if (full.isNotEmpty && (!full.contains(fromCharId) || !full.contains(toCharId))) {
      return;
    }

    final currentMap = Map<String, int>.from(_h.getInterCharacterRelationships(fromCharId));
    final currentValue = currentMap[toCharId] ?? 0;
    final newValue = (currentValue + delta).clamp(-300, 300);

    _h.setGroupInterCharacterRelationships(fromCharId, {...currentMap, toCharId: newValue});
  }

  void ensureInterCharacterRelationshipsSeeded(String charId) {
    if (!_h.getShouldTrackInterCharacterRelationships()) return;
    if (!_h.getIsGroupActive()) return;
    if (_h.getGroupCharacterCount() < 2) return;
    if (!_h.getCurrentGroupMemberIds().contains(charId)) return;

    final currentRels = Map<String, int>.from(_h.getInterCharacterRelationships(charId));
    bool changed = false;

    final currentMemberIds = _h.getCurrentGroupMemberIds();
    final stale = currentRels.keys.where((id) => !currentMemberIds.contains(id)).toList();
    for (final staleId in stale) {
      currentRels.remove(staleId);
      changed = true;
    }

    for (final otherId in _h.getOtherGroupMemberIds(charId)) {
      if (!currentRels.containsKey(otherId)) {
        currentRels[otherId] = 0;
        changed = true;
      }
    }

    if (changed) {
      _h.setGroupInterCharacterRelationships(charId, currentRels);
      debugPrint('[Realism:Group] Updated inter-character relationships for $charId (seeded + pruned stale)');
    }
  }

  void updateInterCharacterFeelingsFromRecentExchange(String speakerId) {
    if (!_h.getShouldTrackInterCharacterRelationships()) return;
    if (!_h.getIsGroupActive() || _h.getMessageCount() < 2) return;
    if (!_h.getCurrentGroupMemberIds().contains(speakerId)) return;

    final rels = Map<String, int>.from(_h.getInterCharacterRelationships(speakerId));
    if (rels.isEmpty) return;

    final recent = _h.getRecentExchangeLowerText();
    bool changed = false;

    final otherNames = _h.getOtherGroupMemberIdToLowerName(speakerId);
    for (final otherId in rels.keys) {
      if (!otherNames.containsKey(otherId)) continue;
      final otherName = otherNames[otherId]!;
      if (!recent.contains(otherName)) continue;

      int delta = 0;
      if (recent.contains('love') ||
          recent.contains('adore') ||
          recent.contains('wonderful') ||
          recent.contains('great') ||
          recent.contains('amazing') ||
          recent.contains('friend')) {
        delta = 4;
      } else if (recent.contains('hate') ||
          recent.contains('annoying') ||
          recent.contains('stupid') ||
          recent.contains('awful') ||
          recent.contains('dislike') ||
          recent.contains('enemy')) {
        delta = -4;
      } else if (recent.contains('like') || recent.contains('nice') || recent.contains('good')) {
        delta = 2;
      } else if (recent.contains('bad') || recent.contains('rude') || recent.contains('problem')) {
        delta = -2;
      }

      if (delta != 0) {
        final newVal = (rels[otherId]! + delta).clamp(-300, 300);
        rels[otherId] = newVal;
        changed = true;
      }
    }

    if (changed) {
      _h.setGroupInterCharacterRelationships(speakerId, rels);
      debugPrint('[Realism:Group] Updated hidden inter-char feelings for $speakerId from recent exchange');
    }
  }

  void applyInterCharacterDeltas(String speakerId, Map<String, int> deltas) {
    if (!_h.getShouldTrackInterCharacterRelationships()) return;
    if (!_h.getIsGroupActive()) return;
    if (!_h.getCurrentGroupMemberIds().contains(speakerId)) return;
    final rels = Map<String, int>.from(_h.getInterCharacterRelationships(speakerId));
    var changed = false;
    deltas.forEach((otherId, delta) {
      final current = rels[otherId];
      if (current == null || delta == 0) return;
      rels[otherId] = (current + delta).clamp(-300, 300);
      changed = true;
    });
    if (changed) {
      _h.setGroupInterCharacterRelationships(speakerId, rels);
      debugPrint('[Realism:Group] Judged inter-char feelings for $speakerId');
    }
  }

  void restoreFromMessageState(Map<dynamic, dynamic> state, {String? groupSpeakerId, required bool keepSplitTrust}) {
    _s.affectionScore = (state['affectionScore'] as int?) ?? _s.affectionScore;
    _s.relationshipTier = (state['relationshipTier'] as int?) ?? _s.relationshipTier;
    _s.longTermScore = (state['longTermScore'] as int?) ?? _s.longTermScore;
    _s.longTermTier = (state['longTermTier'] as int?) ?? _s.longTermTier;
    _s.turnsSinceLongTermCheck = (state['turnsSinceLongTermCheck'] as int?) ?? _s.turnsSinceLongTermCheck;
    _s.shortTermDeltasSummary = (state['shortTermDeltasSummary'] as int?) ?? _s.shortTermDeltasSummary;

    _s.restoreTrustState(state, keepSplit: keepSplitTrust);
    _s.activeFixation =
        (state['activeFixation'] as String?) ?? _s.activeFixation;
    _s.fixationLifespan =
        (state['fixationLifespan'] as int?) ?? _s.fixationLifespan;
    _s.spatialStance = (state['spatialStance'] as String?) ?? _s.spatialStance;
    if (state.containsKey('withUser')) {
      final v = state['withUser'];
      _s.withUser = v is bool ? v : null;
    }

    final cadence = state['turnsSinceDecayCheck'] as int?;
    final rels = state['interCharacterRelationships'];
    if (groupSpeakerId != null && groupSpeakerId.isNotEmpty) {
      final trust = _s.captureTrustState();
      final fullStamp = state['trustLevel'] is num;
      for (final key in GroupRealismKeys.trustRegisters) {
        if (keepSplitTrust || (!fullStamp && !state.containsKey(key))) continue;
        final value = trust[key] as int;
        if (key == GroupRealismKeys.longTermTrust) {
          _h.setGroupLongTermTrust?.call(groupSpeakerId, value);
        } else {
          _h.setGroupCounter?.call(groupSpeakerId, key, value);
        }
      }
      if (cadence != null && _h.setGroupCounter != null) {
        _h.setGroupCounter!(groupSpeakerId, 'turnsSinceDecayCheck', cadence);
      }
      if (rels is Map) {
        _h.setGroupInterCharacterRelationships(groupSpeakerId, rels.map((k, v) => MapEntry(k.toString(), (v as num).toInt())));
      }
    } else if (!_h.getIsGroupActive() && cadence != null) {
      _s.turnsSinceDecayCheck = cadence;
    }
  }
}
