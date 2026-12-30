// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Needs pass: the one place Needs run from, behind one gate.
//
// Disabled means disabled. [NeedsPass._needsActive] is the gate (the Realism
// engine, this chat's Needs switch, the global Needs switch read live), and
// every way Needs run reads it: the pre-turn stamp, the prompt lines and the
// judge (wired to [NeedsPass.active] in chat_service_wiring_*), the clock's
// wear, the chip under the reply, Reprocess Needs. Off, none of them run and
// nothing of Needs is written. What this file does not gate on the gate is
// state: the bars seeded from a card or a session (the chat's stored
// switch). Regen / delete undoing a stamp a reply already carries, which
// came from wear that happened, lives in needs_rewinds.dart.
// The Needs contract this file implements is documented in CLAUDE.md
// ("Chat contracts" -> Needs); the ratchet test that pinned it was removed
// in #788 and has no replacement.
//
// The wear: after the clock commits, every present body wears the beat's
// story minutes at fixed rates (needs_wear.dart); the scene eval then
// scores events on top. With the clock off the reply is the beat: the
// speaker's hunger, bladder and energy tick a fixed step (version 1's
// per-turn tick, the maintainer's ruling of 2026-10-08), so the body still
// moves between events. Continue does not invent a second beat.

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/body_clock.dart';
import 'package:front_porch_ai/services/chat/enabled_needs.dart';
import 'package:front_porch_ai/services/chat/group_member_realism.dart';
import 'package:front_porch_ai/services/chat/group_speaker_resolution.dart';
import 'package:front_porch_ai/services/chat/needs_beat_wear.dart';
import 'package:front_porch_ai/services/chat/needs_simulation.dart';
import 'package:front_porch_ai/services/chat/needs_wear.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/time_service.dart';

class NeedsPass {
  NeedsPass(this._scope, {required this.loadIntoScalars, required this.chatRealism, this.awayCareEnabled});

  final bool Function()? awayCareEnabled;

  final RealismScope _scope;

  final void Function(String charId) loadIntoScalars;

  final bool Function() chatRealism;

  bool get active => _needsActive;

  bool get _realismEnabled => _scope.realismEnabled();
  bool get _needsSimEnabled => _scope.needsSimEnabled();
  bool get _clockRunning => _scope.clockRunning();
  NeedsSimulation get _needsSimulation => _scope.needs();
  TimeService get _timeService => _scope.time();
  GroupChat? get _activeGroup => _scope.session.activeGroup;
  CharacterCard? get _activeCharacter => _scope.session.activeCharacter;
  List<CharacterCard> get _groupCharacters => _scope.session.groupCharacters;
  List<ChatMessage> get _messages => _scope.session.messages;
  Map<String, dynamic>? get _pendingRealismMetadata => _scope.pending();
  set _pendingRealismMetadata(Map<String, dynamic>? v) => _scope.setPending(v);
  String _getCharacterIdFromCard(CharacterCard c) => _scope.characterIdFor(c);
  Map<String, int> _getGroupNeeds(String id) => _scope.groups.needsOf(id);
  GroupMemberRealism _memberForWrite(String id) => _scope.groups.memberForWrite(id);
  void _loadGroupRealismIntoScalars(String id) => loadIntoScalars(id);
  late final NeedsBeatWear _wear = NeedsBeatWear(_scope, activeFor: (id) => activeFor(id), awayCareEnabled: awayCareEnabled);

  bool get _needsActive =>
      _realismEnabled &&
      (_activeGroup == null && _needsSimEnabled || _activeGroup != null && _scope.groups.needsOnFor(_scope.groups.currentSpeakerId())) &&
      _scope.realismSettings().needsSimDefault;

  bool activeFor(String? id) {
    if (_activeGroup == null) return _needsActive;
    final realism = _scope.realismEnabledFor?.call(id) ?? _realismEnabled;
    return realism && _scope.groups.needsOnFor(id) && _scope.realismSettings().needsSimDefault;
  }

  bool get _anyBodyActive => _activeGroup == null ? _needsActive : _groupCharacters.any((c) => !c.isLite && activeFor(_getCharacterIdFromCard(c)));

  bool seedNeedsSim(bool? cardChoice) => cardChoice ?? chatRealism();

  Map<String, int>? stampPreTurn({CharacterCard? groupSpeaker}) {
    if (!_needsActive) return null;
    if (groupSpeaker == null) {
      if (_needsSimulation.vector.isEmpty) return null;
      final preTurnVector = Map<String, int>.from(_needsSimulation.vector);
      _pendingRealismMetadata ??= {};
      _pendingRealismMetadata!['needs_pre_turn_vector'] = preTurnVector;
      _pendingRealismMetadata![kNeedsPreTurnCarry] = Map<String, double>.from(_needsSimulation.wearCarry);
      return preTurnVector;
    }
    final charId = _getCharacterIdFromCard(groupSpeaker);
    final currentForSpeaker = _getGroupNeeds(charId);
    final preTurn = currentForSpeaker.isNotEmpty
        ? Map<String, int>.from(currentForSpeaker)
        : NeedsSimulation.baselinesFromExtensions(groupSpeaker.frontPorchExtensions);
    _pendingRealismMetadata ??= {};
    _pendingRealismMetadata!['needs_pre_turn_vector'] = preTurn;
    _pendingRealismMetadata![kNeedsPreTurnCarry] = Map<String, double>.from(_memberForWrite(charId).needsWearCarry);
    _loadGroupRealismIntoScalars(charId);
    return preTurn;
  }

