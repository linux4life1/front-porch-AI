// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card import (single + bulk, PNG or standalone V2 JSON) and duplication
// (library copy + the group private-copy variant) for the character library.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'package:front_porch_ai/database/database.dart';
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_store/character_row_codec.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';

class CharacterImporter {
  CharacterImporter({
    required AppDatabase Function() db,
    required StorageService storage,
    required List<CharacterCard> Function() characters,
    required CharacterCard? Function(String? stableId) findByStableId,
    required Future<void> Function(CharacterCard card) updateCharacter,
    required Future<void> Function(String characterId) clearGalleryLooks,
    required void Function(CharacterCard card) addToLibrary,
  }) : _db = db,
       _storage = storage,
       _characters = characters,
       _findByStableId = findByStableId,
       _updateCharacter = updateCharacter,
       _clearGalleryLooks = clearGalleryLooks,
       _addToLibrary = addToLibrary;

  final AppDatabase Function() _db;
  final StorageService _storage;
  final List<CharacterCard> Function() _characters;
  final CharacterCard? Function(String? stableId) _findByStableId;
  final Future<void> Function(CharacterCard card) _updateCharacter;
  final Future<void> Function(String characterId) _clearGalleryLooks;
  final void Function(CharacterCard card) _addToLibrary;

  Future<CharacterCard?> importFile(File file, {CharacterCard? forceReplaceTarget}) async {
    final v2Service = V2CardService();

    final isJson = file.path.toLowerCase().endsWith('.json');

    CharacterCard? card = isJson
        ? await v2Service.readCardFromJsonFile(file.path)
        : await v2Service.readCard(file.path);

    card ??= CharacterCard(
      name: p.basenameWithoutExtension(file.path),
      description: '',
      imagePath: isJson ? null : file.path,
    );

    return await _persist(card, sourceFileForCopy: isJson ? null : file, forceReplaceTarget: forceReplaceTarget);
  }

  Future<CharacterCard?> _persist(
    CharacterCard card, {
    File? sourceFileForCopy,
    CharacterCard? forceReplaceTarget,
  }) async {
    final charDir = _storage.charactersDir;
    if (!await charDir.exists()) {
      await charDir.create(recursive: true);
    }

    final safeName = card.name.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');

    final stableMatch = _findByStableId(card.frontPorchExtensions?.stableId);
    CharacterCard? target = stableMatch;
    if (target == null && forceReplaceTarget != null) {
      final rid = forceReplaceTarget.dbId;
      if (rid != null) {
        for (final c in _characters()) {
          if (c.dbId == rid) {
            target = c;
            break;
          }
        }
      }
      target ??= forceReplaceTarget;
    }

    card.frontPorchExtensions ??= FrontPorchExtensions();
    final incomingStable = card.frontPorchExtensions!.stableId;
    if ((incomingStable == null || incomingStable.isEmpty) && target != null) {
      final keep = target.frontPorchExtensions?.stableId;
      if (keep != null && keep.isNotEmpty) {
        card.frontPorchExtensions!.stableId = keep;
      }
    }
    card.frontPorchExtensions!.ensureStableId();

    String destPath;
    if (target != null && target.imagePath != null) {
      destPath = target.imagePath!;
    } else if (sourceFileForCopy != null) {
      destPath = '${charDir.path}/${safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
    } else if (card.imagePath != null) {
      destPath = '${charDir.path}/${safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
    } else {
      destPath = '${charDir.path}/${safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
    }

    final v2Service = V2CardService();
    final sourcePathForEmbed = sourceFileForCopy?.path ?? card.imagePath;
    await v2Service.saveCardAsPng(card, destPath, sourcePathForEmbed);

    final destFile = File(destPath);
    if (!destFile.existsSync() || destFile.lengthSync() == 0) {
      debugPrint('[Import] Written file missing or empty: $destPath');
    }

    card.imagePath = destPath;

    final dbImagePath = card.imagePath != null ? toBasename(card.imagePath!) : null;

    if (target != null) {
      if (target.imagePath != null) {
        final oldBase = toBasename(target.imagePath!);
        final newBase = toBasename(destPath);
        if (oldBase != newBase) {
          try {
            final oldFile = File(target.imagePath!);
            if (await oldFile.exists()) {
              await oldFile.delete();
              debugPrint(
                '[Import] Deleted previous PNG for matched identity '
                '${card.name} (old=$oldBase)',
              );
            }
          } catch (e) {
            debugPrint('[Import] Could not delete previous PNG on reimport: $e');
          }
        }
      }
      card.dbId = target.dbId;
      await _clearGalleryLooks(card.dbId!);

      await _updateCharacter(card);
    } else {
      final dbId = await _db().insertCharacterReturningId(characterCompanion(card, dbImagePath: dbImagePath));
      card.dbId = dbId;

      _addToLibrary(card);
    }

    return card;
  }

