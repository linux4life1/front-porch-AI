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

import 'package:front_porch_ai/database/database.dart' show Objective;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/web/facade/chat_realism_read.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_context.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_chaos.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_growth.dart';
import 'package:front_porch_ai/services/web/facade/chat_tools/chat_tools_scene.dart';
import 'package:front_porch_ai/utils/character_id.dart';

class ChatToolsSnapshot {
  ChatToolsSnapshot(this._ctx, this._scene);

  final ChatToolsContext _ctx;
  final ChatToolsScene _scene;
  ChatService get _chat => _ctx.chat;
  StorageService get _storage => _ctx.storage;

  Map<String, dynamic> build({String? participantId}) {
    final chaos = _chat.chaosModeService;
    final nsfw = _chat.nsfwService;
    final time = _chat.timeService;
    final rs = _storage.realismSettings;
    final mem = _storage.memorySettings;
    final clockRunning = StoryClock.isRunning(passageOfTimeEnabled: rs.passageOfTimeDefault);
    final weather = _chat.currentWeather;
    final focused = _ctx.focusedParticipant(participantId);
    final owner = _ctx.growthOwner(participantId);
    final focusedCard = owner?.card ?? _chat.activeCharacter;
    final ownerIsLite = owner?.isLite ?? false;
    final ownerMember = _chat.isGroupMode && owner != null && owner.realismEnabled ? owner.card : null;
    final switchOwner = _chat.isGroupMode && owner != null && !owner.isLite ? owner.card : null;
    final switchId = switchOwner == null ? '' : _chat.characterIdFor(switchOwner);
    final ringsOwnerId = switchOwner != null
        ? _chat.characterIdFor(switchOwner)
        : (_chat.activeCharacter == null ? '' : _chat.characterIdFor(_chat.activeCharacter!));
    final afterglowRuns = _chat.isGroupMode
        ? ownerMember != null && _chat.afterglowRunsFor(ownerMember)
        : nsfw.nsfwCooldownEnabled;
    final memberArousal = ownerMember == null || !afterglowRuns ? 0 : _chat.getArousalForGroupCharacter(ownerMember);
    final memberRefractory = ownerMember == null || !afterglowRuns
        ? null
        : _chat.getRefractoryForGroupCharacter(ownerMember);
    final shownArousal = !afterglowRuns
        ? 0
        : _chat.isGroupMode
        ? memberArousal
        : nsfw.arousalLevel;
    final bbAllowed = mem.characterEvolutionEnabled && mem.boonsBogiesEnabled;
    return {
      'wikiBaseUrl': _chat.wikiBaseUrl,
      'wikiSavedUrls': _storage.webSearchSettings.savedWikiUrls,
      'realismEnabled': switchOwner == null ? _chat.realismEnabled : _chat.realismEnabledFor(switchId),
      'realismAllowed': rs.realismAllowed,
      'realismSwitch': _chat.realismSwitchFor(switchId),
      'needsEnabled': _chat.needsSwitchFor(switchId),
      'boonsBogiesEnabled': _chat.bbSwitchFor(switchId),
      'boonsBogiesRings': bbRingsJson(_chat, ringsOwnerId, allowed: bbAllowed),
      'boonsBogiesBogeyCap': BoonsBogies.kMaxActiveBogies,
      'boonsBogiesAllowed': bbAllowed,
      'memberId': switchOwner == null ? null : groupMemberStoreId(switchOwner),
      'needsAllowed': rs.needsSimDefault,
      'pocketsSwitch': focusedCard == null || _ctx.isGuestFocus(focused)
          ? null
          : _chat.pocketsSwitchFor(_chat.characterIdFor(focusedCard)),
      'pocketsAllowed': rs.pocketsEnabled,
      'pocketsName': focusedCard == null || _ctx.isGuestFocus(focused) ? null : focusedCard.name,
      'pocketsMemberId': focusedCard == null || !_chat.isGroupMode || _ctx.isGuestFocus(focused)
          ? null
          : groupMemberStoreId(focusedCard),
      'realismOneShotEval': rs.realismOneShotEval,
      'realismOneShotMode': rs.oneShotMode.name,
      'focusedId': focused?.id,
      'memory': {
        'ragEnabled': _chat.isGroupMode ? _chat.groupRagEnabled : mem.ragEnabled,
        'ragScope': _chat.isGroupMode ? 'group' : 'global',
        'ragGlobalEnabled': mem.ragEnabled,
        'ragRetrievalCount': _chat.isGroupMode ? _chat.groupRetrievalCount : mem.ragRetrievalCount,
        'ragWindowSize': mem.ragWindowSize,
        'lastRagReceipt': _chat.lastRagReceipt,
        'embedding': _chat.memoryService?.embeddingService.statusSnapshot,
        'journalEnabled': mem.journalEnabled,
        'journalInterval': mem.journalInterval,
        'journalReviewFirst': mem.journalReviewFirst,
        'importLlmertaPorchMemories': mem.importLlmertaPorchMemories,
        'growthEnabled': mem.characterEvolutionEnabled,
        'growthInterval': mem.growthInterval,
        'growthReviewFirst': mem.growthReviewFirst,
        'boonsBogiesEnabled': mem.boonsBogiesEnabled,
        'bogeyRollsEnabled': mem.bogeyRollsEnabled,
        'milestonePopupsEnabled': mem.milestonePopupsEnabled,
      },
      'summary': {
        'text': _chat.summary,
        'paused': _chat.summaryPaused,
        'isGenerating': _chat.isSummaryGenerating,
        'lastIndex': _chat.summaryLastIndex,
      },
      'chaos': chaosBlock(_chat, chaos, switchOwner: switchOwner, switchId: switchId),
      'nsfw': {
        'cooldownEnabled': afterglowRuns,
        'afterglowAllowed': rs.afterglowEnabled,
        'afterglowSwitch': _chat.afterglowSwitchFor(switchId),
        if (_chat.isGroupMode)
          'members': [
            for (final c in _chat.groupCharacters)
              {
                'id': groupMemberStoreId(c),
                'name': c.name,
                'afterglow': _chat.afterglowSwitchFor(_chat.characterIdFor(c)),
              },
          ],
        'refractoryMinutesRemaining': !afterglowRuns
            ? 0
            : _chat.isGroupMode
            ? memberRefractory?.minutes ?? 0
            : nsfw.refractoryMinutesRemaining,
        'refractoryClockRunning': nsfw.clockRunning,
        'refractoryLabel': !afterglowRuns
            ? ''
            : _chat.isGroupMode
            ? memberRefractory?.chip ?? ''
            : nsfw.refractoryWords.chip,
        'arousalLevel': shownArousal,
        'arousalTier': nsfw.arousalTierNameForLevel(shownArousal),
        ...ChatRealismRead.heatFields(_chat, ownerMember, runs: afterglowRuns),
      },
      'ambitions': focusedCard == null || ownerIsLite || !_chat.objectivesActive
          ? const []
          : () {
              final steps = AmbitionService.activeStepsFrom(_chat.getObjectivesForGroupCharacter(focusedCard));
              return [
                for (final a in _chat.ambitionsFor(focusedCard))
                  {
                    'text': a.text,
                    'progress': a.progress,
                    'stage': AmbitionService.stageWord(a.progress),
                    'step': steps[a.text],
                  },
              ];
            }(),
      'pockets':
          focusedCard == null ||
              !_chat.pocketsEnabledFor(_chat.characterIdFor(focusedCard)) ||
              _ctx.isGuestFocus(focused)
          ? null
          : (_chat.pocketsFor(_chat.characterIdFor(focusedCard)) ?? Pockets()).toJsonOn(_chat.storyDayCount),
      'time': {
        'timeOfDay': time.timeOfDay,
        'dayCount': time.dayCount,
        'weekday': time.narrativeWeekday,
        'passageEnabled': rs.passageOfTimeDefault,
        'clockRunning': clockRunning,
        'weather': weather == null
            ? null
            : {
                'condition': weather.condition.name,
                'temp': weather.temp.name,
                'season': seasonDisplayName(weather.season, _chat.activeChatBiome.seasonLabels),
                'label': switch (_chat.currentSegmentWeather) {
                  final seg? => skinnedChipLabel(seg, _chat.activeChatBiome, fahrenheit: rs.weatherFahrenheit),
                  null => WeatherEngine.label(weather),
                },
                'emoji': switch (_chat.currentSegmentWeather) {
                  final seg? => skinnedEmoji(_chat.activeChatBiome, seg.condition),
                  null => skinnedEmoji(_chat.activeChatBiome, weather.condition),
                },
                'segment': _chat.currentSegmentWeather?.segment.name,
                'segmentCondition': _chat.currentSegmentWeather?.condition.name,
                'tempC': _chat.currentSegmentWeather?.tempC,
                'tempF': switch (_chat.currentSegmentWeather?.tempC) {
                  null => null,
                  final c => WeatherSegments.tempF(c),
                },
                'unit': rs.weatherFahrenheit ? 'f' : 'c',
                'dayLabel': WeatherEngine.label(weather),
                'tomorrow': switch (_chat.upcomingWeather) {
                  null => null,
                  final n => {
                    'condition': n.condition.name,
                    'temp': n.temp.name,
                    'season': seasonDisplayName(n.season, _chat.activeChatBiome.seasonLabels),
                    'label': WeatherEngine.label(n),
                    'emoji': WeatherEngine.emoji(n.condition),
                  },
                },
              },
        'clock': time.displayClock,
        'date': time.displayShortDate,
        'dateLong': time.displayDate,
        'storyClock': time.storyClockIso,
        'storyStartDate': time.storyStartDateIso,
        'presence': _scene.presenceWord(),
        'todaySentence': _chat.todaySentence,
      },
      'objectives': _objectivesBlock(ownerIsLite ? null : focusedCard),
      'group': _groupBlock(),
      'groupDynamics': _groupDynamicsBlock(owner),
    };
  }

