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

import '../../dialogs/desktop_voice_selection.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/models/zonos_accent.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

class CreateCharacterDraft {
  CreateCharacterDraft() {
    for (final c in allControllers) {
      c.addListener(updateTokenEstimate);
    }
    _blank = fingerprint();
  }

  CardMode cardMode = CardMode.character;
  bool get isBot => cardMode == CardMode.bot;
  bool get isScenario => cardMode == CardMode.scenario;
  final behaviorController = TextEditingController();
  ScenarioCast voiceCast = const ScenarioCast();
  String ttsVoice = '';
  bool changingVoice = false;
  DesktopVoiceSelection? pendingVoice;
  bool pendingVoiceRestored = false;
  bool useRecoveredVoice = false;

  DesktopVoiceSelection? get voiceForSave => pendingVoiceRestored && !useRecoveredVoice ? null : pendingVoice;

  void replacePendingVoice(DesktopVoiceSelection? selection, {bool restored = false, bool alreadyReleased = false}) {
    if (!alreadyReleased) pendingVoice?.discard();
    pendingVoice = selection;
    pendingVoiceRestored = restored;
    useRecoveredVoice = false;
  }

  ZonosAccent? zonosAccent;
  final facilitationController = TextEditingController(text: defaultScenarioFacilitationRules);

  late String _blank;

  bool get hasContent => fingerprint() != _blank;

  String fingerprint() => jsonEncode([
    cardMode.name,
    ttsVoice,
    voiceCast.toJson(),
    if (voiceForSave?.choice case final choice?) [choice.draft, choice.take, choice.name] else null,
    encodeZonosAccent(zonosAccent),
    for (final c in allControllers) c.text,
    [for (final s in altGreetingSeeds) s?.toJson()],
    [for (final e in lorebookEntries) e.toJson()],
    tags,
    realismEnabled,
    realismTimeOfDay,
    realismDayCount,
    realismStoryStartDate,
    realismStoryStartTime,
    realismShortTermBond,
    realismLongTermBond,
    realismTrustLevel,
    realismEmotion,
    realismEmotionIntensity,
    realismNsfwCooldown,
    realismChaosMode,
    realismAfterglow,
    realismNeedsSim,
    realismPocketsEnabled,
    realismEnjoysLowHygiene,
    realismAmbitions,
    realismTraitKit,
    realismBoonsBogiesChoice,
    realismPlanLines,
    realismOccupation,
    realismOccupationBrief,
    realismBirthday,
    realismHours,
    realismWorkDays,
    realismLikes,
    realismDislikes,
    realismIntimateInto,
    realismIntimateNotInto,
    realismRecovery.toJson(),
    realismWorn,
    realismCarrying,
    realismVerificationEnabled,
    realismVerificationMaxReprocesses,
    realismVerificationStrictness,
    realismNeedsDirectorAuthority,
    needsBaselineHunger,
    needsBaselineBladder,
    needsBaselineEnergy,
    needsBaselineSocial,
    needsBaselineFun,
    needsBaselineHygiene,
    needsBaselineComfort,
    needsPace,
    needsOff,
  ]);

  bool _disposed = false;

  final nameController = TextEditingController();
  final List<String> tags = [];
  final tagController = TextEditingController();

  final descriptionController = StyledTextController(preset: StyledTextPreset.macros);
  final personalityController = StyledTextController(preset: StyledTextPreset.macros);
  final scenarioController = StyledTextController(preset: StyledTextPreset.macros);
  final systemPromptController = StyledTextController(preset: StyledTextPreset.macros);
  final postHistoryController = StyledTextController(preset: StyledTextPreset.macros);

  final firstMessageController = StyledTextController(preset: StyledTextPreset.prose);
  final exampleDialogueController = StyledTextController(preset: StyledTextPreset.prose);
  final List<StyledTextController> altGreetingControllers = [];
  final List<GreetingRealismSeed?> altGreetingSeeds = [];

  final List<LorebookEntry> lorebookEntries = [];

  bool realismEnabled = false;
  String realismTimeOfDay = 'morning';
  int realismDayCount = 1;
  String? realismStoryStartDate;
  String? realismStoryStartTime;
  int realismShortTermBond = 0;
  int realismLongTermBond = 0;
  int realismTrustLevel = 0;
  String realismEmotion = '';
  String realismEmotionIntensity = 'mild';
  bool realismNsfwCooldown = false;
  bool realismChaosMode = false;

  bool realismAfterglow = true;
  bool realismNeedsSim = true;
  bool realismPocketsEnabled = true;
  bool realismEnjoysLowHygiene = false;

  List<String> realismAmbitions = const [];

  List<TraitKitEntry> realismTraitKit = const [];

  bool? realismBoonsBogiesChoice;
  List<String> realismPlanLines = const [];
  String realismOccupation = '';
  String realismOccupationBrief = '';
  String realismBirthday = '';
  String realismHours = '';
  List<int>? realismWorkDays;
  List<String> realismLikes = const [];
  List<String> realismDislikes = const [];
  List<String> realismIntimateInto = const [];
  List<String> realismIntimateNotInto = const [];

  RecoveryProfile realismRecovery = const RecoveryProfile();

  List<String> realismWorn = const [];
  List<String> realismCarrying = const [];
  bool realismVerificationEnabled = false;
  int realismVerificationMaxReprocesses = 1;
  int realismVerificationStrictness = 3;
  bool realismNeedsDirectorAuthority = false;

