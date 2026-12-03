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

FrontPorchExtensions frontPorchFromFields(Map<String, dynamic> fields, {FrontPorchExtensions? base}) {
  final b = base ?? FrontPorchExtensions();

  int asInt(String key, int fallback) {
    final v = fields[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  bool asBool(String key, bool fallback) => fields[key] is bool ? fields[key] as bool : fallback;

  List<String> asStrList(String key, List<String> fallback) {
    final v = fields[key];
    if (v is! List) return List<String>.from(fallback);
    return [
      for (final e in v)
        if (e is String && e.trim().isNotEmpty) e.trim(),
    ];
  }

  List<TraitKitEntry> asTraitKit(String key, List<TraitKitEntry> fallback) =>
      fields.containsKey(key) ? TraitKitEntry.parse(fields[key]) : List<TraitKitEntry>.from(fallback);

  String asStr(String key, String fallback) =>
      fields.containsKey(key) && fields[key] != null ? fields[key].toString() : fallback;

  List<int>? asWorkDays(String key, List<int>? fallback) {
    if (!fields.containsKey(key) || fields[key] == null) return fallback;
    final v = fields[key];
    if (v is! List) return fallback;
    if (v.isEmpty) return const [];
    final days = <int>{};
    for (final e in v) {
      final n = e is int
          ? e
          : e is num
          ? e.toInt()
          : e is String
          ? int.tryParse(e.trim())
          : null;
      if (n != null && n >= DateTime.monday && n <= DateTime.sunday) {
        days.add(n);
      }
    }
    if (days.isEmpty) return fallback;
    final list = days.toList()..sort();
    return list;
  }

  return FrontPorchExtensions(
    stableId: b.stableId,
    tier: b.tier,
    avatarLocked: b.avatarLocked,
    userBubbleColor: b.userBubbleColor,
    userTextColor: b.userTextColor,
    aiBubbleColor: b.aiBubbleColor,
    aiTextColor: b.aiTextColor,
    dialogueColor: b.dialogueColor,
    actionColor: b.actionColor,
    chatFontFamily: b.chatFontFamily,
    storyStartDate: fields.containsKey('storyStartDate') ? _blankToNull(fields['storyStartDate']) : b.storyStartDate,
    storyStartTime: fields.containsKey('storyStartTime') ? _blankToNull(fields['storyStartTime']) : b.storyStartTime,
    favoriteAvatarId: b.favoriteAvatarId,
    greetingSeeds: () {
      final altsPresent = fields['alternateGreetings'] is List;
      if (!fields.containsKey('greetingSeeds')) {
        if (!altsPresent) return b.greetingSeeds;
        return compactGreetingPairs(greetingSlotsFromRaw(fields['alternateGreetings']), const []).seeds;
      }
      final parsed = parseGreetingSeeds(fields['greetingSeeds']);
      if (!altsPresent) return parsed;
      return compactGreetingPairs(greetingSlotsFromRaw(fields['alternateGreetings']), parsed).seeds;
    }(),

    realismEnabled: asBool('realismEnabled', b.realismEnabled),
    shortTermBond: asInt('shortTermBond', b.shortTermBond),
    longTermBond: asInt('longTermBond', b.longTermBond),
    trustLevel: asInt('trustLevel', b.trustLevel),
    dayCount: asInt('dayCount', b.dayCount),
    timeOfDay: asStr('timeOfDay', b.timeOfDay),
    characterEmotion: asStr('characterEmotion', b.characterEmotion),
    emotionIntensity: asStr('emotionIntensity', b.emotionIntensity),
    nsfwCooldownEnabled: asBool('nsfwCooldownEnabled', b.nsfwCooldownEnabled),
    passageOfTimeEnabled: asBool('passageOfTimeEnabled', b.passageOfTimeEnabled),
    chaosModeEnabled: asBool('chaosModeEnabled', b.chaosModeEnabled),
    currentTask: asStr('currentTask', b.currentTask),
    ambitions: asStrList('ambitions', b.ambitions),
    traitKit: asTraitKit('traitKit', b.traitKit),
    boonsBogiesChoice: fields['boonsBogiesEnabled'] is bool
        ? fields['boonsBogiesEnabled'] as bool
        : fields['boonsBogiesChoice'] is bool
        ? fields['boonsBogiesChoice'] as bool
        : b.boonsBogiesChoice,
    planLines: asStrList('planLines', b.planLines),
    occupation: asStr('occupation', b.occupation),
    hours: asStr('hours', b.hours),
    occupationBrief: asStr('occupationBrief', b.occupationBrief),
    workDays: asWorkDays('workDays', b.workDays),
    birthday: asStr('birthday', b.birthday),
    likes: asStrList('likes', b.likes),
    dislikes: asStrList('dislikes', b.dislikes),
    intimateInto: asStrList('intimateInto', b.intimateInto),
    intimateNotInto: asStrList('intimateNotInto', b.intimateNotInto),
    sex: normalizeCharacterSex(fields['sex'] ?? b.sex),
    recovery: fields['recovery'] is Map ? RecoveryProfile.fromFields(fields['recovery']) : b.recovery,
    inventory: fields['inventory'] is Map ? Map<String, dynamic>.from(fields['inventory'] as Map) : b.inventory,

    realismVerificationEnabled: asBool('realismVerificationEnabled', b.realismVerificationEnabled),
    realismVerificationMaxReprocesses: asInt('realismVerificationMaxReprocesses', b.realismVerificationMaxReprocesses),
    realismVerificationStrictness: asInt('realismVerificationStrictness', b.realismVerificationStrictness),
    realismNeedsDirectorAuthority: asBool('realismNeedsDirectorAuthority', b.realismNeedsDirectorAuthority),

    needsSimEnabled: fields['needsSimEnabled'] is bool ? fields['needsSimEnabled'] as bool : b.needsSimChoice,
    pocketsEnabled: asBool('pocketsEnabled', b.pocketsEnabled),
    afterglowEnabled: asBool('afterglowEnabled', b.afterglowEnabled),
    startsAway: asBool('startsAway', b.startsAway),
    enjoysLowHygiene: asBool('enjoysLowHygiene', b.enjoysLowHygiene),
    needsPace: (fields['needsPace'] as String?) ?? b.needsPace,
    needsOff: asStrList('needsOff', b.needsOff),
    needsBaselineHunger: asInt('needsBaselineHunger', b.needsBaselineHunger),
    needsBaselineBladder: asInt('needsBaselineBladder', b.needsBaselineBladder),
    needsBaselineEnergy: asInt('needsBaselineEnergy', b.needsBaselineEnergy),
    needsBaselineSocial: asInt('needsBaselineSocial', b.needsBaselineSocial),
    needsBaselineFun: asInt('needsBaselineFun', b.needsBaselineFun),
    needsBaselineHygiene: asInt('needsBaselineHygiene', b.needsBaselineHygiene),
    needsBaselineComfort: asInt('needsBaselineComfort', b.needsBaselineComfort),
  )..ensureStableId();
}

Map<String, dynamic> frontPorchToJson(FrontPorchExtensions e, {bool needsSimWhenSilent = false}) => {
  'realismEnabled': e.realismEnabled,
  'shortTermBond': e.shortTermBond,
  'longTermBond': e.longTermBond,
  'trustLevel': e.trustLevel,
  'dayCount': e.dayCount,
  'timeOfDay': e.timeOfDay,
  'characterEmotion': e.characterEmotion,
  'emotionIntensity': e.emotionIntensity,
  'nsfwCooldownEnabled': e.nsfwCooldownEnabled,
  'passageOfTimeEnabled': e.passageOfTimeEnabled,
  'storyStartDate': e.storyStartDate,
  'storyStartTime': e.storyStartTime,
  'chaosModeEnabled': e.chaosModeEnabled,
  'currentTask': e.currentTask,
  'ambitions': e.ambitions,
  'traitKit': [for (final k in e.traitKit) k.toJson()],
  'boonsBogiesEnabled': e.boonsBogiesChoice,
  'planLines': e.planLines,
  'occupation': e.occupation,
  'hours': e.hours,
  'occupationBrief': e.occupationBrief,
  'workDays': e.workDays,
  'birthday': e.birthday,
  'likes': e.likes,
  'dislikes': e.dislikes,
  'intimateInto': e.intimateInto,
  'intimateNotInto': e.intimateNotInto,
  'sex': e.sex,
  'recovery': e.recovery.toFields(),
  'inventory': e.inventory,
  'realismVerificationEnabled': e.realismVerificationEnabled,
  'realismVerificationMaxReprocesses': e.realismVerificationMaxReprocesses,
  'realismVerificationStrictness': e.realismVerificationStrictness,
  'realismNeedsDirectorAuthority': e.realismNeedsDirectorAuthority,
  'needsSimEnabled': e.needsSimChoice ?? needsSimWhenSilent,
  'pocketsEnabled': e.pocketsEnabled,
  'afterglowEnabled': e.afterglowEnabled,
  'startsAway': e.startsAway,
  'enjoysLowHygiene': e.enjoysLowHygiene,
  'needsPace': e.needsPace,
  'needsOff': e.needsOff,
  'needsBaselineHunger': e.needsBaselineHunger,
  'needsBaselineBladder': e.needsBaselineBladder,
  'needsBaselineEnergy': e.needsBaselineEnergy,
  'needsBaselineSocial': e.needsBaselineSocial,
  'needsBaselineFun': e.needsBaselineFun,
  'needsBaselineHygiene': e.needsBaselineHygiene,
  'needsBaselineComfort': e.needsBaselineComfort,
  'greetingSeeds': [for (final s in e.greetingSeeds) s?.toFields()],
};

String? _blankToNull(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
