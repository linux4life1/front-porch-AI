// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/mood_registers.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';
import 'package:front_porch_ai/services/chat/story_clock.dart';

/// A clock event may change characters who never got a reply stamp.
/// Keep changes on the event, including elapsed days for rescoring the speaker.
class InnerLifeDays {
  static const key = 'innerLifeDays';
  final RealismScope scope;
  final String? _session;
  final int _startDay;
  final Map<String, InnerLife> _before;

  InnerLifeDays(this.scope)
    : _session = scope.session.currentSessionId,
      _startDay = scope.time().dayCount,
      _before = !scope.realismSettings().innerLifeEnabled
          ? const {}
          : scope.session.activeGroup == null
          ? {'': scope.session.innerLife}
          : {
              for (final e in scope.groups.members.entries)
                e.key: e.value.innerLife,
            };

  void record(ChatMessage event, {int? manualDays}) {
    if (_before.isEmpty || _session != scope.session.currentSessionId) return;
    final meta = event.activeMetadata ?? <String, dynamic>{};
    final prior = meta[key];
    final changes = <String, dynamic>{
      if (manualDays != null && prior is Map) ...prior.cast<String, dynamic>(),
    };
    final days = manualDays ?? scope.time().dayCount - _startDay;
    final speaker = scope.session.activeGroup == null ? '' : event.characterId;
    for (final e in _before.entries) {
      final after = e.key.isEmpty
          ? scope.session.innerLife
          : scope.groups.members[e.key]?.innerLife;
      if (after == null) continue;
      // A different reading may introduce a feeling even if the first
      // reading left both slots empty or they expired on an earlier nudge.
      if (e.value.encoded == after.encoded &&
          (days <= 0 ||
              event.isUser ||
              e.key != speaker ||
              !MoodRegisters(scope).enabledFor(speaker))) {
        continue;
      }
      final previous = changes[e.key];
      changes[e.key] = {
        'before': previous is Map ? previous['before'] : e.value.json,
        'after': after.json,
        if (days > 0)
          'elapsed': days + (previous is Map ? _elapsed(meta, previous) : 0),
      };
    }
    if (changes.isEmpty) return;
    meta[key] = changes;
    event.activeMetadata = meta;
    if (event.isUser) event.metadata = meta;
  }

  // With no accepted reading the speaker's state at generation already
  // includes any player skip. Only the reply's own clock event comes later.
  static Object? beforeReading(ChatMessage msg, String id) {
    final meta = msg.activeMetadata;
    final stamp = meta?['realism_state'];
    return meta?[innerBeforeKey] ??
        states(msg, before: true)[id]?.json ??
        (stamp is Map ? stamp[innerLifeKey] : null);
  }

  static int _elapsed(Map<String, dynamic> meta, Map event) {
    final elapsed = event['elapsed'];
    if (elapsed is int && elapsed > 0) return elapsed;
    // Legacy events predate the counter. Manual nudges can replace the
    // clock pair, so new events keep the actual cumulative forward steps.
    final start = meta['story_clock_before'], end = meta['story_clock_after'];
    final before = start is String ? StoryClock.parse(start) : null;
    final after = end is String ? StoryClock.parse(end) : null;
    if (before == null || after == null) return 0;
    if (after.isBefore(before)) return 0;
    return StoryClock.dateOnly(after)
        .difference(StoryClock.dateOnly(before))
        .inDays;
  }

  // A rescore replaces one speaker's reading. Keep the original variant's
  // time and all other members' transitions intact for swipe and reload.
  static InnerLife replay(
    Map<String, dynamic> meta,
    String id,
    InnerLife reading,
  ) {
    final events = meta[key];
    if (events is! Map || events[id] is! Map) return reading;
    final days = _elapsed(meta, events[id] as Map);
    final after = reading.days(days);
    meta[key] = <String, dynamic>{
      ...events.cast<String, dynamic>(),
      id: {'before': reading.json, 'after': after.json, 'elapsed': days},
    };
    return after;
  }

  static Map<String, InnerLife> states(ChatMessage msg, {bool before = false}) {
    final events = msg.activeMetadata?[key];
    if (events is! Map) return const {};
    return {
      for (final e in events.entries)
        if (e.key is String && e.value is Map)
          e.key as String: InnerLife.read(e.value[before ? 'before' : 'after']),
    };
  }

  static void restore(
    RealismScope scope,
    ChatMessage msg, {
    bool before = false,
    String? except,
  }) {
    for (final e in states(msg, before: before).entries) {
      if (e.key == except) continue;
      if (scope.session.activeGroup == null) {
        if (e.key.isEmpty) scope.session.innerLife = e.value;
      } else if (scope.groups.members.containsKey(e.key)) {
        scope.groups.members[e.key]!.innerLife = e.value;
        if (scope.groups.currentSpeakerId() == e.key) {
          scope.session.innerLife = e.value;
        }
      }
    }
  }
}
