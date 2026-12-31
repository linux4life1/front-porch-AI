// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';

const innerLifeKey = 'innerLife';
const innerBeforeKey = 'innerLifeBefore';

class Feeling {
  const Feeling._(this.label, this.level, this.why, this.open, this.quiet);
  final String label, why;
  final int level, quiet;
  final bool open;
  Map<String, dynamic> get json => {
    'feeling': label,
    'level': level,
    'why': why,
    'share': open ? 'open' : 'private',
    'quiet': quiet,
  };

  static Feeling? read(Object? value) {
    if (value is! Map) return null;
    final label = value['feeling'],
        level = value['level'],
        quiet = value['quiet'],
        why = value['why'],
        share = value['share'];
    if (label is! String ||
        label.length > 32 ||
        canonicalMoodLabel(label) != label ||
        moodToneOf(label) == null ||
        level is! int ||
        level < 1 ||
        level > 3 ||
        quiet is! int ||
        quiet < 0 ||
        quiet > 3 ||
        (share != 'open' && share != 'private') ||
        why is! String ||
        !validCause(why)) {
      return null;
    }
    return Feeling._(label, level, why.trim(), share == 'open', quiet);
  }

  static bool validCause(String s) =>
      s.trim().isNotEmpty &&
      s.length <= 160 &&
      s.runes.length <= 80 &&
      s.trim().split(RegExp(r'\s+')).length <= 8 &&
      !RegExp(
        r'[\x00-\x1F\x7F-\x9F<>{}\[\]|\u2028-\u202E\u2066-\u2069]|(?:assistant|user|system|developer)\s*:',
        caseSensitive: false,
      ).hasMatch(s);

  Feeling? decay(int steps, [int count = 0]) =>
      level <= steps ? null : Feeling._(label, level - steps, why, open, count);
}

// Map free-form labels for secondary memory only. Preserve the primary mood.
String _feelingLabel(String mood) => switch (canonicalMoodLabel(mood)) {
  'wounded' || 'hurt' || 'hollow' => 'sadness',
  final label => label,
};

/// A cue lasts one reading. Restoring a stamp cannot replay a disclosure.
class InnerLife {
  const InnerLife.empty() : _slots = const {}, cue = null;
  InnerLife._(Map<String, Feeling> slots, [this.cue])
    : _slots = Map.unmodifiable(slots);
  final Map<String, Feeling> _slots;
  final Feeling? cue;
  Iterable<Feeling> get feelings => _slots.values;
  Map<String, dynamic> get json => {
    'v': 1,
    for (final e in _slots.entries) e.key: e.value.json,
  };
  String? get encoded => _slots.isEmpty ? null : jsonEncode(json);

  static InnerLife read(Object? data) {
    if (data == null) return const InnerLife.empty();
    if (data is String && data.length <= 2048) {
      try {
        data = jsonDecode(data);
      } on FormatException {
        data = null;
      }
    }
    if (data is! Map || data['v'] != 1) {
      debugPrint('[Inner Life] Ignored unreadable or unsupported state');
      return const InnerLife.empty();
    }
    final slots = <String, Feeling>{};
    for (final key in const ['A', 'B']) {
      final f = Feeling.read(data[key]);
      if (f != null && !slots.values.any((v) => v.label == f.label)) {
        slots[key] = f;
      }
    }
    return InnerLife._(slots);
  }

  // Prefer a repeated cause over a passing reaction during one run of
  // the same mood. Never reach past a missing or different mood stamp.
  static MoodState carrySource(
    MoodState previous,
    Iterable<MoodState> newestFirst,
  ) {
    if (previous.intensityRank != 3) return previous;
    final recent = newestFirst.take(4).iterator;
    if (!recent.moveNext() || recent.current != previous) return previous;
    String? nearest;
    String? last;
    bool repeated = false;
    while (recent.moveNext() && recent.current.label == previous.label) {
      final cause = recent.current.cause;
      repeated = cause == last && cause != previous.cause;
      last = cause;
      if (Feeling.validCause(cause)) nearest ??= cause;
    }
    if (repeated && last != null) {
      final clause = last.split(',').first.trim();
      if (clause.split(' ').length >= 3 && Feeling.validCause(clause)) {
        return previous.copyWith(cause: clause);
      }
    }
    if (previous.cause.split(' ').length > 8 && nearest != null) {
      return previous.copyWith(cause: nearest);
    }
    return previous;
  }

