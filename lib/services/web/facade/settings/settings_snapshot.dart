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

import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings_backend_names.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings_reasoning.dart';
import 'package:front_porch_ai/services/web/facade/settings/settings_theme.dart';
import 'package:front_porch_ai/services/web/facade/settings_worker.dart';

class SettingsSnapshot {
  SettingsSnapshot(this._storage, this._llm, this._reasoning, {this.update});

  final StorageService _storage;
  final LLMProvider _llm;
  final SettingsReasoning _reasoning;

  final UpdateService? update;

  String _loadedModel() {
    final b = _storage.backendSettings;
    if (_llm.isLocal) {
      final path = b.lastUsedModelPath;
      return (path != null && path.isNotEmpty)
          ? p.basename(path)
          : 'No model loaded';
    }
    return b.remoteModelName.isNotEmpty ? b.remoteModelName : 'Not set';
  }

  Map<String, dynamic> build() {
    _reasoning.seedCatalog();
    _reasoning.kickRemoteEffortProbe();
    final g = _storage.generationSettings;
    final b = _storage.backendSettings;
    return {
      'backend': backendWireName(_llm.activeBackend),
      'backends': kWebSettingsBackends,
      'isLocal': _llm.isLocal,
      'loadedModel': _loadedModel(),
      'remoteApiUrl': b.remoteApiUrl,
      'remoteModelName': b.remoteModelName,
      'hasApiKey': b.remoteApiKey.isNotEmpty,
      'hasHfToken': _storage.backendSettings.hf.hasToken,
      'remoteApiUrlsWithKeys': b.remoteApiUrlsWithKeys,
      'remoteApiModels': b.rememberedRemoteModels,
      'omlxAvailable': Platform.isMacOS,
      'remoteConfigured': _llm.openRouterService.isConfigured,
      'remoteReachability': _llm.openRouterService.reachability.name,
      'contextSize': b.contextSize,
      'contextFloor': kKoboldContextFloor,
      'koboldIdleUnloadMinutes': b.idleUnloadMinutes,
      'koboldIdleUnloadChoices': kKoboldIdleUnloadChoices,
      'koboldKeepRecentChats': b.keepRecentChats,
      'koboldKeepRecentChoices': kKoboldKeepRecentChoices,
      'reasoningEnabled': b.reasoningEnabled,
      'reasoningEffort': b.reasoningEffort,
      'reasoningMandatory': reasoningEffortIsMandatory(_reasoning.modelKey),
      'reasoningEfforts': reasoningEffortChipsFor(_reasoning.modelKey),
      'reasoningLocalSupport': _reasoning.thinkingSupportName,
      'samplerKnobs': [
        for (final k in samplerKnobsFor(
          _llm.activeBackend,
          remoteApiUrl: b.remoteApiUrl,
        ))
          k.name,
      ],
      'generation': {
        'temperature': g.temperature,
        'minP': g.minP,
        'topP': g.topP,
        'topK': g.topK,
        'dryMultiplier': g.dryMultiplier,
        'repeatPenalty': g.repeatPenalty,
        'repeatPenaltyTokens': g.repeatPenaltyTokens,
        'xtcThreshold': g.xtcThreshold,
        'xtcProbability': g.xtcProbability,
        'maxLength': g.maxLength,
        'minLength': g.minLength,
        'dynamicTempEnabled': g.dynamicTempEnabled,
        'dynamicTempRange': g.dynamicTempRange,
        'dynamicResponses': g.dynamicResponses,
        'dynamicResponseInterval': g.dynamicResponseInterval,
        'dynamicResponseMaxMessages': g.dynamicResponseMaxMessages,
        'dynamicResponsePacePeriods': g.dynamicResponsePacePeriods,
        'outputSanitizerEnabled': g.outputSanitizerEnabled,
        'sanitiseExistingHistory': g.sanitiseExistingHistory,
        'outputSanitizerRules': [
          for (final r in g.outputSanitizerRules) r.toJson(),
        ],
        'stopSequences': g.stopSequences,
      },
      'systemPrompt': g.systemPrompt,
      'additionalSystemPrompt': g.additionalSystemPrompt,
      'groupSystemPrompt': g.groupSystemPrompt,
      'builtInGroupSystemPrompt': defaultGroupSystemPrompt,
      'systemPromptName': _storage.presetSettings.oneToOneSlotName,
      'groupSystemPromptName': _storage.presetSettings.groupSlotName,
      'savedPrompts': userSavedPrompts(_storage.presetSettings.savedPrompts),
      'builtInSystemPrompts': [for (final b in kOneToOneBuiltIns) b.toJson()],
      'additionalPostHistoryInstructions': g.additionalPostHistoryInstructions,
      'bannedPhrases': _storage.realismSettings.bannedPhrases,
      'realism': {
        'ambitionsEnabled': _storage.realismSettings.ambitionsEnabled,
        'plannerEnabled': _storage.realismSettings.plannerEnabled,
        'promiseLedgerEnabled': _storage.realismSettings.promiseLedgerEnabled,
        'realismDefaultWritable': true,
        'nsfwCooldownDefault': _storage.realismSettings.nsfwCooldownDefault,
        'needsSimDefault': _storage.realismSettings.needsSimDefault,
        'timeSkipBridgeEnabled': _storage.realismSettings.timeSkipBridgeEnabled,
        'chatSlopCheck': _storage.realismSettings.chatSlopCheck,
        'passageOfTimeDefault': _storage.realismSettings.passageOfTimeDefault,
        'standaloneClockEnabled':
            _storage.realismSettings.standaloneClockEnabled,
        'objectivesEnabled': _storage.realismSettings.objectivesEnabled,
        'pocketsEnabled': _storage.realismSettings.pocketsEnabled,
        'standingMoodEnabled': _storage.realismSettings.standingMoodEnabled,
        'showInnerFeelings': _storage.realismSettings.showInnerFeelings,
        'innerLifeEnabled': _storage.realismSettings.innerLifeEnabled,
        'pocketTransfersEnabled':
            _storage.realismSettings.pocketTransfersEnabled,
        'intimateAgencyEnabled': _storage.realismSettings.intimateAgencyEnabled,
        'classicLustEnabled': _storage.realismSettings.classicLustEnabled,
        'classicTrustEnabled': _storage.realismSettings.classicTrustEnabled,
        'chaosModeDefault': _storage.realismSettings.chaosModeDefault,
        'chaosFrequency': _storage.realismSettings.chaosFrequency.name,
        'webSearchDefault': _storage.webSearchSettings.webSearchDefault,
        'hasSearchApiKey': _storage.webSearchSettings.hasApiKey,
        'wikiBaseUrl': _storage.webSearchSettings.wikiBaseUrl,
        'wikiSavedUrls': _storage.webSearchSettings.savedWikiUrls,
        'sceneGuestDetectionEnabled':
            _storage.realismSettings.sceneGuestDetectionEnabled,
        'sceneSuggestionsEnabled':
            _storage.realismSettings.sceneSuggestionsEnabled,
        'adultThemesEnabled': _storage.realismSettings.adultThemesEnabled,
        'weatherEnabled': _storage.realismSettings.weatherEnabled,
        'weatherFahrenheit': _storage.realismSettings.weatherFahrenheit,
        'dreamsEnabled': _storage.realismSettings.dreamsEnabled,
        'absenceBannerEnabled': _storage.realismSettings.absenceBannerEnabled,
        'userMessagesOnRight': _storage.realismSettings.userMessagesOnRight,
        'absenceAckEnabled': _storage.realismSettings.absenceAckEnabled,
        'absenceThresholdHours': _storage.realismSettings.absenceThresholdHours,
        'journalEnabled': _storage.memorySettings.journalEnabled,
        'groupPresenceContextEnabled':
            _storage.memorySettings.groupPresenceContextEnabled,
        'characterEvolutionEnabled':
            _storage.memorySettings.characterEvolutionEnabled,
        'boonsBogiesEnabled': _storage.memorySettings.boonsBogiesEnabled,
        'bogeyRollsEnabled': _storage.memorySettings.bogeyRollsEnabled,
        'milestonePopupsEnabled':
            _storage.memorySettings.milestonePopupsEnabled,
        'realismDefault': _storage.realismSettings.realismDefault,
        'realismAllowed': _storage.realismSettings.realismAllowed,
        'preferTextEvals': _storage.realismSettings.preferTextEvals,
      },
      'spellCheckLanguage': _storage.spellCheckLanguage,
      'evaluationMinimized': _storage.uiSettings.evaluationMinimized,
      'followStreamingReplies': _storage.uiSettings.followStreamingReplies,
      'displayBufferEnabled': _storage.uiSettings.displayBufferEnabled,
      'targetDisplayTps': _storage.uiSettings.targetDisplayTps,
      'bufferDurationSeconds': _storage.uiSettings.bufferDurationSeconds,
      'theme': webThemeWire(_storage.appearance),
      'appearance': appearanceWire(_storage.appearance, _storage.uiSettings),
      if (update != null) 'autoCheckForUpdates': update!.autoCheckEnabled,
      'ambientScene': _storage.appearance.ambientScene.key,
      'pauseEffectsWhileGenerating':
          _storage.appearance.pauseEffectsWhileGenerating,
      'sceneSound': _storage.appearance.sceneSound,
      'sceneSoundVolume': _storage.appearance.sceneSoundVolume,
      'moodOnCharacter': _storage.appearance.moodOnCharacter.key,
      'moodDrama': _storage.appearance.moodDrama,
      'bubbleOpacity': _storage.uiSettings.bubbleOpacity,
      'sidebarOrder': _storage.uiSettings.sidebarOrder,
      'sidebarLeafOrder': _storage.uiSettings.sidebarLeafOrder,
      'webSidebarOrder': _storage.uiSettings.webSidebarOrder,
      'webSidebarToolsOrder': _storage.uiSettings.webSidebarToolsOrder,
      'sidebarLayoutLocked': _storage.uiSettings.sidebarLayoutLocked,
      ...readWorkerSettings(_storage, _llm),
    };
  }
}
