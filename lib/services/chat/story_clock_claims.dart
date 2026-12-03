// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure: pull a PRESENT story-clock time out of a reply. Used after
// generation so the sidebar matches what they just said (the Senjumaru
// 8:05-vs-6am class). Think-blocks are stripped — those quote the
// injection, not the fiction.

import 'package:front_porch_ai/utils/utils.dart';

const int kNamedClockMaxDeltaHours = 6;

const Map<String, int> _kSpokenHour = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
};

DateTime? clockNamedInReply(String reply, DateTime current) {
  final text = stripThinkTags(reply).replaceAll('\u2018', "'").replaceAll('\u2019', "'");
  if (text.isEmpty) return null;

  final claims = <({int hour, int minute, int index})>[];

  for (final m in _ampm.allMatches(text)) {
    if (_boundIsNotPresent(text, m.start)) continue;
    final hourRaw = int.tryParse(m.group(1)!);
    if (hourRaw == null || hourRaw < 1 || hourRaw > 12) continue;
    final minute = int.tryParse(m.group(2) ?? '0') ?? 0;
    if (minute > 59) continue;
    final pm = m.group(3)!.toLowerCase().startsWith('p');
    claims.add((hour: _to24(hourRaw, pm: pm), minute: minute, index: m.start));
  }

  for (final m in _spokenInPeriod.allMatches(text)) {
    if (_boundIsNotPresent(text, m.start)) continue;
    final hourRaw = int.tryParse(m.group(1) ?? '') ?? _kSpokenHour[m.group(2)!.toLowerCase()];
    if (hourRaw == null || hourRaw < 1 || hourRaw > 12) continue;
    final minute = int.tryParse(m.group(3) ?? '0') ?? 0;
    if (minute > 59) continue;
    final period = m.group(4)!.toLowerCase();
    claims.add((hour: _hourInPeriod(hourRaw, period), minute: minute, index: m.start));
  }

  if (claims.isEmpty) {
    final dawn = _bareDawn.firstMatch(text);
    if (dawn != null && !_boundIsNotPresent(text, dawn.start)) {
      return _namedTimeToday(current, 6, 0);
    }
    return null;
  }

  claims.sort((a, b) => a.index.compareTo(b.index));
  final last = claims.last;
  return _namedTimeToday(current, last.hour, last.minute);
}

final _ampm = RegExp(r"\b(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)\b", caseSensitive: false);

final _spokenInPeriod = RegExp(
  r"\b(?:at|it's|it is|now)\s+"
  r"(?:(\d{1,2})|(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve))"
  r"(?::(\d{2}))?\s+in the (morning|afternoon|evening|night)\b",
  caseSensitive: false,
);

final _bareDawn = RegExp(r"\b(?:it's|it is|in the)\s+dawn\b", caseSensitive: false);

final _notPresent = RegExp(
  r'(?:^|\W)(until|by|before|after|past|around|about|tomorrow|tonight|'
  r'another|for|in|at|till|til|since|from|toward|towards|was|were)\s+$',
  caseSensitive: false,
);

bool _boundIsNotPresent(String text, int start) {
  final lead = text.substring(start > 24 ? start - 24 : 0, start);
  if (_notPresent.hasMatch(lead)) return true;
  final trimmed = lead.trimRight().toLowerCase();
  if (trimmed.endsWith('it is') || trimmed.endsWith("it's")) return false;
  return trimmed.endsWith(' is') || trimmed.endsWith("'s");
}

int _to24(int hour12, {required bool pm}) {
  if (hour12 == 12) return pm ? 12 : 0;
  return pm ? hour12 + 12 : hour12;
}

int _hourInPeriod(int hour12, String period) {
  return switch (period) {
    'afternoon' || 'evening' => hour12 == 12 ? 12 : hour12 + 12,
    'night' => hour12 >= 6 && hour12 < 12 ? hour12 + 12 : (hour12 == 12 ? 0 : hour12),
    _ => hour12 == 12 ? 0 : hour12,
  };
}

DateTime? _namedTimeToday(DateTime current, int hour, int minute) {
  final today = DateTime.utc(current.year, current.month, current.day, hour, minute);
  final abs = today.difference(current).inMinutes.abs();
  if (abs > kNamedClockMaxDeltaHours * 60) return null;
  if (abs == 0) return null; // already agrees
  return today;
}
