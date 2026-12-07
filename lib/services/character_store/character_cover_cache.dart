// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/storage_service.dart';

class CharacterCoverCache {
  CharacterCoverCache(this._storage);

  final StorageService _storage;
  final Map<String, File?> _cache = {};

  void clear() => _cache.clear();

  File? fileFor(CharacterCard card, {required int epoch}) {
    final favId = card.frontPorchExtensions?.favoriteAvatarId;
    final key = '${card.name}|$favId|${card.imagePath}|$epoch';
    if (_cache.containsKey(key)) return _cache[key];
    if (_cache.length > 512) _cache.clear();

    File? result;
    if (favId != null) {
      for (final a in card.avatarImages ?? const <AvatarImage>[]) {
        if (a.id == favId) {
          final f = a.resolveFile(_storage.characterBaseDir(card.name).path);
          if (f.existsSync()) result = f;
          break;
        }
      }
    }
    if (result == null) {
      final img = card.imagePath;
      if (img != null && img.isNotEmpty) {
        result = _storage.resolveCharacterImage(img);
      }
    }
    _cache[key] = result;
    return result;
  }
}
