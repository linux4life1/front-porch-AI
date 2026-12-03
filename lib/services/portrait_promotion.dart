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

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/placeholder_portrait_probe.dart';
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';

AvatarImage? promotionCandidate(List<AvatarImage> looks, String? favoriteId) {
  if (looks.isEmpty) return null;
  for (final l in looks) {
    if (l.id == favoriteId) return l;
  }
  return looks.first;
}

Future<String> promoteLookOverPortrait({
  required CharacterCard card,
  required StorageService storage,
  String? candidateId,
  bool preserveMetadata = false,
  required Future<void> Function(CharacterCard card) updateCharacter,
  required Future<void> Function(String characterId, String avatarId) removeAvatar,
  required Future<String> Function(String characterId, String characterName, Uint8List bytes) addLook,
}) async {
  final looks = [
    for (final a in card.avatarImages ?? const <AvatarImage>[])
      if (a.isLook) a,
  ];
  if (looks.isEmpty) {
    throw StateError('Cannot delete the portrait with no gallery avatars');
  }
  final favId = card.frontPorchExtensions?.favoriteAvatarId;
  final promoted = candidateId == null
      ? promotionCandidate(looks, favId)!
      : looks.firstWhere((look) => look.id == candidateId);
  final bytes = await promoted.resolveFile(storage.characterBaseDir(card.name).path).readAsBytes();

  Uint8List? oldPortraitBytes;
  final oldPath = card.imagePath;
  if (oldPath != null && oldPath.isNotEmpty) {
    try {
      final oldFile = storage.resolveCharacterImage(oldPath);
      if (await oldFile.exists()) {
        oldPortraitBytes = await oldFile.readAsBytes();
      }
    } catch (_) {
      oldPortraitBytes = null; // unreadable → nothing to preserve
    }
  }

  final target = portraitWriteTarget(card: card, storage: storage);
  if (preserveMetadata) {
    await V2CardService().replacePortraitPixels(
      fallbackCard: card,
      outputPath: target.path,
      pixels: bytes,
      metadataSourcePath: oldPath == null ? null : storage.resolveCharacterImage(oldPath).path,
    );
  } else {
    await target.writeAsBytes(bytes);
  }
  await FileImage(target).evict();

  if (favId == promoted.id) {
    (card.frontPorchExtensions ??= FrontPorchExtensions()).favoriteAvatarId = null;
  }
  await updateCharacter(card);
  await removeAvatar(card.dbId!, promoted.id);
  if (oldPortraitBytes != null) {
    await addLook(card.dbId!, card.name, oldPortraitBytes);
  }
  return promoted.id;
}

File portraitWriteTarget({required CharacterCard card, required StorageService storage}) {
  final oldPath = card.imagePath;
  if (oldPath != null && oldPath.isNotEmpty) {
    final old = storage.resolveCharacterImage(oldPath);
    if (p.isWithin(storage.charactersDir.path, old.path) && old.existsSync()) {
      return old;
    }
  }
  final safe = card.name.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
  storage.charactersDir.createSync(recursive: true);
  final target = File(p.join(storage.charactersDir.path, '${safe}_${DateTime.now().millisecondsSinceEpoch}.png'));
  card.imagePath = target.path;
  return target;
}

bool hasUsablePortrait(CharacterCard card, StorageService storage) {
  final path = card.imagePath;
  if (path == null || path.isEmpty) return false;
  return storage.resolveCharacterImage(path).existsSync();
}

Future<bool> isPlaceholderPortrait(CharacterCard card, StorageService storage) async {
  if (!hasUsablePortrait(card, storage)) return false;
  try {
    final file = storage.resolveCharacterImage(card.imagePath!);
    final decoded = img.decodeImage(await file.readAsBytes());
    return decoded != null && isSolidPlaceholderImage(decoded);
  } catch (_) {
    return false;
  }
}

Future<bool> bootstrapPortraitIfMissing({
  required CharacterCard card,
  required StorageService storage,
  required List<int> bytes,
  required Future<void> Function(CharacterCard card) updateCharacter,
}) async {
  if (bytes.isEmpty) return false;
  try {
    if (img.decodeImage(Uint8List.fromList(bytes)) == null) return false;
  } catch (_) {
    return false;
  }
  if (hasUsablePortrait(card, storage)) {
    if (!await isPlaceholderPortrait(card, storage)) return false;
  }
  final target = portraitWriteTarget(card: card, storage: storage);
  await target.writeAsBytes(bytes);
  await FileImage(target).evict();
  await updateCharacter(card);
  return true;
}