  InnerLife withoutLead(String label) {
    final lead = _feelingLabel(label);
    if (!feelings.any((f) => f.label == lead)) return this;
    return InnerLife._(
      {..._slots}..removeWhere((k, v) => v.label == lead),
      cue?.label == lead ? null : cue,
    );
  }

  InnerLife days(int count) => count <= 0
      ? this
      : InnerLife._({
          for (final e in _slots.entries) e.key: ?e.value.decay(count),
        });

  /// Only complete, accepted mood fields. Only use topic overlap for resolution. Never use
  /// hidden reasoning, raw replies, or relationship scores.
  InnerLife accept(
    MoodState previous,
    MoodState lead,
    String text, {
    String scene = '',
  }) {
    final fields = parseEvalJsonObject(text);
    final label = fields?['emotion'], intensity = fields?['emotion_intensity'];
    if (label is! String ||
        label.trim().isEmpty ||
        intensity is! String ||
        moodIntensityRank(intensity) == 0 ||
        canonicalMoodLabel(label) != canonicalMoodLabel(lead.label)) {
      return this;
    }
    final why = fields?['emotion_cause'];
    return advance(
      previous,
      lead,
      why is String ? cleanMoodCause(why) : '',
      scene: scene,
    );
  }

  InnerLife advance(
    MoodState previous,
    MoodState lead,
    String cause, {
    String scene = '',
  }) {
    final evidence = _Evidence(cause);
    final main = _feelingLabel(lead.label);
    final next = <String, Feeling>{};
    final fresh = <String>{};
    final candidate = evidence.secondary(main);
    for (final e in _slots.entries) {
      final f = e.value;
      if (f.label == main || evidence.resolves(f, scene, main)) continue;
      final quiet = f.quiet + 1;
      Feeling? updated = f.decay(quiet ~/ 4, quiet % 4);
      if (candidate == f.label && evidence.related(f)) {
        final level = (f.level + evidence.changeFor(f.label)).clamp(0, 3);
        if (level != f.level) {
          updated = level == 0
              ? null
              : Feeling._(f.label, level, f.why, f.open, 0);
          fresh.add(e.key);
        }
        if (updated != null && (evidence.shown || evidence.hidden)) {
          updated = Feeling._(
            updated.label,
            updated.level,
            updated.why,
            evidence.shown && !evidence.hidden,
            updated.quiet,
          );
          if (updated.open != f.open) fresh.add(e.key);
        }
      }
      if (updated != null) next[e.key] = updated;
    }

    // Carry a strong, unresolved mood across a genuine reversal only.
    final old = _feelingLabel(previous.label);
    final carry =
        candidate == null &&
        previous.intensityRank == 3 &&
        !_ambiguous(previous.label) &&
        !_ambiguous(lead.label) &&
        _opposite(old, main) &&
        !evidence.endsPrior(old) &&
        !evidence.denies(old) &&
        main != 'relief' &&
        cause.isNotEmpty;
    final add = evidence.disclosureOnly ? null : (carry ? old : candidate);
    final reason = carry
        ? previous.cause.split(' ').take(8).join(' ')
        : evidence.causeFor(add);
    if (add != null &&
        !_slots.values.any((f) => f.label == add) &&
        Feeling.validCause(reason)) {
      for (final key in const ['A', 'B']) {
        if (_slots.containsKey(key)) continue;
        next[key] = Feeling._(
          add,
          carry ? 2 : lead.intensityRank.clamp(1, 2),
          reason,
          !carry && evidence.shown && !evidence.hidden,
          0,
        );
        fresh.add(key);
        break;
      }
    }
    Feeling? chosen;
    var priority = 0;
    final ordered = <String, Feeling>{};
    for (final key in const ['A', 'B']) {
      final f = next[key];
      if (f == null) continue;
      ordered[key] = f;
      final score = fresh.contains(key)
          ? 4 + f.level
          : f.quiet == 2 && f.level > 1
          ? f.level
          : 0;
      if (score > priority) {
        chosen = f;
        priority = score;
      }
    }
    return InnerLife._(ordered, chosen);
  }

