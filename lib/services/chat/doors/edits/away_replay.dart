// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart' show listEquals;
import 'package:front_porch_ai/models/models.dart';

import '../../away_self_care.dart';
import '../../body_clock.dart';

/// Restore the pre-beat snapshot, then replay only the same uninterrupted
/// absence. A later return, independent wear or long skip is a boundary.
AwayCareResult? replayAwayAfterDelete(
  ChatMessage deleted,
  Iterable<ChatMessage> following,
  String id, {
  AwayCare? live,
}) {
  final meta = deleted.activeMetadata;
  final pre = meta?[kAwayCareBefore];
  final bars = presentBodiesFromMeta(meta?[kNeedsPreWearByMember])[id];
  if (pre is! Map || pre[id] is! Map || bars == null) return null;
  final carry = presentCarriesFromMeta(meta?[kNeedsPreWearCarryByMember])[id];
  AwayCareResult state = (bars: bars, carry: carry ?? <String, double>{}, care: AwayCare.from(pre[id]));
  final post = meta?[kAwayCareAfter];
  if (post is! Map || post[id] is! Map) return null;
  var expected = AwayCare.from(post[id]);
  bool continuous(AwayCare value) =>
      expected.kind == value.kind && expected.elapsed == value.elapsed && listEquals(expected.recent, value.recent);
  final steps = <void Function()>[];
  for (final row in following) {
    final data = row.activeMetadata;
    if (data == null) continue;
    final worn = data[kNeedsWornByMember];
    if (worn is! Map || !worn.containsKey(id)) continue;
    final after = data[kAwayCareAfter];
    final record = after is Map ? after[id] : null;
    if (record is! Map) return null;
    final prior = data[kAwayCareBefore];
    if (prior is! Map || prior[id] is! Map || !continuous(AwayCare.from(prior[id]))) return null;
    expected = AwayCare.from(record);
    final minutes = record['minutes'];
    final end = DateTime.tryParse(record['end'].toString());
    final enabled = record['enabled'];
    if (minutes is! int || minutes <= 0 || minutes > 180 || end == null || enabled is! List) {
      return null;
    }
    final before = state;
    state = advanceAwayCare(
      care: before.care,
      current: before.bars,
      carry: before.carry,
      minutes: minutes,
      end: end,
      pace: BodyPace.parse(record['pace'].toString()),
      enabled: enabled.whereType<String>().toList(),
      enjoysLowHygiene: record['lowHygiene'] == true,
    );
    final next = state;
    steps.add(() {
      void stamp(String key, Object value) {
        final current = data[key];
        data[key] = <String, dynamic>{if (current is Map) ...Map<String, dynamic>.from(current), id: value};
      }

      stamp(kNeedsPreWearByMember, before.bars);
      stamp(kNeedsPreWearCarryByMember, before.carry);
      stamp(kNeedsWornByMember, next.bars);
      stamp(kAwayCareBefore, before.care.toJson());
      stamp(kAwayCareAfter, {...(Map.of(record)..remove('kind')), ...next.care.toJson(), 'carry': next.carry});
    });
  }
  if (live != null && !continuous(live)) return null;
  for (final apply in steps) {
    apply();
  }
  return state;
}
