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
import 'package:path/path.dart' as path;

class AppDirectories {
  final String? rootPath;
  final String? customModelsPath;

  AppDirectories({required this.rootPath, required this.customModelsPath});

  Directory get binDir => Directory(rootPath != null ? path.join(rootPath!, 'koboldcpp_bin') : '');

  Directory get modelsDir => customModelsPath != null && customModelsPath!.isNotEmpty
      ? Directory(customModelsPath!)
      : Directory(path.join(rootPath ?? '', 'models'));

  Directory get chatsDir => Directory(path.join(rootPath ?? '', 'chats'));

  Directory get worldsDir => Directory(path.join(rootPath ?? '', 'worlds'));

  Directory get toolsDir => Directory(path.join(rootPath ?? '', 'tools'));

  Directory get skillsDir => Directory(path.join(rootPath ?? '', 'skills'));

  Directory get charactersDir => Directory(path.join(rootPath ?? '', 'KoboldManager', 'Characters'));

  Directory get groupsDir => Directory(path.join(rootPath ?? '', 'groups'));

  Directory get customBackgroundDir => Directory(path.join(rootPath ?? '', 'custom_backgrounds'));

  Directory get audioDir => Directory(path.join(rootPath ?? '', 'audio'));

  Directory get webThumbnailCacheDir => Directory(path.join(rootPath ?? '', 'cache', 'web_thumbs'));

  Directory get stoopAssetCacheDir => Directory(path.join(rootPath ?? '', 'cache', 'stoop_assets'));

  File resolveCharacterImage(String imagePath) {
    if (path.isAbsolute(imagePath)) return File(imagePath);
    final resolved = File(path.join(charactersDir.path, imagePath));
    return resolved;
  }

  Directory characterBaseDir(String characterName) {
    final safeName = characterName.replaceAll(RegExp(r'[^\w\s\-]'), '').replaceAll(' ', '_');
    return Directory(path.join(charactersDir.path, safeName));
  }

  Directory characterAvatarDir(String characterName) =>
      Directory(path.join(characterBaseDir(characterName).path, 'avatars'));
}
