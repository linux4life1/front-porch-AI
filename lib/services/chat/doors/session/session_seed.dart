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

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/utils/utils.dart';
import 'package:front_porch_ai/services/chat/doors/cast/cast_door.dart';

import 'package:front_porch_ai/services/chat/doors/entry/group_start_seeds.dart';

import 'session_store.dart';

class SessionSeed {
  SessionSeed(this._d, this._store);

  final SessionDeps _d;
  final SessionStore _store;

  ChatSessionState get _session => _d.session;
  SessionServices get _s => _d.services;
  SessionShellHooks get _h => _d.hooks;
  RealismScope get _scope => _s.realism();
  GroupChat? get _activeGroup => _session.activeGroup;
  CastDoor get _cast => _s.cast();
  RelationshipService get _relationshipService => _scope.relationship();
  NsfwService get _nsfwService => _scope.nsfw();
  TimeService get _timeService => _scope.time();
  NeedsSimulation get _needsSimulation => _scope.needs();
  ChaosModeService get _chaosModeService => _s.chaos();
  GroupRealismStore get _groupStore => _scope.groups;

  bool get _realismChatSwitch => _s.controls().chatRealism;
  set _realismChatSwitch(bool on) => _s.controls().setChatRealism(on);
  set _bbChatSwitch(bool on) => _s.controls().setChatBb(on);

  bool get _needsSimEnabled => _scope.needsSimEnabled();
  set _needsSimEnabled(bool on) => _s.controls().needsSimEnabled = on;

