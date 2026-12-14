// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import '../../models/character_card.dart';
import '../v2_card_service.dart';

final _writes = <String, Future<void>>{};
final _heldWrite = Object();
final _pendingVoiceActivations = <String, ({String operation, DateTime until})>{};

void holdCharacterVoiceActivation(String target, String operation) {
  _pendingVoiceActivations[target] = (operation: operation, until: DateTime.now().add(const Duration(minutes: 30)));
}

void releaseCharacterVoiceActivation(String target, String operation) {
  if (_pendingVoiceActivations[target]?.operation == operation) _pendingVoiceActivations.remove(target);
}

void checkCharacterVoiceActivation(String target, String? operation) {
  final pending = _pendingVoiceActivations[target];
  if (pending == null) return;
  if (pending.until.isBefore(DateTime.now())) {
    _pendingVoiceActivations.remove(target);
  } else if (pending.operation != operation) {
    throw StateError('A voice Save is awaiting activation. Retry or discard that Save before editing this card.');
  }
}

/// Desktop and hosted editors share the same lock per stored card or member.
/// A voice comparison belongs inside the same lease as its write.
Future<T> serializeCharacterEditorWrite<T>(String target, Future<T> Function() write) async {
  final held = Zone.current[_heldWrite] as (String, Completer<void>)?;
  if (held != null && held.$1 == target && !held.$2.isCompleted) return write();
  final previous = _writes[target];
  final finished = Completer<void>();
  _writes[target] = finished.future;
  await previous;
  try {
    return await runZoned(write, zoneValues: {_heldWrite: (target, finished)});
  } finally {
    if (identical(_writes[target], finished.future)) _writes.remove(target);
    finished.complete();
  }
}

CharacterCard detachedCharacterForEditorSave(CharacterCard original) {
  final copy = V2CardService().parseCardJson(jsonEncode(original.toJson()));
  if (copy == null) throw StateError('Could not prepare the character for saving.');
  return copy
    ..dbId = original.dbId
    ..imagePath = original.imagePath
    ..folderId = original.folderId
    ..originLibraryDbId = original.originLibraryDbId
    ..originStableId = original.originStableId
    ..createdAt = original.createdAt
    ..avatarImages = original.avatarImages?.toList()
    ..primeAvatarIndex = original.primeAvatarIndex;
}
