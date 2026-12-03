// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen_service.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';

String chargenFailure(CharacterGenService gen, String? reported, String fallback) {
  final recorded = gen.lastFailure?.trim() ?? '';
  return reported ?? (recorded.isEmpty ? fallback : recorded);
}

Map<String, dynamic> chargenErrorEvent(String text) => {'event': 'chargen_error', 'error': text, 'message': text};

Map<String, dynamic> chargenRefuse(int status, String error) => {'ok': false, 'status': status, 'error': error};

class ProgressThrottle {
  var _sentAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get ready {
    final now = DateTime.now();
    if (now.difference(_sentAt).inMilliseconds < 120) return false;
    _sentAt = now;
    return true;
  }
}

IdentityFacts identityFactsOfCard(CharacterCard card) {
  final e = card.frontPorchExtensions;
  if (e == null) return IdentityFacts(creatorNotes: card.creatorNotes);
  return IdentityFacts(
    birthday: e.birthday,
    occupation: e.occupation,
    occupationBrief: e.occupationBrief,
    hours: e.hours,
    workDays: e.workDays,
    currentTask: e.currentTask,
    warmth: e.shortTermBond > 0
        ? 'warm'
        : e.shortTermBond < 0
        ? 'cold'
        : 'strangers',
    shortTermBond: e.shortTermBond,
    trustLevel: e.trustLevel,
    ambitions: e.ambitions,
    traitKit: List<TraitKitEntry>.unmodifiable(e.traitKit),
    planLines: e.planLines,
    likes: e.likes,
    dislikes: e.dislikes,
    intimateInto: e.intimateInto,
    intimateNotInto: e.intimateNotInto,
    creatorNotes: card.creatorNotes,
  );
}

void writeEditedFacts(CharacterCard card, IdentityFacts f, {bool nsfw = true}) {
  applyIdentityFacts(card, f, nsfw: nsfw);
  final e = card.frontPorchExtensions!;
  e
    ..birthday = f.birthday
    ..occupation = f.occupation
    ..occupationBrief = f.occupationBrief
    ..hours = f.hours
    ..currentTask = f.currentTask
    ..ambitions = List.unmodifiable(f.ambitions)
    ..planLines = List.unmodifiable(f.planLines)
    ..likes = List.unmodifiable(f.likes)
    ..dislikes = List.unmodifiable(f.dislikes)
    ..intimateInto = nsfw ? List.unmodifiable(f.intimateInto) : const []
    ..intimateNotInto = nsfw ? List.unmodifiable(f.intimateNotInto) : const [];
  card.creatorNotes = f.creatorNotes;
}

({String description, String personality, String scenario})? profileTextsOf(Map<String, dynamic> body) {
  final d = body['description'];
  final p = body['personality'];
  final s = body['scenario'];
  if (d is! String || p is! String || s is! String) return null;
  return (description: d, personality: p, scenario: s);
}
