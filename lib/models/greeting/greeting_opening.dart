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

import 'package:front_porch_ai/models/greeting_realism_seed.dart';

class GreetingOpeningSnapshot {
  final int shortTermBond;
  final int longTermBond;
  final int trustLevel;
  final int dayCount;
  final String timeOfDay;
  final String? storyStartDate;
  final String? storyStartTime;
  final String characterEmotion;
  final String emotionIntensity;
  final String currentTask;
  final int needsBaselineHunger;
  final int needsBaselineBladder;
  final int needsBaselineEnergy;
  final int needsBaselineSocial;
  final int needsBaselineFun;
  final int needsBaselineHygiene;
  final int needsBaselineComfort;
  final Map<String, dynamic> inventory;

  const GreetingOpeningSnapshot({
    required this.shortTermBond,
    required this.longTermBond,
    required this.trustLevel,
    required this.dayCount,
    required this.timeOfDay,
    this.storyStartDate,
    this.storyStartTime,
    required this.characterEmotion,
    required this.emotionIntensity,
    required this.currentTask,
    required this.needsBaselineHunger,
    required this.needsBaselineBladder,
    required this.needsBaselineEnergy,
    required this.needsBaselineSocial,
    required this.needsBaselineFun,
    required this.needsBaselineHygiene,
    required this.needsBaselineComfort,
    required this.inventory,
  });

  Map<String, int> get needsBaselines => {
    'hunger': needsBaselineHunger,
    'bladder': needsBaselineBladder,
    'energy': needsBaselineEnergy,
    'social': needsBaselineSocial,
    'fun': needsBaselineFun,
    'hygiene': needsBaselineHygiene,
    'comfort': needsBaselineComfort,
  };
}

class GreetingOpeningBase {
  final int shortTermBond;
  final int longTermBond;
  final int trustLevel;
  final int dayCount;
  final String timeOfDay;
  final String? storyStartDate;
  final String? storyStartTime;
  final String characterEmotion;
  final String emotionIntensity;
  final String currentTask;
  final int needsBaselineHunger;
  final int needsBaselineBladder;
  final int needsBaselineEnergy;
  final int needsBaselineSocial;
  final int needsBaselineFun;
  final int needsBaselineHygiene;
  final int needsBaselineComfort;
  final Map<String, dynamic> inventory;

  const GreetingOpeningBase({
    this.shortTermBond = 0,
    this.longTermBond = 0,
    this.trustLevel = 0,
    this.dayCount = 1,
    this.timeOfDay = 'morning',
    this.storyStartDate,
    this.storyStartTime,
    this.characterEmotion = '',
    this.emotionIntensity = 'mild',
    this.currentTask = '',
    this.needsBaselineHunger = 80,
    this.needsBaselineBladder = 80,
    this.needsBaselineEnergy = 80,
    this.needsBaselineSocial = 80,
    this.needsBaselineFun = 80,
    this.needsBaselineHygiene = 80,
    this.needsBaselineComfort = 80,
    this.inventory = const {},
  });
}

const kGreetingIndexMetadataKey = 'greeting_index';

List<GreetingRealismSeed?> parseGreetingSeeds(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e == null) null else if (e is Map) GreetingRealismSeed.fromJson(Map<String, dynamic>.from(e)) else null,
  ];
}

List<String> greetingSlotsFromRaw(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      e == null
          ? ''
          : e is String
          ? e
          : e.toString(),
  ];
}

List<GreetingRealismSeed?> alignGreetingSeeds(List<GreetingRealismSeed?> seeds, int altCount) {
  if (altCount <= 0) return <GreetingRealismSeed?>[];
  if (seeds.length == altCount) return List<GreetingRealismSeed?>.from(seeds);
  if (seeds.length > altCount) {
    return seeds.sublist(0, altCount);
  }
  return [...seeds, ...List<GreetingRealismSeed?>.filled(altCount - seeds.length, null)];
}

List<GreetingRealismSeed?> compactGreetingSeeds(List<GreetingRealismSeed?> seeds) {
  var end = seeds.length;
  while (end > 0 && seeds[end - 1] == null) {
    end--;
  }
  if (end == 0) return const [];
  return seeds.sublist(0, end);
}

