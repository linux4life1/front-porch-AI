// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/chat.dart';

int? _int(Map<String, dynamic>? map, String key) {
  final v = map?[key];
  return v is num ? v.toInt() : null;
}

typedef MemberBondBaseline = ({int shortTerm, int longTerm, int trust});

const legacyCardExtSeedKeys = ['shortTermBond', 'longTermBond', 'trustLevel', 'characterEmotion'];

Map<String, dynamic> applyBaselineToMemberSeed(
  Map<String, dynamic> seed, {
  required int affection,
  required int longTermScore,
  required int trust,
  required String emotion,
  required String emotionIntensity,
}) {
  seed[GroupRealismKeys.affection] = affection;
  seed[GroupRealismKeys.longTermScore] = longTermScore;
  seed[GroupRealismKeys.trust] = trust;
  for (final e in GroupRealismKeys.freshTrust.entries) {
    seed.putIfAbsent(e.key, () => e.value);
  }
  seed[GroupRealismKeys.emotion] = emotion;
  seed[GroupRealismKeys.emotionIntensity] = emotionIntensity;
  for (final dead in legacyCardExtSeedKeys) {
    seed.remove(dead);
  }
  return seed;
}

MemberBondBaseline bondSlidersFromMemberSeed(Map<String, dynamic> seed) {
  final affection = _int(seed, GroupRealismKeys.affection) ?? 35;
  final longTerm = _int(seed, GroupRealismKeys.longTermScore);
  final trust = _int(seed, GroupRealismKeys.trust);
  final mixedUp = _longTermInTrust(seed);
  return (
    shortTerm: affection.clamp(-300, 300),
    longTerm: (longTerm ?? (mixedUp ? trust! : affection)).clamp(-300, 300),
    trust: (mixedUp ? 50 : trust ?? 40).clamp(-100, 100),
  );
}

Map<String, int> bondSliderEdit(Map<String, dynamic> seed, {int? shortTerm, int? longTerm, int? trust}) {
  if (!_longTermInTrust(seed)) {
    return {GroupRealismKeys.affection: ?shortTerm, GroupRealismKeys.longTermScore: ?longTerm, GroupRealismKeys.trust: ?trust};
  }
  final shown = bondSlidersFromMemberSeed(seed);
  return {
    GroupRealismKeys.affection: shortTerm ?? shown.shortTerm,
    GroupRealismKeys.longTermScore: longTerm ?? shown.longTerm,
    GroupRealismKeys.trust: trust ?? shown.trust,
  };
}

bool _longTermInTrust(Map<String, dynamic> seed) {
  final trust = _int(seed, GroupRealismKeys.trust);
  return _int(seed, GroupRealismKeys.longTermScore) == null && trust != null && trust.abs() > 100;
}

const emotionIntensities = ['mild', 'moderate', 'strong'];

String emotionIntensityFromSeed(Object? value) => switch (value) {
  'calm' => 'mild',
  'intense' => 'strong',
  final String s when emotionIntensities.contains(s) => s,
  _ => 'moderate',
};