  // Only canonical labels enter generation. Never interpolate a stored cause.
  String replyCue({required bool group}) {
    final f = cue;
    if (f == null) return '';
    final expression = f.open && !group
        ? 'Let it show only if natural.'
        : 'Keep it unspoken. It may color a pause or small choice.';
    final label = f.label;
    return 'Underneath, there is also $label. Keep the lead mood intact. $expression';
  }
}

// Portraits map "overwhelmed" to fear even for joy, so skip that inference.
bool _ambiguous(String label) => const {
  'overwhelmed',
  'tearful_smile',
}.contains(label.toLowerCase().trim().replaceAll(' ', '_'));

bool _opposite(String a, String b) {
  int tone(String label) => switch (moodToneOf(label)) {
    MoodTone.lifted || MoodTone.warm => 1,
    MoodTone.low || MoodTone.anxious || MoodTone.sour => -1,
    _ => 0,
  };
  // Reassurance can lift the tone while a concern remains unresolved.
  final current = b == 'reassured' ? 1 : tone(b);
  return tone(a) * current < 0;
}

/// Conservative English evidence from the character's own mood explanation.
/// Other languages still support cross-turn inertia and decay.
class _Evidence {
  // Ending concealment opens a feeling. It doesn't end the feeling.
  static final _disclosure = RegExp(
    r'\bno longer (?:hiding|masking|concealing)\b',
  );
  _Evidence(String cause)
    : disclosureOnly = _disclosure.hasMatch(cause.toLowerCase()),
      text = cause.toLowerCase().replaceAll(_disclosure, 'openly expressing');
  final String text;
  final bool disclosureOnly;
  bool has(String pattern) => RegExp(pattern).hasMatch(text);
  bool get ended =>
      !has(r"\b(not|never|hasn't|hadn't|isn't)\b") &&
      has(
        r'\b(resolved|vanished|gone|lifted|disappeared|overcame|no longer|free of|let go of|faded away|put to rest)\b',
      );
  // Losing a shared routine can cause sadness without ending pride in
  // an achievement. A resolved concern must not return at a happy turn.
  bool endsPrior(String label) {
    if (!ended) return false;
    final tone = moodToneOf(label);
    return labels.contains(label) ||
        (tone != MoodTone.warm && tone != MoodTone.lifted);
  }

  bool denies(String label) =>
      labels.contains(label) &&
      has(r"\b(no|not|never|without|denied|isn't|wasn't|didn't)\b");
  bool get hidden => has(
    r'\b(hiding|hidden|hides|concealed|masking|masks|privately|secretly|suppressed|beneath|underneath|swallowing)\b',
  );
  bool get shown =>
      has(r'\b(admitted|admitting|shared my|openly|confessed|expressed my)\b');
  // Count "growing" only when it modifies the feeling, as in "growing worry".
  static final _change = RegExp(
    r'\b(deeper|growing|mounting|intensified|stronger|renewed|easing|eased|less|fading|softening|weaker)\b',
  );
  static final _before = RegExp(r'\b([a-z]+)(?: (?:is|was|has|has been))? $');
  static final _after = RegExp(r'^ ([a-z]+)\b');
  int changeFor(String label) {
    for (final match in _change.allMatches(text)) {
      final before = _before.firstMatch(text.substring(0, match.start))?[1];
      final after = _after.firstMatch(text.substring(match.end))?[1];
      if (_feelings[before] != label && _feelings[after] != label) continue;
      return switch (match[0]) {
        'easing' ||
        'eased' ||
        'less' ||
        'fading' ||
        'softening' ||
        'weaker' => -1,
        _ => 1,
      };
    }
    return 0;
  }