({List<String> greetings, List<GreetingRealismSeed?> seeds}) compactGreetingPairs(
  List<String> greetings,
  List<GreetingRealismSeed?> seeds,
) {
  final aligned = alignGreetingSeeds(seeds, greetings.length);
  final outG = <String>[];
  final outS = <GreetingRealismSeed?>[];
  for (var i = 0; i < greetings.length; i++) {
    if (greetings[i].trim().isEmpty) continue;
    outG.add(greetings[i]);
    outS.add(aligned[i]);
  }
  return (greetings: outG, seeds: compactGreetingSeeds(outS));
}

({List<String> greetings, List<GreetingRealismSeed?> seeds}) compactRewrittenGreetingAlts(
  List<String> alts, [
  List<GreetingRealismSeed?>? authoredSeeds,
]) => compactGreetingPairs(greetingSlotsFromRaw(alts), authoredSeeds ?? const []);

bool greetingFirstMesEmpty(String firstMes) => firstMes.trim().isEmpty;

GreetingRealismSeed? greetingOverlayAt(
  List<GreetingRealismSeed?> seeds,
  int greetingIndex, {
  bool firstMesEmpty = false,
}) {
  if (firstMesEmpty) {
    if (greetingIndex < 0 || greetingIndex >= seeds.length) return null;
    return seeds[greetingIndex];
  }
  if (greetingIndex <= 0) return null;
  final i = greetingIndex - 1;
  if (i < 0 || i >= seeds.length) return null;
  return seeds[i];
}

bool greetingHasAuthoredSeed({
  required bool hasCardExtensions,
  required List<GreetingRealismSeed?> seeds,
  required int greetingIndex,
  bool firstMesEmpty = false,
}) {
  if (firstMesEmpty) {
    return greetingOverlayAt(seeds, greetingIndex, firstMesEmpty: true) != null;
  }
  if (greetingIndex <= 0) {
    return hasCardExtensions && greetingOverlayAt(seeds, greetingIndex) != null;
  }
  return greetingOverlayAt(seeds, greetingIndex) != null;
}

GreetingOpeningSnapshot resolveGreetingOpening(GreetingOpeningBase base, GreetingRealismSeed? overlay) {
  final o = overlay;
  return GreetingOpeningSnapshot(
    shortTermBond: o?.shortTermBond ?? base.shortTermBond,
    longTermBond: o?.longTermBond ?? base.longTermBond,
    trustLevel: o?.trustLevel ?? base.trustLevel,
    dayCount: (o?.dayCount ?? base.dayCount).clamp(1, 9999),
    timeOfDay: o?.timeOfDay ?? base.timeOfDay,
    storyStartDate: o?.storyStartDate ?? base.storyStartDate,
    storyStartTime: o?.storyStartTime ?? base.storyStartTime,
    characterEmotion: o?.characterEmotion ?? base.characterEmotion,
    emotionIntensity: o?.emotionIntensity ?? base.emotionIntensity,
    currentTask: o?.currentTask ?? base.currentTask,
    needsBaselineHunger: o?.needsBaselineHunger ?? base.needsBaselineHunger,
    needsBaselineBladder: o?.needsBaselineBladder ?? base.needsBaselineBladder,
    needsBaselineEnergy: o?.needsBaselineEnergy ?? base.needsBaselineEnergy,
    needsBaselineSocial: o?.needsBaselineSocial ?? base.needsBaselineSocial,
    needsBaselineFun: o?.needsBaselineFun ?? base.needsBaselineFun,
    needsBaselineHygiene: o?.needsBaselineHygiene ?? base.needsBaselineHygiene,
    needsBaselineComfort: o?.needsBaselineComfort ?? base.needsBaselineComfort,
    inventory: o?.inventory ?? base.inventory,
  );
}

int recoverGreetingIndex({required List<String> resolvedGreetings, required String currentText, Object? storedIndex}) {
  if (storedIndex is int && storedIndex >= 0 && storedIndex < resolvedGreetings.length) {
    return storedIndex;
  }
  if (storedIndex is num) {
    final i = storedIndex.toInt();
    if (i >= 0 && i < resolvedGreetings.length) return i;
  }
  final t = currentText;
  for (var i = 0; i < resolvedGreetings.length; i++) {
    if (resolvedGreetings[i] == t) return i;
  }
  return 0;
}
