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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:front_porch_ai/models/models.dart';
import 'package:front_porch_ai/services/group_card_importer.dart';
import 'package:front_porch_ai/services/services.dart';
import 'package:front_porch_ai/ui/theme/app_colors.dart';
import 'package:front_porch_ai/ui/widgets/widgets.dart';
import 'package:front_porch_ai/utils/utils.dart';

Future<void> exportHomeCharacterPng(BuildContext context, CharacterCard character) async {
  String? outputFile = await GuardedPicker.saveFromBuilder(
    context,
    category: PickerPrefs.catExport,
    dialogTitle: 'Export Character Card',
    fileName: '${character.name}.png',
    type: FileType.custom,
    allowedExtensions: ['png'],
    writeTemp: (path) async {
      final v2Service = V2CardService();
      final cover = Provider.of<CharacterRepository>(context, listen: false).coverImageFileFor(character);
      await v2Service.saveCardAsPng(character, path, cover?.path ?? character.imagePath);
    },
  );

  if (outputFile != null) {
    try {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported to $outputFile')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }
}

Future<void> exportHomeCharacterJson(BuildContext context, CharacterCard character) async {
  final safeName = character.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  String? outputFile = await GuardedPicker.saveFromBuilder(
    context,
    category: PickerPrefs.catExport,
    dialogTitle: 'Export Character Card (JSON)',
    fileName: '$safeName.json',
    type: FileType.custom,
    allowedExtensions: ['json'],
    writeTemp: (path) => V2CardService().saveCardAsJson(character, path),
  );

  if (outputFile == null) return;

  try {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported to $outputFile')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }
}

Future<void> importHomeGroupCard(BuildContext context, File file, GroupCard groupCard) async {
  final groups = Provider.of<GroupChatRepository>(context, listen: false);
  final storage = Provider.of<StorageService>(context, listen: false);
  final db = liveDatabase(context);
  final result = await GroupCardImporter(groups, storage, db).importCard(groupCard);
  if (!context.mounted) return;
  if (!result.created) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Group import failed — no members could be created.')));
    return;
  }
  final msg = result.failCount > 0
      ? 'Partially imported group "${result.groupName}": ${result.successCount} member(s) succeeded, ${result.failCount} failed. The group shell was created with the successful members only (their data + private avatars are fully usable; use "Separate to my library" to extract any as solo characters).'
      : 'Imported group "${result.groupName}" with ${result.successCount} members!';
  ScaffoldMessenger.of(context).showSnackBar(
    result.failCount > 0
        ? SnackBar(
            content: Text(msg, style: TextStyle(color: AppColors.onAccentOf(context))),
            backgroundColor: AppColors.porchAmberOf(context),
          )
        : porchSnackBar(context, msg),
  );
}

Future<void> extractHomeGroupCharacters(BuildContext context, GroupChat group) async {
  final charRepo = Provider.of<CharacterRepository>(context, listen: false);

  final groupRepo = Provider.of<GroupChatRepository>(context, listen: false);
  final storage = Provider.of<StorageService>(context, listen: false);
  final folders = Provider.of<FolderService>(context, listen: false);
  final members = await groupRepo.getMembersForGroup(group.id);

  if (members.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No characters found in this group.')));
    }
    return;
  }

  final extracted = await GroupMemberExtractor(groupRepo, storage, charRepo, folders).extract(group.id);

  if (context.mounted) {
    final msg = extracted == 1
        ? 'Extracted 1 character as an individual.'
        : 'Extracted $extracted characters as individuals.';
    ScaffoldMessenger.of(context).showSnackBar(porchSnackBar(context, msg));
  }
}

Future<void> exportHomeGroupCard(BuildContext context, GroupChat group) async {
  final groupRepo = Provider.of<GroupChatRepository>(context, listen: false);
  final storage = Provider.of<StorageService>(context, listen: false);
  final db = liveDatabase(context);

  final members = await groupRepo.getMembersForGroup(group.id);

  if (members.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot export empty group')));
    }
    return;
  }

  final safeName = group.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  String? outputFile = await GuardedPicker.saveFromBuilder(
    context,
    category: PickerPrefs.catExport,
    dialogTitle: 'Export Group Card',
    fileName: '$safeName.group.png',
    type: FileType.custom,
    allowedExtensions: ['png'],
    writeTemp: (path) => GroupCardExporter(
      groupRepo,
      storage,
      db,
      Provider.of<WorldRepository>(context, listen: false),
    ).exportToFile(group, path),
  );

  if (outputFile != null) {
    try {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Group card exported to $outputFile')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Group export failed: $e')));
      }
    }
  }
}
