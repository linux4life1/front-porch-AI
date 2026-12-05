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

import 'package:flutter/material.dart';

import 'package:front_porch_ai/models/character/front_porch_extensions_codec.dart';
import 'package:front_porch_ai/models/character/recovery_profile.dart';
import 'package:front_porch_ai/models/character/trait_kit.dart';
import 'package:front_porch_ai/models/greeting_realism_seed.dart';

class FrontPorchExtensions {
  bool realismEnabled;
  int shortTermBond; // -300 to 300
  int longTermBond; // -300 to 300
  int trustLevel; // -100 to 100
  int dayCount; // starts at 1
  String timeOfDay; // dawn/morning/late_morning/afternoon/evening/night

  String? storyStartDate; // ISO date the story begins on; null = "the day the chat starts"
  String? storyStartTime; // "HH:MM" exact opening clock; null = period default
  String characterEmotion; // e.g. "curious"
  String emotionIntensity; // mild/moderate/strong
  bool nsfwCooldownEnabled;
  bool passageOfTimeEnabled; // sub-toggle for automatic time advancement
  bool chaosModeEnabled;

  bool? needsSimChoice;

  bool get needsSimEnabled => needsSimChoice ?? false;
  set needsSimEnabled(bool value) => needsSimChoice = value;

  bool pocketsEnabled;

  bool afterglowEnabled;

  bool startsAway;
  bool enjoysLowHygiene; // when true, low hygiene is desirable (inverted behavior for filthy/musky characters)

  List<String> ambitions;
  List<TraitKitEntry> traitKit; // Boons & Bogies kit — see trait_kit.dart (§4)

  bool? boonsBogiesChoice;

  List<String> planLines;

  String occupation;
  String hours;
  String occupationBrief;
  List<int>? workDays;

  String birthday;

  List<String> likes;
  List<String> dislikes;

  List<String> intimateInto;
  List<String> intimateNotInto;

  String sex;

  RecoveryProfile recovery;

  Map<String, dynamic> inventory;

  bool realismVerificationEnabled;
  int realismVerificationMaxReprocesses; // 1-5
  int realismVerificationStrictness; // 1-5 (default 3 = Balanced; higher = stricter director)

  bool realismNeedsDirectorAuthority;

  String needsPace;

  List<String> needsOff;

  int needsBaselineHunger;
  int needsBaselineBladder;
  int needsBaselineEnergy;
  int needsBaselineSocial;
  int needsBaselineFun;
  int needsBaselineHygiene;
  int needsBaselineComfort;

  bool avatarLocked; // when true, avatar won't grow past default sidebar width on resize

  Color? userBubbleColor;
  Color? userTextColor;
  Color? aiBubbleColor;
  Color? aiTextColor;
  Color? dialogueColor;
  Color? actionColor;

  String? chatFontFamily;

  String currentTask; // initial quest/task for the character

  List<GreetingRealismSeed?> greetingSeeds;

  String? stableId;

  String? tier;

  String? favoriteAvatarId;

