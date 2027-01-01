// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/services/chat/eval_json_merge.dart';
import 'package:front_porch_ai/services/chat/inner_feeling.dart';
import 'package:front_porch_ai/services/chat/inner_life_language.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';

export 'package:front_porch_ai/services/chat/inner_feeling.dart' show Feeling;

const innerLifeKey = 'innerLife';
const innerBeforeKey = 'innerLifeBefore';

// Map free-form labels for secondary memory only. Preserve the primary mood.
String _feelingLabel(String mood) => switch (canonicalMoodLabel(mood)) {
  'wounded' || 'hurt' || 'hollow' => 'sadness',
  'jealous' => 'jealousy',
  'insecure' => 'insecurity',
  'heartbreak' => 'grief',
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

  // A chat preference, deliberately excluded from swipe and day stamps.
  String? encodeSession(bool enabled) =>
      enabled ? encoded : jsonEncode({...json, 'enabled': false});

  static ({InnerLife life, bool enabled}) readSession(String? raw) {
    final data = _decode(raw);
    return (
      life: _readMap(data),
      enabled: data is! Map || data['v'] != 1 || data['enabled'] != false,
    );
  }

  static InnerLife read(Object? data) => _readMap(_decode(data));

  static Object? _decode(Object? data) {
    if (data is String && data.length <= 2048) {
      try {
        data = jsonDecode(data);
      } on FormatException {
        data = null;
      }
    }
    return data;
  }

  static InnerLife _readMap(Object? data) {
    if (data == null) return const InnerLife.empty();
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

  InnerLife withoutLead(String label, {bool retainLasting = false}) {
    final lead = _feelingLabel(label);
    if (!feelings.any((f) => f.label == lead)) return this;
    return InnerLife._(
      {..._slots}..removeWhere(
        (k, v) => v.label == lead && !(retainLasting && v.lasting),
      ),
      cue?.label == lead ? null : cue,
    );
  }

  InnerLife days(int count) => count <= 0
      ? this
      : InnerLife._({
          for (final e in _slots.entries) e.key: ?e.value.afterDays(count),
        });

  /// Only a complete accepted reading can advance the slots. The visible
  /// scene can recall or resolve an existing topic, never create one.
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
    final topic = _Evidence(scene);
    final main = _feelingLabel(lead.label);
    final next = <String, Feeling>{};
    final fresh = <String>{};
    final reminders = <String>{};
    final contrast = contrastedFeeling(evidence.text, main);
    final candidate = contrast?.label ?? evidence.secondary(main);
    for (final e in _slots.entries) {
      final f = e.value;
      if (evidence.resolves(f, topic, main)) continue;
      // Keep the cause through a temporary change of lead, but don't
      // show or inject the same emotion twice.
      final leading = f.label == main;
      if (leading && !f.lasting) continue;
      final matches = (candidate == f.label || leading) && evidence.related(f);
      final change = matches ? evidence.changeFor(f.label) : 0;
      final shown = matches && (evidence.shown || evidence.hidden)
          ? evidence.shown && !evidence.hidden
          : f.open;
      final updated = f.afterReading(change: change, shown: shown);
      if (updated == null) continue;
      next[e.key] = updated;
      if (leading) continue;
      if (change > 0 || (change < 0 && f.level > 1) || shown != f.open) {
        fresh.add(e.key);
      } else if (updated.lasting &&
          f.quiet >= 3 &&
          !evidence.ended &&
          !evidence.denies(f.label) &&
          (evidence.related(f) || topic.related(f))) {
        reminders.add(e.key);
      }
    }

    // An unresolved fear of loss can outlast a return to calm.
    final old = _feelingLabel(previous.label);
    final carry =
        candidate == null &&
        old != main &&
        !_ambiguous(previous.label) &&
        !_ambiguous(lead.label) &&
        ((previous.intensityRank == 3 && opposingFeelings(old, main)) ||
            separationConcern(old, previous.cause)) &&
        !evidence.endsPrior(old) &&
        !evidence.denies(old) &&
        main != 'relief' &&
        cause.isNotEmpty;
    final add = evidence.disclosureOnly ? null : (carry ? old : candidate);
    final reason = carry
        ? shortFeelingCause(previous.cause.split(' '))
        : contrast?.clause ?? evidence.causeFor(add);
    final separation = add != null && separationConcern(add, reason);
    // A repeated or easing feeling at its deadline must not be born
    // again just because its own slot opened on this reading.
    final duplicate = separation
        ? next.values.any((f) => f.unresolved)
        : _slots.values.any((f) => f.label == add);
    if (add != null && !duplicate) {
      // Keep one slot per label. A passing fear shouldn't crowd out
      // a newly named separation, even when the other slot is occupied.
      final same = next.entries.where((e) => e.value.label == add).firstOrNull;
      final key =
          same?.key ??
          const ['A', 'B'].where((key) => !next.containsKey(key)).firstOrNull;
      if (key != null) {
        final feeling = Feeling.create(
          add,
          (carry ? previous : lead).intensityRank.clamp(1, 2),
          reason,
          !carry && evidence.shown && !evidence.hidden,
        );
        if (feeling != null) {
          next[key] = feeling;
          fresh.add(key);
        }
      }
    }
    String? chosen;
    var priority = 0;
    final ordered = <String, Feeling>{};
    for (final key in const ['A', 'B']) {
      final f = next[key];
      if (f == null) continue;
      ordered[key] = f;
      final score = fresh.contains(key)
          ? 8 + f.level
          : reminders.contains(key)
          ? 4 + f.level
          : f.label != main && f.turns == 2 && f.quiet == 2 && f.level > 1
          ? f.level
          : 0;
      if (score > priority) {
        chosen = key;
        priority = score;
      }
    }
    if (chosen != null && reminders.contains(chosen)) {
      ordered[chosen] = ordered[chosen]!.recalled();
    }
    return InnerLife._(ordered, ordered[chosen]);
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
      definiteResolution(text) &&
      has(
        r'\b(resolved|vanished|gone|lifted|disappeared|overcame|no longer|free of|let go of|faded away|put to rest)\b',
      );
  // Losing a shared routine can cause sadness without ending pride in
  // an achievement. A resolved concern must not return at a happy turn.
  bool endsPrior(String label) {
    if (!ended) return false;
    final tone = innerTone(label);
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
      if (feelingWords[before] != label && feelingWords[after] != label) {
        continue;
      }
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

  Iterable<String> get labels sync* {
    for (final word in RegExp(r'\b[a-z]+\b').allMatches(text)) {
      final label = feelingWords[word[0]];
      if (label != null) yield label;
    }
  }

  String causeFor(String? label) {
    final words = text.split(' ');
    final at = words.indexWhere((w) => feelingWords[w] == label);
    // Keep the relevant clause if the judge put it late in the explanation.
    final start = words.length <= 8 ? 0 : at.clamp(0, words.length - 8);
    return shortFeelingCause(words, start: start);
  }

  bool related(Feeling f) {
    if (text.isEmpty) return false;
    if (f.unresolved && mentionsSeparation(text)) return true;
    final tokens = RegExp(r'\b[a-z]{4,}\b')
        .allMatches(f.why.toLowerCase())
        .map((m) => m[0]!)
        .where(
          (s) =>
              !feelingWords.containsKey(s) &&
              !const {
                'with',
                'their',
                'that',
                'hiding',
                'hidden',
                'hides',
                'behind',
                'masking',
                'confessed',
                'admitted',
                'openly',
                'alongside',
                'mixed',
                'feeling',
                'them',
                'because',
                'there',
                'something',
                'being',
                'only',
                'before',
                'after',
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
  bool resolves(Feeling f, _Evidence scene, String main) {
    if (!definiteResolution(text)) return false;
    // The subject and its ending must belong to the same clause.
    final clauses = text.split(RegExp(r'[,;.!]|\b(?:but|while|yet|and)\b'));
    if (clauses.length == 1) return _resolvesClause(f, scene, main);
    return clauses.any(
      (s) => _Evidence(s.trim())._resolvesClause(f, scene, main),
    );
  }

  bool _resolvesClause(Feeling f, _Evidence scene, String main) {
    if (anotherPersonsFeeling(text)) return false;
    if (f.unresolved && main == 'relief' && relocationCancelled(text, f.why)) {
      return true;
    }
    if (!ended) return false;
    if (f.unresolved && !sameLossSubject(f.why, text)) return false;
    if (labels.contains(f.label) ||
        (f.unresolved && labels.any((l) => separationConcern(l, text)))) {
      // An explicit subject in the reading wins over scene overlap.
      // A fear of flying can end during a conversation about separation.
      return related(f) ||
          (!has(r'\b(?:of|over|about|for)\s+\w+') && scene.related(f));
    }
    // Relief can name the threat without repeating its subject. Only
    // accept a subject from the scene if it is explicitly safe again.
    return (main == 'relief' || labels.contains('relief')) &&
        (innerTone(f.label) == MoodTone.anxious ||
            innerTone(f.label) == MoodTone.low) &&
        has(r'\b(threat|danger|risk|fear|terror|worry|anxiety)\b') &&
        (related(f) || scene.safeAgain(f));
  }

  bool safeAgain(Feeling f) => text.split(RegExp(r'[.!?\n]')).any((clause) {
    final part = _Evidence(clause);
    return part.has(r'\b(is|are|will be) (safe|secure|back on)\b') &&
        !part.has(r"\b(no|not|never|if|unless|isn't|aren't)\b") &&
        part.related(f);
  });

  String? secondary(String main) {
    // "Fear of losing her" belongs to the speaker. "Her fear" does not.
    final ownership = text.replaceAll(
      RegExp(r'\b(?:(?:lose|losing) her|her leaving)\b'),
      '',
    );
    if (ended ||
        anotherPersonsFeeling(text) ||
        RegExp(
          r"\b(no|not|never|without|pretend|pretending|denied|his|her|their own|your|isn't|wasn't|didn't)\b",
        ).hasMatch(ownership)) {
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
          (innerTone(main) == null ||
              innerTone(label) != innerTone(main) ||
              has(r'\b(mixed with|alongside|tinged with)\b'))) {
        return label;
      }
    }
    return null;
  }
}