  Map<String, dynamic>? _groupDynamicsBlock(ChatParticipant? owner) {
    if (!_chat.isGroupMode ||
        owner == null ||
        owner.isLite ||
        !_chat.realismEnabledFor(_chat.characterIdFor(owner.card))) {
      return null;
    }
    final dynamics = GroupDynamics.of(
      focused: owner.card,
      roster: _chat.groupCharacters,
      relationships: _chat.getRealismStateForGroupCharacter(owner.card)?['relationships'] as Map<String, dynamic>?,
      idOf: _chat.characterIdFor,
    );
    return {
      'member': owner.name,
      'tracked': dynamics.tracked,
      'feelings': [
        for (final f in dynamics.feelings)
          {'id': f.memberId, 'name': f.name, 'score': f.score, 'tier': f.tierName, 'percent': f.progress},
      ],
    };
  }

  Map<String, dynamic> _objectivesBlock(CharacterCard? card) {
    if (card == null) {
      return {
        'primary': null,
        'secondary': const [],
        'isChecking': _chat.isCheckingCompletion,
        'enabled': _chat.objectivesActive,
      };
    }
    Objective? primary;
    final secondary = <Objective>[];
    for (final o in _chat.getObjectivesForGroupCharacter(card)) {
      if (o.isPrimary && primary == null) {
        primary = o;
      } else {
        secondary.add(o);
      }
    }
    final tally = _chat.objectiveTally;
    return {
      'enabled': _chat.objectivesActive,
      'primary': _objJson(primary),
      'secondary': secondary.map(_objJson).whereType<Map>().toList(),
      'isChecking': _chat.isCheckingCompletion,
      'tally': tally.charId == _chat.characterIdFor(card) ? tally.label : '',
    };
  }

