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

import 'pcd_mood.dart';

const String kRecoveryModeAuto = 'auto';
const String kRecoveryModeHard = 'hard';
const String kRecoveryModeSoft = 'soft';

const String kSexMale = 'male';
const String kSexFemale = 'female';
const String kSexOther = 'other';

const int kRecoveryMinutesMin = 0;
const int kRecoveryMinutesMax = 180;

class RecoveryPreset {
  const RecoveryPreset({
    required this.key,
    required this.label,
    required this.recoveryMode,
    required this.recoveryMinutes,
  });

  final String key;
  final String label;
  final String recoveryMode;
  final int? recoveryMinutes;
}

const List<RecoveryPreset> kRecoveryPresets = [
  RecoveryPreset(
    key: 'auto',
    label: 'Auto — judge + physiology decide',
    recoveryMode: kRecoveryModeAuto,
    recoveryMinutes: null,
  ),
  RecoveryPreset(key: 'none', label: 'None / multiorgasmic', recoveryMode: kRecoveryModeSoft, recoveryMinutes: null),
  RecoveryPreset(
    key: 'personality',
    label: 'Lock, length by personality',
    recoveryMode: kRecoveryModeHard,
    recoveryMinutes: null,
  ),
  RecoveryPreset(key: 'short', label: 'Short (30)', recoveryMode: kRecoveryModeHard, recoveryMinutes: 30),
  RecoveryPreset(key: 'typical', label: 'Typical (90)', recoveryMode: kRecoveryModeHard, recoveryMinutes: 90),
  RecoveryPreset(key: 'long', label: 'Long (180)', recoveryMode: kRecoveryModeHard, recoveryMinutes: 180),
  RecoveryPreset(key: 'custom', label: 'Custom', recoveryMode: kRecoveryModeHard, recoveryMinutes: null),
];

String normalizeCharacterSex(Object? raw) {
  final s = (raw ?? '').toString().trim().toLowerCase();
  if (s.isEmpty) return '';
  bool has(Iterable<String> words) => words.any((w) => RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(s));
  if (has(const [
    'they',
    'them',
    'nonbinary',
    'non-binary',
    'non binary',
    'enby',
    'nb',
    'genderfluid',
    'agender',
    'genderless',
    'asexual',
    'ace',
    'futanari',
    'futa',
    'shapeshifter',
    'shapechanger',
    'herm',
  ])) {
    return kSexOther;
  }
  if (has(const ['female', 'woman', 'women', 'girl', 'lady', 'feminine', 'she', 'her', 'f'])) {
    return kSexFemale;
  }
  if (has(const ['male', 'man', 'men', 'boy', 'guy', 'masculine', 'he', 'him', 'm'])) {
    return kSexMale;
  }
  return kSexOther;
}

class RecoveryProfile {
  const RecoveryProfile({this.recoveryMode = kRecoveryModeAuto, this.recoveryMinutes, this.pcdMood = kPcdMoodOff});

  final String recoveryMode;

  final int? recoveryMinutes;

  final String pcdMood;

  static const auto = RecoveryProfile();

  bool get isDefault => recoveryMode == kRecoveryModeAuto && recoveryMinutes == null && pcdMood == kPcdMoodOff;

  double get pcdRate => switch (pcdMood) {
    kPcdMoodRare => kPcdRateRare,
    kPcdMoodSometimes => kPcdRateSometimes,
    _ => 0.0,
  };

  bool pcdRollHit(double Function() rand) => pcdRate > 0 && rand() < pcdRate;

  String resolvedMode(String sex) => switch (recoveryMode) {
    kRecoveryModeHard => kRecoveryModeHard,
    kRecoveryModeSoft => kRecoveryModeSoft,
    _ => normalizeCharacterSex(sex) == kSexFemale ? kRecoveryModeSoft : kRecoveryModeHard,
  };

  String get presetKey {
    if (recoveryMode == kRecoveryModeSoft) return 'none';
    if (recoveryMode != kRecoveryModeHard) return 'auto';
    return switch (recoveryMinutes) {
      null => 'personality',
      30 => 'short',
      90 => 'typical',
      180 => 'long',
      _ => 'custom',
    };
  }

  String get presetLabel => kRecoveryPresets.firstWhere((p) => p.key == presetKey).label;

  static RecoveryProfile fromPreset(String key, {String pcdMood = kPcdMoodOff}) => switch (key) {
    'none' => RecoveryProfile(recoveryMode: kRecoveryModeSoft, pcdMood: pcdMood),
    'personality' => RecoveryProfile(recoveryMode: kRecoveryModeHard, pcdMood: pcdMood),
    'short' => RecoveryProfile(recoveryMode: kRecoveryModeHard, recoveryMinutes: 30, pcdMood: pcdMood),
    'typical' => RecoveryProfile(recoveryMode: kRecoveryModeHard, recoveryMinutes: 90, pcdMood: pcdMood),
    'long' => RecoveryProfile(recoveryMode: kRecoveryModeHard, recoveryMinutes: 180, pcdMood: pcdMood),
    _ => RecoveryProfile(pcdMood: pcdMood),
  };

  RecoveryProfile withMinutes(int minutes) => RecoveryProfile(
    recoveryMode: kRecoveryModeHard,
    recoveryMinutes: minutes.clamp(kRecoveryMinutesMin, kRecoveryMinutesMax),
    pcdMood: pcdMood,
  );

