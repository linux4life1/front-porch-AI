// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../models/character_card.dart';
import '../../models/zonos_accent.dart';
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

/// Only fields edited since opening the form may replace saved data. Voice
/// and steering are checked separately, including a deliberate switch to Off.
/// The caller holds the card's write lease and supplies a detached draft.
void mergeConcurrentCardEdits(CharacterCard before, CharacterCard draft, CharacterCard saved) {
  final original = before.toJson();
  final current = saved.toJson();
  final proposed = draft.toJson();
  T field<T>(String key, T local, T remote) {
    final previous = jsonEncode(original[key]);
    final latest = jsonEncode(current[key]);
    if (latest == previous) return local;
    final edited = jsonEncode(proposed[key]);
    if (edited == previous || edited == latest) return remote;
    throw StateError('Both editors changed ${key.replaceAll('_', ' ')}. Review the saved character before trying again.');
  }

  draft
    ..name = field('name', draft.name, saved.name)
    ..title = field('title', draft.title, saved.title)
    ..description = field('description', draft.description, saved.description)
    ..personality = field('personality', draft.personality, saved.personality)
    ..scenario = field('scenario', draft.scenario, saved.scenario)
    ..firstMessage = field('first_mes', draft.firstMessage, saved.firstMessage)
    ..mesExample = field('mes_example', draft.mesExample, saved.mesExample)
    ..systemPrompt = field('system_prompt', draft.systemPrompt, saved.systemPrompt)
    ..postHistoryInstructions = field('post_history_instructions', draft.postHistoryInstructions, saved.postHistoryInstructions)
    ..alternateGreetings = field('alternate_greetings', draft.alternateGreetings, saved.alternateGreetings)
    ..tags = field('tags', draft.tags, saved.tags)
    ..worldNames = field('world_names', draft.worldNames, saved.worldNames)
    ..loreWorldNames = field('lore_world_names', draft.loreWorldNames, saved.loreWorldNames)
    ..creator = field('creator', draft.creator, saved.creator)
    ..creatorNotes = field('creator_notes', draft.creatorNotes, saved.creatorNotes)
    ..characterVersion = field('character_version', draft.characterVersion, saved.characterVersion);
  if (before.lorebook == null && draft.lorebook?.entries.isEmpty == true) proposed['character_book'] = null;
  draft.lorebook = field('character_book', draft.lorebook, saved.lorebook);

  // Editor controls can change independent keys of the same extension.
  // Treat arrays as units so a stale form cannot combine mismatched entries.
  if (jsonEncode(original['extensions']) == jsonEncode(current['extensions'])) return;
  final accent = draft.zonosAccent;
  final merged = _mergeExtensions(original['extensions'], proposed['extensions'], current['extensions']);
  final porch = merged.remove('front_porch');
  draft.rawExtensions = merged;
  if (accent != draft.zonosAccent) draft.zonosAccent = accent;
  if (porch is Map<String, dynamic>) {
    draft.frontPorchExtensions = FrontPorchExtensions.fromJson(porch, alternateGreetings: draft.alternateGreetings);
  } else {
    draft.frontPorchExtensions = null;
  }
}

Map<String, dynamic> _mergeExtensions(Map? original, Map? local, Map? remote) {
  final merged = Map<String, dynamic>.of((local ?? const {}).cast<String, dynamic>());
  for (final key in {...?original?.keys, ...?remote?.keys}) {
    if (key == zonosAccentExtension || jsonEncode(original?[key]) == jsonEncode(remote?[key])) continue;
    if (jsonEncode(original?[key]) == jsonEncode(local?[key])) {
      if (remote?.containsKey(key) ?? false) {
        merged[key] = remote![key];
      } else {
        merged.remove(key);
      }
    } else if (local?[key] is Map && remote?[key] is Map && (original?[key] == null || original?[key] is Map)) {
      merged[key] = _mergeExtensions(original?[key], local![key], remote![key]);
    } else if (jsonEncode(local?[key]) != jsonEncode(remote?[key])) {
      throw StateError('Both editors changed the same character setting. Review the saved character before trying again.');
    }
  }
  return merged;
}
