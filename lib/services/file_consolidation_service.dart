import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:front_porch_ai/app_version.dart';
import 'package:front_porch_ai/services/storage/storage.dart' show devDataRootOverride;

class FileConsolidationService {
  static String rootPathKeyFor({required bool preRelease}) => preRelease ? 'root_path_beta' : 'root_path';

  static String rootFolderNameFor({required bool preRelease}) => preRelease ? 'FrontPorchAI-Beta' : 'FrontPorchAI';

  static bool isAlreadyNested(String basename) {
    final lower = basename.toLowerCase();
    return lower == 'frontporchai' || lower == 'frontporch' || lower == 'frontporchai-beta';
  }

  static Future<void> consolidate({bool? preRelease}) async {
    // An env-pinned root is already isolated; never consolidate (move) real folders.
    if (devDataRootOverride() != null) return;
    final beta = preRelease ?? isPreRelease;
    final rootPathKey = rootPathKeyFor(preRelease: beta);
    final prefs = await SharedPreferences.getInstance();

    final docsDir = await getApplicationDocumentsDirectory();
    final currentRootPath = prefs.getString(rootPathKey) ?? docsDir.path;

    // library (issue #206: groups/ and custom_backgrounds left behind).
    final basename = p.basename(currentRootPath);
    if (isAlreadyNested(basename) || !p.equals(currentRootPath, docsDir.path)) {
      await _migrateSystemDependencies(currentRootPath);
      return;
    }

    final targetRootPath = p.join(currentRootPath, rootFolderNameFor(preRelease: beta));
    final targetRoot = Directory(targetRootPath);

    final internalScatteredFolders = ['KoboldManager', 'chats', 'worlds', 'models', 'koboldcpp_bin'];

    bool needsMigration = false;
    for (String folder in internalScatteredFolders) {
      if (await Directory(p.join(currentRootPath, folder)).exists()) {
        needsMigration = true;
        break;
      }
    }

    if (!needsMigration && prefs.getString(rootPathKey) != null) {
      if (!await targetRoot.exists()) {
        await targetRoot.create(recursive: true);
      }
      await prefs.setString(rootPathKey, targetRootPath);
      await _migrateSystemDependencies(targetRootPath);
      return;
    } else if (needsMigration) {
      debugPrint('[Consolidator] Scattered files detected. Aggregating into ${targetRoot.path}...');
      if (!await targetRoot.exists()) {
        await targetRoot.create(recursive: true);
      }

      for (String folder in internalScatteredFolders) {
        final scatteredDir = Directory(p.join(currentRootPath, folder));
        final targetDir = Directory(p.join(targetRootPath, folder));

        if (await scatteredDir.exists()) {
          try {
            await _moveDirectory(scatteredDir, targetDir);
            await scatteredDir.delete(recursive: true);
            debugPrint('[Consolidator] Relocated $folder');
          } catch (e) {
            debugPrint('[Consolidator] Error relocating $folder: $e');
          }
        }
      }

      await prefs.setString(rootPathKey, targetRootPath);
      await _migrateSystemDependencies(targetRootPath);
    }
  }

  static Future<void> _migrateSystemDependencies(String targetRootPath) async {
    final appSupport = await getApplicationSupportDirectory();
    final systemDir = Directory(p.join(targetRootPath, 'system'));

    if (!await systemDir.exists()) {
      await systemDir.create(recursive: true);
    }

    final systemFoldersMap = {
      'piper_voices': 'piper_voices',
      'kokoro_models': 'kokoro_models',
      'whisper_models': 'whisper_models',
      'image_cache': 'image_cache',
    };

    for (var entry in systemFoldersMap.entries) {
      final oldDir = Directory(p.join(appSupport.path, entry.key));
      final newDir = Directory(p.join(systemDir.path, entry.value));

      if (await oldDir.exists()) {
        debugPrint('[Consolidator] Moving hidden system files: ${entry.key} -> ${newDir.path}');
        try {
          await _moveDirectory(oldDir, newDir);
          await oldDir.delete(recursive: true);
        } catch (e) {
          debugPrint('[Consolidator] Failed to move system folder ${entry.key}: $e');
        }
      }
    }
  }

  static Future<void> _moveDirectory(Directory source, Directory destination) async {
    if (!await destination.exists()) {
      await destination.create(recursive: true);
    }
    await for (final entity in source.list(recursive: false)) {
      final baseName = p.basename(entity.path);
      final newPath = p.join(destination.path, baseName);
      if (entity is File) {
        await entity.copy(newPath);
        await entity.delete();
      } else if (entity is Directory) {
        await _moveDirectory(entity, Directory(newPath));
      }
    }
  }
}