  RecoveryProfile withPcdMood(String mood) =>
      RecoveryProfile(recoveryMode: recoveryMode, recoveryMinutes: recoveryMinutes, pcdMood: normalizePcdMood(mood));

  Map<String, dynamic> toJson() => {
    'mode': recoveryMode,
    if (recoveryMinutes != null) 'minutes': recoveryMinutes,
    if (pcdMood != kPcdMoodOff) 'pcd': pcdMood,
  };

  Map<String, dynamic> toFields() => {
    'recoveryMode': recoveryMode,
    'recoveryMinutes': recoveryMinutes,
    'pcdMood': pcdMood,
  };

  static RecoveryProfile fromFields(Object? raw) =>
      _read(raw, modeKey: 'recoveryMode', minutesKey: 'recoveryMinutes', pcdKey: 'pcdMood');

  static RecoveryProfile fromJson(Object? raw) => _read(raw, modeKey: 'mode', minutesKey: 'minutes', pcdKey: 'pcd');

  static RecoveryProfile _read(
    Object? raw, {
    required String modeKey,
    required String minutesKey,
    required String pcdKey,
  }) {
    if (raw is! Map) return auto;
    final mode = switch (raw[modeKey]?.toString().trim().toLowerCase()) {
      kRecoveryModeHard => kRecoveryModeHard,
      kRecoveryModeSoft => kRecoveryModeSoft,
      _ => kRecoveryModeAuto,
    };
    final pcd = normalizePcdMood(raw[pcdKey]);
    if (mode != kRecoveryModeHard) {
      return RecoveryProfile(recoveryMode: mode, pcdMood: pcd);
    }
    final m = raw[minutesKey];
    final n = m is num
        ? m.toInt()
        : m is String
        ? int.tryParse(m.trim())
        : null;
    return RecoveryProfile(
      recoveryMode: mode,
      recoveryMinutes: (n ?? -1) < kRecoveryMinutesMin ? null : n!.clamp(kRecoveryMinutesMin, kRecoveryMinutesMax),
      pcdMood: pcd,
    );
  }
}

String? suggestRecoveryPreset({required List<String> intimateInto, List<String> intimateNotInto = const []}) {
  final into = intimateInto.join(' · ').toLowerCase();
  final not = intimateNotInto.join(' · ').toLowerCase();
  final multi = [
    'multi-orgasm',
    'multi orgasm',
    'multiple orgasm',
    'insatiable',
    'always ready',
    'always up for',
    'high sex drive',
    'high libido',
    'very sexual',
    'again and again',
    'no refractory',
    'no cooldown',
    'recovers fast',
    'recovers quickly',
    'recovers in minutes',
    'go again',
    'endless',
    'non-stop',
    'nonstop',
    'all day long',
  ].any(into.contains);
  final reserved = [
    'slow to warm',
    'takes a while',
    'takes some time',
    'takes me a while',
    'low sex drive',
    'low libido',
    'hardly ever',
    'rarely',
    'rare ',
    'delicate',
    'slow burn',
    'hard to arouse',
    'once in a while',
    'after a long',
    'easily over',
    'quick to fade',
  ].any((k) => into.contains(k) || not.contains(k));
  if (multi && !reserved) return 'none';
  if (reserved && !multi) return 'long';
  return null;
}

String? recoverySuggestionLine(String? suggestionKey) {
  if (suggestionKey == null) return null;
  final label = kRecoveryPresets.firstWhere((p) => p.key == suggestionKey).label;
  return 'Your intimacy notes read like "$label" may fit them — pick it '
      'above if you agree. Any preset except Auto or "Lock, length by '
      'personality" overrides the personality judge with a fixed length '
      'or a fixed window.';
}

String recoveryResolvesLine(RecoveryProfile profile, String sex) {
  final kind = profile.resolvedMode(sex);
  final minutes = profile.recoveryMinutes;
  final String kindLine;
  if (profile.recoveryMode == kRecoveryModeAuto) {
    final by = switch (normalizeCharacterSex(sex)) {
      kSexFemale => 'soft gate (card says female)',
      kSexMale => 'hard lock (card says male)',
      kSexOther => 'hard lock (sex not female — chosen here to change)',
      _ => 'hard lock (no structured sex — today\'s behavior)',
    };
    kindLine = 'Auto → $by';
  } else if (kind == kRecoveryModeSoft) {
    kindLine =
        'Soft gate — arousal stays up; a ~15 min tenderness window '
        'halves touch gains, and each peak within the hour costs more';
  } else {
    kindLine = 'Hard lock';
  }
  final length = minutes != null
      ? '$minutes min fixed (replaces the judge\'s number)'
      : 'length by the personality judge';
  return 'Resolves to: $kindLine — $length.';
}

String recoveryClockOffHint(int? minutes) => minutes == null
    ? 'With Passage of Time off, each reply of theirs is 15 minutes — '
          'the judge\'s length becomes that many replies.'
    : 'With Passage of Time off, $minutes min ≈ '
          '${(minutes + kRefractoryMinutesPerTurnHint - 1) ~/ kRefractoryMinutesPerTurnHint} '
          'replies (15 min per reply).';

String recoverySoftGateHint() =>
    'This gate has no length to set — the ~15 min tenderness window is '
    'fixed, about one reply of theirs with Passage of Time off.';

const int kRefractoryMinutesPerTurnHint = 15;
