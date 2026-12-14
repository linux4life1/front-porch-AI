// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import '../../models/character_card.dart';
import '../v2_card_service.dart';

final _writes = <String, Future<void>>{};

/// Desktop and hosted editors share the same lock per stored card or member.
/// A voice comparison belongs inside the same lease as its write.
Future<T> serializeCharacterEditorWrite<T>(String target, Future<T> Function() write) async {
  final previous = _writes[target];
  final finished = Completer<void>();
  _writes[target] = finished.future;
  await previous;
  try {
    return await write();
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