  static const _feelings = {
    'fear': 'fear',
    'terror': 'fear',
    'afraid': 'fear',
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
  Iterable<String> get labels sync* {
    for (final word in RegExp(r'\b[a-z]+\b').allMatches(text)) {
      final label = _feelings[word[0]];
      if (label != null) yield label;
    }
  }

  String causeFor(String? label) {
    final words = text.split(' ');
    final at = words.indexWhere((w) => _feelings[w] == label);
    // Keep the relevant clause if the judge put it late in the explanation.
    final start = words.length <= 8 ? 0 : at.clamp(0, words.length - 8);
    return words.skip(start).take(8).join(' ');
  }

  bool related(Feeling f) {
    final tokens = RegExp(r'\b[a-z]{4,}\b')
        .allMatches(f.why.toLowerCase())
        .map((m) => m[0]!)
        .where(
          (s) =>
              !_feelings.containsKey(s) &&
              !const {
                'with',
                'their',
                'that',
                'hiding',
                'from',
                'still',
                'about',
                'while',
                'over',
                'beneath',
                'underneath',
                'despite',
                'losing',
                'privately',
                'threat',
                'danger',
                'risk',
                'gone',
                'just',
                'they',
                'were',
                'have',
                'when',
                'what',
                'would',
                'will',
                'this',
              }.contains(s),
        );
    return tokens.any((s) {
      final stem = s.length > 4 && s.endsWith('s') && !s.endsWith('ss')
          ? s.substring(0, s.length - 1)
          : s;
      return text.contains(RegExp('\\b${stem}s?\\b'));
    });
  }

  // Scene overlap may identify an existing concern, never create one.
  bool resolves(Feeling f, String scene, String main) {
    if (!ended) return false;
    if (labels.contains(f.label)) {
      return related(f) || _Evidence(scene).related(f);
    }
    // Relief can name the threat without repeating its subject. Only
    // accept a subject from the scene if it is explicitly safe again.
    return (main == 'relief' || labels.contains('relief')) &&
        (moodToneOf(f.label) == MoodTone.anxious ||
            moodToneOf(f.label) == MoodTone.low) &&
        has(r'\b(threat|danger|risk|fear|terror|worry|anxiety)\b') &&
        (related(f) || _Evidence(scene).safeAgain(f));
  }

  bool safeAgain(Feeling f) => text.split(RegExp(r'[.!?\n]')).any((clause) {
    final part = _Evidence(clause);
    return part.has(r'\b(is|are|will be) (safe|secure|back on)\b') &&
        !part.has(r"\b(no|not|never|if|unless|isn't|aren't)\b") &&
        part.related(f);
  });

  String? secondary(String main) {
    // In "the opportunity is gone, but I am proud", pride is still present.
    final contrast = RegExp(
      r"\b(?:but|yet|though|although) (?:i am|i['’]m|i feel|i still feel|i remain) (.+)",
    ).firstMatch(text);
    if (contrast != null) {
      return _Evidence('privately ' + contrast[1]!).secondary(main);
    }
    if (ended ||
        has(
          r"\b(no|not|never|without|pretend|pretending|denied|his|her|their own|your|isn't|wasn't|didn't)\b",
        )) {
      return null;
    }
    final mixed =
        hidden ||
        shown ||
        has(
          r'\b(despite|alongside|clashes with|mixed with|torn between|conflicts with|even as|tinged with|behind)\b',
        );
    // In "pride masks fear" the second clause is the concealed one.
    final mask = RegExp(r'\b(?:masks|hides|conceals)\s+(.+)').firstMatch(text);
    final candidates = mask == null ? labels : _Evidence(mask[1]!).labels;
    for (final label in candidates) {
      if (label != main &&
          (mixed || changeFor(label) != 0) &&
          (moodToneOf(main) == null ||
              moodToneOf(label) != moodToneOf(main) ||
              has(r'\b(mixed with|alongside|tinged with)\b'))) {
        return label;
      }
    }
    return null;
  }
}
