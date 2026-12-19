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

import 'package:front_porch_ai/models/zonos_accent.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart' show Pockets;
import 'package:front_porch_ai/services/world_repository.dart';
import 'package:front_porch_ai/services/world_store/world_store.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';

class EditCharacterDraft {
  final TextEditingController nameController;
  final TextEditingController titleController;
  final StyledTextController descriptionController;
  final StyledTextController personalityController;
  final StyledTextController scenarioController;
  final TextEditingController behaviorController;
  final TextEditingController facilitationController;
  CardMode cardMode;
  bool keepBot = true;
  bool keepScenario = true;
  bool get isBot => cardMode == CardMode.bot;
  bool get isScenario => cardMode == CardMode.scenario;
  final StyledTextController firstMessageController;
  final StyledTextController mesExampleController;
  final StyledTextController systemPromptController;
  final StyledTextController postHistoryController;

  List<LorebookEntry> loreEntries = [];

  GroupWorldChoice worldChoice = const GroupWorldChoice();

  GroupWorldChoice worldsAsLoaded = const GroupWorldChoice();

  List<String> initialWorldNames = const [];
  List<String>? initialLoreWorldNames;
  List<StyledTextController> altGreetingControllers = [];
  List<GreetingRealismSeed?> altGreetingSeeds = [];
  List<String> tags = [];

  ScenarioCast voiceCast = const ScenarioCast();
  String ttsVoice = '';
  late String initialVoice;
  bool changingVoice = false;
  bool touchedVoice = false;
  DesktopVoiceSelection? pendingVoice;
  bool pendingVoiceRestored = false;

  void replacePendingVoice(DesktopVoiceSelection? selection, {bool restored = false, bool alreadyReleased = false}) {
    touchedVoice = true;
    if (!alreadyReleased) pendingVoice?.discard();
    pendingVoice = selection;
    pendingVoiceRestored = restored;
  }

  ZonosAccent? zonosAccent;
  bool zonosAccentChanged = false;
  final tagController = TextEditingController();

  List<String> ambitions = const [];

  List<TraitKitEntry> traitKit = const [];

  bool? boonsBogiesChoice;
  List<String> planLines = const [];
  String occupation = '';
  String occupationBrief = '';
  String hours = '';
  List<int>? workDays;
  String birthday = '';

  List<String> likes = const [];
  List<String> dislikes = const [];
  List<String> intimateInto = const [];
  List<String> intimateNotInto = const [];

  List<String> worn = const [];
  List<String> carrying = const [];
  final ValueNotifier<int> tokenNotifier = ValueNotifier<int>(0);

  bool realismEnabled = false;
  bool realismSettingsModified = false;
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
  bool realismPassageOfTime = true;
  bool realismChaosMode = false;

  bool realismAfterglow = true;

  bool realismStartsAway = false;

  String sex = '';
  RecoveryProfile recovery = const RecoveryProfile();
  bool realismNeedsSim = false;

  bool? needsSimShownForSilent;
  bool realismPocketsEnabled = true;
  bool realismEnjoysLowHygiene = false;

  String realismCurrentTask = '';
  bool realismVerificationEnabled = false;
  int realismVerificationMaxReprocesses = 1;
  int realismVerificationStrictness = 3;
  bool realismNeedsDirectorAuthority = false;
  String needsPace = 'normal';
  List<String> needsOff = const [];

  int needsBaselineHunger = 80;
  int needsBaselineBladder = 80;
  int needsBaselineEnergy = 80;
  int needsBaselineSocial = 80;
  int needsBaselineFun = 80;
  int needsBaselineHygiene = 80;
  int needsBaselineComfort = 80;