  static Future<Map<String, dynamic>> importAll(
    List<File> files, {
    required Future<CharacterCard?> Function(File file) importOne,
    void Function(int current, int total, String name, String? error)? onProgress,
    bool Function()? isCancelled,
  }) async {
    int imported = 0;
    int failed = 0;
    final List<String> errors = [];

    for (int i = 0; i < files.length; i++) {
      if (isCancelled != null && isCancelled()) break;

      final file = files[i];
      final fileName = file.path.split(Platform.pathSeparator).last;
      try {
        final card = await importOne(file);
        if (card != null) {
          imported++;
          onProgress?.call(i + 1, files.length, card.name, null);
        } else {
          failed++;
          final err = 'No card data found in $fileName';
          errors.add(err);
          onProgress?.call(i + 1, files.length, fileName, err);
        }
      } catch (e) {
        failed++;
        final err = '$fileName: $e';
        errors.add(err);
        onProgress?.call(i + 1, files.length, fileName, e.toString());
      }
    }

    return {'imported': imported, 'failed': failed, 'errors': errors};
  }

  Future<CharacterCard> duplicate(
    CharacterCard card, {
    String? targetDirOverride,
    String? forcedBasename,
    bool skipLibraryInsert = false,
    String? newNameOverride,
  }) async {
    final newName = newNameOverride ?? '${card.name} (duplicate)';

    final clonedCard = CharacterCard(
      name: newName,
      title: card.title,
      creator: card.creator,
      creatorNotes: card.creatorNotes,
      characterVersion: card.characterVersion,
      description: card.description,
      personality: card.personality,
      scenario: card.scenario,
      firstMessage: card.firstMessage,
      mesExample: card.mesExample,
      systemPrompt: card.systemPrompt,
      postHistoryInstructions: card.postHistoryInstructions,
      alternateGreetings: List.from(card.alternateGreetings),
      tags: List.from(card.tags),
      ttsVoice: card.ttsVoice,
      lorebook: card.lorebook != null ? Lorebook(entries: List.from(card.lorebook!.entries)) : null,
      worldNames: List.from(card.worldNames),
      loreWorldNames: card.loreWorldNames == null ? null : List.from(card.loreWorldNames!),
      frontPorchExtensions: card.frontPorchExtensions != null ? card.frontPorchExtensions!.copyWith() : null,
      rawExtensions: card.rawExtensions != null ? Map<String, dynamic>.from(card.rawExtensions!) : null,
    );

    if (clonedCard.frontPorchExtensions != null) {
      clonedCard.frontPorchExtensions!.stableId = const Uuid().v4();
    }

    if (card.imagePath != null) {
      final originalFile = File(card.imagePath!);
      if (await originalFile.exists()) {
        final charDir = targetDirOverride != null ? Directory(targetDirOverride) : _storage.charactersDir;
        if (!await charDir.exists()) {
          await charDir.create(recursive: true);
        }
        final baseForName = forcedBasename ?? newName;
        final safeName = baseForName.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
        final destPath = targetDirOverride != null
            ? '${charDir.path}/$safeName.png' // caller controls exact name (e.g. uuid)
            : '${charDir.path}/${safeName}_${DateTime.now().millisecondsSinceEpoch}.png';
        await originalFile.copy(destPath);
        clonedCard.imagePath = destPath;

        final v2Service = V2CardService();
        debugPrint(
          '[Duplicate] Saving PNG with extensions: ${clonedCard.frontPorchExtensions != null ? 'realism=${clonedCard.frontPorchExtensions!.realismEnabled}, bond=${clonedCard.frontPorchExtensions!.shortTermBond}' : 'none'}',
        );
        await v2Service.saveCardAsPng(clonedCard, destPath, destPath);
      }
    }

    if (clonedCard.imagePath == null) {
      final charDir = targetDirOverride != null ? Directory(targetDirOverride) : _storage.charactersDir;
      if (!await charDir.exists()) {
        await charDir.create(recursive: true);
      }
      final baseForName = forcedBasename ?? newName;
      final safeName = baseForName.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
      final destPath = targetDirOverride != null
          ? '${charDir.path}/$safeName.png'
          : '${charDir.path}/${safeName}_${DateTime.now().millisecondsSinceEpoch}.png';

      final v2Service = V2CardService();
      debugPrint('[Duplicate] Source had no usable avatar — generating placeholder PNG for $newName at $destPath');
      await v2Service.saveCardAsPng(clonedCard, destPath, null);
      clonedCard.imagePath = destPath;
    }

    if (!skipLibraryInsert) {
      final dbImagePath = clonedCard.imagePath != null ? toBasename(clonedCard.imagePath!) : null;
      final dbId = await _db().insertCharacterReturningId(characterCompanion(clonedCard, dbImagePath: dbImagePath));
      clonedCard.dbId = dbId;

      _addToLibrary(clonedCard);
    }
    return clonedCard;
  }
}
