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

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/database/database.dart' show GrowthMomentData;
import 'package:front_porch_ai/services/chat/growth_milestones.dart';

class MilestoneSurface {
  MilestoneSurface({
    required this.milestones,
    required this.sessionId,
    required this.userMessageCount,
    required this.popupsOn,
    required this.replyOwed,
    required this.onDecided,
    required this.notify,
  });

  final GrowthMilestones milestones;
  final String? Function() sessionId;
  final int Function() userMessageCount;
  final bool Function() popupsOn;

  final bool Function() replyOwed;

  final Future<void> Function() onDecided;
  final VoidCallback notify;

  GrowthMomentData? _showing;
  bool _replaying = false;

  int revision = 0;

  GrowthMomentData? get showing {
    final m = _showing;
    if (m == null || m.sessionId != sessionId()) return null;
    return m;
  }

  bool get replaying => showing != null && _replaying;

  Future<void> check({bool afterReply = false}) async {
    revision++; // a pass or a roll may have queued a moment
    if (showing != null || (!afterReply && replyOwed())) return;
    final s = sessionId();
    if (s == null) return;
    final count = userMessageCount();
    final next = await milestones.nextToShow(s, userMessages: count, popupsOn: popupsOn());
    if (next == null || showing != null || sessionId() != s) return;
    await milestones.markShown(next.id, count);
    _showing = next;
    _replaying = false;
    notify();
  }

  Future<MilestoneOutcome> answer(String id, {required bool accept}) async {
    final outcome = await milestones.decide(id, accept: accept);
    if (outcome != MilestoneOutcome.bogeyCapFull && _showing?.id == id) {
      _showing = null;
    }
    revision++;
    await onDecided();
    notify();
    return outcome;
  }

  Future<void> replay(String id) async {
    final s = sessionId();
    if (s == null) return;
    GrowthMomentData? found;
    for (final m in await milestones.momentsFor(s)) {
      if (m.id == id) found = m;
    }
    if (found == null) return;
    await milestones.markSeen(id);
    _showing = found;
    _replaying = found.status != 'pending';
    revision++;
    notify();
  }

  void forget(List<String> ids) {
    if (ids.isEmpty) return;
    if (ids.contains(_showing?.id)) {
      _showing = null;
      _replaying = false;
    }
    revision++;
    notify();
  }

  void dismiss() {
    if (_showing == null) return;
    _showing = null;
    _replaying = false;
    notify();
  }
}
