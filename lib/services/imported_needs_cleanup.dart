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

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'package:front_porch_ai/database/database.dart' show AppDatabase;
import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/character_repository.dart';
import 'package:front_porch_ai/services/storage/settings/realism_settings.dart' show RealismSettingsImportStamp;
import 'package:front_porch_ai/services/storage_service.dart';
import 'package:front_porch_ai/services/v2_card_service.dart';
import 'package:front_porch_ai/utils/utils.dart' show PngMetadataUtils;

const _cosmeticKeys = {
  'stable_id',
  'avatar_locked',
  'user_bubble_color',
  'user_text_color',
  'ai_bubble_color',
  'ai_text_color',
  'dialogue_color',
  'action_color',
  'chat_font_family',
  'favorite_avatar_id',
};

String _shape(FrontPorchExtensions ext) {
  final realism = Map<String, dynamic>.of(ext.toJson()['realism_engine'] as Map<String, dynamic>)
    ..removeWhere((key, _) => _cosmeticKeys.contains(key));
  return jsonEncode(realism);
}

final String _importerStamp = _shape(FrontPorchExtensions(needsSimEnabled: false));

bool isImporterNeedsStamp(FrontPorchExtensions? ext) =>
    ext != null && ext.needsSimChoice == false && _shape(ext) == _importerStamp;

class ImportedNeedsCleanupResult {
  const ImportedNeedsCleanupResult({required this.cleared, this.skipped = 0});
  final int cleared;
  final int skipped;
}

Future<ImportedNeedsCleanupResult> clearImportedNeedsStamps(CharacterRepository repo) async {
  final paths = [
    for (final c in repo.characters)
      if (c.imagePath != null && (c.frontPorchExtensions == null || isImporterNeedsStamp(c.frontPorchExtensions)))
        c.imagePath!,
  ];
  if (paths.isEmpty) return const ImportedNeedsCleanupResult(cleared: 0);

  final outcome = await _clearInBackground(paths);
  for (final entry in outcome.skipped.entries) {
    debugPrint('[ImportedNeeds] skipped ${entry.key}: ${entry.value}');
  }
  final cleared = outcome.cleared.toSet();
  for (final c in repo.characters) {
    if (cleared.contains(c.imagePath)) {
      c.frontPorchExtensions?.needsSimChoice = null;
    }
  }
  if (cleared.isNotEmpty) repo.notifyCharactersChanged();
  return ImportedNeedsCleanupResult(cleared: cleared.length, skipped: outcome.skipped.length);
}

CharacterRepository openCharacterRepository(AppDatabase db, StorageService storage) {
  final repo = CharacterRepository(db, storage);
  final cleanup = runImportedNeedsCleanupOnce(repo, storage);
  debugImportedNeedsCleanup = cleanup;
  unawaited(cleanup);
  return repo;
}

@visibleForTesting
Future<ImportedNeedsCleanupResult?>? debugImportedNeedsCleanup;

Future<ImportedNeedsCleanupResult?> runImportedNeedsCleanupOnce(
  CharacterRepository repo,
  StorageService storage,
) async {
  try {
    await storage.initialized;
    if (storage.realismSettings.importedNeedsStampCleared) return null;
    await repo.whenLoaded;
    if (!repo.libraryLoaded) await repo.loadCharacters();
    if (!repo.libraryLoaded) {
      debugPrint('[ImportedNeeds] library not loaded; trying next launch');
      return null;
    }
    final result = await clearImportedNeedsStamps(repo);
    if (result.skipped == 0) {
      await storage.realismSettings.markImportedNeedsStampCleared();
    }
    debugPrint(
      '[ImportedNeeds] ${result.cleared} imported card(s) now follow the '
      'Porch Life Needs switch; ${result.skipped} skipped'
      '${result.skipped == 0 ? '' : ', trying those next launch'}',
    );
    return result;
  } catch (e) {
    debugPrint('[ImportedNeeds] clean-up failed; trying next launch: $e');
    return null;
  }
}

typedef _FilesOutcome = ({List<String> cleared, Map<String, String> skipped});

Future<_FilesOutcome> _clearInBackground(List<String> paths) => Isolate.run(() => _clearStampsInFiles(paths));

Future<_FilesOutcome> _clearStampsInFiles(List<String> paths) async {
  final cleared = <String>[];
  final skipped = <String, String>{};
  for (final path in paths) {
    try {
      final reason = await _clearStampInFile(path);
      if (reason == null) {
        cleared.add(path);
      } else if (reason.isNotEmpty) {
        skipped[path] = reason;
      }
    } catch (e) {
      skipped[path] = '$e';
    }
  }
  return (cleared: cleared, skipped: skipped);
}

Future<String?> _clearStampInFile(String path) async {
  final file = File(path);
  final before = await file.stat();
  final bytes = await file.readAsBytes();
  final chara = PngMetadataUtils.extractTextChunk(bytes, 'chara');
  if (chara == null) {
    return _isPng(bytes) ? '' : 'not a readable PNG';
  }
  final json = utf8.decode(base64Decode(chara));
  final payload = jsonDecode(json);
  final card = V2CardService().parseCardJson(json);
  if (card == null || payload is! Map) return 'card data could not be read';
  if (!isImporterNeedsStamp(card.frontPorchExtensions)) return '';

  final data = payload['data'] is Map ? payload['data'] as Map : payload;
  final extensions = data['extensions'] as Map;
  final realism = (extensions['front_porch'] as Map)['realism_engine'] as Map;
  realism.remove('needs_sim_enabled');
  final updated = PngMetadataUtils.replaceTextChunk(bytes, 'chara', base64Encode(utf8.encode(jsonEncode(payload))));
  if (updated == null) return 'card data is not in a plain text chunk';

  final tmp = File('$path.needs-clear.tmp');
  await tmp.writeAsBytes(updated, flush: true);
  final now = await file.stat();
  if (now.modified != before.modified || now.size != before.size) {
    await tmp.delete();
    return 'the card changed while it was being cleared';
  }
  await tmp.rename(path);
  return null;
}

bool _isPng(List<int> bytes) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return false;
  }
  return true;
}
