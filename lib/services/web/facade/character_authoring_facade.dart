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

import 'package:path/path.dart' as p;

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart';
import 'package:front_porch_ai/ui/dialogs/avatar_gallery/avatar_gallery_io.dart'
    show SpritePackResult, SpritePackTooLarge, decodeSpritePack;
import 'package:front_porch_ai/utils/emotion_labels.dart';
import 'package:front_porch_ai/utils/portrait_image_cache.dart';

class CharacterAuthoringFacade {
  CharacterAuthoringFacade(this._repo, this._storage);

  final CharacterRepository _repo;
  final StorageService _storage;

  Future<bool> delete(String id) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    await _repo.deleteCharacter(card, chatsDir: _storage.chatsDir);
    return true;
  }

  Future<List<Map<String, dynamic>>> avatars(String id) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return const [];
    final images = await _repo.getAvatarImages(id);
    final favoriteId = card.frontPorchExtensions?.favoriteAvatarId;
    return images
        .map(
          (a) => {
            'id': a.id,
            'label': a.isLook ? '' : (a.label ?? ''),
            'displayOrder': a.displayOrder,
            'isPrime': a.displayOrder + 1 == card.primeAvatarIndex,
            'isLook': a.isLook,
            'isFavorite': a.id == favoriteId,
          },
        )
        .toList();
  }

  Future<bool> addAvatar(String id, List<int> bytes, String? label) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    final clean = (label == null || label.trim().isEmpty || label.trim() == AvatarImage.lookLabel) ? null : label;
    await _repo.addAvatar(id, card.name, Uint8List.fromList(bytes), clean);
    return true;
  }

  Future<bool> addLook(String id, List<int> bytes) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    await _repo.addLook(id, card.name, Uint8List.fromList(bytes));
    return true;
  }

  Future<bool> attachPortrait(String id, List<int> bytes) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    final target = portraitWriteTarget(card: card, storage: _storage);
    await target.writeAsBytes(bytes);
    await evictPortraitImage(target);
    await _repo.updateCharacter(card);
    return true;
  }

  Future<bool> setAvatarLabel(String id, String avatarId, String label) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    final images = await _repo.getAvatarImages(id);
    if (!images.any((a) => a.id == avatarId && !a.isLook)) return false;
    final clean = label.trim();
    if (clean.isNotEmpty && !EmotionLabels.all.contains(clean)) return false;
    await _repo.updateAvatarLabel(avatarId, clean);
    return true;
  }

  static const int maxExpressionZipUnpackedBytes = 64 * 1024 * 1024;

  Future<({int added, int unrecognized, bool tooLarge})?> importExpressionZip(String id, List<int> bytes) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return null;
    final SpritePackResult result;
    try {
      result = decodeSpritePack(Uint8List.fromList(bytes), maxUnpackedBytes: maxExpressionZipUnpackedBytes);
    } on SpritePackTooLarge {
      return (added: 0, unrecognized: 0, tooLarge: true);
    }
    var added = 0;
    for (final e in result.entries) {
      await _repo.addAvatar(id, card.name, e.bytes, e.emotion);
      added++;
    }
    if (added > 0 && !_storage.expressionSettings.expressionEnabled) {
      await _storage.expressionSettings.setExpressionEnabled(true);
    }
    return (added: added, unrecognized: result.unrecognized, tooLarge: false);
  }

  Future<bool> deletePortrait(String id) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    card.avatarImages = await _repo.getAvatarImages(id);
    if (!card.avatarImages!.any((a) => a.isLook)) return false;
    await _repo.deletePortraitPromotingLook(card);
    return true;
  }

  Future<bool> removeAvatar(String id, String avatarId) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    final wasFavorite = card.frontPorchExtensions?.favoriteAvatarId == avatarId;
    final before = await _repo.getAvatarImages(id);
    final removed = before.where((a) => a.id == avatarId).firstOrNull;
    final removedPrimeIdx = removed != null ? removed.displayOrder + 1 : -1;

    await _repo.removeAvatar(id, avatarId);

    if (wasFavorite) await setFavorite(id, null); // → portrait
    if (card.primeAvatarIndex == removedPrimeIdx) {
      final remaining = (await _repo.getAvatarImages(id)).where((a) => !a.isLook).toList()
        ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
      final newPrime = remaining.isNotEmpty ? remaining.first.displayOrder + 1 : 1;
      await _repo.setPrimeAvatar(id, newPrime);
      card.primeAvatarIndex = newPrime;
    }
    return true;
  }

  Future<bool> setPrime(String id, String avatarId) async {
    final images = await _repo.getAvatarImages(id);
    AvatarImage? target;
    for (final a in images) {
      if (a.id == avatarId) {
        target = a;
        break;
      }
    }
    if (target == null) return false;
    final primeIndex = target.displayOrder + 1;
    await _repo.setPrimeAvatar(id, primeIndex);
    final card = await _repo.getCharacterCardById(id);
    if (card != null) card.primeAvatarIndex = primeIndex;
    return true;
  }

  Future<File?> avatarFile(String id, String avatarId) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return null;
    final images = await _repo.getAvatarImages(id);
    AvatarImage? target;
    for (final a in images) {
      if (a.id == avatarId) {
        target = a;
        break;
      }
    }
    if (target == null) return null;
    final safeName = card.name.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
    final characterBaseDir = p.join(_storage.charactersDir.path, safeName);
    final file = target.resolveFile(characterBaseDir);
    return file.existsSync() ? file : null;
  }

  Future<bool> setFavorite(String id, String? avatarId) async {
    final card = await _repo.getCharacterCardById(id);
    if (card == null) return false;
    final clean = (avatarId == null || avatarId.trim().isEmpty) ? null : avatarId;
    final ext = card.frontPorchExtensions ?? FrontPorchExtensions();
    ext.favoriteAvatarId = clean;
    card.frontPorchExtensions = ext;
    card.avatarImages = await _repo.getAvatarImages(id);
    if (clean != null && !hasUsablePortrait(card, _storage)) {
      AvatarImage? target;
      for (final a in card.avatarImages ?? const <AvatarImage>[]) {
        if (a.id == clean) {
          target = a;
          break;
        }
      }
      if (target != null) {
        final file = target.resolveFile(_storage.characterBaseDir(card.name).path);
        if (file.existsSync()) {
          await bootstrapPortraitIfMissing(
            card: card,
            storage: _storage,
            bytes: await file.readAsBytes(),
            updateCharacter: _repo.updateCharacter,
          );
          return true;
        }
      }
    }
    await _repo.updateCharacter(card);
    return true;
  }
}
