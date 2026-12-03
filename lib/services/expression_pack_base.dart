// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'package:front_porch_ai/services/services.dart';

Future<Uint8List?> packCurrentPortraitImage(
  CharacterRepository repository,
  StorageService storage,
  String characterDbId,
) async {
  final card = await repository.getCharacterCardById(characterDbId);
  final path = card?.imagePath;
  if (path == null || path.isEmpty) return null;
  final file = storage.resolveCharacterImage(path);
  return await file.exists() ? file.readAsBytes() : null;
}

Future<Uint8List?> packBaseImage(
  CharacterRepository repository,
  StorageService storage,
  String characterDbId,
  String characterName,
) async {
  final portrait = await packCurrentPortraitImage(repository, storage, characterDbId);
  if (portrait != null) return portrait;

  final card = await repository.getCharacterCardById(characterDbId);

  final avatars = await repository.getAvatarImages(characterDbId);
  if (avatars.isNotEmpty) {
    final primeIdx = ((card?.primeAvatarIndex ?? 1) - 1).clamp(0, avatars.length - 1);
    final dirPath = storage.characterAvatarDir(characterName).path;
    for (final avatar in [avatars[primeIdx], ...avatars]) {
      final file = avatar.file(dirPath);
      if (await file.exists()) return file.readAsBytes();
    }
  }

  return null;
}
