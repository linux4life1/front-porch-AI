// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_gen_service.dart';
import 'package:front_porch_ai/services/chargen/chargen.dart';

/// Why a run that wrote nothing failed, in words the phone can show: what
/// the engine reported ([reported], from its `onError`), else the failure
/// it recorded (a backend refusal keeps the provider's own message), else
/// [fallback].
String chargenFailure(
  CharacterGenService gen,
  String? reported,
  String fallback,
) {
  final recorded = gen.lastFailure?.trim() ?? '';
  return reported ?? (recorded.isEmpty ? fallback : recorded);
}

/// A `chargen_error` event. `message` is additive and carries the same text
/// as `error`, which older phones read.
Map<String, dynamic> chargenErrorEvent(String text) => {
  'event': 'chargen_error',
  'error': text,
  'message': text,
};

/// A relay refusal: the route answers [status] with [error].
Map<String, dynamic> chargenRefuse(int status, String error) => {
  'ok': false,
  'status': status,
  'error': error,
};

/// Lets a progress event through at most every 120 ms. The hub paints
/// every ~33 ms anyway; a phone needs far fewer frames.
class ProgressThrottle {
  var _sentAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get ready {
    final now = DateTime.now();
    if (now.difference(_sentAt).inMilliseconds < 120) return false;
    _sentAt = now;
    return true;
  }
}

/// The facts [card] carries now, in the relay's facts shape. Warmth is not
/// stored on a card; it is read back from the opening bond.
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

/// Write [f] onto [card] exactly as the author left it: unlike
/// [applyIdentityFacts], an emptied list or field stays empty, because on
/// the Profile step an empty value is the author's choice. Without [nsfw]
/// the intimate lists are cleared, as [applyIdentityFacts] clears them.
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

/// The three profile texts in a request body, or null when one is missing.
({String description, String personality, String scenario})? profileTextsOf(
  Map<String, dynamic> body,
) {
  final d = body['description'];
  final p = body['personality'];
  final s = body['scenario'];
  if (d is! String || p is! String || s is! String) return null;
  return (description: d, personality: p, scenario: s);
}
