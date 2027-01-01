// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/services/chat/inner_life_language.dart';
import 'package:front_porch_ai/services/chat/mood_physics.dart';

/// Count accepted readings for this speaker and elapsed story days separately.
/// A deadline is independent of the current strength. A null deadline requires
/// resolution. Derive the policy from the saved evidence, never a model field.
enum _Persistence {
  fleeting(4, 1),
  ordinary(8, 2),
  setback(10, 3),
  achievement(18, 5),
  insecurity(30, 7),
  grief(84, 14),
  separation(null, null);

  const _Persistence(this.readings, this.days);
  final int? readings, days;

  static int get maxTurns => grief.readings!;
  static int get maxDays => grief.days!;

  bool expired(int turns, int elapsedDays) =>
      (readings != null && turns >= readings!) ||
      (days != null && elapsedDays >= days!);

  static _Persistence forCause(String label, String why) => switch (label) {
    'embarrassment' => fleeting,
    'disappointment' => setback,
    'pride' || 'excitement' => achievement,
    'insecurity' || 'jealousy' => insecurity,
    'grief' => grief,
    _ => separationConcern(label, why) ? separation : ordinary,
  };
}

class Feeling {
  const Feeling._(
    this.label,
    this.level,
    this.why,
    this.open,
    this.quiet,
    this.turns,
    this.days,
  );
  final String label, why;
  final int level, quiet, turns, days;
  final bool open;
  _Persistence get _policy => _Persistence.forCause(label, why);
  bool get unresolved => _policy == _Persistence.separation;
  bool get lasting =>
      _policy != _Persistence.fleeting && _policy != _Persistence.ordinary;

  Map<String, dynamic> get json => {
    'feeling': label,
    'level': level,
    'why': why,
    'share': open ? 'open' : 'private',
    'quiet': quiet,
    'turns': turns,
    'days': days,
  };

  static Feeling? create(String label, int level, String why, bool open) {
    if (canonicalMoodLabel(label) != label ||
        innerTone(label) == null ||
        level < 1 ||
        level > 3 ||
        !validCause(why)) {
      return null;
    }
    return Feeling._(label, level, why.trim(), open, 0, 0, 0);
  }

  static Feeling? read(Object? value) {
    if (value is! Map) return null;
    final label = value['feeling'],
        level = value['level'],
        quiet = value['quiet'],
        why = value['why'],
        share = value['share'];
    // The old slot only recorded progress within a four-reading step.
    final turns = value['turns'] ?? quiet;
    final days = value['days'] ?? 0;
    if (label is! String ||
        label.length > 32 ||
        level is! int ||
        quiet is! int ||
        quiet < 0 ||
        quiet > 3 ||
        turns is! int ||
        turns < 0 ||
        turns > _Persistence.maxTurns ||
        days is! int ||
        days < 0 ||
        days > _Persistence.maxDays ||
        (share != 'open' && share != 'private') ||
        why is! String) {
      return null;
    }
    final parsed = create(label, level, why, share == 'open');
    if (parsed == null || parsed._policy.expired(turns, days)) return null;
    return Feeling._(label, level, parsed.why, parsed.open, quiet, turns, days);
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

  // Time can bring a reaction down to mild without settling its cause.
  Feeling? afterDays(int count) {
    final elapsed = days + count;
    if (_policy.expired(turns, elapsed)) return null;
    return Feeling._(
      label,
      (level - count).clamp(1, 3),
      why,
      open,
      3,
      turns,
      elapsed.clamp(0, _Persistence.maxDays),
    );
  }

  Feeling? afterReading({required int change, required bool shown}) {
    final reinforced = change > 0;
    final age = reinforced ? 0 : turns + 1;
    if (!reinforced && _policy.expired(age, days)) return null;
    final delta = change != 0 ? change : (age % 4 == 0 ? -1 : 0);
    return Feeling._(
      label,
      (level + delta).clamp(1, 3),
      why,
      shown,
      change != 0 || shown != open ? 0 : (quiet + 1).clamp(0, 3),
      age.clamp(0, _Persistence.maxTurns),
      reinforced ? 0 : days,
    );
  }

  Feeling recalled() => Feeling._(label, level, why, open, 0, turns, days);
}