  EditCharacterDraft(CharacterCard character, {required bool Function() porchLifeNeedsDefault, WorldRepository? worlds})
    : cardMode = character.cardMode,
      behaviorController = TextEditingController(text: character.editorRulesFor(CardMode.bot)),
      facilitationController = TextEditingController(text: character.editorRulesFor(CardMode.scenario)),
      nameController = TextEditingController(text: character.name),
      titleController = TextEditingController(text: character.title),
      descriptionController = StyledTextController(text: character.description, preset: StyledTextPreset.macros),
      personalityController = StyledTextController(text: character.personality, preset: StyledTextPreset.macros),
      scenarioController = StyledTextController(text: character.scenario, preset: StyledTextPreset.macros),
      firstMessageController = StyledTextController(text: character.firstMessage, preset: StyledTextPreset.prose),
      mesExampleController = StyledTextController(text: character.mesExample, preset: StyledTextPreset.prose),
      systemPromptController = StyledTextController(text: character.systemPrompt, preset: StyledTextPreset.macros),
      postHistoryController = StyledTextController(text: character.postHistoryInstructions, preset: StyledTextPreset.macros) {
    if (character.lorebook != null) {
      loreEntries = List.from(character.lorebook!.entries);
    } else {
      character.lorebook = Lorebook(entries: []);
      loreEntries = character.lorebook!.entries;
    }

    initialWorldNames = List.from(character.worldNames);
    initialLoreWorldNames = character.loreWorldNames == null ? null : List.from(character.loreWorldNames!);
    if (worlds != null) {
      worldChoice = worldsAsLoaded = characterWorldChoiceIn(character, worlds);
    }

    altGreetingControllers = character.alternateGreetings.map((g) => StyledTextController(text: g, preset: StyledTextPreset.prose)).toList();
    altGreetingSeeds = alignGreetingSeeds(character.frontPorchExtensions?.greetingSeeds ?? const [], altGreetingControllers.length);

    tags = List.from(character.tags);
    voiceCast = character.voiceCast;
    initialVoice = ttsVoice = character.ttsVoice ?? '';
    zonosAccent = character.zonosAccent;
    zonosAccentChanged = false;

    final ext = character.frontPorchExtensions;
    if (ext != null) {
      _seedRealism(ext, porchLifeNeedsDefault);
    } else {
      realismNeedsSim = needsSimShownForSilent = porchLifeNeedsDefault();
    }
    _seedIdentity(ext);

    for (final c in [
      nameController,
      descriptionController,
      personalityController,
      scenarioController,
      behaviorController,
      facilitationController,
      firstMessageController,
      mesExampleController,
      systemPromptController,
      postHistoryController,
    ]) {
      c.addListener(updateTokenCount);
    }
    for (final c in altGreetingControllers) {
      c.addListener(updateTokenCount);
    }
    updateTokenCount();
    _start = fingerprint();
    _startWithoutDescription = fingerprint(includeDescription: false);
  }

  late final String _start;
  late final String _startWithoutDescription;

  bool get isDirty => fingerprint() != _start;
  bool get onlyDescriptionChanged => isDirty && fingerprint(includeDescription: false) == _startWithoutDescription;

  String fingerprint({bool includeDescription = true}) => jsonEncode([
    cardMode.name,
    keepBot,
    keepScenario,
    behaviorController.text,
    facilitationController.text,
    for (final c in [
      nameController,
      titleController,
      descriptionController,
      personalityController,
      scenarioController,
      facilitationController,
      firstMessageController,
      mesExampleController,
      systemPromptController,
      postHistoryController,
      ...altGreetingControllers,
    ])
      if (includeDescription || !identical(c, descriptionController)) c.text,
    [for (final s in altGreetingSeeds) s?.toJson()],
    [for (final e in loreEntries) e.toJson()],
    worldChoice.settingId,
    worldChoice.loreIds,
    tags,
    ttsVoice,
    voiceCast.toJson(),
    if (pendingVoice?.choice case final choice?) [choice.draft, choice.take, choice.name] else null,
    encodeZonosAccent(zonosAccent),
    ambitions,
    [for (final e in traitKit) e.toJson()],
    boonsBogiesChoice,
    planLines,
    occupation,
    occupationBrief,
    hours,
    workDays,
    birthday,
    likes,
    dislikes,
    intimateInto,
    intimateNotInto,
    worn,
    carrying,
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
    realismPassageOfTime,
    realismChaosMode,
    realismAfterglow,
    realismStartsAway,
    sex,
    recovery.toJson(),
    realismNeedsSim,
    realismPocketsEnabled,
    realismEnjoysLowHygiene,
    realismVerificationEnabled,
    realismVerificationMaxReprocesses,
    realismVerificationStrictness,
    realismNeedsDirectorAuthority,
    needsPace,
    needsOff,
    needsBaselineHunger,
    needsBaselineBladder,
    needsBaselineEnergy,
    needsBaselineSocial,
    needsBaselineFun,
    needsBaselineHygiene,
    needsBaselineComfort,
  ]);