  Future<void> seedImported({required bool transcriptOnly}) async {
    _s.mood().inner = const InnerLife.empty();
    _cast.idle.cancelIdleTimer();

    _cast.idle.hasCompletedExchange = false;
    _cast.away.state.reset();
    _cast.greetings.greetingIndex = 0;

    _store.summary = '';
    _store.summaryLastIndex = 0;
    _store.parentSessionId = null;
    _store.forkIndex = null;
    _store.selectedLooks.clear();
    _store.genSettings = transcriptOnly
        ? _store.freshGenerationSettings()
        : ChatGenerationSettings();
    _s.prompts().budget.clear();
    _store.summaryPaused = false;
    _store.isSummaryGenerating = false;
    _s.graph().growthPassRunning = false;
    _s.objectives().resetForChatSwitch();
    final guests = _cast.guests;
    guests.state.ids.clear();
    guests.state.cards.clear();
    guests.state.pendingDeparture = null;
    guests.state.nextQueuedSpeakerId = null;
    guests.state.pendingPickerFilter = null;
    guests.resetActivityState();
    guests.state.turnsSinceCastScan = 0;
    guests.state.pendingDetection = null;
    guests.state.offeredOrIgnoredNames.clear();
    _s.sceneMoves.reset(); // Slice 6: stale offers die with the session too.

    final settings = _s.storage.realismSettings;
    if (_session.activeCharacter != null && _activeGroup == null) {
      final extSeed = _session.activeCharacter!.frontPorchExtensions ?? FrontPorchExtensions();
      _realismChatSwitch = extSeed.realismEnabled || settings.realismDefault;
      _bbChatSwitch = extSeed.boonsBogiesChoice ?? true;
      _relationshipService.resetForFreshChat();
      _relationshipService.seedFromCardV2OrExt(shortTermBond: extSeed.shortTermBond, longTermBond: extSeed.longTermBond, trustLevel: extSeed.trustLevel);
      _s.expression().resetForFreshChat();
      _s.lorebook().resetLorebookTriggerState();
      _timeService.seedFromV2OrExt(
        dayCount: extSeed.dayCount.clamp(1, 9999),
        timeOfDay: extSeed.timeOfDay,
        storyStartDate: extSeed.storyStartDate,
        storyStartTime: extSeed.storyStartTime,
      );
      _s.graph().applySeededPassageOfTime();
      _scope.setEmotion(extSeed.characterEmotion);
      _scope.setIntensity(extSeed.emotionIntensity);
      _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: extSeed.afterglowEnabled);
      _nsfwService.resetRuntimeArousalAndCooldown();
      _chaosModeService.seedFromGroupOrExt(extSeed.chaosModeEnabled || settings.chaosModeDefault, false);
      _needsSimEnabled = _s.needsPass().seedNeedsSim(extSeed.needsSimChoice);
      _s.controls().objectivesEnabled = settings.objectivesEnabled;
      _s.controls().chatEnjoysLowHygiene = extSeed.enjoysLowHygiene;
      if (_needsSimEnabled) {
        _needsSimulation.initializeFreshWithDefaults({
          'hunger': extSeed.needsBaselineHunger,
          'bladder': extSeed.needsBaselineBladder,
          'energy': extSeed.needsBaselineEnergy,
          'social': extSeed.needsBaselineSocial,
          'fun': extSeed.needsBaselineFun,
          'hygiene': extSeed.needsBaselineHygiene,
          'comfort': extSeed.needsBaselineComfort,
        });
      } else {
        _needsSimulation.clearVector();
      }
      _needsSimulation.resetBuffers();
      _s.graph().hostPockets = null;
    } else {
      _relationshipService.resetForFreshChat();
      _s.expression().resetForFreshChat();
      _timeService.resetForFreshChat();
      if (_activeGroup != null) {
        _groupStore.afterglowOn = groupAfterglowIn(_activeGroup!.defaultMemberRealismState);
        final timeSeed = parseGroupTimeSeedOf(_activeGroup!);
        if (timeSeed != null) {
          _timeService.seedFromV2OrExt(
            dayCount: timeSeed.dayCount,
            timeOfDay: timeSeed.timeOfDay,
            storyStartDate: timeSeed.storyStartDate,
            storyStartTime: timeSeed.storyStartTime,
          );
          _s.graph().applySeededPassageOfTime();
        }
        _groupStore.members = groupStartMembers(_activeGroup!, _session.groupCharacters, _session.characterIdFor);
        await _h.rekeyGroupStores();
        _chaosModeService.seedFromGroupOrExt(_activeGroup!.chaosModeEnabled || settings.chaosModeDefault, _activeGroup!.chaosNsfwEnabled);
      }
      _nsfwService.resetForFreshChat();
      _s.lorebook().resetLorebookTriggerState();
      _needsSimEnabled = false;
      _s.controls().chatEnjoysLowHygiene = false;
      _needsSimulation.clearVector();
      _needsSimulation.resetBuffers();
      _s.graph().hostPockets = null;
      if (_activeGroup != null) {
        _needsSimEnabled =
            settings.needsSimDefault &&
            _groupStore.members.values.any((state) {
              final n = state.needs;
              return n != null && n.isNotEmpty;
            });
        if (_needsSimEnabled) {
          _needsSimulation.initializeFreshWithDefaults(const {
            'hunger': 80,
            'bladder': 80,
            'energy': 80,
            'social': 80,
            'fun': 80,
            'hygiene': 80,
            'comfort': 80,
          });
        }
      }
    }
    _s.graph().seedGroupPocketsSwitches();
    _s.graph().seedPocketsFromCards();
    _s.growthStore().invalidate();
  }

  Map<String, dynamic> captureHead() {
    final pockets = _s.graph().hostPockets;
    final head = <String, dynamic>{
      'realism_enabled': _realismChatSwitch,
      'needs_sim_enabled': _scope.needsSimEnabled(),
      'pockets_enabled': _s.controls().pocketsChatSwitch,
      'enjoys_low_hygiene': _s.controls().chatEnjoysLowHygiene,
      'objectives_enabled': _s.controls().objectivesEnabled,
      'afterglow_enabled': _s.controls().afterglowChatSwitch,
      'summary': _store.summary,
      'summary_last_index': _store.summaryLastIndex,
      'affection_score': _relationshipService.affectionScore,
      if (_store.genSettings.soloBot case final bot?) 'bot_card': bot.toJson(),
      if (_store.genSettings.groupBots.isNotEmpty)
        'group_bot_cards': _store.genSettings.groupBots.map(
          (id, bot) => MapEntry(id, bot.toJson()),
        ),
      if (_store.genSettings.soloScenario case final scenario?)
        'scenario_card': scenario.toJson(),
      if (_store.genSettings.groupScenarios.isNotEmpty)
        'group_scenario_cards': _store.genSettings.groupScenarios.map(
          (id, scenario) => MapEntry(id, scenario.toJson()),
        ),
      'long_term_score': _relationshipService.longTermScore,
      'trust_level': _relationshipService.trustLevel,
      'trust_repair_pending': _relationshipService.pendingTrustRepair,
      'long_term_trust_score': _relationshipService.longTermTrust,
      'turns_since_trust_check': _relationshipService.turnsSinceTrustCheck,
      'turns_since_trust_decay_check':
          _relationshipService.turnsSinceTrustDecayCheck,
      'turns_since_trust_change': _relationshipService.turnsSinceTrustChange,
      'trust_cap_level': _relationshipService.trustCapLevel,
      'trust_breach_level': _relationshipService.trustBreachLevel,
      'turns_since_trust_breach': _relationshipService.turnsSinceTrustBreach,
      'trust_cap_hostility': _relationshipService.trustCapHostility,
      'relationship_tier': _relationshipService.relationshipTier,
      'long_term_tier': _relationshipService.longTermTier,
      'turns_since_long_term_check': _relationshipService.turnsSinceLongTermCheck,
      'short_term_deltas_summary': _relationshipService.shortTermDeltasSummary,
      if (_activeGroup == null) ..._relationshipService.captureCadenceAndFeelings(),
      'character_emotion': _scope.emotion(),
      'emotion_intensity': _scope.intensity(),
      'emotion_cause': _scope.cause(),
      if (_activeGroup == null) 'inner_life': _session.innerLife.json,
      if (_activeGroup == null) 'inner_life_enabled': _session.innerLifeSwitch,
      'emotion_held_turns': _scope.heldTurns(),
      'active_fixation': _relationshipService.activeFixation,
      'fixation_lifespan': _relationshipService.fixationLifespan,
      'spatial_stance': _relationshipService.spatialStance,
      'arousal_level': _nsfwService.arousalLevel,
      'heat_level': _nsfwService.heatLevel,
      'refractory_minutes_remaining': _nsfwService.refractoryMinutesRemaining,
      'refractory_minutes_total': _nsfwService.refractoryMinutesTotal,
      'refractory_opened': _nsfwService.refractoryOpened,
      if (_nsfwService.refractory.soft) 'refractory_soft': true,
      if (_nsfwService.refractory.peaks.isNotEmpty) 'refractory_peaks': _nsfwService.refractory.peaks,
      if (_nsfwService.refractory.tail case final tail?) ...{'refractory_tail_minutes': tail.minutes, 'refractory_tail_total': tail.total},
      'time_of_day': _timeService.timeOfDay,
      'day_count': _timeService.dayCount,
      'start_day_of_week': _timeService.startDayOfWeekAnchor,
      'story_clock': _timeService.storyClockIso,
      'story_start_date': _timeService.storyStartDateIso,
      'chaos_mode_enabled': _chaosModeService.chaosModeEnabled,
      'chaos_pressure': _chaosModeService.chaosPressure,
      'chaos_nsfw_enabled': _chaosModeService.chaosNsfwEnabled,
      'needs_vector': Map<String, int>.from(_needsSimulation.vector),
      if (pockets != null) 'pockets': pockets.toJson(),
      if (_activeGroup != null) 'group_realism_state': {for (final e in _groupStore.members.entries) e.key: e.value.toJson()},
    };
    return head;
  }

  Future<void> applyHead(Map<String, dynamic> head) async {
    if (_activeGroup == null) {
      _store.genSettings.soloScenario = ScenarioCardSnapshot.fromJson(head['scenario_card']);
      _store.genSettings.soloBot = BotCardSnapshot.fromJson(head['bot_card']);
    } else {
      final bots = readGroupBots(head['group_bot_cards']);
      _store.genSettings.groupBots = {
        for (final member in _session.groupCharacters)
          _session.characterIdFor(member): ?bots[_session.characterIdFor(member)],
      };
      final stored = readGroupScenarios(head['group_scenario_cards']);
      _store.genSettings.groupScenarios = {
        for (final member in _session.groupCharacters)
          _session.characterIdFor(member):
              ?stored[_session.characterIdFor(member)],
      };
    }
    if (head['realism_enabled'] is bool) {
      _realismChatSwitch = head['realism_enabled'] as bool;
    }
    if (_activeGroup == null && head['inner_life_enabled'] is bool) {
      _session.innerLifeSwitch = head['inner_life_enabled'] as bool;
    }
    if (head['needs_sim_enabled'] is bool) {
      _needsSimEnabled = head['needs_sim_enabled'] as bool;
    }
    if (head['enjoys_low_hygiene'] is bool) {
      _s.controls().chatEnjoysLowHygiene = head['enjoys_low_hygiene'] as bool;
    }
    if (head['objectives_enabled'] is bool) {
      _s.controls().objectivesEnabled = head['objectives_enabled'] as bool;
    }
    if (head['pockets_enabled'] case final bool on) {
      if (_activeGroup == null) _s.controls().setChatPockets(on);
    }
    if (head['afterglow_enabled'] case final bool on) {
      if (_activeGroup == null) {
        _nsfwService.seedFromV2OrExt(nsfwCooldownEnabled: on);
      } else {
        _groupStore.afterglowOn = on;
      }
    }
    _store.summary = head['summary'] as String? ?? _store.summary;
    _store.summaryLastIndex = (head['summary_last_index'] as num?)?.toInt() ?? _store.summaryLastIndex;

    final state = _headRealismState(head);
    if (head['story_clock'] != null || head['story_start_date'] != null) {
      _timeService.loadTimeScalars(
        timeOfDay: head['time_of_day'] as String? ?? _timeService.timeOfDay,
        dayCount: (head['day_count'] as num?)?.toInt() ?? _timeService.dayCount,
        startDayOfWeek: (head['start_day_of_week'] as num?)?.toInt() ?? _timeService.startDayOfWeekAnchor,
        storyClock: head['story_clock'] as String?,
        storyStartDate: head['story_start_date'] as String?,
      );
    }
    if (state.isNotEmpty) {
      final synth = ChatMessage(text: '', sender: _session.activeCharacter?.name ?? '', isUser: false, metadata: {'realism_state': state});
      _nsfwService.carry(() => _s.graph().restores.fromMessage(synth, restoreParkedTrust: true));
    }
    _s.clockWriter().syncLoadedSlotClocks();

    if (_activeGroup == null && head['pockets'] is Map) {
      final id = _session.activeCharacter != null ? _h.characterIdFor(_session.activeCharacter!) : '';
      if (id.isNotEmpty) {
        _s.graph().setPocketsFor(id, Pockets.fromJson(head['pockets']));
      }
    }

    if (head['chaos_mode_enabled'] is bool) {
      _chaosModeService.seedFromGroupOrExt(head['chaos_mode_enabled'] as bool, head['chaos_nsfw_enabled'] == true);
    }
    final pressure = (head['chaos_pressure'] as num?)?.toInt();
    if (pressure != null) {
      _chaosModeService.setPressure(pressure.clamp(0, 100));
    }
    if (head['group_realism_state'] is Map && _activeGroup != null) {
      final raw = Map<String, dynamic>.from(head['group_realism_state'] as Map);
      _groupStore.members = {
        for (final e in raw.entries)
          if (e.value is Map) e.key: GroupMemberRealism.fromJson(Map<String, dynamic>.from(e.value as Map)),
      };
      await _h.rekeyGroupStores();
    }
  }
}