  void wearBodiesAfterClock(GenerationMode mode, ChatMessage target) {
    if (!_anyBodyActive) return;
    if (mode == GenerationMode.continue_) return;
    _pendingRealismMetadata ??= {};
    _pendingRealismMetadata!['needs_time_wear'] = const <String, int>{};
    wearBeatOn(target);
  }

  void landLivedBeatBeforeReply() {
    if (!_anyBodyActive || !_clockRunning) return;
    if (!_timeService.bodyBeatLivedOwed) return;
    final minutes = _timeService.takeBodyWearMinutes();
    final beat = _activeGroup == null ? _wear.host(minutes, offScreen: true, lived: true) : _wear.group(minutes, offScreen: true, lived: true);
    _pendingRealismMetadata ??= {};
    final pending = _pendingRealismMetadata!;
    pending[kLongSkipMinutesMeta] = minutes;
    if (beat.before.isEmpty) return;
    pending.putIfAbsent(kNeedsPreWearByMember, () => beat.before);
    pending.putIfAbsent(kNeedsPreWearCarryByMember, () => beat.carryBefore);
    pending[kNeedsWornByMember] = beat.after;
    if (beat.awayBefore.isNotEmpty) {
      pending.putIfAbsent(kAwayCareBefore, () => beat.awayBefore);
      pending[kAwayCareAfter] = beat.awayAfter;
    }
  }

  void wearBeatOn(ChatMessage target) {
    if (!_anyBodyActive) return;
    final BeatWear beat;
    if (_clockRunning) {
      final minutes = _timeService.takeBodyWearMinutes();
      if (minutes <= 0) return;
      final offScreen = _timeService.bodyBeatOffScreen;
      final lived = _timeService.bodyBeatLongSkip;
      final rested = _timeService.bodyBeatSlept;
      beat = _activeGroup == null
          ? _wear.host(minutes, offScreen: offScreen, lived: lived, rested: rested)
          : _wear.group(minutes, offScreen: offScreen, lived: lived, rested: rested);
    } else {
      beat = _wear.tickSpeaker();
    }
    if (beat.before.isNotEmpty) {
      final slot = target.activeMetadata;
      final meta = slot ?? <String, dynamic>{};
      meta.putIfAbsent(kNeedsPreWearByMember, () => beat.before);
      meta.putIfAbsent(kNeedsPreWearCarryByMember, () => beat.carryBefore);
      meta[kNeedsWornByMember] = beat.after;
      if (beat.awayBefore.isNotEmpty) {
        meta.putIfAbsent(kAwayCareBefore, () => beat.awayBefore);
        meta[kAwayCareAfter] = beat.awayAfter;
      }
      if (slot == null) target.activeMetadata = meta;
    }
    _pendingRealismMetadata ??= {};
    final wear = Map<String, int>.from((_pendingRealismMetadata!['needs_time_wear'] as Map?)?.cast<String, int>() ?? const <String, int>{});
    for (final e in beat.speakerTaken.entries) {
      wear[e.key] = (wear[e.key] ?? 0) - e.value;
    }
    _pendingRealismMetadata!['needs_time_wear'] = wear;
  }

  Map<String, int> _coerceNeedsVector(dynamic src) {
    if (src == null) return const {};
    if (src is Map<String, int>) return Map<String, int>.from(src);
    if (src is Map) {
      final out = <String, int>{};
      src.forEach((k, v) {
        final key = k.toString();
        if (v is num) {
          out[key] = v.toInt();
        } else if (v is int) {
          out[key] = v;
        }
      });
      return out;
    }
    return const {};
  }

  void attachDeltaChipToLastMessage() {
    if (!_needsActive || _messages.isEmpty) return;
    var preVec = _coerceNeedsVector(_messages.last.activeMetadata?['needs_pre_turn_vector']);
    if (preVec.isEmpty) {
      preVec = _coerceNeedsVector((_messages.last.activeMetadata?['realism_state'] as Map<String, dynamic>?)?['needs']?['vector']);
    }
    if (preVec.isEmpty) return;
    final needsDeltas = _needsSimulation.computeNeedsDeltasWithReasons(preVec);
    final senderCard = _activeGroup != null ? resolveGroupSpeakerForMessage(_groupCharacters, _messages.last) ?? _activeCharacter : _activeCharacter;
    needsDeltas.removeWhere((key, _) => !visibleNeedsFor({key: 1}, senderCard).containsKey(key));
    final wear = _pendingRealismMetadata?['needs_time_wear'];
    final passed = _timeService.bodyTimeLabel;
    if (wear is Map && passed != null && passed.isNotEmpty) {
      for (final entry in needsDeltas.entries) {
        final row = entry.value;
        if (row is! Map) continue;
        final worn = wear[entry.key];
        final delta = row['delta'];
        if (worn is! int || worn >= 0 || delta is! int || delta >= 0) continue;
        final scene = row['reason'];
        row['reason'] = (scene is String && scene.isNotEmpty && scene != 'Natural decay') ? '$passed · $scene' : passed;
      }
    }
    final meta = Map<String, dynamic>.from(_messages.last.activeMetadata ?? const {});
    if (needsDeltas.isEmpty) {
      meta[kNeedsUnaffectedMeta] = true;
      meta.remove('needs_deltas');
      _messages.last.activeMetadata = meta;
      debugPrint('[Realism:Needs] Chip: no needs affected for ${_messages.last.sender}');
      return;
    }
    meta.remove(kNeedsUnaffectedMeta);
    meta['needs_deltas'] = needsDeltas;
    _messages.last.activeMetadata = meta;
    debugPrint(
      '[Realism:Needs] Chip: ${needsDeltas.length} need delta(s) attached for '
      '${_messages.last.sender}',
    );
  }
}