  void _seedRealism(FrontPorchExtensions ext, bool Function() porchLifeNeedsDefault) {
    realismEnabled = ext.realismEnabled;
    realismTimeOfDay = ext.timeOfDay;
    realismDayCount = ext.dayCount;
    realismStoryStartDate = ext.storyStartDate;
    realismStoryStartTime = ext.storyStartTime;
    realismShortTermBond = ext.shortTermBond;
    realismLongTermBond = ext.longTermBond;
    realismTrustLevel = ext.trustLevel;
    realismEmotion = ext.characterEmotion;
    realismEmotionIntensity = ext.emotionIntensity;
    realismNsfwCooldown = ext.nsfwCooldownEnabled;
    realismPassageOfTime = ext.passageOfTimeEnabled;
    realismChaosMode = ext.chaosModeEnabled;
    realismAfterglow = ext.afterglowEnabled;
    realismStartsAway = ext.startsAway;
    sex = ext.sex;
    recovery = ext.recovery;
    if (ext.needsSimChoice == null) {
      realismNeedsSim = needsSimShownForSilent = porchLifeNeedsDefault();
    } else {
      realismNeedsSim = ext.needsSimChoice!;
    }
    realismPocketsEnabled = ext.pocketsEnabled;
    realismEnjoysLowHygiene = ext.enjoysLowHygiene;
    realismCurrentTask = ext.currentTask;
    realismVerificationEnabled = ext.realismVerificationEnabled;
    realismVerificationMaxReprocesses = ext.realismVerificationMaxReprocesses;
    realismVerificationStrictness = ext.realismVerificationStrictness;
    realismNeedsDirectorAuthority = ext.realismNeedsDirectorAuthority;
    needsPace = ext.needsPace;
    needsOff = List<String>.from(ext.needsOff);
    needsBaselineHunger = ext.needsBaselineHunger;
    needsBaselineBladder = ext.needsBaselineBladder;
    needsBaselineEnergy = ext.needsBaselineEnergy;
    needsBaselineSocial = ext.needsBaselineSocial;
    needsBaselineFun = ext.needsBaselineFun;
    needsBaselineHygiene = ext.needsBaselineHygiene;
    needsBaselineComfort = ext.needsBaselineComfort;
  }

  void _seedIdentity(FrontPorchExtensions? ext) {
    ambitions = List<String>.from(ext?.ambitions ?? const []);
    traitKit = List<TraitKitEntry>.from(ext?.traitKit ?? const []);
    boonsBogiesChoice = ext?.boonsBogiesChoice;
    planLines = List<String>.from(ext?.planLines ?? const []);
    occupation = ext?.occupation ?? '';
    occupationBrief = ext?.occupationBrief ?? '';
    hours = ext?.hours ?? '';
    workDays = ext?.workDays;
    birthday = ext?.birthday ?? '';
    likes = List<String>.from(ext?.likes ?? const []);
    dislikes = List<String>.from(ext?.dislikes ?? const []);
    intimateInto = List<String>.from(ext?.intimateInto ?? const []);
    intimateNotInto = List<String>.from(ext?.intimateNotInto ?? const []);
    final startingPockets = Pockets.fromJson(ext?.inventory);
    worn = startingPockets.wornDisplay;
    carrying = startingPockets.carryingDisplay;
  }

  void updateTokenCount() {
    int totalChars =
        nameController.text.length +
        descriptionController.text.length +
        personalityController.text.length +
        scenarioController.text.length +
        firstMessageController.text.length +
        mesExampleController.text.length +
        systemPromptController.text.length +
        postHistoryController.text.length;
    if (isBot) {
      totalChars += limitBotInstructions(behaviorController.text).length;
    }
    if (isScenario) {
      totalChars += limitScenarioRules(facilitationController.text).length;
    }
    for (final c in altGreetingControllers) {
      totalChars += c.text.length;
    }
    tokenNotifier.value = (totalChars / 4).ceil();
  }

  void addAltGreeting() {
    final c = StyledTextController(preset: StyledTextPreset.prose);
    c.addListener(updateTokenCount);
    altGreetingControllers.add(c);
    altGreetingSeeds.add(null);
  }

  void removeAltGreeting(int idx) {
    altGreetingControllers[idx].dispose();
    altGreetingControllers.removeAt(idx);
    if (idx < altGreetingSeeds.length) {
      altGreetingSeeds.removeAt(idx);
    }
  }

  void setAltGreetingSeed(int idx, GreetingRealismSeed? next) {
    while (altGreetingSeeds.length <= idx) {
      altGreetingSeeds.add(null);
    }
    altGreetingSeeds[idx] = next;
  }

  void dispose() {
    if (!pendingVoiceRestored) pendingVoice?.discard();
    pendingVoice = null;
    nameController.dispose();
    titleController.dispose();
    descriptionController.dispose();
    personalityController.dispose();
    scenarioController.dispose();
    behaviorController.dispose();
    facilitationController.dispose();
    firstMessageController.dispose();
    mesExampleController.dispose();
    systemPromptController.dispose();
    postHistoryController.dispose();
    for (final c in altGreetingControllers) {
      c.dispose();
    }
    tagController.dispose();
    tokenNotifier.dispose();
  }
}
