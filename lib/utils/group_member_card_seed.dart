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

import 'package:front_porch_ai/models/character_card.dart';
import 'package:front_porch_ai/utils/group_realism_blobs.dart';

const groupSeedNeeds = ['hunger', 'bladder', 'energy', 'social', 'fun', 'hygiene', 'comfort'];

String groupSeedBaselineKey(String need) => 'needsBaseline${need[0].toUpperCase()}${need.substring(1)}';

const _intensities = ['mild', 'moderate', 'strong'];

Map<String, dynamic> groupMemberSeedFromExtensions(FrontPorchExtensions? ext) {
  final e = ext ?? FrontPorchExtensions();
  final baselines = <String, int>{
    'hunger': e.needsBaselineHunger.clamp(0, 100),
    'bladder': e.needsBaselineBladder.clamp(0, 100),
    'energy': e.needsBaselineEnergy.clamp(0, 100),
    'social': e.needsBaselineSocial.clamp(0, 100),
    'fun': e.needsBaselineFun.clamp(0, 100),
    'hygiene': e.needsBaselineHygiene.clamp(0, 100),
    'comfort': e.needsBaselineComfort.clamp(0, 100),
  };
  final emotion = e.characterEmotion.trim();
  return defaultGroupMemberRealismSeed()..addAll({
    'affection': e.shortTermBond.clamp(-300, 300),
    'longTermScore': e.longTermBond.clamp(-300, 300),
    'trust': e.trustLevel.clamp(-100, 100),
    'emotion': emotion.isEmpty ? 'neutral' : emotion,
    'emotionIntensity': _intensities.contains(e.emotionIntensity) ? e.emotionIntensity : 'mild',
    'needs': Map<String, int>.of(baselines),
    for (final b in baselines.entries) groupSeedBaselineKey(b.key): b.value,
    'enjoysLowHygiene': e.enjoysLowHygiene,
    'verificationEnabled': e.realismVerificationEnabled,
    'verificationMaxReprocesses': e.realismVerificationMaxReprocesses,
    'verificationStrictness': e.realismVerificationStrictness,
    'needsDirectorAuthority': e.realismNeedsDirectorAuthority,
    'needsPace': e.needsPace,
    'needsOff': List<String>.of(e.needsOff),
  });
}

Map<String, dynamic> groupMemberSeedFromCard(CharacterCard card) =>
    groupMemberSeedFromExtensions(card.frontPorchExtensions);

Map<String, dynamic> groupMemberStartingSeed(FrontPorchExtensions? ext, [Map<String, dynamic> edits = const {}]) {
  final fromCard = groupMemberSeedFromExtensions(ext);
  final seed = <String, dynamic>{...fromCard, ...edits};
  final bars = <String, dynamic>{
    ...(fromCard['needs'] as Map<String, int>),
    if (edits['needs'] case final Map<dynamic, dynamic> posted)
      for (final e in posted.entries) e.key.toString(): e.value,
  };
  for (final need in groupSeedNeeds) {
    final key = groupSeedBaselineKey(need);
    if (seed[key] case final int moved when moved != fromCard[key]) {
      bars[need] = moved;
    }
  }
  seed['needs'] = bars;
  return seed;
}

GroupRealismBlobs cardGroupRealismBlobs(Map<String, FrontPorchExtensions?> membersById, {required bool needsEnabled}) =>
    buildGroupRealismBlobs(
      seeds: {for (final e in membersById.entries) e.key: groupMemberStartingSeed(e.value)},
      needsEnabled: needsEnabled,
      timeOfDay: 'morning',
      dayCount: 1,
    );
