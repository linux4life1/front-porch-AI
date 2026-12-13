// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/chat/realism_snapshot.dart';
import 'package:front_porch_ai/services/chat/relationship_service/trust_ladder.dart';

typedef TrustSwing = ({bool down, bool fresh});
typedef _Point = ({int trust, int age, Map? meta});

/// Stamped values are post-judge. A repair supplies the separate value before
/// recovery so that a breach counts even if an apology offsets it immediately.
TrustSwing? deriveTrustSwing({
  required Iterable<ChatMessage> messages,
  required int liveTrust,
  required Map? pending,
  required bool Function(ChatMessage) isSpeaker,
}) {
  final points = <_Point>[(trust: liveTrust, age: 0, meta: pending)];
  var age = 0;
  for (final message in messages) {
    if (message.isUser) {
      age++;
      continue;
    }
    if (message.isStatusBanner ||
        message.isDirectorNarration ||
        !isSpeaker(message)) {
      continue;
    }
    final meta = message.activeMetadata;
    final state = meta?['realism_state'];
    final trust = state is Map ? state['trustLevel'] : null;
    if (trust is! int) continue;
    points.add((trust: trust, age: age, meta: meta));
    if (points.length == kTrustSwingWindow + 2 || age >= kTrustSwingWindow) {
      break;
    }
  }

  int? lastRecoveryAge;
  ({int movement, int age})? strongest;
  for (var i = 0; i < points.length; i++) {
    final point = points[i];
    if (point.age >= kTrustSwingWindow) break;
    final preRepair = point.meta?[kTrustPreRepair];
    final legacyRepair =
        point.meta?.containsKey('trust_repair_verdict') ?? false;
    final recovery = preRepair is int
        ? point.trust - preRepair
        : point.meta?['trust_repair_recovery'];
    if (recovery is num && recovery > 0) lastRecoveryAge ??= point.age;
    if (legacyRepair && preRepair is! int) continue;

    final preJudge = point.meta?[kTrustPreJudge];
    final older = i + 1 < points.length
        ? points[i + 1].trust
        : (preJudge is Map ? preJudge['trustLevel'] : null);
    if (older is! int) continue;
    final movement = (preRepair is int ? preRepair : point.trust) - older;
    if (movement.abs() < kTrustSwingMeasured) continue;
    if (strongest == null ||
        (point.age == strongest.age &&
            movement.abs() > strongest.movement.abs())) {
      strongest = (movement: movement, age: point.age);
    }
  }

  if (strongest == null) return null;
  final down = strongest.movement < 0;
  final eased =
      down &&
      strongest.age >= 1 &&
      lastRecoveryAge != null &&
      lastRecoveryAge <= strongest.age;
  return (down: down, fresh: !eased && strongest.age <= kTrustSwingFreshMax);
}
