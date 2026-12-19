// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One full read of the character library (rows + PNG extensions + avatar
// rows), and the orphaned-portrait sweep that trusts its result.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/database/database.dart' hide AvatarImage;
import 'package:front_porch_ai/database/database.dart' as rows show AvatarImage;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_image_path.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/utils/utils.dart' show StartupTrace;

class CharacterLibraryLoader {
  const CharacterLibraryLoader(this._storage);

  final StorageService _storage;

  String resolveImagePath(String stored) => resolveStoredCharacterImage(_storage.charactersDir.path, stored);

  Future<bool> loadInto(AppDatabase db, List<CharacterCard> into) async {
    final dbChars = await db.getAllCharacters();
    StartupTrace.mark('CharacterRepository: got ${dbChars.length} rows from DB');

    into.clear();

    final missingPngNames = <String>[];
    final noCardDataNames = <String>[];

    Map<String, List<rows.AvatarImage>> avatarsByCharacter = const {};
    try {
      avatarsByCharacter = await db.getAvatarImagesGroupedByCharacter();
    } catch (e) {
      debugPrint('[CharacterRepository] Failed to load avatar images: $e');
    }

    final hadRoot = _storage.rootPath != null;
    for (final c in dbChars) {
      final card = characterFromRow(c);

      if (card.imagePath != null) {
        final basename = storedCharacterImagePath(card.imagePath!);
        if (basename != card.imagePath) {
          if (card.dbId != null) {
            await db.updateCharacterImagePath(card.dbId!, basename);
          }
        }
        card.imagePath = resolveImagePath(basename);

        // library was building 500+ log strings nobody reads on every load.
        try {
          if (!await hydrateCharacterPng(card)) noCardDataNames.add(card.name);
        } catch (e) {
          if (e is PathNotFoundException || e.toString().contains('No such file')) {
            missingPngNames.add(card.name);
          } else {
            debugPrint('[CharacterRepository] Failed to load PNG for ${card.name}: $e');
          }
        }
      }

      if (card.dbId != null) {
        final driftAvatars = avatarsByCharacter[card.dbId!];
        if (driftAvatars != null && driftAvatars.isNotEmpty) {
          card.avatarImages = driftAvatars.map(avatarFromRow).toList();
        }
      }

      into.add(card);
    }

    if (missingPngNames.isNotEmpty) {
      debugPrint(
        '[CharacterRepository] ${missingPngNames.length} characters are '
        'missing their portrait file: ${missingPngNames.join(", ")}',
      );
    }
    if (noCardDataNames.isNotEmpty) {
      debugPrint(
        '[CharacterRepository] ${noCardDataNames.length} PNGs carry no card '
        'data: ${noCardDataNames.join(", ")}',
      );
    }
    return hadRoot;
  }

  Future<int> cleanOrphanedPngs(Iterable<CharacterCard> library) async {
    try {
      final charDir = _storage.charactersDir;
      if (!await charDir.exists()) return 0;

      final referencedNames = <String>{};
      for (final c in library) {
        if (c.imagePath != null) {
          referencedNames.add(toBasename(c.imagePath!).toLowerCase());
        }
      }

      int deletedCount = 0;
      await for (final entity in charDir.list()) {
        if (entity is File && entity.path.toLowerCase().endsWith('.png')) {
          if (!referencedNames.contains(toBasename(entity.path).toLowerCase())) {
            debugPrint('[Cleanup] Deleting orphaned PNG: ${p.basename(entity.path)}');
            await entity.delete();
            deletedCount++;
          }
        }
      }

      if (deletedCount > 0) {
        debugPrint('[Cleanup] Deleted $deletedCount orphaned character PNG(s)');
      }
      return deletedCount;
    } catch (e) {
      debugPrint('[Cleanup] Error cleaning orphaned PNGs: $e');
      return 0;
    }
  }
}

// Load PNG-only metadata while retaining row-backed fields.
Future<bool> hydrateCharacterPng(CharacterCard card) async {
  final path = card.imagePath;
  if (path == null) return false;
  final png = await V2CardService().readCard(path);
  if (png == null) return false;
  card
    ..frontPorchExtensions = png.frontPorchExtensions
    ..rawExtensions = png.rawExtensions
    ..title = png.title
    ..creator = png.creator
    ..creatorNotes = png.creatorNotes
    ..characterVersion = png.characterVersion;
  return true;
}
