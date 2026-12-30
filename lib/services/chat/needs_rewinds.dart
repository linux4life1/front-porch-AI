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
// The Needs rewinds: regen, swipe and delete putting bodies back to the
// stamps a reply carries (needs_pass.dart writes them). State, not runs: a
// stamp came from wear that happened, so these read the chat's stored Needs
// switch, not the live gate, and a chat whose Needs are off still rewinds
// what an earlier turn wore.

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'away_self_care.dart';
import 'doors/edits/away_replay.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/needs_wear.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';

class NeedsRewinds {
  NeedsRewinds(this._scope, {required this.restoreRefractoryAfterBeat});

  final RealismScope _scope;

  final void Function(ChatMessage msg, String speakerId) restoreRefractoryAfterBeat;

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  NeedsSimulation get _needsSimulation => _scope.needs();
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);
  String _getCurrentSpeakerIdForRealism() => _scope.groups.currentSpeakerId();
  Map<String, int> _getGroupNeeds(String id) => _scope.groups.needsOf(id);
  void _setGroupNeeds(String id, Map<String, int> needs) => _scope.groups.setNeeds(id, needs);

  void restoreBaselineForReplay(ChatMessage msg) {
    if (!_needsSimEnabled) return;
    final preTurn = msg.activeMetadata?['needs_pre_turn_vector'];
    if (preTurn is Map && preTurn.isNotEmpty) {
      final carry = msg.activeMetadata?[kNeedsPreTurnCarry];
      _needsSimulation.restoreFromSnapshot({'vector': Map<String, int>.from(preTurn), if (carry is Map) kNeedsWearCarryKey: carry});
      return;
    }
    restorePresentBodiesForReplay(msg);
  }

  void _restoreAway(ChatMessage msg, String key, {String? except}) {
    if (_activeGroup == null) return;
    final raw = msg.activeMetadata?[key];
    if (raw is! Map) return;
    for (final entry in raw.entries) {
      final id = entry.key.toString();
      if (id == except || !_scope.groups.members.containsKey(id)) continue;
      final member = _scope.groups.memberForWrite(id);
      if (!member.awayHeld) continue;
      member.awayCare = AwayCare.from(entry.value);
      final data = entry.value;
      if (data is Map && data['carry'] is Map) {
        member.needsWearCarry = wearCarryFrom(data['carry']);
      }
    }
  }

  void restorePresentBodiesForReplay(ChatMessage msg) {
    _restoreAway(msg, kAwayCareBefore);
    final before = presentBodiesFromMeta(msg.activeMetadata?[kNeedsPreWearByMember]);
    if (before.isEmpty) return;
    final carries = presentCarriesFromMeta(msg.activeMetadata?[kNeedsPreWearCarryByMember]);
    if (_activeGroup == null) {
      _restoreLiveHostFromBodyMap(before, carries: carries);
      return;
    }
    final worn = <String, Map<String, int>>{};
    for (final id in before.keys) {
      final live = _getGroupNeeds(id);
      worn[id] = live.isNotEmpty ? Map<String, int>.from(live) : Map<String, int>.from(before[id]!);
    }
    final restored = presentBodiesForReplay(before: before, worn: worn);
    for (final entry in restored.entries) {
      _setGroupNeeds(entry.key, entry.value);
      final carry = carries[entry.key];
      if (carry != null) {
        _scope.groups.memberForWrite(entry.key).needsWearCarry = carry;
      }
    }
  }

  void _restoreLiveHostFromBodyMap(Map<String, Map<String, int>> bodies, {Map<String, Map<String, double>> carries = const {}}) {
    if (bodies.isEmpty) return;
    final hostId = _activeCharacter != null ? _getCharacterIdFromCard(_activeCharacter!) : '';
    final snap = bodies[hostId] ?? (bodies.length == 1 ? bodies.values.first : null);
    if (snap == null || snap.isEmpty) return;
    final carry = carries[hostId] ?? (carries.length == 1 ? carries.values.first : null);
    _needsSimulation.restoreFromSnapshot({'vector': Map<String, int>.from(snap), kNeedsWearCarryKey: ?carry});
  }

  void _refundPresentWearExcept(ChatMessage deleted, String? speakerId, Map<String, Map<String, int>> capturedBeforeRestore) {
    if (_activeGroup == null && !_needsSimEnabled) return;
    final refunded = refundCoPresentWear(
      captured: capturedBeforeRestore,
      preWear: presentBodiesFromMeta(deleted.activeMetadata?[kNeedsPreWearByMember]),
      worn: presentBodiesFromMeta(deleted.activeMetadata?[kNeedsWornByMember]),
      skipId: speakerId,
    );
    if (_activeGroup == null) {
      _restoreLiveHostFromBodyMap(refunded);
      return;
    }
    for (final entry in refunded.entries) {
      if (!_scope.groups.needsOnFor(entry.key)) continue;
      _setGroupNeeds(entry.key, entry.value);
    }
  }

  Map<String, Map<String, int>> capturePresentBeforeDelete(ChatMessage deleted) {
    final ids = <String>{
      ...presentBodiesFromMeta(deleted.activeMetadata?[kNeedsPreWearByMember]).keys,
      ...presentBodiesFromMeta(deleted.activeMetadata?[kNeedsWornByMember]).keys,
    };
    final out = <String, Map<String, int>>{};
    for (final id in ids) {
      if (_activeGroup == null) {
        final live = _needsSimulation.vector;
        if (live.isEmpty) continue;
        out[id] = Map<String, int>.from(live);
        continue;
      }
      final live = _getGroupNeeds(id);
      if (live.isEmpty) continue;
      out[id] = Map<String, int>.from(live);
    }
    return out;
  }

  void restoreWornBodiesExceptSpeaker(ChatMessage msg, String speakerId) {
    restoreRefractoryAfterBeat(msg, speakerId);
    _restoreAway(msg, kAwayCareAfter, except: speakerId);
    final worn = presentBodiesFromMeta(msg.activeMetadata?[kNeedsWornByMember]);
    if (_activeGroup == null) {
      final hostOnly = <String, Map<String, int>>{
        for (final entry in worn.entries)
          if (entry.key != speakerId) entry.key: entry.value,
      };
      _restoreLiveHostFromBodyMap(hostOnly);
      return;
    }
    for (final entry in worn.entries) {
      if (entry.key == speakerId) continue;
      _setGroupNeeds(entry.key, Map<String, int>.from(entry.value));
    }
  }

  void revertForDeletedMessage(
    ChatMessage deleted,
    Map<String, int> liveBefore, {
    String? groupSid,
    Iterable<ChatMessage> following = const [],
    Map<String, Map<String, int>> presentBeforeDelete = const {},
  }) {
    _refundPresentWearExcept(deleted, groupSid, presentBeforeDelete);
    if (_activeGroup != null) {
      final pre = deleted.activeMetadata?[kAwayCareBefore];
      final post = deleted.activeMetadata?[kAwayCareAfter];
      if (pre is Map && post is Map) {
        for (final entry in post.entries) {
          final id = entry.key.toString();
          if (!_scope.groups.members.containsKey(id)) continue;
          final member = _scope.groups.memberForWrite(id);
          final result = member.awayHeld && _scope.groups.needsOnFor(id)
              ? replayAwayAfterDelete(deleted, following, id, live: member.awayCare)
              : null;
          if (result != null) {
            member.awayCare = result.care;
            member.needsWearCarry = result.carry;
            _setGroupNeeds(id, result.bars);
          } else {
            final previous = AwayCare.from(pre[id]);
            final old = AwayCare.from(entry.value);
            final removed = old.recent.toSet().difference(previous.recent.toSet());
            final live = member.awayCare;
            member.awayCare = AwayCare(kind: live.kind, elapsed: live.elapsed,
                recent: live.recent.where((r) => !removed.contains(r)).toList());
          }
        }
      }
    }
    final sidOn = groupSid != null && groupSid.isNotEmpty ? _scope.groups.needsOnFor(groupSid) : _needsSimEnabled;
    if (!sidOn || liveBefore.isEmpty) return;
    final raw = deleted.activeMetadata?['needs_deltas'];
    if (raw is! Map || raw.isEmpty) return;

    final refunded = Map<String, int>.from(liveBefore);
    var changed = false;
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      final v = entry.value;
      final delta = (v is Map && v['delta'] is num) ? (v['delta'] as num).toInt() : (v is num ? v.toInt() : 0);
      if (delta == 0 || !refunded.containsKey(key)) continue;
      refunded[key] = (refunded[key]! - delta).clamp(0, 100);
      changed = true;
    }
    if (!changed) return;

    if (groupSid != null && groupSid.isNotEmpty) {
      _setGroupNeeds(groupSid, refunded);
      if (_getCurrentSpeakerIdForRealism() == groupSid) {
        _needsSimulation.restoreFromSnapshot({'vector': refunded});
      }
    } else {
      _needsSimulation.restoreFromSnapshot({'vector': refunded});
    }
    debugPrint(
      '[Realism:Needs] Deleted message refunded its deltas to '
      '${deleted.sender}${groupSid == null ? '' : ' ($groupSid)'}',
    );
  }
}