  Map<String, dynamic>? _groupBlock() {
    final g = _chat.activeGroup;
    if (g == null) return null;
    return {
      'name': g.name,
      'turnOrder': g.turnOrder.name,
      'directorMode': _chat.observerMode,
      'systemPrompt': g.systemPrompt,
      'scenario': g.scenario,
      'firstMessage': g.firstMessage,
      'alternateGreetings': g.alternateGreetings,
      'greetingSeeds': [for (final s in g.greetingSeeds) s?.toFields()],
      'members': _chat.cast
          .map(
            (p) => {
              'id': p.id,
              'name': p.name,
              'prompt': g.characterSystemPrompts[p.id] ?? '',
              if (!p.isSceneGuest) ...{
                'dbId': p.card.dbId,
                'afterglowRuns': _chat.afterglowRunsFor(p.card),
                'recovery': (p.card.frontPorchExtensions?.recovery ?? RecoveryProfile.auto).toFields(),
                'sex': p.card.frontPorchExtensions?.sex ?? '',
              },
            },
          )
          .toList(),
    };
  }

  Map<String, dynamic>? _objJson(Objective? o) {
    if (o == null) return null;
    final tasks = _chat.tasksForObjective(o);
    return {
      'id': o.id,
      'objective': o.objective,
      'isPrimary': o.isPrimary,
      'checkFrequency': o.checkFrequency,
      'tasks': tasks,
      'completedCount': completedQuestTaskCount(tasks),
      'countableCount': countableQuestTaskCount(tasks),
      'servedAmbition': o.servedAmbition,
      'dormant': objectiveIsDormant(o),
      'origin': objectiveOrigin(o),
    };
  }
}