  FrontPorchExtensions({
    this.realismEnabled = false,
    this.shortTermBond = 0,
    this.longTermBond = 0,
    this.trustLevel = 0,
    this.dayCount = 1,
    this.timeOfDay = 'morning',
    this.storyStartDate,
    this.storyStartTime,
    this.characterEmotion = '',
    this.emotionIntensity = 'mild',
    this.nsfwCooldownEnabled = false,
    this.passageOfTimeEnabled = true, // defaults to on when realism is enabled
    this.chaosModeEnabled = false,
    bool? needsSimEnabled,
    this.pocketsEnabled = true,
    this.afterglowEnabled = true,
    this.startsAway = false,
    this.enjoysLowHygiene = false,
    this.ambitions = const [],
    this.traitKit = const [],
    this.boonsBogiesChoice,
    this.planLines = const [],
    this.occupation = '',
    this.hours = '',
    this.occupationBrief = '',
    this.workDays,
    this.birthday = '',
    this.likes = const [],
    this.dislikes = const [],
    this.intimateInto = const [],
    this.intimateNotInto = const [],
    this.sex = '',
    this.recovery = const RecoveryProfile(),
    this.inventory = const {},

    this.realismVerificationEnabled = false,
    this.realismVerificationMaxReprocesses = 1,
    this.realismVerificationStrictness = 3,

    this.realismNeedsDirectorAuthority = false,

    this.needsPace = 'normal',
    List<String>? needsOff,

    this.needsBaselineHunger = 80,
    this.needsBaselineBladder = 80,
    this.needsBaselineEnergy = 80,
    this.needsBaselineSocial = 80,
    this.needsBaselineFun = 80,
    this.needsBaselineHygiene = 80,
    this.needsBaselineComfort = 80,

    this.avatarLocked = false,

    this.userBubbleColor,
    this.userTextColor,
    this.aiBubbleColor,
    this.aiTextColor,
    this.dialogueColor,
    this.actionColor,

    this.chatFontFamily,

    this.currentTask = '',
    this.greetingSeeds = const [],
    this.stableId,
    this.tier,
    this.favoriteAvatarId,
  }) : needsSimChoice = needsSimEnabled,
       needsOff = List<String>.from(needsOff ?? const []);

  factory FrontPorchExtensions.fromJson(Map<String, dynamic> json, {List<String> alternateGreetings = const []}) =>
      decodeFrontPorchExtensions(json, alternateGreetings: alternateGreetings);

  Map<String, dynamic> toJson() => encodeFrontPorchExtensions(this);

