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
  'grieving': 'grief',
  'heartbreak': 'grief',
  'heartbroken': 'grief',
  'jealous': 'jealousy',
  'jealousy': 'jealousy',
  'insecure': 'insecurity',
  'insecurity': 'insecurity',
  'embarrassment': 'embarrassment',
  'embarrassed': 'embarrassment',
  'disappointed': 'disappointment',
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

// Secondary vocabulary stays local. It must not change primary judgments,
// portrait mappings or the existing evaluator schema.
MoodTone? innerTone(String label) => switch (label) {
  'jealousy' || 'insecurity' => MoodTone.anxious,
  _ => moodToneOf(label),
};

// "Losing her" can mean a person or introduce a possession. Require
// an end or a clear continuation before treating "her" as the object.
final _personalLoss = RegExp(
  r'\b(?:lose|losing) (him|them|you|us|someone|each other|'
  r'her(?=$|[.,!?;:]| (?:to|again|forever|too|when|if|is|was|has|vanished|gone|resolved|lifted|disappeared)\b)|'
  r"my (?:partner|wife|husband|friend|family))\b(?!['’]s\b)",
);
final _separation = RegExp(
  r'\b(?:separation|abandonment|being abandoned|growing apart|drifting apart|'
  r'(?:lose|losing) (?:our |everyday )?time together|'
  r'leaving me|moving away|move away|'
  r'(?:long[ -]|of |about |the )distance|being apart)\b',
);
final _relocation = RegExp(
  r'\b(?:move|moving|relocate|relocating|relocation) (?:away|overseas|across the country|abroad)\b',
);
final _leaving = RegExp(
  r'\b(him|her|them|you|my (?:wife|husband|friend|partner|family)) leaving\b',
);

String? _lossSubject(String text) =>
    _personalLoss.firstMatch(text)?[1] ?? _leaving.firstMatch(text)?[1];

bool separationConcern(String label, String cause) =>
    (label == 'fear' || label == 'nervousness') &&
    mentionsSeparation(cause.toLowerCase());

bool mentionsSeparation(String text) =>
    _lossSubject(text) != null ||
    _separation.hasMatch(text) ||
    _relocation.hasMatch(text);

// Broad overlap is useful for reminders. Ending a specific fear takes
// stronger evidence than mentioning another person or a different move.
bool sameLossSubject(String why, String text) =>
    _lossSubject(why.toLowerCase()) == _lossSubject(text);

final _possessive = RegExp(
  r"\b(?:his|her|their|your|\w+['’]s) (?:own |hidden |private )?([a-z]+)\b",
);

bool anotherPersonsFeeling(String text) => _possessive
    .allMatches(text)
    .any((match) => feelingWords.containsKey(match[1]));

bool definiteResolution(String text) =>
    !text.contains('?') &&
    !RegExp(
      r"\b(not|never|if|may|might|maybe|unless|could|would|should|perhaps|whether|possibly|"
      r"hopefully|wish|wishing|hope|hoping|imagine|imagining|suppose|"
      r"dreams?|dreaming|dreamt|dreamed|imagined|hypothetical|hypothetically|"
      r"isn't|wasn't|hasn't|hadn't|haven't|didn't|aren't|weren't)\b",
    ).hasMatch(text.replaceAll('’', "'"));

// A clipped "losing her job" would change the lifetime if it became
// "losing her". Keep the following word inside the eight-word limit.
String shortFeelingCause(List<String> words, {int start = 0}) {
  if (words.length > start + 8 && words[start + 7].toLowerCase() == 'her') {
    start++;
  }
  return words.skip(start).take(8).join(' ');
}

// Require a definite change of plans in the accepted explanation. Mere
// comfort, a question or a proposal to cancel does not settle a worry.
bool relocationCancelled(String text, String why) =>
    definiteResolution(text) &&
    _lossSubject(why.toLowerCase()) == null &&
    RegExp(r'\b(?:move|moving|relocat\w*|separation|apart|distance|leaving)\b')
        .hasMatch(why.toLowerCase()) &&
    !RegExp(r"\b(?:his|her|their|\w+['’]s) (?:move|relocation)\b")
        .hasMatch(text) &&
    RegExp(
      r'\b(?:(?:move|relocation) (?:was |is |got |has been )?(?:cancelled|canceled|called off)|'
      r'(?:cancelled|canceled|called off) (?:the|our|my) (?:move|relocation)|'
      r'no (?:more |need for (?:the )?)?(?:move|relocation|separation))\b',
    ).hasMatch(text);

bool opposingFeelings(String a, String b) {
  int tone(String label) => switch (innerTone(label)) {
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
    if (innerTone(label) == innerTone(lead)) continue;
    final feeling = (
      label: label,
      clause: shortFeelingCause(clause.split(' ')),
    );
    if (opposingFeelings(label, lead)) return feeling;
    fallback ??= feeling;
  }
  return fallback;
}
