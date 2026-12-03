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

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/avatar_gallery.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/services/portrait_promotion.dart';
import 'package:front_porch_ai/utils/utils.dart';

enum WardrobeMode { library, inChat }

class AvatarGalleryController extends ChangeNotifier {
  AvatarGalleryController({
    required this.libraryCard,
    required this.repository,
    required this.storage,
    required this.mode,
    this.chat,
  });

  final CharacterCard libraryCard;
  final CharacterRepository repository;
  final StorageService storage;
  final WardrobeMode mode;

  final ChatService? chat;

  static const int maxExpressions = 30;

  List<AvatarImage> looks = const [];
  List<AvatarImage> expressions = const [];

  String? favoriteId;

  int primeIndex = 1;

  final Map<String, String> tempLabels = {};

  bool saving = false;

  String? lastError;

  bool expressionsExpanded = false;

  int mediaGen = 0;

  bool _disposed = false;

  void _bumpMedia() => mediaGen++;

  Future<void> _evictPortraitImage() async {
    final f = portraitFile();
    if (f != null) await evictPortraitImage(f);
  }

  @override
  void dispose() {
    _disposed = true;
    if (_needsCloseBroadcast) {
      final repo = repository;
      Future(() => repo.notifyCharactersChanged());
    }
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  String? get dbId => libraryCard.dbId;
  String? get portraitPath => libraryCard.imagePath;
  String get baseDirPath => storage.characterBaseDir(libraryCard.name).path;

  String? get selectedFaceId => (mode == WardrobeMode.inChat && dbId != null) ? chat?.selectedLookFor(dbId!) : null;

  File? portraitFile() => portraitPath == null ? null : storage.resolveCharacterImage(portraitPath!);

  File fileFor(AvatarImage a) => a.resolveFile(baseDirPath);

  Future<void> init() async {
    _loadFromCard(libraryCard.avatarImages ?? const []);
    favoriteId = libraryCard.frontPorchExtensions?.favoriteAvatarId;
    primeIndex = libraryCard.primeAvatarIndex;
    expressionsExpanded = storage.expressionSettings.expressionEnabled || expressions.isNotEmpty;
    notifyListeners();
    await _reload();
  }

  void _loadFromCard(List<AvatarImage> all) {
    looks = looksFrom(all);
    expressions = expressionsFrom(all);
    for (final e in expressions) {
      tempLabels.putIfAbsent(e.id, () => e.label ?? '');
    }
  }

  Future<void> _reload() async {
    if (dbId == null) return;
    final all = await repository.getAvatarImages(dbId!);
    _loadFromCard(all);
    libraryCard.avatarImages = all;
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    saving = true;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      lastError = '$e';
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  Future<void> setFavorite(String? avatarId) => _run(() => _persistFavorite(avatarId));

  Future<void> _persistFavorite(String? id) async {
    favoriteId = id;
    (libraryCard.frontPorchExtensions ??= FrontPorchExtensions()).favoriteAvatarId = id;
    if (id != null && !hasUsablePortrait(libraryCard, storage)) {
      final img = looks.followedBy(expressions).where((a) => a.id == id).firstOrNull;
      if (img != null) {
        final file = fileFor(img);
        if (await file.exists()) {
          await bootstrapPortraitIfMissing(
            card: libraryCard,
            storage: storage,
            bytes: await file.readAsBytes(),
            updateCharacter: (c) => repository.updateCharacter(c, notify: false),
          );
          await _evictPortraitImage();
          _bumpMedia();
          _needsCloseBroadcast = true;
          return;
        }
      }
    }
    await repository.updateCharacter(libraryCard, notify: false);
    _needsCloseBroadcast = true;
  }

  bool _needsCloseBroadcast = false;

  Future<void> addLook(Uint8List bytes) => _run(() async {
    if (dbId == null) return;
    await repository.addLook(dbId!, libraryCard.name, bytes);
    final fresh = await repository.getCharacterCardById(dbId!);
    if (fresh?.imagePath != null) libraryCard.imagePath = fresh!.imagePath;
    await _evictPortraitImage();
    _bumpMedia();
    await _reload();
    _needsCloseBroadcast = true;
  });

  Future<void> selectFaceInChat(String? faceId) async {
    if (mode != WardrobeMode.inChat || dbId == null) return;
    await chat?.setLookForCharacter(dbId!, faceId);
    notifyListeners();
  }

  Future<void> replacePortrait(Uint8List bytes) => _run(() async {
    final metadataSourcePath = portraitFile()?.path;
    final target = portraitWriteTarget(card: libraryCard, storage: storage);
    await V2CardService().replacePortraitPixels(
      fallbackCard: libraryCard,
      outputPath: target.path,
      pixels: bytes,
      metadataSourcePath: metadataSourcePath,
    );
    await evictPortraitImage(target);
    await repository.updateCharacterImagePathOnly(libraryCard, notify: false);
    await _evictPortraitImage();
    _bumpMedia();
    _needsCloseBroadcast = true;
  });

  Future<void> deletePortrait() => _run(() async {
    if (dbId == null) return;
    final promotedId = await repository.deletePortraitPromotingLook(libraryCard);
    favoriteId = libraryCard.frontPorchExtensions?.favoriteAvatarId;
    if (mode == WardrobeMode.inChat && selectedFaceId == promotedId) {
      await chat?.setLookForCharacter(dbId!, null);
    }
    await _evictPortraitImage();
    _bumpMedia();
    await _reload();
    _needsCloseBroadcast = true;
  });

  Future<void> addExpression(Uint8List bytes, String? emotion) => _run(() async {
    if (dbId == null || expressions.length >= maxExpressions) return;
    await repository.addAvatar(dbId!, libraryCard.name, bytes, emotion);
    await _reload();
  });

  Future<(int, int, int)> importSpritePack(List<({Uint8List bytes, String emotion})> entries, int unrecognized) async {
    if (dbId == null) return (0, unrecognized, 0);
    var added = 0;
    var skippedForCap = 0;
    await _run(() async {
      for (final e in entries) {
        if (expressions.length + added >= maxExpressions) {
          skippedForCap++;
          continue;
        }
        await repository.addAvatar(dbId!, libraryCard.name, e.bytes, e.emotion);
        added++;
      }
      if (added > 0) await _reload();
    });
    return (added, unrecognized, skippedForCap);
  }

  Future<void> setPrime(AvatarImage expr) => _run(() async {
    if (dbId == null) return;
    primeIndex = expr.displayOrder + 1;
    await repository.setPrimeAvatar(dbId!, primeIndex);
    libraryCard.primeAvatarIndex = primeIndex;
  });

  void setLabelDraft(String avatarId, String label) {
    tempLabels[avatarId] = label;
    notifyListeners();
  }

  Future<void> remove(AvatarImage img) => _run(() async {
    if (dbId == null) return;
    await evictPortraitImage(fileFor(img));
    await repository.removeAvatar(dbId!, img.id);
    if (favoriteId == img.id) await _persistFavorite(null);
    if (mode == WardrobeMode.inChat && selectedFaceId == img.id) {
      await chat?.setLookForCharacter(dbId!, null);
    }
    _bumpMedia();
    await _reload();
    if (!expressions.any((e) => e.displayOrder + 1 == primeIndex)) {
      primeIndex = expressions.isNotEmpty ? expressions.first.displayOrder + 1 : 1;
      libraryCard.primeAvatarIndex = primeIndex;
      await repository.setPrimeAvatar(dbId!, primeIndex);
    }
    _needsCloseBroadcast = true;
  });

  Future<void> flushOnDone() => _run(() async {
    if (dbId == null) return;
    for (final e in expressions) {
      final label = tempLabels[e.id] ?? '';
      if (label != e.label) {
        await repository.updateAvatarLabel(e.id, label);
      }
    }
    libraryCard.primeAvatarIndex = primeIndex;
    await _reload();
  });
}