Map<String, dynamic> _headRealismState(Map<String, dynamic> head) => <String, dynamic>{
  if (head['affection_score'] != null) 'affectionScore': head['affection_score'],
  if (head['long_term_score'] != null) 'longTermScore': head['long_term_score'],
  if (head['trust_level'] != null) 'trustLevel': head['trust_level'],
  if (head['trust_repair_pending'] != null)
    'pendingTrustRepair': head['trust_repair_pending'],
  if (head['long_term_trust_score'] != null)
    'longTermTrust': head['long_term_trust_score'],
  if (head['turns_since_trust_check'] != null)
    'turnsSinceTrustCheck': head['turns_since_trust_check'],
  if (head['turns_since_trust_decay_check'] != null)
    'turnsSinceTrustDecayCheck': head['turns_since_trust_decay_check'],
  if (head['turns_since_trust_change'] != null)
    'turnsSinceTrustChange': head['turns_since_trust_change'],
  if (head['trust_cap_level'] != null) 'trustCapLevel': head['trust_cap_level'],
  if (head['trust_breach_level'] != null)
    'trustBreachLevel': head['trust_breach_level'],
  if (head['turns_since_trust_breach'] != null)
    'turnsSinceTrustBreach': head['turns_since_trust_breach'],
  if (head['trust_cap_hostility'] != null)
    'trustCapHostility': head['trust_cap_hostility'],
  if (head['relationship_tier'] != null)
    'relationshipTier': head['relationship_tier'],
  if (head['long_term_tier'] != null) 'longTermTier': head['long_term_tier'],
  if (head['turns_since_long_term_check'] != null) 'turnsSinceLongTermCheck': head['turns_since_long_term_check'],
  if (head['short_term_deltas_summary'] != null) 'shortTermDeltasSummary': head['short_term_deltas_summary'],
  if (head['turnsSinceDecayCheck'] != null) 'turnsSinceDecayCheck': head['turnsSinceDecayCheck'],
  if (head['interCharacterRelationships'] is Map) 'interCharacterRelationships': head['interCharacterRelationships'],
  if (head['character_emotion'] != null) 'characterEmotion': head['character_emotion'],
  if (head['emotion_intensity'] != null) 'emotionIntensity': head['emotion_intensity'],
  if (head['emotion_cause'] != null) 'emotionCause': head['emotion_cause'],
  if (head['inner_life'] != null) 'innerLife': head['inner_life'],
  if (head['emotion_held_turns'] != null) 'emotionHeldTurns': head['emotion_held_turns'],
  if (head['active_fixation'] != null) 'activeFixation': head['active_fixation'],
  if (head['fixation_lifespan'] != null) 'fixationLifespan': head['fixation_lifespan'],
  if (head['spatial_stance'] != null) 'spatialStance': head['spatial_stance'],
  if (head['arousal_level'] != null) 'arousalLevel': head['arousal_level'],
  if (head['heat_level'] != null) 'heatLevel': head['heat_level'],
  if (head['refractory_minutes_remaining'] != null) RefractoryKeys.minutes: head['refractory_minutes_remaining'],
  if (head['refractory_minutes_total'] != null) RefractoryKeys.total: head['refractory_minutes_total'],
  if (head['refractory_opened'] != null) RefractoryKeys.opened: head['refractory_opened'],
  if (head['refractory_soft'] != null) RefractoryKeys.soft: head['refractory_soft'],
  if (head['refractory_peaks'] != null) RefractoryKeys.peaks: head['refractory_peaks'],
  if (head['refractory_tail_minutes'] != null)
    RefractoryKeys.tail: {
      RefractoryKeys.minutes: head['refractory_tail_minutes'],
      RefractoryKeys.total: head['refractory_tail_total'] ?? head['refractory_tail_minutes'],
    },
  if (head['cooldown_turns_remaining'] != null) RefractoryKeys.legacyTurns: head['cooldown_turns_remaining'],
  if (head['cooldown_turns_total'] != null) RefractoryKeys.legacyTotal: head['cooldown_turns_total'],
  if (head['time_of_day'] != null) 'timeOfDay': head['time_of_day'],
  if (head['day_count'] != null) 'dayCount': head['day_count'],
  if (head['start_day_of_week'] != null) 'startDayOfWeek': head['start_day_of_week'],
  if (head['story_clock'] != null) 'storyClock': head['story_clock'],
  if (head['story_start_date'] != null) 'storyStartDate': head['story_start_date'],
  if (head['pockets'] is Map) 'pockets': head['pockets'],
  if (head['needs_vector'] is Map)
    'needs': {'vector': Map<String, int>.from((head['needs_vector'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toInt())))},
};