  FrontPorchExtensions copyWith({
    bool? realismEnabled,
    int? shortTermBond,
    int? longTermBond,
    int? trustLevel,
    int? dayCount,
    String? timeOfDay,
    String? storyStartDate,
    String? storyStartTime,
    String? characterEmotion,
    String? emotionIntensity,
    bool? nsfwCooldownEnabled,
    bool? passageOfTimeEnabled,
    bool? chaosModeEnabled,
    bool? needsSimEnabled,
    bool? pocketsEnabled,
    bool? afterglowEnabled,
    bool? startsAway,
    bool? enjoysLowHygiene,
    List<String>? ambitions,
    List<TraitKitEntry>? traitKit,
    bool? boonsBogiesChoice,
    List<String>? planLines,
    String? occupation,
    String? hours,
    String? occupationBrief,
    List<int>? workDays,
    String? birthday,
    List<String>? likes,
    List<String>? dislikes,
    List<String>? intimateInto,
    List<String>? intimateNotInto,
    String? sex,
    RecoveryProfile? recovery,
    Map<String, dynamic>? inventory,
    bool? realismVerificationEnabled,
    int? realismVerificationMaxReprocesses,
    int? realismVerificationStrictness,
    bool? realismNeedsDirectorAuthority,
    String? needsPace,
    List<String>? needsOff,
    int? needsBaselineHunger,
    int? needsBaselineBladder,
    int? needsBaselineEnergy,
    int? needsBaselineSocial,
    int? needsBaselineFun,
    int? needsBaselineHygiene,
    int? needsBaselineComfort,
    bool? avatarLocked,

    Color? userBubbleColor,
    Color? userTextColor,
    Color? aiBubbleColor,
    Color? aiTextColor,
    Color? dialogueColor,
    Color? actionColor,

    String? chatFontFamily,

    String? currentTask,
    List<GreetingRealismSeed?>? greetingSeeds,
    String? stableId,
    String? tier,
    String? favoriteAvatarId,
  }) {
    return FrontPorchExtensions(
      realismEnabled: realismEnabled ?? this.realismEnabled,
      shortTermBond: shortTermBond ?? this.shortTermBond,
      longTermBond: longTermBond ?? this.longTermBond,
      trustLevel: trustLevel ?? this.trustLevel,
      dayCount: dayCount ?? this.dayCount,
      timeOfDay: timeOfDay ?? this.timeOfDay,
      storyStartDate: storyStartDate ?? this.storyStartDate,
      storyStartTime: storyStartTime ?? this.storyStartTime,
      characterEmotion: characterEmotion ?? this.characterEmotion,
      emotionIntensity: emotionIntensity ?? this.emotionIntensity,
      nsfwCooldownEnabled: nsfwCooldownEnabled ?? this.nsfwCooldownEnabled,
      passageOfTimeEnabled: passageOfTimeEnabled ?? this.passageOfTimeEnabled,
      chaosModeEnabled: chaosModeEnabled ?? this.chaosModeEnabled,
      needsSimEnabled: needsSimEnabled ?? needsSimChoice,
      pocketsEnabled: pocketsEnabled ?? this.pocketsEnabled,
      afterglowEnabled: afterglowEnabled ?? this.afterglowEnabled,
      startsAway: startsAway ?? this.startsAway,
      enjoysLowHygiene: enjoysLowHygiene ?? this.enjoysLowHygiene,
      ambitions: ambitions ?? this.ambitions,
      traitKit: traitKit ?? this.traitKit,
      boonsBogiesChoice: boonsBogiesChoice ?? this.boonsBogiesChoice,
      planLines: planLines ?? this.planLines,
      occupation: occupation ?? this.occupation,
      hours: hours ?? this.hours,
      occupationBrief: occupationBrief ?? this.occupationBrief,
      workDays: workDays ?? this.workDays,
      birthday: birthday ?? this.birthday,
      likes: likes ?? this.likes,
      dislikes: dislikes ?? this.dislikes,
      intimateInto: intimateInto ?? this.intimateInto,
      intimateNotInto: intimateNotInto ?? this.intimateNotInto,
      sex: sex ?? this.sex,
      recovery: recovery ?? this.recovery,
      inventory: inventory ?? this.inventory,
      realismVerificationEnabled: realismVerificationEnabled ?? this.realismVerificationEnabled,
      realismVerificationMaxReprocesses: realismVerificationMaxReprocesses ?? this.realismVerificationMaxReprocesses,
      realismVerificationStrictness: realismVerificationStrictness ?? this.realismVerificationStrictness,
      realismNeedsDirectorAuthority: realismNeedsDirectorAuthority ?? this.realismNeedsDirectorAuthority,
      needsPace: needsPace ?? this.needsPace,
      needsOff: List<String>.from(needsOff ?? this.needsOff),
      needsBaselineHunger: needsBaselineHunger ?? this.needsBaselineHunger,
      needsBaselineBladder: needsBaselineBladder ?? this.needsBaselineBladder,
      needsBaselineEnergy: needsBaselineEnergy ?? this.needsBaselineEnergy,
      needsBaselineSocial: needsBaselineSocial ?? this.needsBaselineSocial,
      needsBaselineFun: needsBaselineFun ?? this.needsBaselineFun,
      needsBaselineHygiene: needsBaselineHygiene ?? this.needsBaselineHygiene,
      needsBaselineComfort: needsBaselineComfort ?? this.needsBaselineComfort,
      avatarLocked: avatarLocked ?? this.avatarLocked,

      userBubbleColor: userBubbleColor ?? this.userBubbleColor,
      userTextColor: userTextColor ?? this.userTextColor,
      aiBubbleColor: aiBubbleColor ?? this.aiBubbleColor,
      aiTextColor: aiTextColor ?? this.aiTextColor,
      dialogueColor: dialogueColor ?? this.dialogueColor,
      actionColor: actionColor ?? this.actionColor,

      chatFontFamily: chatFontFamily ?? this.chatFontFamily,

      currentTask: currentTask ?? this.currentTask,
      greetingSeeds: greetingSeeds ?? this.greetingSeeds,
      stableId: stableId ?? this.stableId,
      tier: tier ?? this.tier,
      favoriteAvatarId: favoriteAvatarId ?? this.favoriteAvatarId,
    );
  }
}
