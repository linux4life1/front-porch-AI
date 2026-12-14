// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../models/character_card.dart';
import '../v2_card_service.dart';

final _writes = <Object, Future<void>>{};
final _heldWrite = Object();

bool holdsCharacterEditorWrite(Object target) {
  final held = Zone.current[_heldWrite] as (Object, Completer<void>)?;
  return held != null && held.$1 == target && !held.$2.isCompleted;
}

/// Desktop and hosted editors share a lock per card, member or unsaved form.
/// A voice comparison belongs inside the same lease as its write.
Future<T> serializeCharacterEditorWrite<T>(Object target, Future<T> Function() write) async {
  if (holdsCharacterEditorWrite(target)) return write();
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

Future<Uint8List?> readOptionalEditorPortrait(String? path) async {
  if (path == null) return null;
  try {
    return await File(path).readAsBytes();
  } on FileSystemException {
    // New cards use the default portrait when their source cannot be read.
    return null;
  }
}