  int needsBaselineHunger = 80;
  int needsBaselineBladder = 80;
  int needsBaselineEnergy = 80;
  int needsBaselineSocial = 80;
  int needsBaselineFun = 80;
  int needsBaselineHygiene = 80;
  int needsBaselineComfort = 80;
  String needsPace = 'normal';
  List<String> needsOff = const [];

  String? portraitSourcePath;

  void applyPersonaSeed(PersonaCharacterSeed seed) {
    nameController.text = seed.name;
    descriptionController.text = seed.description;
    personalityController.text = seed.personality;
    realismBirthday = seed.birthday;
    portraitSourcePath = seed.portraitPath;
    updateTokenEstimate();
    _blank = fingerprint();
  }

  final ValueNotifier<int> tokenNotifier = ValueNotifier<int>(0);

  List<TextEditingController> get allControllers => [
    nameController,
    descriptionController,
    personalityController,
    scenarioController,
    behaviorController,
    facilitationController,
    systemPromptController,
    postHistoryController,
    firstMessageController,
    exampleDialogueController,
    ...altGreetingControllers,
  ];

  void updateTokenEstimate() {
    int total = 0;
    for (final c in allControllers) {
      final value = identical(c, behaviorController)
          ? (isBot ? limitBotInstructions(c.text) : '')
          : identical(c, facilitationController)
          ? (isScenario ? limitScenarioRules(c.text) : '')
          : c.text;
      total += (value.length / 4).ceil();
    }
    for (final entry in lorebookEntries) {
      total += ((entry.name.length + entry.key.length + entry.content.length) / 4).ceil();
    }
    if (!_disposed) {
      tokenNotifier.value = total;
    }
  }

  void addAltGreeting() {
    final ctrl = StyledTextController(preset: StyledTextPreset.prose);
    ctrl.addListener(updateTokenEstimate);
    altGreetingControllers.add(ctrl);
    altGreetingSeeds.add(null);
  }

  void removeAltGreeting(int idx) {
    altGreetingControllers[idx].dispose();
    altGreetingControllers.removeAt(idx);
    if (idx < altGreetingSeeds.length) {
      altGreetingSeeds.removeAt(idx);
    }
  }

  GreetingRealismSeed? altGreetingSeedAt(int idx) => idx < altGreetingSeeds.length ? altGreetingSeeds[idx] : null;

  void setAltGreetingSeed(int idx, GreetingRealismSeed? next) {
    while (altGreetingSeeds.length <= idx) {
      altGreetingSeeds.add(null);
    }
    altGreetingSeeds[idx] = next;
  }

  void reset() {
    nameController.clear();
    descriptionController.clear();
    personalityController.clear();
    scenarioController.clear();
    behaviorController.clear();
    facilitationController.text = defaultScenarioFacilitationRules;
    cardMode = CardMode.character;
    voiceCast = const ScenarioCast();
    ttsVoice = '';
    if (!pendingVoiceRestored) replacePendingVoice(null);
    useRecoveredVoice = false;
    zonosAccent = null;
    firstMessageController.clear();
    exampleDialogueController.clear();
    systemPromptController.clear();
    postHistoryController.clear();
    for (final c in altGreetingControllers) {
      c.dispose();
    }
    altGreetingControllers.clear();
    altGreetingSeeds.clear();
    lorebookEntries.clear();
    tags.clear();
    realismEnabled = false;
    realismTimeOfDay = 'morning';
    realismDayCount = 1;
    realismStoryStartDate = null;
    realismStoryStartTime = null;
    realismShortTermBond = 0;
    realismLongTermBond = 0;
    realismTrustLevel = 0;
    realismEmotion = '';
    realismEmotionIntensity = 'mild';
    realismNsfwCooldown = false;
    realismChaosMode = false;
    realismAfterglow = true;
    realismNeedsSim = true;
    realismPocketsEnabled = true;
    realismEnjoysLowHygiene = false;
    realismAmbitions = const [];
    realismTraitKit = const [];
    realismBoonsBogiesChoice = null;
    realismPlanLines = const [];
    realismOccupation = '';
    realismOccupationBrief = '';
    realismBirthday = '';
    realismHours = '';
    realismWorkDays = null;
    realismLikes = const [];
    realismDislikes = const [];
    realismIntimateInto = const [];
    realismIntimateNotInto = const [];
    realismRecovery = const RecoveryProfile();
    realismWorn = const [];
    realismCarrying = const [];
    realismVerificationEnabled = false;
    realismVerificationMaxReprocesses = 1;
    realismVerificationStrictness = 3;
    realismNeedsDirectorAuthority = false;
    needsBaselineHunger = 80;
    needsBaselineBladder = 80;
    needsBaselineEnergy = 80;
    needsBaselineSocial = 80;
    needsBaselineFun = 80;
    needsBaselineHygiene = 80;
    needsBaselineComfort = 80;
    needsPace = 'normal';
    needsOff = const [];
    portraitSourcePath = null;
    tokenNotifier.value = 0;
  }

  void dispose() {
    if (!pendingVoiceRestored) pendingVoice?.discard();
    pendingVoice = null;
    _disposed = true;
    nameController.dispose();
    tagController.dispose();
    descriptionController.dispose();
    personalityController.dispose();
    scenarioController.dispose();
    behaviorController.dispose();
    facilitationController.dispose();
    systemPromptController.dispose();
    postHistoryController.dispose();
    firstMessageController.dispose();
    exampleDialogueController.dispose();
    for (final c in altGreetingControllers) {
      c.dispose();
    }
    tokenNotifier.dispose();
  }
}
