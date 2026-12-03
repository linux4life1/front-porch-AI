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

import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' show AppDatabaseMemoryQueries, ObjectivesCompanion;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/chat.dart';
import 'package:front_porch_ai/services/chat/doors/objectives/objectives_door.dart';

class ObjectiveTurnOps {
  ObjectiveTurnOps(this._door, this._d);

  final ObjectivesDoor _door;
  final ObjectiveDeps _d;

  bool armed = false;

  ChatMessage? reply;

  bool get inTurn => armed || reply != null;

  void record(Map<String, dynamic> op) {
    final r = reply;
    final Map<String, dynamic> target = r != null
        ? (r.activeMetadata ??= <String, dynamic>{})
        : _d.hooks.pendingMetadata();
    final list = (target['objective_turn_ops'] ??= <dynamic>[]) as List;
    list.add(op);
  }

  List<int> cite() {
    final base = _d.hooks.historyBase();
    final messages = _d.session.messages;
    final r = reply;
    if (r != null) {
      final i = messages.lastIndexWhere((m) => identical(m, r));
      return i < 0 ? const [] : [persistMessagePosition(base: base, index: i)];
    }
    if (armed) {
      return [persistMessagePosition(base: base, index: messages.length)];
    }
    return const [];
  }

  Future<void> revert(ChatMessage rejectedMsg) async {
    final raw = rejectedMsg.activeMetadata?['objective_turn_ops'];
    if (raw is! List || raw.isEmpty) return;
    for (final entry in raw.reversed) {
      if (entry is! Map) continue;
      if (entry['op'] == 'today') {
        await _d.hooks.revertToday(entry);
        continue;
      }
      if (entry['op'] == 'mood') {
        final charId = entry['charId'] as String?;
        final prev = entry['prev'];
        if (charId != null && prev is Map) {
          _d.mood().writeMemberFromStamp(charId, prev);
        }
        continue;
      }
      final id = entry['id'] as String?;
      if (id == null || id.isEmpty) continue;
      try {
        await _invert(entry, id);
      } catch (e) {
        debugPrint('[Objective] Regen revert op failed (${entry['op']}): $e');
      }
    }
    debugPrint('[Objective] Regen reverted ${raw.length} turn op(s) from rejected message');
    if (_d.session.activeGroup != null) {
      await _door.loadObjectivesForCurrentSpeaker();
    } else {
      await _door.loadActiveObjectives();
    }
  }

  Future<void> _invert(Map<dynamic, dynamic> entry, String id) async {
    final db = _d.db;
    switch (entry['op']) {
      case 'created':
        await db.deleteObjective(id);
      case 'tasks_changed':
        final prev = entry['prev'];
        if (prev is String) {
          await db.updateObjective(ObjectivesCompanion(id: drift.Value(id), tasks: drift.Value(prev)));
        }
      case 'deactivated' || 'evicted':
        final restoresStatus = entry.containsKey('prevStatus');
        await db.updateObjective(
          ObjectivesCompanion(
            id: drift.Value(id),
            active: const drift.Value(true),
            status: restoresStatus ? drift.Value(entry['prevStatus'] as String?) : const drift.Value.absent(),
            endedAt: restoresStatus ? const drift.Value(null) : const drift.Value.absent(),
          ),
        );
      case 'status':
        await db.updateObjective(
          ObjectivesCompanion(id: drift.Value(id), status: drift.Value(entry['prev'] as String?)),
        );
      case 'demoted':
        final charId = entry['charId'] as String?;
        var otherPrimaryExists = false;
        if (charId != null && charId.isNotEmpty) {
          final current = await db.getObjectivesForCharacter(charId, chatId: _d.session.currentSessionId);
          otherPrimaryExists = current.any((o) => o.active && o.isPrimary && o.id != id);
        }
        if (!otherPrimaryExists) {
          await db.updateObjective(ObjectivesCompanion(id: drift.Value(id), isPrimary: const drift.Value(true)));
        }
    }
  }
}
