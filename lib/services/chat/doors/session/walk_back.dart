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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life_days.dart';
import 'package:front_porch_ai/services/chat/doors/entry/group_start_seeds.dart';

import 'session_deps.dart';

class WalkBack {
  WalkBack(this._d);

  final SessionDeps _d;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  SessionShellHooks get _h => _d.hooks;
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _session.activeGroup;
  List<CharacterCard> get _groupCharacters => _session.groupCharacters;
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();
  ChaosModeService get _chaosModeService => _s.chaos();
  Map<String, GroupMemberRealism> get _groupRealism => _scope.groups.members;
  String _getCharacterIdFromCard(CharacterCard c) => _h.characterIdFor(c);

  bool get _realismChatSwitch => _s.controls().chatRealism;
  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);

  Future<void> _rewindScalarsFromCardKeepingToggles({bool seedClock = false}) async {
    if (_session.activeCharacter == null || _activeGroup != null) return;

    final ext = _session.activeCharacter!.frontPorchExtensions ?? FrontPorchExtensions();
    final keepRealism = _realismChatSwitch;
    final keepNeeds = _scope.needsSimEnabled();
    final keepObj = _s.controls().objectivesEnabled;
    final keepHyg = _s.controls().chatEnjoysLowHygiene;
    final keepChaos = _chaosModeService.chaosModeEnabled;
    final keepChaosNsfw = _chaosModeService.chaosNsfwEnabled;
    final keepPressure = _chaosModeService.chaosPressure;
    final keepNsfwCooldown = _nsfwService.storedNsfwCooldownEnabled;

    _relationshipService.resetForFreshChat();
    _relationshipService.seedFromCardV2OrExt(shortTermBond: ext.shortTermBond, longTermBond: ext.longTermBond, trustLevel: ext.trustLevel);
    _s.expression().resetForFreshChat();
    if (seedClock) {
      _timeService.seedFromV2OrExt(
        dayCount: ext.dayCount.clamp(1, 9999),
        timeOfDay: ext.timeOfDay,
        storyStartDate: _timeService.storyStartDateIso,
        storyStartTime: ext.storyStartTime,
      );
      _s.graph().applySeededPassageOfTime();
    }
    _s.mood().seed(ext.characterEmotion, ext.emotionIntensity);
    _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: keepNsfwCooldown);
    _nsfwService.resetRuntimeArousalAndCooldown();

    if (keepNeeds) {
      _needsSimulation.initializeFreshWithDefaults(NeedsSimulation.baselinesFromExtensions(ext));
    } else {
      _needsSimulation.clearVector();
    }
    _needsSimulation.resetBuffers();

    final charId = _getCharacterIdFromCard(_session.activeCharacter!);
    if (_s.graph().pocketsEnabledFor(charId)) {
      _s.graph().hostPockets = null;
      _s.graph().seedPocketsFromCards();
    }

    _realismChatSwitch = keepRealism;
    _s.controls().needsSimEnabled = keepNeeds;
    _s.controls().objectivesEnabled = keepObj;
    _s.controls().chatEnjoysLowHygiene = keepHyg;
    _chaosModeService.seedFromGroupOrExt(keepChaos, keepChaosNsfw);
    _chaosModeService.setPressure(keepPressure);
  }

  Future<void> _restoreGroupRealismWalkingBack(int start) async {
    final keepChaos = _chaosModeService.chaosModeEnabled;
    final keepChaosNsfw = _chaosModeService.chaosNsfwEnabled;
    final keepPressure = _chaosModeService.chaosPressure;

    _relationshipService.resetForFreshChat();
    _s.expression().resetForFreshChat();
    _needsSimulation.resetBuffers();

    final seeds = groupStartSeeds(_activeGroup!, _groupCharacters, _getCharacterIdFromCard);

    for (final c in _groupCharacters) {
      final sid = _getCharacterIdFromCard(c);
      if (sid.isEmpty) continue;
      ChatMessage? dayEvent;
      ChatMessage? stamp;
      for (var i = start; i >= 0 && i < _session.messages.length; i--) {
        final m = _session.messages[i];
        if (InnerLifeDays.states(m).containsKey(sid)) dayEvent ??= m;
        if (m.isUser) continue;
        final speaker = resolveGroupSpeakerForMessage(_groupCharacters, m);
        if (speaker == null || _getCharacterIdFromCard(speaker) != sid) {
          continue;
        }
        if (m.activeMetadata?['realism_state'] is Map) {
          stamp = m;
          break;
        }
      }
      if (stamp != null) {
        final m = stamp;
        _nsfwService.carry(() => _s.graph().restores.forSpeaker(m));
      } else {
        final keptPockets = _s.graph().pocketsEnabledFor(sid) ? null : _groupRealism[sid]?.pockets;
        final keptNsfw = _groupRealism[sid]?.nsfwCooldownEnabled;
        final old = _groupRealism[sid];
        final keptRealism = old?.realismSwitch;
        final keptNeedsSwitch = old?.needsSwitch;
        final keptAfterglow = old?.afterglowSwitch;
        final keptObjectives = old?.objectivesSwitch;
        final seed = seeds[sid];
        _groupRealism[sid] = seed != null ? GroupMemberRealism.fromJson(Map<String, dynamic>.from(seed)) : GroupMemberRealism();
        _groupRealism[sid]!
          ..realismSwitch = keptRealism
          ..needsSwitch = keptNeedsSwitch
          ..innerLifeSwitch = old?.innerLifeSwitch
          ..afterglowSwitch = keptAfterglow
          ..objectivesSwitch = keptObjectives;
        if (keptPockets != null) _groupRealism[sid]!.pockets = keptPockets;
        if (keptNsfw != null) {
          _groupRealism[sid]!.nsfwCooldownEnabled = keptNsfw;
        }
      }
      if (dayEvent != null) _groupRealism[sid]!.innerLife = InnerLifeDays.states(dayEvent)[sid]!;
    }

    _s.pocketsRewinds().restoreChronologically(start);

    _s.clockWriter().syncLoadedSlotClocks();

    _s.graph().seedPocketsFromCards();

    CharacterCard? scratch;
    if (_session.messages.isNotEmpty) {
      final tip = _session.messages[start.clamp(0, _session.messages.length - 1)];
      if (!tip.isUser && tip.sender != 'System') {
        final hits = _groupCharacters.where((c) => c.name == tip.sender).toList();
        if (hits.length == 1) scratch = hits.first;
      }
    }
    scratch ??= _groupCharacters.isNotEmpty ? _groupCharacters.first : null;
    if (scratch != null) {
      final id = _getCharacterIdFromCard(scratch);
      if (id.isNotEmpty) _s.dance().loadIntoScalars(id);
    }

    _chaosModeService.seedFromGroupOrExt(keepChaos, keepChaosNsfw);
    _chaosModeService.setPressure(keepPressure);
  }

  Future<void> restoreWalkingBack({required int fromIndex, bool seedClockIfUnstamped = true}) async {
    _s.cast().idle.cancelIdleTimer();

    if (_session.messages.isEmpty) {
      if (_activeGroup != null) {
        await _restoreGroupRealismWalkingBack(0);
      } else {
        await _rewindScalarsFromCardKeepingToggles(seedClock: seedClockIfUnstamped);
      }
      return;
    }
    final start = fromIndex.clamp(0, _session.messages.length - 1);

    if (_activeGroup != null) {
      await _restoreGroupRealismWalkingBack(start);
      return;
    }

    ChatMessage? dayEvent;
    var restored = false;
    for (var i = start; i >= 0; i--) {
      final m = _session.messages[i];
      if (InnerLifeDays.states(m).containsKey('')) dayEvent ??= m;
      final meta = m.activeMetadata;
      if (meta?['realism_state'] is Map) {
        _nsfwService.carry(() => _s.graph().restores.forSpeaker(m, restoreClock: false));
        if (m.metadata?['pockets_before'] is Map) {
          _s.pocketsRewinds().restoreFromStamp(m, after: true);
        }
        restored = true;
        break;
      }
    }
    if (!restored) {
      debugPrint(
        '[Realism] No stamp in prefix (index ≤ $fromIndex) — rewind scalars '
        'from card, keep feature toggles',
      );
      await _rewindScalarsFromCardKeepingToggles(seedClock: seedClockIfUnstamped);
    }
    if (dayEvent != null) InnerLifeDays.restore(_scope, dayEvent);
    _s.clockWriter().syncLoadedSlotClocks();
  }
}
