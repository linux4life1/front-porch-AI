// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/inner_life.dart';
import 'package:front_porch_ai/services/chat/realism_scope.dart';

/// A clock event may change characters who never got a reply stamp.
/// Keep just the participants whose two slots changed, on the event itself.
class InnerLifeDays {
  static const key = 'innerLifeDays';
  final RealismScope scope;
  final String? _session;
  final Map<String, InnerLife> _before;

  InnerLifeDays(this.scope)
    : _session = scope.session.currentSessionId,
      _before = !scope.realismSettings().innerLifeEnabled
          ? const {}
          : scope.session.activeGroup == null
          ? {'': scope.session.innerLife}
          : {
              for (final e in scope.groups.members.entries)
                e.key: e.value.innerLife,
            };

  void record(ChatMessage event) {
    if (_before.isEmpty || _session != scope.session.currentSessionId) return;
    final changes = <String, dynamic>{};
    for (final e in _before.entries) {
      final after = e.key.isEmpty
          ? scope.session.innerLife
          : scope.groups.members[e.key]?.innerLife;
      if (after == null || e.value.encoded == after.encoded) continue;
      changes[e.key] = {'before': e.value.json, 'after': after.json};
    }
    if (changes.isEmpty) return;
    final meta = event.activeMetadata ?? <String, dynamic>{};
    meta[key] = changes;
    event.activeMetadata = meta;
    if (event.isUser) event.metadata = meta;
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
