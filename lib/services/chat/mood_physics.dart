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

library;

import 'package:front_porch_ai/utils/emotion_labels.dart';

const String kMoodStampLabel = 'characterEmotion';
const String kMoodStampIntensity = 'emotionIntensity';
const String kMoodStampCause = 'emotionCause';
const String kMoodStampHeld = 'emotionHeldTurns';

enum MoodChange { held, stoked, moved }

enum MoodTone { sour, low, anxious, lifted, warm, charged }

class MoodState {
  const MoodState({this.label = '', this.intensity = '', this.cause = '', this.held = 0});

  final String label;
  final String intensity;
  final String cause;

  final int held;

  static const MoodState neutral = MoodState();

  bool get isNeutral => label.trim().isEmpty || label.trim() == 'neutral';

  int get intensityRank => moodIntensityRank(intensity);

  MoodState copyWith({String? label, String? intensity, String? cause, int? held}) => MoodState(
    label: label ?? this.label,
    intensity: intensity ?? this.intensity,
    cause: cause ?? this.cause,
    held: held ?? this.held,
  );

  Map<String, dynamic> toStamp() => {
    kMoodStampLabel: label,
    kMoodStampIntensity: intensity,
    kMoodStampCause: cause,
    kMoodStampHeld: held,
  };

  static MoodState fromStamp(Map<dynamic, dynamic>? stamp, MoodState fallback) {
    if (stamp == null) return fallback;
    final rawLabel = stamp[kMoodStampLabel];
    final rawIntensity = stamp[kMoodStampIntensity];
    final hasLabel = rawLabel is String;
    final cause = stamp[kMoodStampCause];
    final held = stamp[kMoodStampHeld];
    return MoodState(
      label: hasLabel ? rawLabel : fallback.label,
      intensity: rawIntensity is String ? rawIntensity : fallback.intensity,
      cause: cause is String ? cause : (hasLabel ? '' : fallback.cause),
      held: held is num ? held.toInt() : (hasLabel ? 0 : fallback.held),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MoodState &&
      other.label == label &&
      other.intensity == intensity &&
      other.cause == cause &&
      other.held == held;

  @override
  int get hashCode => Object.hash(label, intensity, cause, held);

  @override
  String toString() => 'MoodState($label, $intensity, "$cause", held $held)';
}

class MoodJudgeResult {
  const MoodJudgeResult({required this.label, required this.intensity, this.cause, this.change});

  final String label;
  final String intensity;

  final String? cause;

  final MoodChange? change;
}

int moodIntensityRank(String intensity) => switch (intensity.trim().toLowerCase()) {
  'strong' || 'high' || 'intense' => 3,
  'moderate' || 'medium' => 2,
  'mild' || 'low' || 'faint' => 1,
  _ => 0,
};

String moodIntensityWord(int rank) => switch (rank) {
  >= 3 => 'strong',
  2 => 'moderate',
  1 => 'mild',
  _ => '',
};

MoodChange? parseMoodChange(Object? raw) {
  if (raw == null) return null;
  if (raw is bool) return raw ? MoodChange.held : MoodChange.moved;
  final text = raw.toString().trim().toLowerCase();
  if (text.isEmpty) return null;
  if (text.startsWith('stok') || text.startsWith('fed')) {
    return MoodChange.stoked;
  }
  if (text.startsWith('held') ||
      text.startsWith('hold') ||
      text.startsWith('same') ||
      text == 'yes' ||
      text == 'y' ||
      text == 'true') {
    return MoodChange.held;
  }
  if (text.startsWith('mov') ||
      text.startsWith('chang') ||
      text.startsWith('new') ||
      text == 'no' ||
      text == 'n' ||
      text == 'false') {
    return MoodChange.moved;
  }
  return null;
}

String cleanMoodCause(String? raw) {
  if (raw == null) return '';
  var text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  text = text.replaceAll(RegExp(r'''^["'“”‘’]+|["'“”‘’]+$'''), '').trim();
  text = text.replaceAll(RegExp(r'[.。]+$'), '').trim();
  final lower = text.toLowerCase();
  if (lower.isEmpty ||
      lower == 'none' ||
      lower == 'n/a' ||
      lower == 'null' ||
      lower == 'nothing' ||
      lower == 'unknown') {
    return '';
  }
  final words = text.split(' ');
  if (words.length <= 12) return text;
  return words.take(12).join(' ');
}

String moodHoldWord(int held) {
  if (held >= 5) return 'for a while now';
  if (held >= 2) return 'still';
  return '';
}

String canonicalMoodLabel(String label) {
  final l = label.trim().toLowerCase().replaceAll(' ', '_');
  if (l.isEmpty) return '';
  return EmotionLabels.nuancedToStandard[l] ?? l;
}

const Map<String, MoodTone> _toneByCanonical = {
  'anger': MoodTone.sour,
  'annoyance': MoodTone.sour,
  'disgust': MoodTone.sour,
  'disapproval': MoodTone.sour,
  'sadness': MoodTone.low,
  'grief': MoodTone.low,
  'disappointment': MoodTone.low,
  'remorse': MoodTone.low,
  'fear': MoodTone.anxious,
  'nervousness': MoodTone.anxious,
  'confusion': MoodTone.anxious,
  'embarrassment': MoodTone.anxious,
  'joy': MoodTone.lifted,
  'amusement': MoodTone.lifted,
  'excitement': MoodTone.lifted,
  'optimism': MoodTone.lifted,
  'pride': MoodTone.lifted,
  'relief': MoodTone.lifted,
  'gratitude': MoodTone.lifted,
  'admiration': MoodTone.lifted,
  'approval': MoodTone.lifted,
  'love': MoodTone.warm,
  'affection': MoodTone.warm,
  'caring': MoodTone.warm,
  'desire': MoodTone.charged,
  'anticipation': MoodTone.charged,
  'curiosity': MoodTone.charged,
  'surprise': MoodTone.charged,
  'realization': MoodTone.charged,
};

MoodTone? moodToneOf(String label) => _toneByCanonical[canonicalMoodLabel(label)];

int easedMoodRank(int currentRank, int held) {
  if (currentRank <= 0) return currentRank;
  if (held == 3 || held == 6) return currentRank - 1 < 1 ? 1 : currentRank - 1;
  return currentRank;
}

MoodState applyMoodJudge({required MoodState stored, required MoodJudgeResult judged}) {
  final judgedLabel = judged.label.trim().toLowerCase();
  final judgedRank = moodIntensityRank(judged.intensity);
  final judgedCause = cleanMoodCause(judged.cause);

  var change = judged.change;
  if (stored.isNeutral) {
    change = MoodChange.moved;
  } else if (change == null) {
    final same = judgedLabel.isNotEmpty && canonicalMoodLabel(judgedLabel) == canonicalMoodLabel(stored.label);
    change = same ? MoodChange.held : MoodChange.moved;
  } else if (change != MoodChange.moved &&
      judgedLabel.isNotEmpty &&
      judgedLabel != 'neutral' &&
      canonicalMoodLabel(judgedLabel) != canonicalMoodLabel(stored.label)) {
    change = MoodChange.moved;
  }

  switch (change) {
    case MoodChange.moved:
      if (judgedLabel.isEmpty) return stored;
      if (judgedLabel == 'neutral') return const MoodState(label: 'neutral');
      return MoodState(
        label: judgedLabel,
        intensity: moodIntensityWord(
          judgedRank > 0 ? judgedRank : (stored.intensityRank > 0 ? stored.intensityRank : 2),
        ),
        cause: judgedCause,
        held: 0,
      );
    case MoodChange.stoked:
      return MoodState(
        label: stored.label,
        intensity: moodIntensityWord(judgedRank > 0 ? judgedRank : stored.intensityRank),
        cause: judgedCause.isNotEmpty ? judgedCause : stored.cause,
        held: 0,
      );
    case MoodChange.held:
      final held = stored.held + 1;
      final current = stored.intensityRank > 0 ? stored.intensityRank : 2;
      final eased = easedMoodRank(current, held);
      final rank = judgedRank > 0 && judgedRank < eased ? judgedRank : eased;
      return MoodState(
        label: stored.label,
        intensity: moodIntensityWord(rank),
        cause: stored.cause.isNotEmpty ? stored.cause : judgedCause,
        held: held,
      );
  }
}

MoodState easeMoodForDays(MoodState stored, int days) {
  if (days <= 0 || stored.isNeutral) return stored;
  var rank = stored.intensityRank > 0 ? stored.intensityRank : 2;
  for (var i = 0; i < days; i++) {
    if (rank <= 1) return MoodState.neutral;
    rank -= 1;
  }
  return stored.copyWith(intensity: moodIntensityWord(rank));
}
