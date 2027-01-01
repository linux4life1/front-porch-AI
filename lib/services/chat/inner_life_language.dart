// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/mood_physics.dart';

const feelingWords = {
  'fear': 'fear',
  'terror': 'fear',
  'afraid': 'fear',
  'scared': 'fear',
  'terrified': 'fear',
  'worried': 'nervousness',
  'anxious': 'nervousness',
  'nervous': 'nervousness',
  'sad': 'sadness',
  'happy': 'joy',
  'excited': 'excitement',
  'thrilled': 'excitement',
  'grateful': 'gratitude',
  'relieved': 'relief',
  'worry': 'nervousness',
  'anxiety': 'nervousness',
  'pride': 'pride',
  'proud': 'pride',
  'anger': 'anger',
  'angry': 'anger',
  'grief': 'grief',
  'sadness': 'sadness',
  'guilt': 'remorse',
  'shame': 'embarrassment',
  'hope': 'optimism',
  'gratitude': 'gratitude',
  'affection': 'affection',
  'love': 'love',
  'joy': 'joy',
  'relief': 'relief',
  'regret': 'remorse',
  'excitement': 'excitement',
  'disappointment': 'disappointment',
  'resentment': 'anger',
};

bool opposingFeelings(String a, String b) {
  int tone(String label) => switch (moodToneOf(label)) {
    MoodTone.lifted || MoodTone.warm => 1,
    MoodTone.low || MoodTone.anxious || MoodTone.sour => -1,
    _ => 0,
  };
  // Reassurance can lift the tone while a concern remains unresolved.
  final current = b == 'reassured' ? 1 : tone(b);
  return tone(a) * current < 0;
}

// The judge writes short first-person fragments. Only take a feeling at
// the start of a clause. "Proud of her" is ours, "she is proud" is hers.
final _contrast = RegExp(r'\s*[,;]?\s*\b(?:but|yet|though|although)\s+');
final _ownFeeling = RegExp(
  r"^(?:(?:i am|i['’]m|i feel|i still feel|i remain|my|i) )?(?:still |also |very )?([a-z]+)\b",
);
final _excluded = RegExp(
  r"\b(?:not|never|no longer|gone|vanished|disappeared|ended|resolved|pretending|feigning)\b",
);

/// An existing mood can hold while this turn names a competing feeling.
/// Inputs are the accepted judge's explanation and lead, never player text.
({String label, String clause})? contrastedFeeling(String cause, String lead) {
  final split = _contrast.firstMatch(cause);
  if (split == null) return null;
  final before = cause.substring(0, split.start).trim();
  final after = cause.substring(split.end).trim();
  // With a sad lead and "proud but scared", preserve the positive side
  // first. Otherwise prefer the new clause over the opening one.
  ({String label, String clause})? fallback;
  for (final clause in [after, before]) {
    final word = _ownFeeling.firstMatch(clause)?[1];
    final label = feelingWords[word];
    if (label == null || label == lead || _excluded.hasMatch(clause)) continue;
    if (moodToneOf(label) == moodToneOf(lead)) continue;
    final feeling = (label: label, clause: clause.split(' ').take(8).join(' '));
    if (opposingFeelings(label, lead)) return feeling;
    fallback ??= feeling;
  }
  return fallback;
}
